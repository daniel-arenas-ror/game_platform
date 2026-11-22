# One record per thing that happened, for the admin stats. Written once and never changed, so the
# numbers survive when players are removed or a room switches games. No nicknames or other
# personal data: only what happened, when, and in which room and game.
class Event
  include Mongoid::Document

  KINDS = %w[room_created game_started player_joined game_rated solo_played].freeze
  RATINGS = %w[like dislike].freeze

  field :kind,       type: String
  field :created_at, type: Time, default: -> { Time.current }
  field :room_id,    type: BSON::ObjectId
  field :game_id,    type: BSON::ObjectId
  field :players,    type: Integer # game_started: players in the room when the game started
  field :again,      type: Boolean # game_started: "play again", not the first game after the lobby
  field :rating,     type: String  # game_rated: like / dislike, from the game-over card on a phone
  field :player_id,  type: BSON::ObjectId # game_rated: one vote per player per room and game
  field :challenge_id, type: BSON::ObjectId # solo_played: the weekly challenge it counted for (none = practice)
  field :rounds,     type: Integer # solo_played: rounds finished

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

  # A finished solo run (no room): practice, or for a weekly challenge.
  def self.record_solo(game:, rounds:, challenge: nil)
    create!(kind: "solo_played", game_id: game.id, challenge_id: challenge&.id, rounds: rounds)
  rescue StandardError => e
    Rails.logger.error("Event.record_solo failed: #{e.class}: #{e.message}")
    nil
  end

  # { game_id => { practice: n, challenge: n } } of solo runs since `since` (nil = ever).
  def self.solo_runs_by_game(since: nil)
    match = { kind: "solo_played" }
    match[:created_at] = { "$gte" => since } if since
    collection.aggregate([
      { "$match" => match },
      { "$group" => { _id: { game: "$game_id", challenge: { "$gt" => [ "$challenge_id", nil ] } }, count: { "$sum" => 1 } } }
    ]).each_with_object(Hash.new { |h, k| h[k] = { practice: 0, challenge: 0 } }) do |row, totals|
      totals[row["_id"]["game"]][row["_id"]["challenge"] ? :challenge : :practice] = row["count"]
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
