module GameServices
  class SequenceMemory < Base
    # Points awarded per consecutive correct step from the start.
    POINTS_PER_STEP = 10

    # Bonus for the first player to send the whole sequence right: half its full score.
    FIRST_BONUS_PER_STEP = 5

    # Bonus for perfect rounds in a row: 10 for the 2nd, 20 for the 3rd… up to 50.
    STREAK_BONUS     = 10
    STREAK_BONUS_MAX = 50

    # How long each cell stays highlighted during playback (seconds).
    FLASH_DURATION = 0.6

    # Gap between flashes (seconds).
    FLASH_GAP = 0.25

    def initialize(room)
      @room    = room
      @players = room.players.to_a
    end

    def setup_game!
      total_rounds = (@room.game_state["total_rounds"] || 10).to_i
      grid_size    = (@room.game_state["grid_size"]    || 4).to_i
      scores       = @players.each_with_object({}) { |p, h| h[p.id.to_s] = 0 }

      @room.update!(
        status: "playing",
        game_state: @room.game_state.merge(
          "status"       => "waiting",
          "round"        => 0,
          "total_rounds" => total_rounds,
          "grid_size"    => grid_size,
          "sequence"     => [],
          "scores"       => scores,
          "submissions"  => {},
          "round_scores" => {},
          "submit_order" => [], # player ids in the order they sent their taps
          "streaks"      => {}, # perfect rounds in a row, per player
          "bonuses"      => {},
          "loop_id"      => nil, # ApplicationCable::ClaimedLoop
          "loop_beat"    => nil
        )
      )

      broadcast_start
      true
    end

    # Appends one random cell index to the stored sequence and returns the full sequence.
    # Cell indices are 0-based (0 to grid_size²-1).
    def next_sequence!
      grid_size = (@room.game_state["grid_size"] || 4).to_i
      sequence  = @room.game_state["sequence"] || []
      cell      = rand(grid_size * grid_size)
      sequence  = sequence + [cell]
      @room.atomic_set("game_state.sequence" => sequence)
      sequence
    end

    # Input window for players: starts at 7s, grows by 2s per round, capped at 30s.
    def self.input_duration_for(round)
      (5 + round * 2).clamp(7, 30)
    end

    # Playback duration the server must sleep while the host animates the sequence.
    def self.playback_duration_for(sequence_length)
      ((FLASH_DURATION + FLASH_GAP) * sequence_length + 0.5).ceil
    end

    # Partial credit: 10pts per consecutive correct step from index 0.
    # Stops counting at the first wrong cell.
    def self.calculate_score(sequence, submission)
      return 0 unless submission.is_a?(Array) && sequence.is_a?(Array)
      correct = 0
      sequence.each_with_index do |cell, i|
        break unless submission[i] == cell
        correct += 1
      end
      correct * POINTS_PER_STEP
    end

    def self.perfect?(sequence, submission)
      submission.is_a?(Array) && submission == sequence
    end

    # A round's bonuses on top of calculate_score, and everyone's new streak:
    #   first  — the first player (by submit order) who sent the whole sequence right
    #   streak — perfect rounds in a row, from the second one; a miss resets it
    # Returns [ { player_id => { "first" => pts, "streak" => pts } }, { player_id => streak } ]
    def self.round_bonuses(sequence, submissions, order, streaks, player_ids)
      first   = order.find { |id| perfect?(sequence, submissions[id]) }
      bonuses = {}
      new_streaks = player_ids.to_h do |id|
        streak = perfect?(sequence, submissions[id]) ? streaks[id].to_i + 1 : 0
        bonus  = {}
        bonus["first"]  = sequence.length * FIRST_BONUS_PER_STEP if id == first
        bonus["streak"] = [ (streak - 1) * STREAK_BONUS, STREAK_BONUS_MAX ].min if streak > 1
        bonuses[id] = bonus if bonus.any?
        [ id, streak ]
      end
      [ bonuses, new_streaks ]
    end
  end
end
