# A weekly challenge for a solo game (SoloGames): everyone playing that game solo between
# starts_at and ends_at plays the same sequence (seed) and lands on one leaderboard.
# Made by hand on the admin Challenges page; old ones are kept.
class Challenge
  include Mongoid::Document
  include Mongoid::Timestamps

  field :name,      type: String
  field :code,      type: String # short public id for its link
  field :seed,      type: Integer
  field :starts_at, type: Time
  field :ends_at,   type: Time

  belongs_to :game
  has_many :entries, class_name: "ChallengeEntry", dependent: :delete_all

  index({ code: 1 }, { unique: true })
  index({ game_id: 1, starts_at: -1 })

  CODE_CHARS = [ *"A".."Z", *"2".."9" ] - %w[I O]

  before_validation(on: :create) do
    self.seed ||= SecureRandom.random_number(2**32)
    self.code ||= loop { c = Array.new(6) { CODE_CHARS.sample }.join; break c unless Challenge.where(code: c).exists? }
  end

  validates :name, :starts_at, :ends_at, :seed, :code, presence: true
  validate :solo_game
  validate :ends_after_start
  validate :no_overlap

  scope :newest_first, -> { order_by(starts_at: :desc) }

  # The challenge running now for a game, if any.
  def self.current_for(game, now = Time.current)
    where(game_id: game.id, :starts_at.lte => now, :ends_at.gt => now).first
  end

  def status(now = Time.current)
    if now < starts_at then "upcoming"
    elsif now < ends_at then "live"
    else "finished"
    end
  end

  def live?(now = Time.current) = status(now) == "live"

  # Best entries first: score, then the higher round, then the faster time, then who got there first.
  def leaderboard
    entries.order_by(score: :desc, rounds: :desc, time_ms: :asc, best_at: :asc)
  end

  def sequence(count = 20)
    SoloGames.sequence(game.code, seed, count)
  end

  private

  def solo_game
    errors.add(:game, "has no solo mode") unless game && SoloGames.game?(game.code)
  end

  def ends_after_start
    errors.add(:ends_at, "must be after the start") if starts_at && ends_at && ends_at <= starts_at
  end

  # One challenge at a time per game, so "the current one" is never in doubt.
  def no_overlap
    return unless game && starts_at && ends_at

    clash = Challenge.where(game_id: game.id, :starts_at.lt => ends_at, :ends_at.gt => starts_at, :id.ne => id).first
    errors.add(:base, "Overlaps “#{clash.name}” for this game") if clash
  end
end
