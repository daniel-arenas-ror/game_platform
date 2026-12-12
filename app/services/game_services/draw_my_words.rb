module GameServices
  # Draw My Words: One player describes a secret SVG figure. Others draw what they hear.
  # Everyone votes on the closest match. Points = votes received.
  #
  # Phases: waiting → get_ready → (describe → vote → reveal per turn)… → game_over.
  class DrawMyWords < Base
    # SVG Figure generation
    class Figures
      CATALOG = YAML.load_file(Rails.root.join("config/draw_my_words/figures.yml")).freeze

      class << self
        def generate
          category = %w[animals landscapes cars motorcycles].sample
          case category
          when "animals"
            generate_animal
          when "landscapes"
            generate_landscape
          when "cars"
            generate_car
          when "motorcycles"
            generate_motorcycle
          end
        end

        private

        def generate_animal
          animal = CATALOG["categories"]["animals"]["animals_list"].sample
          color = CATALOG["categories"]["animals"]["colors"].sample
          style = CATALOG["categories"]["animals"]["styles"].sample

          svg = case animal
                when "dog"
                  dog_svg(color, style)
                when "cat"
                  cat_svg(color, style)
                when "bird"
                  bird_svg(color, style)
                else
                  generic_animal_svg(color)
                end

          {
            "category" => "animals",
            "svg_code" => svg,
            "traits" => { "animal" => animal, "color" => color, "style" => style }
          }
        end

        def generate_landscape
          element = CATALOG["categories"]["landscapes"]["elements"].sample
          color = CATALOG["categories"]["landscapes"]["colors"].sample

          svg = case element
                when "house"
                  house_svg(color)
                when "tree"
                  tree_svg(color)
                when "mountain"
                  mountain_svg(color)
                else
                  generic_landscape_svg(color)
                end

          {
            "category" => "landscapes",
            "svg_code" => svg,
            "traits" => { "element" => element, "color" => color }
          }
        end

        def generate_car
          car = CATALOG["categories"]["cars"]["cars_list"].sample
          color = CATALOG["categories"]["cars"]["colors"].sample

          svg = car_svg(car, color)

          {
            "category" => "cars",
            "svg_code" => svg,
            "traits" => { "car" => car, "color" => color }
          }
        end

        def generate_motorcycle
          style = CATALOG["categories"]["motorcycles"]["styles"].sample
          color = CATALOG["categories"]["motorcycles"]["colors"].sample

          svg = motorcycle_svg(style, color)

          {
            "category" => "motorcycles",
            "svg_code" => svg,
            "traits" => { "style" => style, "color" => color }
          }
        end

        def dog_svg(color, style)
          <<~SVG
            <svg viewBox="0 0 200 200" xmlns="http://www.w3.org/2000/svg">
              <!-- Head -->
              <circle cx="100" cy="80" r="40" fill="#{color}"/>
              <!-- Ears -->
              <ellipse cx="75" cy="45" rx="15" ry="25" fill="#{color}"/>
              <ellipse cx="125" cy="45" rx="15" ry="25" fill="#{color}"/>
              <!-- Body -->
              <rect x="80" y="115" width="40" height="50" rx="20" fill="#{color}"/>
              <!-- Legs -->
              <rect x="85" y="160" width="10" height="30" fill="#{color}"/>
              <rect x="105" y="160" width="10" height="30" fill="#{color}"/>
              <!-- Tail -->
              <path d="M 115 140 Q 150 120 160 100" stroke="#{color}" stroke-width="8" fill="none" stroke-linecap="round"/>
              <!-- Eyes -->
              <circle cx="90" cy="75" r="4" fill="black"/>
              <circle cx="110" cy="75" r="4" fill="black"/>
              <!-- Nose -->
              <circle cx="100" cy="90" r="3" fill="black"/>
            </svg>
          SVG
        end

        def cat_svg(color, style)
          <<~SVG
            <svg viewBox="0 0 200 200" xmlns="http://www.w3.org/2000/svg">
              <!-- Head -->
              <circle cx="100" cy="85" r="38" fill="#{color}"/>
              <!-- Ears -->
              <polygon points="75,45 70,20 85,40" fill="#{color}"/>
              <polygon points="125,45 130,20 115,40" fill="#{color}"/>
              <!-- Body -->
              <ellipse cx="100" cy="130" rx="30" ry="45" fill="#{color}"/>
              <!-- Front legs -->
              <rect x="85" y="165" width="8" height="30" fill="#{color}"/>
              <rect x="107" y="165" width="8" height="30" fill="#{color}"/>
              <!-- Tail -->
              <path d="M 130 120 Q 160 100 150 60" stroke="#{color}" stroke-width="10" fill="none" stroke-linecap="round"/>
              <!-- Eyes -->
              <circle cx="90" cy="80" r="4" fill="black"/>
              <circle cx="110" cy="80" r="4" fill="black"/>
            </svg>
          SVG
        end

        def bird_svg(color, style)
          <<~SVG
            <svg viewBox="0 0 200 200" xmlns="http://www.w3.org/2000/svg">
              <!-- Body -->
              <ellipse cx="100" cy="100" rx="35" ry="30" fill="#{color}"/>
              <!-- Head -->
              <circle cx="130" cy="90" r="22" fill="#{color}"/>
              <!-- Wing -->
              <path d="M 100 95 Q 70 80 65 110" stroke="#{color}" stroke-width="12" fill="none" stroke-linecap="round"/>
              <!-- Tail -->
              <path d="M 70 100 L 40 95 L 50 105 Z" fill="#{color}"/>
              <!-- Eye -->
              <circle cx="135" cy="85" r="3" fill="black"/>
              <!-- Beak -->
              <polygon points="150,90 165,88 150,92" fill="#FFA500"/>
              <!-- Legs -->
              <line x1="95" y1="125" x2="95" y2="145" stroke="#{color}" stroke-width="3"/>
              <line x1="105" y1="125" x2="105" y2="145" stroke="#{color}" stroke-width="3"/>
            </svg>
          SVG
        end

        def generic_animal_svg(color)
          <<~SVG
            <svg viewBox="0 0 200 200" xmlns="http://www.w3.org/2000/svg">
              <circle cx="100" cy="80" r="35" fill="#{color}"/>
              <ellipse cx="100" cy="130" rx="30" ry="40" fill="#{color}"/>
              <rect x="80" y="165" width="8" height="25" fill="#{color}"/>
              <rect x="112" y="165" width="8" height="25" fill="#{color}"/>
              <circle cx="90" cy="75" r="3" fill="black"/>
              <circle cx="110" cy="75" r="3" fill="black"/>
            </svg>
          SVG
        end

        def house_svg(color)
          <<~SVG
            <svg viewBox="0 0 200 200" xmlns="http://www.w3.org/2000/svg">
              <!-- Roof -->
              <polygon points="50,80 100,30 150,80" fill="#{color}"/>
              <!-- Wall -->
              <rect x="50" y="80" width="100" height="90" fill="#{color}"/>
              <!-- Door -->
              <rect x="85" y="130" width="30" height="40" fill="#8B4513"/>
              <!-- Door handle -->
              <circle cx="112" cy="150" r="2" fill="#FFD700"/>
              <!-- Window 1 -->
              <rect x="60" y="90" width="20" height="20" fill="#87CEEB"/>
              <line x1="70" y1="90" x2="70" y2="110" stroke="#333" stroke-width="1"/>
              <line x1="60" y1="100" x2="80" y2="100" stroke="#333" stroke-width="1"/>
              <!-- Window 2 -->
              <rect x="120" y="90" width="20" height="20" fill="#87CEEB"/>
              <line x1="130" y1="90" x2="130" y2="110" stroke="#333" stroke-width="1"/>
              <line x1="120" y1="100" x2="140" y2="100" stroke="#333" stroke-width="1"/>
            </svg>
          SVG
        end

        def tree_svg(color)
          <<~SVG
            <svg viewBox="0 0 200 200" xmlns="http://www.w3.org/2000/svg">
              <!-- Trunk -->
              <rect x="90" y="120" width="20" height="60" fill="#8B4513"/>
              <!-- Foliage -->
              <circle cx="100" cy="70" r="45" fill="#{color}"/>
              <circle cx="70" cy="90" r="35" fill="#{color}"/>
              <circle cx="130" cy="90" r="35" fill="#{color}"/>
              <circle cx="100" cy="40" r="25" fill="#{color}"/>
            </svg>
          SVG
        end

        def mountain_svg(color)
          <<~SVG
            <svg viewBox="0 0 200 200" xmlns="http://www.w3.org/2000/svg">
              <!-- Mountain 1 (back) -->
              <polygon points="50,120 100,50 150,120" fill="#{color}" opacity="0.6"/>
              <!-- Mountain 2 (front) -->
              <polygon points="20,140 90,60 160,140" fill="#{color}"/>
              <!-- Snow cap -->
              <polygon points="85,60 100,50 115,65 100,75" fill="white"/>
            </svg>
          SVG
        end

        def generic_landscape_svg(color)
          <<~SVG
            <svg viewBox="0 0 200 200" xmlns="http://www.w3.org/2000/svg">
              <!-- Sky -->
              <rect width="200" height="100" fill="#87CEEB"/>
              <!-- Ground -->
              <rect y="100" width="200" height="100" fill="#{color}"/>
              <!-- Sun -->
              <circle cx="170" cy="30" r="20" fill="#FFD700"/>
            </svg>
          SVG
        end

        def car_svg(car, color)
          <<~SVG
            <svg viewBox="0 0 200 200" xmlns="http://www.w3.org/2000/svg">
              <!-- Body -->
              <rect x="40" y="80" width="120" height="40" rx="5" fill="#{color}"/>
              <!-- Top -->
              <rect x="60" y="50" width="80" height="35" rx="5" fill="#{color}"/>
              <!-- Wheels -->
              <circle cx="65" cy="125" r="15" fill="black"/>
              <circle cx="135" cy="125" r="15" fill="black"/>
              <!-- Wheel hubs -->
              <circle cx="65" cy="125" r="8" fill="#999"/>
              <circle cx="135" cy="125" r="8" fill="#999"/>
              <!-- Windows -->
              <rect x="70" y="60" width="25" height="20" fill="#87CEEB" opacity="0.6"/>
              <rect x="105" y="60" width="25" height="20" fill="#87CEEB" opacity="0.6"/>
            </svg>
          SVG
        end

        def motorcycle_svg(style, color)
          <<~SVG
            <svg viewBox="0 0 200 200" xmlns="http://www.w3.org/2000/svg">
              <!-- Wheels -->
              <circle cx="60" cy="130" r="20" fill="black"/>
              <circle cx="140" cy="130" r="20" fill="black"/>
              <!-- Wheel hubs -->
              <circle cx="60" cy="130" r="10" fill="#999"/>
              <circle cx="140" cy="130" r="10" fill="#999"/>
              <!-- Seat -->
              <ellipse cx="100" cy="100" rx="25" ry="15" fill="#{color}"/>
              <!-- Tank -->
              <rect x="85" y="70" width="30" height="35" rx="5" fill="#{color}"/>
              <!-- Handlebars -->
              <line x1="100" y1="65" x2="80" y2="50" stroke="#333" stroke-width="2"/>
              <line x1="100" y1="65" x2="120" y2="50" stroke="#333" stroke-width="2"/>
              <!-- Frame -->
              <line x1="60" y1="130" x2="85" y2="90" stroke="#333" stroke-width="2"/>
              <line x1="140" y1="130" x2="115" y2="90" stroke="#333" stroke-width="2"/>
            </svg>
          SVG
        end
      end
    end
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
      state_for_player(player_id)
    end

    def fresh_state
      Room.where(_id: @room.id).only(:game_state).first&.game_state || {}
    end

    def start_describe_phase!(duration)
      state = @room.game_state
      turn = state["turn"].to_i
      describer_index = turn % state["turn_order"].length
      describer_id = state["turn_order"][describer_index]

      figure = Figures.generate

      state.merge!(
        "phase" => "describe",
        "current_describer_id" => describer_id,
        "current_svg" => figure["svg_code"],
        "current_traits" => figure["traits"],
        "current_category" => figure["category"],
        "phase_ends_at" => Time.now.to_f + duration,
        "skip" => nil
      )

      @room.update!(game_state: state)
    end

    def state_for_player(player_id)
      state = public_state.dup
      player_id_str = player_id.to_s if player_id
      describer_id = @room.game_state["current_describer_id"]

      if @room.game_state["phase"] == "describe" && player_id_str != describer_id
        state.delete("current_svg")
      end

      state
    end

    def tick!
      state = fresh_state
      return unless state["phase_ends_at"]

      case state["phase"]
      when "describe"
        check_describe_timeout!
      when "draw"
        check_draw_timeout!
      when "vote"
        check_vote_timeout!
      when "reveal"
        check_reveal_timeout!
      end
    end

    def seconds_left
      ends_at = @room.game_state["phase_ends_at"]
      return 0 unless ends_at
      [(ends_at.to_f - Time.now.to_f).ceil, 0].max
    end

    private

    def pick(value, choices, default)
      choices.include?(value.to_i) ? value.to_i : default
    end

    def broadcast_start
      # Placeholder for ActionCable broadcast
    end

    def check_describe_timeout!
      ends_at = @room.game_state["phase_ends_at"].to_f
      return if Time.now.to_f < ends_at

      state = @room.game_state
      state["phase"] = "draw"
      state["phase_ends_at"] = Time.now.to_f + state["time_per_turn"].to_i
      @room.update!(game_state: state)
    end

    def check_draw_timeout!
      ends_at = @room.game_state["phase_ends_at"].to_f
      return if Time.now.to_f < ends_at

      state = @room.game_state
      state["phase"] = "vote"
      state["phase_ends_at"] = Time.now.to_f + 30
      @room.update!(game_state: state)
    end

    def check_vote_timeout!
      ends_at = @room.game_state["phase_ends_at"].to_f
      return if Time.now.to_f < ends_at

      state = @room.game_state
      state["phase"] = "reveal"
      state["phase_ends_at"] = Time.now.to_f + 3
      @room.update!(game_state: state)
    end

    def check_reveal_timeout!
      ends_at = @room.game_state["phase_ends_at"].to_f
      return if Time.now.to_f < ends_at

      state = @room.game_state
      turn = state["turn"].to_i + 1
      round = state["round"].to_i
      total_rounds = state["total_rounds"].to_i
      players_count = state["turn_order"].length

      if turn >= total_rounds * players_count
        state["phase"] = "game_over"
      else
        state["turn"] = turn
        state["round"] = (turn / players_count).floor
        state["phase"] = "describe"
        state["phase_ends_at"] = Time.now.to_f + state["time_per_turn"].to_i
      end

      @room.update!(game_state: state)
    end
  end
end
