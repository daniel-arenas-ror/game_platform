module Admin
  # The weekly solo challenges (Challenge): every one of them, newest first, each one's leaderboard,
  # and the form to make the next one. Made by hand each week; old ones are kept.
  class ChallengesController < BaseController
    def index
      @challenge = default_challenge
      load_list
    end

    def show
      @challenge = Challenge.where(code: params[:id].to_s.upcase).first || Challenge.where(id: params[:id]).first
      return redirect_to(admin_challenges_path, alert: "That challenge doesn't exist.") unless @challenge

      @entries = @challenge.leaderboard.to_a
    end

    def create
      @challenge = Challenge.new(params.require(:challenge).permit(:game_id, :name, :starts_at, :ends_at))
      if @challenge.save
        redirect_to admin_challenge_path(@challenge.code), notice: "Challenge created."
      else
        load_list
        render :index, status: :unprocessable_entity
      end
    end

    private

    def load_list
      @challenges   = Challenge.newest_first.limit(200).to_a
      @solo_games   = Game.where(:code.in => SoloGames::GAMES.keys).order_by(name: :asc).to_a
      @game_names   = Game.where(:id.in => @challenges.map(&:game_id).uniq).to_h { |g| [ g.id, g.name ] }
      @entry_counts = ChallengeEntry.collection.aggregate([
        { "$match" => { "challenge_id" => { "$in" => @challenges.map(&:id) } } },
        { "$group" => { "_id" => "$challenge_id", "n" => { "$sum" => 1 } } }
      ]).to_h { [ _1["_id"], _1["n"] ] }
      @leaders = @challenges.to_h { [ _1.id, _1.leaderboard.first ] }
      now = Time.current.utc
      @solo_runs = { "Today" => now.beginning_of_day, "7 days" => now - 7.days, "30 days" => now - 30.days, "All" => nil }
                   .transform_values { Event.solo_runs_by_game(since: _1) }
    end

    # The next week for the first solo game: from where its last challenge ends (or now), 7 days long.
    def default_challenge
      game  = Game.where(:code.in => SoloGames::GAMES.keys).order_by(name: :asc).first
      last  = game && Challenge.where(game_id: game.id).newest_first.first
      start = [ last&.ends_at, Time.current.utc.beginning_of_hour ].compact.max
      Challenge.new(game:, starts_at: start, ends_at: start + 7.days, name: "Week of #{start.strftime('%b %-d')}")
    end
  end
end
