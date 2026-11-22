# One device's place on a challenge's leaderboard: its best run (score, rounds, time) and how
# many runs it sent. The device is a random token kept in the phone's localStorage; no account.
class ChallengeEntry
  include Mongoid::Document
  include Mongoid::Timestamps

  NICKNAME_MAX = 12

  field :nickname,     type: String
  field :device_token, type: String
  field :score,        type: Integer, default: 0
  field :rounds,       type: Integer, default: 0
  field :time_ms,      type: Integer, default: 0 # the best run's total time, the tie-breaker
  field :attempts,     type: Integer, default: 0
  field :best_at,      type: Time

  belongs_to :challenge

  index({ challenge_id: 1, device_token: 1 }, { unique: true })
  index({ challenge_id: 1, score: -1 })

  validates :nickname, presence: true, length: { maximum: NICKNAME_MAX }
  validates :device_token, presence: true, format: { with: /\A[A-Za-z0-9-]{16,64}\z/ }

  # Counts a run and keeps it if it beats this device's best. Returns true for a new best.
  def record_run!(score:, rounds:, time_ms:, now: Time.current)
    self.attempts += 1
    better = new_record? || ([ score, rounds, -time_ms ] <=> [ self.score, self.rounds, -self.time_ms ]) == 1
    assign_attributes(score:, rounds:, time_ms:, best_at: now) if better
    save!
    better
  end

  # 1-based place on the leaderboard (same order as Challenge#leaderboard).
  def rank
    challenge.entries.any_of(
      { :score.gt => score },
      { score: score, :rounds.gt => rounds },
      { score: score, rounds: rounds, :time_ms.lt => time_ms },
      { score: score, rounds: rounds, time_ms: time_ms, :best_at.lt => best_at }
    ).count + 1
  end
end
