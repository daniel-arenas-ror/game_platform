module GameServices
  # The TV asks a question ("Name a fast food people love") that has 10 answers, most popular first.
  # Every phone types one guess. An answer on the list scores 10 points for #1 down to 1 for #10;
  # anything else scores 0. The TV then goes down the board from #10 up to #1, naming only the
  # answers someone found.
  #
  # Teams mode: the players are split into teams; everyone still guesses on their own phone, and the
  # team scores each answer its members found once (two teammates on "pizza" count once). Every
  # member gets the team's points, so the team's score is any member's score.
  #
  # The answers stay on the server until the reveal: see #public_state. The lists are ours, not a
  # real survey, so the game never says "100 people said".
  class CrowdSays < Base
    LOCALES = %w[en es].freeze

    # Questions per room language and pack: config/crowd_says/<pack>.<locale>.yml.
    PACKS = %w[general food christmas].freeze
    DEFAULT_PACK = "general"
    QUESTIONS = LOCALES.to_h do |locale|
      [ locale, PACKS.to_h do |pack|
        [ pack, YAML.load_file(Rails.root.join("config/crowd_says/#{pack}.#{locale}.yml")).map(&:freeze).freeze ]
      end.freeze ]
    end.freeze

    ROUND_CHOICES = [ 5, 8, 10 ].freeze
    DEFAULT_ROUNDS = 5
    TIME_CHOICES  = [ 20, 30, 45 ].freeze # seconds to guess
    DEFAULT_TIME  = 30
    MODE_CHOICES  = %w[individual teams].freeze
    DEFAULT_MODE  = "individual"

    ANSWERS = 10 # per question; #1 scores ANSWERS points, #10 scores 1
    TEAMS   = %w[red blue green yellow].freeze
    TYPO_MIN_LENGTH = 5 # one wrong, missing or extra letter is forgiven from this length on
    MAX_GUESS = 40

    INTERNAL_KEYS = %w[questions guesses loop_id loop_beat].freeze
    REVEALED      = %w[reveal game_over].freeze

    attr_reader :room

    def initialize(room)
      @room    = room
      @players = room.players.to_a
    end

    def setup_game!
      state  = @room.game_state
      rounds = state["rounds"].to_i
      rounds = DEFAULT_ROUNDS unless ROUND_CHOICES.include?(rounds)
      time   = state["answer_time"].to_i
      time   = DEFAULT_TIME unless TIME_CHOICES.include?(time)
      mode   = MODE_CHOICES.include?(state["mode"].to_s) ? state["mode"].to_s : DEFAULT_MODE
      pack   = PACKS.include?(state["pack"].to_s) ? state["pack"].to_s : DEFAULT_PACK
      ids    = @players.map { _1.id.to_s }
      teams  = mode == "teams" ? self.class.split(ids) : {}

      @room.update!(
        status: "playing",
        game_state: state.merge(
          "phase"         => "waiting",
          "loop_id"       => nil,
          "loop_beat"     => nil,
          "round"         => 0,
          "rounds"        => rounds,
          "answer_time"   => time,
          "mode"          => mode,
          "pack"          => pack,
          "questions"     => self.class.pick_questions(locale, pack, rounds),
          "phase_ends_at" => nil,
          "ready_ends_at" => nil,
          "teams"         => teams,
          "scores"        => ids.to_h { [ _1, 0 ] },
          "team_scores"   => teams.values.uniq.to_h { [ _1, 0 ] },
          "guesses"       => {},
          "round_points"  => {}
        )
      )

      broadcast_start
      true
    end

    # `rounds` different questions (fewer when the pack is smaller).
    def self.pick_questions(locale, pack, rounds)
      QUESTIONS.fetch(locale).fetch(pack).sample(rounds).map do |q|
        { "question" => q["question"], "answers" => q["answers"].map { Array(_1).map(&:to_s) } }
      end
    end

    # How many teams for this many players: 2, then 3 from 8 players, 4 from 12.
    def self.team_count(players)
      players >= 12 ? 4 : players >= 8 ? 3 : 2
    end

    # Random even teams: { player_id => "red" | "blue" | … }.
    def self.split(ids)
      names = TEAMS.first(team_count(ids.size))
      ids.shuffle.each_with_index.to_h { |id, i| [ id, names[i % names.size] ] }
    end

    # The index (0 = most popular) of the answer a guess names, or nil. An exact match (after
    # WordMatch.bare) anywhere on the list wins over a one-typo match; between typo matches, the
    # closest form, then the more popular answer.
    def self.match(guess, answers, locale)
      guess = WordMatch.bare(guess, locale)
      return nil if guess.empty?

      variants = answers.map { |forms| forms.map { WordMatch.bare(_1, locale) } }
      variants.index { |forms| forms.include?(guess) } ||
        variants.each_with_index.filter_map do |forms, rank|
          distance = forms.select { _1.length >= TYPO_MIN_LENGTH }.map { DidYouMean::Levenshtein.distance(guess, _1) }.min
          [ distance, rank ] if distance && distance <= 1
        end.min&.last
    end

    def self.points_for(rank)
      rank ? ANSWERS - rank : 0
    end

    # Player ids, best first.
    def self.ranking(state)
      state["scores"].to_h.sort_by { |_, points| -points.to_i }.map(&:first)
    end

    # A player who came in from the QR during the game. In teams mode they join the smallest team
    # and start with its score, since every member shares it.
    def join!(player_id)
      pid   = player_id.to_s
      state = @room.game_state
      fields =
        if state["mode"] == "teams"
          team = state["team_scores"].to_h.keys.min_by { |t| [ state["teams"].to_h.values.count(t), rand ] }
          { "game_state.teams.#{pid}" => team, "game_state.scores.#{pid}" => state["team_scores"][team].to_i }
        else
          { "game_state.scores.#{pid}" => 0 }
        end
      apply({ "_id" => @room.id, "game_state.scores.#{pid}" => { "$exists" => false } }, "$set" => fields)
    end

    # The "Get ready!" countdown before the first question (controllers/shared/get_ready.js).
    def start_get_ready!(seconds)
      @room.atomic_set("game_state.phase" => "get_ready", "game_state.ready_ends_at" => Time.now.to_f + seconds)
    end

    def start_round!(round)
      @room.atomic_set("game_state.phase" => "question", "game_state.round" => round, "game_state.guesses" => {},
                       "game_state.round_points" => {},
                       "game_state.phase_ends_at" => Time.now.to_f + @room.game_state["answer_time"].to_i)
    end

    # One guess per player while the question is up. True when it counted. The phone only hears
    # that it was sent: whether it's on the board waits for the reveal.
    def guess!(player_id, text)
      text = text.to_s.strip.first(MAX_GUESS)
      return false if text.empty? || @room.game_state["phase"] != "question"

      rank = self.class.match(text, current_question["answers"].to_a, locale)
      apply({ "_id" => @room.id, "game_state.phase" => "question", "game_state.round" => @room.game_state["round"],
              "game_state.scores.#{player_id}" => { "$exists" => true },
              "game_state.guesses.#{player_id}" => { "$exists" => false } },
            "$set" => { "game_state.guesses.#{player_id}" => { "text" => text, "rank" => rank } })
    end

    def all_guessed?
      state = @room.class.where(id: @room.id).only(:game_state).first&.game_state.to_h
      ids   = state["scores"].to_h.keys
      ids.any? && (ids - state["guesses"].to_h.keys).empty?
    end

    # Closes the phones first, so a guess can't land while the points are counted.
    def score_round!
      return false unless apply({ "_id" => @room.id, "game_state.phase" => "question" }, "$set" => { "game_state.phase" => "scoring" })

      state   = @room.game_state
      guesses = state["guesses"].to_h
      players = state["scores"].to_h.keys
      updates = {}

      if state["mode"] == "teams"
        team_points = state["team_scores"].to_h.keys.to_h do |team|
          ranks = players.select { state["teams"].to_h[_1] == team }.filter_map { guesses.dig(_1, "rank") }.uniq
          [ team, ranks.sum { self.class.points_for(_1) } ]
        end
        team_points.each { |team, pts| updates["game_state.team_scores.#{team}"] = state["team_scores"][team].to_i + pts }
        points = players.to_h { [ _1, team_points[state["teams"].to_h[_1]].to_i ] }
      else
        points = players.to_h { [ _1, self.class.points_for(guesses.dig(_1, "rank")) ] }
      end

      players.each { |pid| updates["game_state.scores.#{pid}"] = state["scores"][pid].to_i + points[pid] }
      @room.atomic_set(updates.merge("game_state.round_points" => points, "game_state.phase" => "reveal",
                                     "game_state.phase_ends_at" => nil))
      true
    end

    def finish_game!
      @room.reload
      @room.update!(status: "finished", game_state: @room.game_state.merge("phase" => "game_over", "phase_ends_at" => nil))
    end

    def current_question
      @room.game_state["questions"].to_a[@room.game_state["round"].to_i - 1] || {}
    end

    def total_rounds
      @room.game_state["questions"].to_a.size
    end

    # What every screen may see: the question, who has guessed, and at the reveal everyone's guess
    # and the board, where only the answers someone found are named: the others stay secret, so a
    # question that comes up again is still worth guessing.
    def public_state
      state = @room.game_state
      shown = state.except(*INTERNAL_KEYS)
      question = current_question

      shown["total_rounds"] = total_rounds
      shown["question"]     = question["question"]
      shown["guessed"]      = state["guesses"].to_h.keys
      shown["seconds_left"] = seconds_left_f&.ceil
      if REVEALED.include?(shown["phase"]) && question.any?
        guesses = state["guesses"].to_h
        shown["board"] = question["answers"].each_with_index.map do |forms, rank|
          found_by = guesses.select { |_, g| g["rank"] == rank }.keys
          { "answer" => (forms.first if found_by.any?), "points" => self.class.points_for(rank), "found_by" => found_by }
        end
        shown["guesses"] = guesses
      end
      shown["ranking"] = self.class.ranking(state) if shown["phase"] == "game_over"
      shown
    end

    private

    def locale
      LOCALES.include?(@room.locale.to_s) ? @room.locale.to_s : "en"
    end

    def seconds_left_f
      ends_at = @room.game_state["phase_ends_at"]
      ends_at ? [ ends_at - Time.now.to_f, 0 ].max : nil
    end

    def apply(filter, update)
      changed = Room.collection.update_one(filter, update).modified_count == 1
      @room.reload if changed
      changed
    end
  end
end
