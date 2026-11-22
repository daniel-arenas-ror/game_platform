module GameServices
  # Count Up: every phone gets the same shuffled grid of 1…N and races to tap the numbers in order.
  # The server checks every tap (so the TV shows each player's progress live and nobody can fake
  # finishing): a wrong one freezes that phone for FREEZE_SECONDS. A round ends when everyone has
  # finished or the time runs out; finishers score by place, and the most points after the last
  # round wins. A new grid each round.
  class CountUp < Base
    GRID_SIZES    = [ 3, 4, 5 ].freeze
    ROUND_CHOICES = [ 1, 3, 5 ].freeze
    DEFAULT_GRID   = 5
    DEFAULT_ROUNDS = 3

    FREEZE_SECONDS = 1.0
    # Seconds to find every number, per grid size.
    ROUND_SECONDS = { 3 => 30, 4 => 45, 5 => 60 }.freeze
    # Points by finishing place; later finishers get the last one, players who didn't finish get 0.
    PLACE_POINTS = [ 10, 8, 6, 5, 4, 3, 2 ].freeze
    LAST_POINTS  = 1

    INTERNAL_KEYS = %w[loop_id loop_beat].freeze

    attr_reader :room

    def initialize(room)
      @room    = room
      @players = room.players.to_a
    end

    # Settings from the host's form: grid_size, total_rounds, hard ("1" = found numbers aren't marked).
    def setup_game!
      state = @room.game_state
      grid  = state["grid_size"].to_i
      grid  = DEFAULT_GRID unless GRID_SIZES.include?(grid)
      rounds = state["total_rounds"].to_i
      rounds = DEFAULT_ROUNDS unless ROUND_CHOICES.include?(rounds)

      @room.update!(
        status: "playing",
        game_state: state.merge(
          "phase"            => "waiting",
          "loop_id"          => nil, # ApplicationCable::ClaimedLoop
          "loop_beat"        => nil,
          "round"            => 0,
          "total_rounds"     => rounds,
          "grid_size"        => grid,
          "hard"             => [ true, "1", "true" ].include?(state["hard"]),
          "grid"             => [],
          "scores"           => @players.to_h { |p| [ p.id.to_s, 0 ] },
          "round_scores"     => {},
          "progress"         => {},
          "frozen_until"     => {},
          "finish_order"     => [],
          "finish_times"     => {},
          "round_started_at" => nil,
          "phase_ends_at"    => nil,
          "ready_ends_at"    => nil
        )
      )

      broadcast_start
      true
    end

    def self.round_seconds(grid_size) = ROUND_SECONDS.fetch(grid_size)

    def self.place_points(place) = PLACE_POINTS.fetch(place - 1, LAST_POINTS)

    def cells = @room.game_state["grid_size"].to_i**2

    # A player who came in from the QR during the game: in from the next tap, starting at 1.
    def join!(player_id)
      pid = player_id.to_s
      apply({ "_id" => @room.id, "game_state.scores.#{pid}" => { "$exists" => false } },
            "$set" => { "game_state.scores.#{pid}" => 0, "game_state.progress.#{pid}" => 0 })
    end

    def start_get_ready!(seconds)
      @room.atomic_set("game_state.phase" => "get_ready", "game_state.ready_ends_at" => Time.now.to_f + seconds)
    end

    # A new grid, everyone back to 1.
    def start_round!(round)
      @room.reload
      now = Time.now.to_f
      @room.atomic_set(
        "game_state.phase" => "playing", "game_state.round" => round,
        "game_state.grid" => (1..cells).to_a.shuffle,
        "game_state.progress" => @room.game_state["scores"].to_h.keys.to_h { [ _1, 0 ] },
        "game_state.frozen_until" => {}, "game_state.finish_order" => [], "game_state.finish_times" => {},
        "game_state.round_scores" => {}, "game_state.round_started_at" => now,
        "game_state.phase_ends_at" => now + self.class.round_seconds(@room.game_state["grid_size"].to_i)
      )
    end

    # A phone tapped `number`. Returns [result, found]:
    #   :right / :finished — it was the next number
    #   :wrong             — it wasn't; the phone is frozen for FREEZE_SECONDS
    #   :found / :frozen   — already found, or tapped while frozen: nothing happens
    #   :closed            — not playing, not in the game, or not a number on the grid
    def tap!(player_id, number)
      pid = player_id.to_s
      n   = Integer(number, exception: false)
      now = Time.now.to_f
      playing = { "_id" => @room.id, "game_state.phase" => "playing", "game_state.scores.#{pid}" => { "$exists" => true } }
      return [ :closed, nil ] unless n&.between?(1, cells) && Room.collection.find(playing).limit(1).first

      not_frozen = { "$or" => [ { "game_state.frozen_until.#{pid}" => { "$exists" => false } },
                                { "game_state.frozen_until.#{pid}" => { "$lte" => now } } ] }
      update = { "$set" => { "game_state.progress.#{pid}" => n } }
      if n == cells
        update["$set"]["game_state.finish_times.#{pid}"] = (now - @room.game_state["round_started_at"].to_f).round(2)
        update["$push"] = { "game_state.finish_order" => pid }
      end
      return [ n == cells ? :finished : :right, n ] if apply(playing.merge(not_frozen, "game_state.progress.#{pid}" => n - 1), update)

      @room.reload
      found = @room.game_state.dig("progress", pid).to_i
      return [ :frozen, found ] if @room.game_state.dig("frozen_until", pid).to_f > now
      return [ :found, found ] if n <= found

      apply(playing.merge(not_frozen), "$set" => { "game_state.frozen_until.#{pid}" => now + FREEZE_SECONDS })
      [ :wrong, found ]
    end

    def all_finished?
      state = Room.where(id: @room.id).only(:game_state).first&.game_state.to_h
      ids   = state["scores"].to_h.keys
      ids.any? && (ids - state["finish_order"].to_a).empty?
    end

    # Closes the round first, so a last tap can't land while the points are counted.
    def score_round!
      return false unless apply({ "_id" => @room.id, "game_state.phase" => "playing" }, "$set" => { "game_state.phase" => "scoring" })

      scores = @room.game_state["scores"].to_h
      order  = @room.game_state["finish_order"].to_a.select { scores.key?(_1) }
      points = scores.keys.to_h { |pid| [ pid, order.include?(pid) ? self.class.place_points(order.index(pid) + 1) : 0 ] }
      totals = points.to_h { |pid, won| [ "game_state.scores.#{pid}", scores[pid].to_i + won ] }

      @room.atomic_set(totals.merge("game_state.round_scores" => points, "game_state.phase" => "results",
                                    "game_state.phase_ends_at" => nil))
      true
    end

    def finish_game!
      @room.reload
      @room.update!(status: "finished", game_state: @room.game_state.merge("phase" => "game_over", "phase_ends_at" => nil))
    end

    # What every screen gets (the grid is the same for everyone, so nothing is secret).
    def public_state
      @room.game_state.except(*INTERNAL_KEYS).merge("cells" => cells, "seconds_left" => seconds_left)
    end

    private

    def seconds_left
      ends_at = @room.game_state["phase_ends_at"]
      ends_at ? [ (ends_at - Time.now.to_f).ceil, 0 ].max : nil
    end

    def apply(filter, update)
      changed = Room.collection.update_one(filter, update).modified_count == 1
      @room.reload if changed
      changed
    end
  end
end
