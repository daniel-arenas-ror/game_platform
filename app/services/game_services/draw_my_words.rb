module GameServices
  # Draw My Words: One player describes a secret SVG figure. Others draw what they hear.
  # Everyone votes on the closest match. Points = votes received.
  #
  # Phases: waiting → get_ready → (describe → vote → reveal per turn)… → game_over.
  class DrawMyWords < Base
    ROUND_CHOICES      = (2..8).to_a.freeze
    DEFAULT_ROUNDS     = 2
    ROUND_TIMES        = [60, 90, 120].freeze
    DEFAULT_ROUND_TIME = 90

    attr_reader :room

    def initialize(room)
      @room    = room
      @players = room.players.to_a
    end

    def setup_game!
      state = @room.game_state
      ids = @players.map { |p| p.id.to_s }
      rounds = pick(state["total_rounds"], ROUND_CHOICES, DEFAULT_ROUNDS)
      time_per_turn = pick(state["time_per_turn"], ROUND_TIMES, DEFAULT_ROUND_TIME)

      # Clean up old drawings from previous games
      ::DrawMyWords::Drawing.where(room_id: @room.id).delete_all

      @room.update!(
        status: "playing",
        game_state: state.merge(
          "game_id"         => SecureRandom.hex(6),
          "phase"           => "waiting",
          "round"           => 0,
          "turn"            => 0,
          "total_rounds"    => rounds,
          "time_per_turn"   => time_per_turn,
          "turn_order"      => ids,
          "describer_index" => 0,
          "scores"          => ids.to_h { |id| [id, 0] },
          "votes"           => {},
          "phase_ends_at"   => nil,
          "loop_id"         => nil,
          "loop_beat"       => nil
        )
      )

      broadcast_start
      true
    end

    def start_round!(turn, duration)
      # Placeholder
      true
    end

    def submit_drawing!(player_id, strokes)
      # Placeholder
      true
    end

    def submit_vote!(player_id, drawing_id)
      # Placeholder
      true
    end

    def tally_round!
      # Placeholder
      {}
    end

    def next_turn!
      # Placeholder
      true
    end

    def finish_game!
      # Placeholder
      []
    end

    def public_state
      @room.game_state
    end

    def host_state
      @room.game_state
    end

    def player_state(player_id)
      @room.game_state
    end

    def fresh_state
      Room.where(_id: @room.id).only(:game_state).first&.game_state || {}
    end

    private

    def pick(value, choices, default)
      choices.include?(value.to_i) ? value.to_i : default
    end

    def broadcast_start
      # Placeholder for ActionCable broadcast
    end
  end
end
