# The public side of solo play: /solo-games explains it and shows each game's weekly challenge
# (time left, top 10) and the past ones; a challenge's own page has its whole leaderboard.
# The game itself is SoloController (one full screen, no site header).
class SoloGamesController < ApplicationController
  TOP = 10
  PAST_SHOWN = 20
  LEADERBOARD_MAX = 100

  # Leaderboards change with every run: a short cache only.
  before_action { expires_in 1.minute, public: true }

  def index
    @games   = Game.visible.where(:code.in => SoloGames::GAMES.keys, :slug.nin => [ nil, "" ]).order_by(name: :asc).to_a
    @current = @games.to_h { |game| [ game.id, Challenge.current_for(game) ] }
    @top     = @current.values.compact.to_h { |challenge| [ challenge.id, challenge.leaderboard.limit(TOP).to_a ] }
    @past    = Challenge.where(:game_id.in => @games.map(&:id), :ends_at.lte => Time.current)
                        .order_by(ends_at: :desc).limit(PAST_SHOWN).to_a
    @podiums = @past.to_h { |challenge| [ challenge.id, challenge.leaderboard.limit(3).to_a ] }
  end

  # A weekly leaderboard changes every week, so these pages stay out of search results.
  def challenge
    response.set_header("X-Robots-Tag", "noindex, nofollow")
    @challenge = Challenge.where(code: params[:code].to_s.upcase).first
    raise Mongoid::Errors::DocumentNotFound.new(Challenge, code: params[:code]) unless @challenge && Game.visible.where(id: @challenge.game_id).exists?

    @game    = @challenge.game
    @entries = @challenge.leaderboard.limit(LEADERBOARD_MAX).to_a
  end
end
