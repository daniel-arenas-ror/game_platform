module GameServices
  # Draw Impostor: everyone draws the same secret sentence on their own phone, except one secret
  # impostor (the same one for the whole game) who only sees some of its letters, a few more as the
  # time passes, and may peek at one player's drawing once per round. The TV then shows every
  # drawing and everyone votes. The impostor caught = the players win; a wrong vote or a tie uses one
  # of the chances the host set, and with none left the impostor wins. A new sentence each round.
  #
  # Phases: waiting → get_ready → (drawing → gallery → discussion → vote → verdict)… → game_over.
  # This class holds the rules; Games::DrawImpostorChannel runs the clock.
  class DrawImpostor < Base
    CHANCES         = [ 1, 2, 3 ].freeze
    DEFAULT_CHANCES = 3
    DRAW_TIMES        = [ 60, 90, 120 ].freeze
    DEFAULT_DRAW_TIME = 60
    MIN_VOTERS        = 3 # with fewer players left a vote means nothing: the game ends

    PEEK_SECONDS = 4
    # Share of the sentence's letters the impostor sees at the start and at the end, and the share of
    # the drawing time it takes to get there (so there's time left to draw what they read).
    FIRST_LETTERS = 0.1
    LAST_LETTERS  = 0.6
    LETTERS_TIME  = 0.8
    # Everyone done ends the drawing early, but not before this share of the time: otherwise the
    # players could starve the impostor of letters by scribbling something in five seconds.
    MIN_DRAW_SHARE = 0.5

    MAX_STROKES       = 400  # per drawing
    MAX_STROKE_POINTS = 1000 # per stroke

    SENTENCES = Dir[Rails.root.join("config/draw_impostor/sentences.*.yml")].to_h { |file|
      [ File.basename(file).split(".")[1], YAML.load_file(file).freeze ]
    }.freeze

    attr_reader :room

    def initialize(room)
      @room    = room
      @players = room.players.to_a
    end

    # Settings from the host's form: chances, draw_time.
    def setup_game!
      state   = @room.game_state
      ids     = @players.map { |p| p.id.to_s }
      chances = self.class.pick(state["chances"], CHANCES, DEFAULT_CHANCES)

      ::DrawImpostor::Drawing.where(room_id: @room.id).delete_all
      @room.update!(
        status: "playing",
        game_state: state.merge(
          "game_id"       => SecureRandom.hex(6),
          "phase"         => "waiting",
          "round"         => 0,
          "chances"       => chances,
          "chances_left"  => chances,
          "draw_time"     => self.class.pick(state["draw_time"], DRAW_TIMES, DEFAULT_DRAW_TIME),
          "order"         => ids,
          "impostor"      => ids.sample,
          "sentence"      => nil,
          "used"          => state["used"].to_a, # sentences already played in this room
          "letters"       => [],
          "peeks"         => [], # one per round: { round, target, ends_at }
          "done"          => {},
          "fake_done"     => false, # the impostor's fake Done: a tick on the TV, still drawing
          "gallery"       => [],
          "gallery_index" => nil,
          "votes"         => {},
          "verdict"       => nil,
          "winner"        => nil,
          "win_reason"    => nil,
          "draw_started_at" => nil,
          "draw_ended_at" => nil,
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

    def self.sentences(locale) = SENTENCES.fetch(locale.to_s, SENTENCES["en"])

    # ── The impostor's letters ───────────────────────────────────────────────

    # The positions of the letters the impostor will see, in the order they appear.
    def self.letter_order(sentence)
      positions = sentence.each_char.with_index.filter_map { |char, i| i if char.match?(/[[:alnum:]]/) }
      positions.shuffle.first((positions.size * LAST_LETTERS).floor)
    end

    # How many of them show after `elapsed` seconds of a drawing of `seconds`.
    def self.letters_shown(total, elapsed, seconds)
      first = [ (total * FIRST_LETTERS / LAST_LETTERS).ceil, total ].min
      share = (elapsed / (seconds * LETTERS_TIME)).clamp(0.0, 1.0)
      first + ((total - first) * share).floor
    end

    # "a cat on the moon" → "_ _a_ __ ___ ___n": spaces and punctuation always show.
    def self.mask(sentence, positions)
      sentence.each_char.with_index.map { |char, i| char.match?(/[[:alnum:]]/) && !positions.include?(i) ? "_" : char }.join
    end

    # The sentence as the impostor sees it right now (after the drawing: as it was at the end of it).
    def masked_sentence
      state = @room.game_state
      return nil unless state["sentence"]

      elapsed = [ Time.now.to_f, state["draw_ended_at"] || Float::INFINITY ].min - state["draw_started_at"].to_f
      shown   = self.class.letters_shown(state["letters"].size, elapsed, state["draw_time"].to_i)
      self.class.mask(state["sentence"], state["letters"].first(shown))
    end

    # ── Drawing ──────────────────────────────────────────────────────────────

    def start_get_ready!(seconds)
      @room.atomic_set("game_state.phase" => "get_ready", "game_state.ready_ends_at" => Time.now.to_f + seconds)
    end

    # A new sentence and a blank page each. Players who came in from the QR meanwhile join here.
    def start_round!
      @room.reload
      state    = @room.game_state
      order    = state["order"].to_a | present_players
      sentence = next_sentence(state["used"].to_a)
      used     = state["used"].to_a.include?(sentence) ? [] : state["used"].to_a # every one played: start over
      round    = state["round"].to_i + 1

      order.each do |pid|
        ::DrawImpostor::Drawing.find_or_create_by!(room_id: @room.id, game_id: state["game_id"], round: round, player_id: pid)
      end
      start_phase!("drawing", state["draw_time"].to_i,
                   "game_state.round" => round, "game_state.order" => order,
                   "game_state.sentence" => sentence, "game_state.used" => [ *used, sentence ],
                   "game_state.letters" => self.class.letter_order(sentence),
                   "game_state.draw_started_at" => Time.now.to_f, "game_state.draw_ended_at" => nil,
                   "game_state.done" => {}, "game_state.fake_done" => false, "game_state.votes" => {}, "game_state.verdict" => nil,
                   "game_state.gallery" => [], "game_state.gallery_index" => nil)
    end

    # Phone messages can be handled out of order, so strokes are keyed by an id from the phone and
    # saving, undo and clear each work whatever came first (like Doodle Dash).
    def save_stroke!(player_id, stroke)
      return false unless stroke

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

    # The player taps Done. They can't draw any more this round.
    # A player has finished drawing. The impostor's first Done is a fake one (returns :fake): the TV
    # ticks them like everyone else, but they keep drawing until they tap Done again. Only real Dones
    # end the drawing early.
    def done!(player_id)
      pid   = player_id.to_s
      state = fresh_state
      return false unless state["phase"] == "drawing" && present_ids(state).include?(pid)
      if state["impostor"] == pid && !state["fake_done"]
        return apply(in_phase("drawing").merge("game_state.round" => state["round"], "game_state.fake_done" => { "$ne" => true }),
                     "$set" => { "game_state.fake_done" => true }) && :fake
      end
      return false unless drawing_update(pid, {}, "$set" => { "done" => true })

      apply(in_phase("drawing").merge("game_state.round" => state["round"]), "$set" => { "game_state.done.#{pid}" => true })
    end

    def done_ids
      state = fresh_state
      shown_done(state) & present_ids(state)
    end

    def drawing_over?
      state = fresh_state
      return false if Time.now.to_f < state["draw_started_at"].to_f + state["draw_time"].to_i * MIN_DRAW_SHARE

      (present_ids(state) - state["done"].to_h.keys).empty?
    end

    # The impostor looks at `target_id`'s drawing, once per round. Returns
    #   [:peek, strokes] — go on, for PEEK_SECONDS
    #   [:blank, nil]    — nothing drawn there yet: the peek isn't spent
    #   nil              — not allowed
    def peek!(player_id, target_id)
      pid    = player_id.to_s
      target = target_id.to_s
      state  = fresh_state
      return nil unless state["phase"] == "drawing" && state["impostor"] == pid && !peeked?(state)
      return nil unless target != pid && present_ids(state).include?(target)

      strokes = strokes_of(target, state)
      return [ :blank, nil ] if strokes.empty?

      peek = { "round" => state["round"], "target" => target, "ends_at" => Time.now.to_f + PEEK_SECONDS }
      spent = apply(in_phase("drawing").merge("game_state.peeks.round" => { "$ne" => state["round"] }, "game_state.impostor" => pid),
                    "$push" => { "game_state.peeks" => peek })
      spent ? [ :peek, strokes ] : nil
    end

    # ── Gallery, discussion and vote ─────────────────────────────────────────

    # Closes the drawing; the TV will show the pages one by one in a random order.
    def start_gallery!
      @room.reload
      start_phase!("gallery", nil, "game_state.draw_ended_at" => Time.now.to_f,
                                   "game_state.gallery" => present_ids(@room.game_state).shuffle,
                                   "game_state.gallery_index" => -1)
    end

    def gallery_size = @room.game_state["gallery"].to_a.size

    # Moves the gallery on to the drawing at `index`, and returns it.
    def show_drawing!(index)
      @room.atomic_set("game_state.gallery_index" => index, "game_state.skip" => nil)
      drawings[index]
    end

    # The drawings shown so far (all of them from the discussion on): [{ "player_id", "strokes" }].
    def drawings
      state = @room.game_state
      by_player = ::DrawImpostor::Drawing.where(room_id: @room.id, game_id: state["game_id"], round: state["round"]).index_by(&:player_id)
      shown = state["phase"] == "gallery" ? state["gallery"].first(state["gallery_index"].to_i + 1) : state["gallery"].to_a
      shown.map { |pid| { "player_id" => pid, "strokes" => by_player[pid]&.strokes.to_a } }
    end

    def start_discussion!(seconds) = start_phase!("discussion", seconds)

    def start_vote!(seconds) = start_phase!("vote", seconds, "game_state.votes" => {})

    # One vote per player (the impostor too), never for yourself. The first one counts.
    def vote!(player_id, target_id)
      pid     = player_id.to_s
      target  = target_id.to_s
      present = present_ids(fresh_state)
      return false unless pid != target && present.include?(pid) && present.include?(target)

      apply(in_phase("vote").merge("game_state.votes.#{pid}" => { "$exists" => false }),
            "$set" => { "game_state.votes.#{pid}" => target })
    end

    def voted_ids
      state = fresh_state
      state["votes"].to_h.keys & present_ids(state)
    end

    def all_voted?
      state = fresh_state
      (present_ids(state) - state["votes"].to_h.keys).empty?
    end

    # Whoever has the most votes alone is accused; a tie (or no votes) accuses nobody. Accusing anyone
    # but the impostor uses a chance. Closes the vote first, so none lands while they're counted.
    def end_vote!
      return false unless apply(in_phase("vote"), "$set" => { "game_state.phase" => "counting" })

      @room.reload
      state   = @room.game_state
      present = present_ids(state)
      votes   = state["votes"].to_h.select { |pid, target| present.include?(pid) && present.include?(target) }
      tally   = votes.values.tally
      top     = tally.select { |_, n| n == tally.values.max }.keys
      accused = top.first if top.one?
      caught  = accused == state["impostor"]
      left    = state["chances_left"].to_i - (caught ? 0 : 1)

      # Not over a winner decided meanwhile (the impostor left).
      outcome = if caught then [ "players", "caught" ]
      elsif left <= 0 then [ "impostor", "no_chances" ]
      end
      decide!(*outcome) if outcome
      verdict = { "accused" => accused, "caught" => caught, "tie" => top.size > 1, "votes" => votes }
      start_phase!("verdict", nil, "game_state.verdict" => verdict, "game_state.chances_left" => left)
      true
    end

    # "players", "impostor", or nil while the game goes on.
    def winner = fresh_state["winner"]

    def finish_game!
      @room.reload
      @room.update!(status: "finished", game_state: @room.game_state.merge("phase" => "game_over", "phase_ends_at" => nil))
    end

    # The impostor leaving hands the game to the players; too few players left to vote ends it too.
    def player_removed!(player_id)
      state = fresh_state
      return if state["winner"]

      if state["impostor"] == player_id.to_s
        decide!("players", "impostor_left")
      elsif present_ids(state).size < MIN_VOTERS
        decide!("impostor", "too_few")
      end
    end

    # The host's Skip: the drawing on show, or straight to the vote.
    def skip!
      apply({ "_id" => @room.id, "game_state.phase" => { "$in" => %w[gallery discussion] } }, "$set" => { "game_state.skip" => true })
    end

    def skipped? = fresh_state["skip"] == true

    # ── What each screen may see ─────────────────────────────────────────────

    # The TV and every phone. Listed one by one, so a secret never gets in by accident: the sentence
    # shows once its vote is counted, the impostor and the peeks at game over (or once caught).
    def public_state
      state  = @room.game_state
      phase  = state["phase"]
      shown  = state.slice("game_id", "phase", "round", "chances", "chances_left", "draw_time", "ready_ends_at")
      shown["players"]      = present_ids(state)
      shown["seconds_left"] = seconds_left
      shown["done_ids"]     = shown_done(state) if phase == "drawing"
      shown["gallery"]      = state["gallery"].to_a if %w[discussion vote verdict game_over].include?(phase)
      shown["gallery_size"] = gallery_size
      shown["gallery_index"] = state["gallery_index"]
      shown["on_show"]      = state["gallery"][state["gallery_index"]] if phase == "gallery" && state["gallery_index"]&.>=(0)
      shown["voted_ids"]    = state["votes"].to_h.keys if phase == "vote"
      if %w[verdict game_over].include?(phase)
        shown.merge!(state.slice("sentence", "verdict", "winner", "win_reason"))
        shown["impostor"] = state["impostor"] if phase == "game_over" || state["winner"]
        shown["peeks"]    = state["peeks"].to_a.map { _1.slice("round", "target") } if phase == "game_over"
      end
      shown
    end

    def host_state = public_state

    # A phone also gets its secret: the sentence (the impostor: its letters so far), its drawing (to
    # carry on after a reload) and its vote. A player who came in this round only watches.
    def player_state(player_id)
      pid   = player_id.to_s
      state = @room.game_state
      shown = public_state
      shown["playing"] = state["order"].to_a.include?(pid)
      return shown unless shown["playing"]

      impostor = state["impostor"] == pid
      shown["is_impostor"] = impostor
      shown["peek_used"]   = peeked?(state) if impostor
      shown["my_sentence"] = impostor ? masked_sentence : state["sentence"]
      shown["my_vote"]     = state["votes"].to_h[pid]
      if state["phase"] == "drawing"
        shown["my_strokes"] = strokes_of(pid, state)
        shown["my_done"]    = state["done"].to_h.key?(pid)
        shown["peeking"]    = current_peek(state) if impostor
        shown["my_fake_done"] = !!state["fake_done"] if impostor
      end
      shown
    end

    def impostor_id = @room.game_state["impostor"]

    private

    # Who the screens show as done: the real ones, plus the impostor after a fake Done.
    def shown_done(state)
      ids = state["done"].to_h.keys
      state["fake_done"] && state["impostor"] ? (ids | [ state["impostor"] ]) : ids
    end

    # This round's peek, if the impostor has used it.
    def round_peek(state) = state["peeks"].to_a.find { _1["round"] == state["round"] }

    def peeked?(state) = !round_peek(state).nil?

    # A peek still open (a phone that reloads in the middle of it).
    def current_peek(state)
      peek = round_peek(state)
      left = peek ? peek["ends_at"] - Time.now.to_f : 0
      { "target" => peek["target"], "strokes" => strokes_of(peek["target"], state), "seconds" => left.round(1) } if left.positive?
    end

    def next_sentence(used)
      all = self.class.sentences(@room.locale)
      (all - used).sample || all.sample
    end

    def strokes_of(player_id, state)
      ::DrawImpostor::Drawing.where(room_id: @room.id, game_id: state["game_id"], round: state["round"], player_id: player_id)
                             .first&.strokes.to_a
    end

    # Changes the player's drawing of the current round, if they're still drawing it.
    def drawing_update(player_id, filter, update)
      state = fresh_state
      return false unless state["phase"] == "drawing"

      selector = { "room_id" => @room.id, "game_id" => state["game_id"], "round" => state["round"],
                   "player_id" => player_id.to_s, "done" => false }.merge(filter)
      ::DrawImpostor::Drawing.collection.update_one(selector, update).modified_count == 1
    end

    # The first outcome stands.
    def decide!(winner, reason)
      apply({ "_id" => @room.id, "status" => "playing", "game_state.winner" => nil },
            "$set" => { "game_state.winner" => winner, "game_state.win_reason" => reason })
    end

    def present_players = Player.where(room_id: @room.id).pluck(:id).map(&:to_s)

    # The game's players still in the room (a player who left holds nobody up).
    def present_ids(state) = state["order"].to_a & present_players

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
