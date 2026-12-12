class Room
  include Mongoid::Document
  include Mongoid::Timestamps

  field :code, type: String       # The unique room code for the QR
  field :status, type: String, default: 'lobby'     # 'lobby', 'playing', 'finished'
  # Language of every screen in the room (lobby, join page, game), whatever the player's own setting.
  field :locale, type: String, default: "en"
  # True for rooms whose host is known by the session that created them (ApplicationController#host_of?).
  # Rooms from before that (nil) still treat any screen without a player as the host.
  field :hosted, type: Boolean
  # The host's ⋯ menu turns the players' emoji reactions off (lobby and games) when they get too many.
  field :reactions_off, type: Boolean
  
  belongs_to :game
  has_many :players, dependent: :destroy

  # Every channel and game loop finds its room by code, several times a second while a game runs:
  # without this index each lookup reads every room ever created. Create it with
  # `bin/rails db:mongoid:create_indexes` (also after deploying a new index).
  # Sparse: a room without a code (none in production) is left out instead of breaking the unique index.
  index({ code: 1 }, { unique: true, sparse: true })

  # Since you want "in-memory" feel, you can still use Mongo 
  # or store the temporary state in a Hash field
  field :game_state, type: Hash, default: {}
  field :answers_history, type: Array, default: []

  validates :locale, inclusion: { in: ->(_) { I18n.available_locales.map(&:to_s) } }

  before_create :generate_code
  # Atomic, so rooms created at the same time are all counted.
  after_create { Game.where(_id: game_id).inc(rooms_count: 1) }
  after_create { Event.record(:room_created, room: self) }

  # Google Analytics: only a change of status sends an event, so rounds, reloads and reconnects
  # never do. The host's screen hears it on RoomChannel and sends it (room_players_controller), so
  # each game counts once, not once per phone or per host tab.
  after_update :broadcast_analytics, if: -> { previous_changes.key?("status") }

  # Shown in the join page's "where's the code?" illustration, so it must never be a real room.
  EXAMPLE_CODE = "K7QX".freeze

  # ActionCable stream of each game's in-game channel (the lobby uses "game_<code>").
  GAME_STREAM_PREFIXES = {
    "fisherman"              => "fisherman_room_",
    "how_want_be_billionare" => "millionaire_room_",
    "battle_city"            => "battle_city_room_",
    "guess_the_color"        => "guess_the_color_room_",
    "count_birds"            => "count_birds_room_",
    "sequence_memory"        => "sequence_memory_room_",
    "submarine_combat"       => "submarine_combat_room_",
    "mind_match"             => "mind_match_room_",
    "soup_of_numbers"        => "soup_of_numbers_room_",
    "matching_pairs"         => "matching_pairs_room_",
    "doodle_dash"            => "doodle_dash_room_",
    "haunted_house"          => "haunted_house_room_",
    "monster_mash"           => "monster_mash_room_",
    "character_hunt"         => "character_hunt_room_",
    "tug_of_war"             => "tug_of_war_room_",
    "color_chain"            => "color_chain_room_",
    "letter_wheel"           => "letter_wheel_room_",
    "crowd_says"             => "crowd_says_room_",
    "count_up"               => "count_up_room_",
    "draw_impostor"          => "draw_impostor_room_",
    "draw_my_words"          => "draw_my_words_room_"
  }.freeze

  def enough_players?
    players.count >= game.min_players_to_start
  end

  def broadcast_analytics
    event =
      case status
      when "playing"  then previous_changes["status"].first == "lobby" ? "game_started" : "play_again"
      when "finished" then "game_finished"
      end
    return unless event

    ActionCable.server.broadcast(RoomChannel.stream_for_room(code), {
      action: "analytics", event: event, params: analytics_params
    })
  rescue StandardError => e # analytics must never break a game
    Rails.logger.error("Room#broadcast_analytics failed: #{e.class}: #{e.message}")
  end

  # The same parameters on every funnel event. Never the nicknames. `game_name` is the old name of
  # `game`, kept so reports from before the change still work. Not `language`: GA fills that one in
  # by itself on every event, with the browser's language.
  def analytics_params
    { game: game.slug, game_name: game.slug, room_code: code, player_count: players.count, game_language: locale }
  end

  def game_stream_name
    "#{GAME_STREAM_PREFIXES[game.code] || "#{game.code}_room_"}#{code}"
  end

  # Atomically $set nested fields, e.g. atomic_set("game_state.status" => "revealing"), then reload.
  # Mongoid's #set on a Hash field rewrites the *whole* game_state from this in-memory copy, which
  # silently drops writes made meanwhile by other connections (e.g. a player's submitted answer).
  def atomic_set(fields)
    self.class.collection.update_one({ _id: id }, { "$set" => fields })
    reload
  end

  private

  def generate_code
    loop do
      self.code = random_code
      break unless code == EXAMPLE_CODE || Room.where(code: code).exists?
    end
  end

  def random_code
    SecureRandom.alphanumeric(4).upcase
  end
end
