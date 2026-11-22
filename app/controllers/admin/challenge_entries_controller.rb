module Admin
  # Takes one entry off a challenge's leaderboard (a rude nickname, a score that can't be real).
  class ChallengeEntriesController < BaseController
    def destroy
      challenge = Challenge.find(params[:challenge_id])
      entry     = challenge.entries.find(params[:id])
      entry.destroy
      redirect_to admin_challenge_path(challenge.code), notice: "Removed #{entry.nickname}."
    end
  end
end
