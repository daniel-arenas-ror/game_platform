# A finished solo run sent to the challenge it was played in (JSON from the solo game page).
# The phone sends how long each finished round took; the server checks those times could be a
# person's (SoloGames.implausible) and works the score out itself, so a made-up score is ignored.
class ChallengeEntriesController < ApplicationController
  RATE_LIMIT_STORE = ActiveSupport::Cache::MemoryStore.new
  rate_limit to: 30, within: 1.minute, store: RATE_LIMIT_STORE, with: -> { head :too_many_requests }

  def create
    challenge = Challenge.where(code: params[:code].to_s.upcase).first
    return head :not_found unless challenge
    return render json: { error: "closed" }, status: :unprocessable_entity unless challenge.live?

    code  = challenge.game.code
    times = params[:times].is_a?(Array) ? params[:times].map { Integer(_1, exception: false) } : nil
    if (reason = SoloGames.implausible(code, times))
      Rails.logger.info("[Challenge #{challenge.code}] run rejected: #{reason}")
      return render json: { error: "rejected" }, status: :unprocessable_entity
    end

    score   = SoloGames.score(code, times)
    retried = false
    begin
      entry = challenge.entries.find_or_initialize_by(device_token: params[:device_token].to_s)
      entry.nickname = params[:nickname].to_s.squish
      best = entry.record_run!(score:, rounds: times.size, time_ms: times.sum)
    rescue Mongo::Error::OperationFailure => e
      # Two first runs from one device at once: the unique index stopped the second; count it again.
      raise unless e.code == 11_000 && !retried

      retried = true
      retry
    end

    Event.record_solo(game: challenge.game, rounds: times.size, challenge:)
    render json: { score:, rounds: times.size, best:, best_score: entry.score, rank: entry.rank,
                   players: challenge.entries.count }, status: :created
  rescue Mongoid::Errors::Validations
    render json: { error: "invalid", fields: entry.errors.attribute_names }, status: :unprocessable_entity
  end
end
