module GameServices
  # Draw My Words: each turn one player (the describer) gets a secret picture on their phone and
  # describes it out loud; everyone else draws what they hear on their own phone. Then the TV shows
  # the picture and the drawings with no names, and everyone votes for the closest one (never their
  # own). Each vote is a point for its artist. Every player describes once per round.
  #
  # Phases: waiting → get_ready → (drawing → vote → reveal)… → game_over.
  # This class holds the rules; Games::DrawMyWordsChannel runs the clock.
  class DrawMyWords < Base
    ROUNDS            = (2..8).to_a.freeze
    DEFAULT_ROUNDS    = 2
    DRAW_TIMES        = [ 60, 90, 120 ].freeze
    DEFAULT_DRAW_TIME = 90
    DIFFICULTIES       = Figures::DIFFICULTIES
    DEFAULT_DIFFICULTY = "medium"
    MIN_PLAYERS       = 2 # with fewer left the game ends

    MAX_STROKES       = 400  # per drawing
    MAX_STROKE_POINTS = 1000 # per stroke
    # Paint bucket: a "stroke" with one point and fill: true, flood-filled on every screen.
    MAX_FILLS = 30 # per drawing: each one costs every screen a full-canvas pass when it redraws

    attr_reader :room

    def initialize(room)
      @room    = room
      @players = room.players.to_a
    end

    # Settings from the host's form: rounds, draw_time, difficulty.
    def setup_game!
      state  = @room.game_state
      ids    = @players.map { |p| p.id.to_s }.shuffle
      rounds = self.class.pick(state["rounds"], ROUNDS, DEFAULT_ROUNDS)

      ::DrawMyWords::Drawing.where(room_id: @room.id).delete_all
      @room.update!(
        status: "playing",
        game_state: state.merge(
          "game_id"       => SecureRandom.hex(6),
          "phase"         => "waiting",
          "rounds"        => rounds,
          "draw_time"     => self.class.pick(state["draw_time"], DRAW_TIMES, DEFAULT_DRAW_TIME),
          "difficulty"    => self.class.difficulty(state["difficulty"]),
          "order"         => ids,
          "turns"         => ids * rounds, # who describes, turn by turn
          "turn"          => 0,            # turns started so far
          "round"         => 0,
          "describer"     => nil,
          "figure"        => nil,
          "used_figures"  => [],
          "drawers"       => [],
          "done"          => {},
          "candidates"    => [], # the drawings on the vote, shuffled: number n is candidates[n - 1]
          "votes"         => {}, # voter id → number
          "results"       => nil,
          "scores"        => ids.to_h { [ _1, 0 ] },
          "ended"         => nil,
          "phase_ends_at" => nil,
          "ready_ends_at" => nil,
          "skip"          => nil,
          "loop_id"       => nil, # ApplicationCable::ClaimedLoop
          "loop_beat"     => nil
        )
      )

      broadcast_start
      true
    end

    def self.pick(value, choices, default)
      choices.include?(value.to_i) ? value.to_i : default
    end

    def self.difficulty(value) = DIFFICULTIES.include?(value) ? value : DEFAULT_DIFFICULTY

    def start_get_ready!(seconds)
      @room.atomic_set("game_state.phase" => "get_ready", "game_state.ready_ends_at" => Time.now.to_f + seconds)
    end

    # ── Drawing ──────────────────────────────────────────────────────────────

    # The next describer still in the room gets a new picture; everyone else gets a blank page.
    # Players who came in from the QR meanwhile draw from here on. False when no turns are left.
    def start_turn!
      @room.reload
      state   = @room.game_state
      present = present_players
      turns   = state["turns"].to_a
      index   = state["turn"].to_i
      index  += 1 while index < turns.size && !present.include?(turns[index])
      return false if index >= turns.size

      describer = turns[index]
      order     = state["order"].to_a | present
      drawers   = (order & present) - [ describer ]
      figure    = next_figure(state["used_figures"].to_a, state["difficulty"])
      scores    = order.to_h { [ _1, 0 ] }.merge(state["scores"].to_h)

      drawers.each do |pid|
        ::DrawMyWords::Drawing.find_or_create_by!(room_id: @room.id, game_id: state["game_id"], turn: index + 1, player_id: pid)
      end
      start_phase!("drawing", state["draw_time"].to_i,
                   "game_state.turn" => index + 1, "game_state.round" => index * state["rounds"].to_i / turns.size + 1,
                   "game_state.order" => order, "game_state.scores" => scores,
                   "game_state.describer" => describer, "game_state.figure" => figure,
                   "game_state.used_figures" => [ *state["used_figures"].to_a, figure["svg_code"] ],
                   "game_state.drawers" => drawers, "game_state.done" => {},
                   "game_state.candidates" => [], "game_state.votes" => {}, "game_state.results" => nil)
      true
    end

    # Phone messages can be handled out of order, so strokes are keyed by an id from the phone and
    # saving, undo and clear each work whatever came first (like Doodle Dash).
    def save_stroke!(player_id, stroke)
      return false unless stroke
      return false if stroke["fill"] && strokes_of(player_id, fresh_state).count { _1["fill"] } >= MAX_FILLS

      id = stroke["id"]
      drawing_update(player_id, { "strokes.id" => { "$ne" => id }, "removed" => { "$ne" => id }, "cleared_upto" => { "$lt" => id },
                                  "strokes.#{MAX_STROKES - 1}" => { "$exists" => false } },
                     "$push" => { "strokes" => stroke })
    end

    def undo!(player_id, id)
      drawing_update(player_id, {}, "$pull" => { "strokes" => { "id" => id } }, "$addToSet" => { "removed" => id })
    end

    def clear!(player_id, upto)
      drawing_update(player_id, {}, "$pull" => { "strokes" => { "id" => { "$lte" => upto } } }, "$max" => { "cleared_upto" => upto })
    end

    # The artist taps Done: they can't draw any more this turn.
    def done!(player_id)
      pid   = player_id.to_s
      state = fresh_state
      return false unless state["phase"] == "drawing" && drawer_ids(state).include?(pid)
      return false unless drawing_update(pid, {}, "$set" => { "done" => true })

      apply(in_phase("drawing").merge("game_state.turn" => state["turn"]), "$set" => { "game_state.done.#{pid}" => true })
    end

    def done_ids
      state = fresh_state
      state["done"].to_h.keys & drawer_ids(state)
    end

    # Every artist done, or the describer gone (nobody left to listen to).
    def drawing_over?
      state = fresh_state
      describer_gone?(state) || (drawer_ids(state) - state["done"].to_h.keys).empty?
    end

    # Closes the drawing. Returns
    #   :void        — the describer left: the turn doesn't count
    #   :no_drawings — nobody drew anything: straight to the reveal
    #   :vote        — the drawings go to the vote, shuffled and without names
    def end_drawing!
      @room.reload
      state = @room.game_state
      return :void if describer_gone?(state)

      drawn = strokes_by_player(state).select { |pid, strokes| strokes.any? && drawer_ids(state).include?(pid) }.keys
      @room.atomic_set("game_state.candidates" => drawn.shuffle)
      drawn.empty? ? :no_drawings : :vote
    end

    # ── Vote and reveal ──────────────────────────────────────────────────────

    def start_vote!(seconds) = start_phase!("vote", seconds, "game_state.votes" => {})

    # One vote per player, for a drawing's number, never your own. The first one counts.
    def vote!(player_id, number)
      pid        = player_id.to_s
      state      = fresh_state
      candidates = state["candidates"].to_a
      target     = number.is_a?(Integer) && number.between?(1, candidates.size) ? candidates[number - 1] : nil
      return false unless target && target != pid && present_ids(state).include?(pid)

      apply(in_phase("vote").merge("game_state.votes.#{pid}" => { "$exists" => false }),
            "$set" => { "game_state.votes.#{pid}" => number })
    end

    def voted_ids
      state = fresh_state
      state["votes"].to_h.keys & present_ids(state)
    end

    # Everyone who has a drawing to vote for has voted (an artist whose drawing is the only one can't).
    def all_voted?
      state = fresh_state
      (voter_ids(state) - state["votes"].to_h.keys).empty?
    end

    # Each vote is a point for the drawing's artist. Closes the vote first, so none lands while
    # they're counted.
    def end_vote!
      return false unless apply(in_phase("vote"), "$set" => { "game_state.phase" => "counting" })

      @room.reload
      state      = @room.game_state
      candidates = state["candidates"].to_a
      tally      = state["votes"].to_h.values.tally
      results    = candidates.each_with_index.map { |pid, i| { "player_id" => pid, "number" => i + 1, "votes" => tally[i + 1].to_i } }
      points     = results.select { _1["votes"].positive? }.to_h { [ "game_state.scores.#{_1["player_id"]}", _1["votes"] ] }

      apply({ "_id" => @room.id }, { "$inc" => points, "$set" => { "game_state.results" => results } }.reject { |_, v| v.empty? })
      true
    end

    def start_reveal! = start_phase!("reveal", nil)

    # This turn's drawings for the vote (numbers only) or the reveal (with their artists).
    def drawings
      state = @room.game_state
      return [] unless %w[vote counting reveal].include?(state["phase"])

      by_player = strokes_by_player(state)
      state["candidates"].to_a.each_with_index.map do |pid, i|
        drawing = { "number" => i + 1, "strokes" => by_player[pid].to_a }
        state["phase"] == "reveal" ? drawing.merge("player_id" => pid) : drawing
      end
    end

    # The host's Next on the reveal.
    def skip!
      apply(in_phase("reveal"), "$set" => { "game_state.skip" => true })
    end

    def skipped? = fresh_state["skip"] == true

    def over? = fresh_state["ended"].present?

    def finish_game!
      @room.reload
      @room.update!(status: "finished", game_state: @room.game_state.merge("phase" => "game_over", "phase_ends_at" => nil))
    end

    # Too few players left ends the game; a describer leaving ends their turn (drawing_over?).
    def player_removed!(_player_id)
      state = fresh_state
      return if state["ended"] || present_ids(state).size >= MIN_PLAYERS

      apply({ "_id" => @room.id, "status" => "playing", "game_state.ended" => nil }, "$set" => { "game_state.ended" => "too_few" })
    end

    # ── What each screen may see ─────────────────────────────────────────────

    # The TV and every phone. The picture shows from the vote on; who drew what only at the reveal.
    def public_state
      state = @room.game_state
      phase = state["phase"]
      shown = state.slice("game_id", "phase", "round", "rounds", "turn", "draw_time", "describer", "ready_ends_at", "ended")
      shown["turns"]        = state["turns"].to_a.size
      shown["players"]      = present_ids(state)
      shown["scores"]       = state["scores"].to_h.slice(*state["order"].to_a)
      shown["seconds_left"] = seconds_left
      if phase == "drawing"
        shown["drawers"]  = drawer_ids(state)
        shown["done_ids"] = state["done"].to_h.keys
      end
      if %w[vote counting reveal].include?(phase)
        shown["figure"] = state.dig("figure", "svg_code")
        shown["count"]  = state["candidates"].to_a.size
      end
      shown["voted_ids"] = state["votes"].to_h.keys if phase == "vote"
      shown["results"]   = state["results"] if phase == "reveal"
      shown
    end

    def host_state = public_state

    # A phone also gets its secret: the describer the picture, an artist their drawing (to carry on
    # after a reload) and, on the vote, which number is theirs.
    def player_state(player_id)
      pid   = player_id.to_s
      state = @room.game_state
      shown = public_state
      shown["playing"]    = state["order"].to_a.include?(pid)
      shown["describing"] = state["describer"] == pid
      case state["phase"]
      when "drawing"
        shown["my_figure"]  = state.dig("figure", "svg_code") if shown["describing"]
        shown["drawing"]    = state["drawers"].to_a.include?(pid)
        shown["my_strokes"] = strokes_of(pid, state) if shown["drawing"]
        shown["my_done"]    = state["done"].to_h.key?(pid)
      when "vote", "counting", "reveal"
        mine = state["candidates"].to_a.index(pid)
        shown["my_number"] = mine && mine + 1
        shown["my_vote"]   = state["votes"].to_h[pid]
      end
      shown
    end

    private

    def next_figure(used, difficulty)
      figure = nil
      10.times do
        figure = Figures.generate(difficulty)
        break unless used.include?(figure["svg_code"])
      end
      figure
    end

    def strokes_by_player(state)
      ::DrawMyWords::Drawing.where(room_id: @room.id, game_id: state["game_id"], turn: state["turn"]).to_h { [ _1.player_id, _1.strokes.to_a ] }
    end

    def strokes_of(player_id, state) = strokes_by_player(state)[player_id.to_s].to_a

    # Changes the artist's drawing of the current turn, if they're still drawing it.
    def drawing_update(player_id, filter, update)
      state = fresh_state
      return false unless state["phase"] == "drawing"

      selector = { "room_id" => @room.id, "game_id" => state["game_id"], "turn" => state["turn"],
                   "player_id" => player_id.to_s, "done" => false }.merge(filter)
      ::DrawMyWords::Drawing.collection.update_one(selector, update).modified_count == 1
    end

    def present_players = Player.where(room_id: @room.id).pluck(:id).map(&:to_s)

    # The game's players still in the room (a player who left holds nobody up).
    def present_ids(state) = state["order"].to_a & present_players

    def drawer_ids(state) = state["drawers"].to_a & present_players

    def describer_gone?(state) = !present_players.include?(state["describer"])

    def voter_ids(state)
      only = state["candidates"].to_a.one? ? state["candidates"].first : nil
      present_ids(state) - [ only ]
    end

    def in_phase(phase) = { "_id" => @room.id, "game_state.phase" => phase }

    def seconds_left
      ends_at = @room.game_state["phase_ends_at"]
      ends_at && [ (ends_at - Time.now.to_f).ceil, 0 ].max
    end

    def start_phase!(phase, duration, fields = {})
      ends_at = duration && Time.now.to_f + duration
      @room.atomic_set({ "game_state.phase" => phase, "game_state.phase_ends_at" => ends_at, "game_state.skip" => nil }.merge(fields))
    end

    def fresh_state
      Room.where(_id: @room.id).only(:game_state).first&.game_state || {}
    end

    def apply(filter, update)
      Room.collection.update_one(filter, update).modified_count == 1
    end
  end
end
