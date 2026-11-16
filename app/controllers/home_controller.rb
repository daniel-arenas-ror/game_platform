class HomeController < ApplicationController
  include HtmlForAnyAccept
  prepend_before_action :serve_html_for_any_accept, only: :index

  # Games suggested for each setting on the home page, best fit first.
  USE_CASE_GAMES = {
    classroom: %w[how_want_be_billionare sequence_memory count_birds],
    work:      %w[mind_match fisherman submarine_combat],
    family:    %w[guess_the_color soup_of_numbers battle_city]
  }.freeze

  def index
    # Old "Change Game" links pointed here with ?room=CODE; the catalog now lives on /games.
    return redirect_to games_path(room: params[:room]) if params[:room].present?

    games = Game.where(:code.in => USE_CASE_GAMES.values.flatten).index_by(&:code)
    @use_case_games = USE_CASE_GAMES.transform_values { |codes| codes.filter_map { |code| games[code] } }
    @strip_games = Game.catalog
    @games_count = @strip_games.size
  end

  def sitemap
    expires_in 1.day, public: true
  end

  def robots
    expires_in 1.day, public: true
  end

  def traffic_advice
    expires_in 1.day, public: true
    render json: [ { user_agent: "prefetch-proxy", fraction: 1.0 } ], content_type: "application/trafficadvice+json"
  end

  # In English (no locale prefix), with the Spanish pages linked.
  def llms
    expires_in 1.day, public: true
    @games = Game.catalog.reject { |g| g.slug.blank? }
  end
end
