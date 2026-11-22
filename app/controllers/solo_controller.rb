# A game played alone on one screen (SoloGames): the phone shows the sequence and then takes the taps.
# While the game has a live weekly challenge, every run is played on its sequence and sent to its
# leaderboard (ChallengeEntriesController). No room, no channel: the page runs the game itself.
class SoloController < ApplicationController
  # Kept out of search results until the /solo-games page (phase 3) decides how they're indexed.
  before_action { response.set_header("X-Robots-Tag", "noindex, nofollow") }

  RATE_LIMIT_STORE = ActiveSupport::Cache::MemoryStore.new
  rate_limit to: 30, within: 1.minute, only: :played, store: RATE_LIMIT_STORE, with: -> { head :too_many_requests }

  def show
    @game = Game.visible.find_by!(slug: params[:slug])
    raise Mongoid::Errors::DocumentNotFound.new(Game, slug: params[:slug]) unless SoloGames.game?(@game.code)

    @challenge = Challenge.current_for(@game)
  end

  # A finished practice run, for the admin stats: only the game and the rounds, nothing about the player.
  # (Challenge runs are counted when they're sent, ChallengeEntriesController.)
  def played
    game   = Game.where(slug: params[:slug]).first
    rounds = params[:rounds].to_i
    return head(:not_found) unless game && SoloGames.game?(game.code)
    return head(:unprocessable_entity) unless rounds.between?(1, SoloGames::MAX_ROUNDS)

    Event.record_solo(game:, rounds:)
    head :no_content
  end
end
