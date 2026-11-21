# One record per thing that happened, for the admin stats. Written once and never changed, so the
# numbers survive when players are removed or a room switches games. No nicknames or other
# personal data: only what happened, when, and in which room and game.
class Event
  include Mongoid::Document

  KINDS = %w[room_created game_started player_joined game_rated].freeze
  RATINGS = %w[like dislike].freeze

  field :kind,       type: String
  field :created_at, type: Time, default: -> { Time.current }
  field :room_id,    type: BSON::ObjectId
  field :game_id,    type: BSON::ObjectId
  field :players,    type: Integer # game_started: players in the room when the game started
  field :again,      type: Boolean # game_started: "play again", not the first game after the lobby
  field :rating,     type: String  # game_rated: like / dislike, from the game-over card on a phone
  field :player_id,  type: BSON::ObjectId # game_rated: one vote per player per room and game

  validates :kind, inclusion: { in: KINDS }

  index({ kind: 1, created_at: 1 })
  index({ room_id: 1, kind: 1 })
  index({ kind: 1, game_id: 1 })

  # { game_id => { "like" => n, "dislike" => n } } from every vote ever (admin Games page).
  def self.ratings_by_game
    collection.aggregate([
      { "$match" => { kind: "game_rated" } },
      { "$group" => { _id: { game: "$game_id", rating: "$rating" }, count: { "$sum" => 1 } } }
    ]).each_with_object(Hash.new { |h, k| h[k] = Hash.new(0) }) do |row, totals|
      totals[row["_id"]["game"]][row["_id"]["rating"]] = row["count"]
    end
  end

  # Stats must never break the game: a failed write is logged and the request carries on.
  def self.record(kind, room:, **fields)
    create!(kind: kind.to_s, room_id: room.id, game_id: room.game_id, **fields)
  rescue StandardError => e
    Rails.logger.error("Event.record(#{kind}) failed: #{e.class}: #{e.message}")
    nil
  end
end
