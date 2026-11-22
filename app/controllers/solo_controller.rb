# A game played alone on one screen (SoloGames): the phone shows the sequence and then takes the taps.
# While the game has a live weekly challenge, every run is played on its sequence and sent to its
# leaderboard (ChallengeEntriesController). No room, no channel: the page runs the game itself.
class SoloController < ApplicationController
  # Kept out of search results until the /solo-games page (phase 3) decides how they're indexed.
  before_action { response.set_header("X-Robots-Tag", "noindex, nofollow") }

  def show
    @game = Game.visible.find_by!(slug: params[:slug])
    raise Mongoid::Errors::DocumentNotFound.new(Game, slug: params[:slug]) unless SoloGames.game?(@game.code)

    @challenge = Challenge.current_for(@game)
  end
end
