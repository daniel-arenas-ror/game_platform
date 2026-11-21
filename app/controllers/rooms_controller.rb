class RoomsController < ApplicationController
  # Game screens need import maps, CSS nesting and :has. Older browsers still get every page
  # (no 406: real people on old devices should still reach the room)
  # with a banner suggesting an update (layouts/application).
  allow_browser versions: :modern, block: -> { @outdated_browser = true }

  # Rooms and join links are temporary and private — keep them out of search results.
  before_action { response.set_header("X-Robots-Tag", "noindex, nofollow") }
  before_action :redirect_removed_player, only: %i[show playing]
  before_action :player_or_host, only: %i[show playing]
  before_action :host_only, only: %i[edit update start change_game players remove_player reactions]

  # Christmas mode (SiteSetting): a new room starts with the game's Christmas option picked. The host
  # can still change it on the settings screen.
  CHRISTMAS_SETTINGS = {
    "how_want_be_billionare" => { "pack" => "christmas" },
    "doodle_dash"            => { "word_source" => "christmas" },
    "mind_match"             => { "theme" => "christmas" },
    "letter_wheel"           => { "level" => "christmas" },
    "crowd_says"             => { "pack" => "christmas" },
    "guess_the_color"        => { "mode" => "christmas" },
    "character_hunt"         => { "theme" => "christmas" }
  }.freeze

  def create
    session[:player_id] = nil
    @game = Game.find(params[:game_id])
    @room = Room.create!(game: @game, locale: I18n.locale, hosted: true, game_state: starting_settings(@game))
    mark_host!(@room)
    track_analytics("room_created", **@room.analytics_params)

    redirect_to edit_room_path(@room.code)
  end

  def edit
    @room = Room.find_by(code: params[:id])
  end

  def update
    @room = Room.find(params[:id])

    if @room.update(room_params)
      redirect_to room_path(@room.code), notice: t("rooms.configured")
    else
      render :edit
    end
  end

  def show
    @room = Room.find_by(code: params[:id])
    @game = @room.game
    
    if @room.status == 'playing'
      return redirect_to playing_room_path(@room.code), alert: t("rooms.already_started")
    end

    prepare_join_qr
  end

  def join
    @room = Room.find_by!(code: params[:code].upcase)
    @game = @room.game
    flash.now[:alert] = t("rooms.kicked") if params[:removed] == "host"
    flash.now[:alert] = t("rooms.no_cookies") if params[:cookies] == "off"
  end

  def player_join
    @room = Room.find_by!(code: params[:code].upcase)
    @game = @room.game
    nickname = params[:nickname].to_s.strip

    if nickname.present?
      # A phone that's already in this room (QR scanned again, Back to this page) keeps its player:
      # a second one would sit on the TV next to it.
      if current_player && current_player.room_id == @room.id
        current_player.update!(nickname: nickname)
        return redirect_to room_path(@room.code)
      end

      @player = @room.players.create!(nickname: nickname)
      # Removed after the grace period if no room screen ever connects for it (PlayerRemover).
      PlayerRemover.schedule(@player.id, check: :remove_if_never_connected)

      session[:player_id] = @player.id
      session[:nickname] = nickname
      session[:room_code] = @room.code

      joined = { action: "player_joined", nickname: @player.nickname, player_id: @player.id.to_s }
      ActionCable.server.broadcast("game_#{@room.code}", joined)
      ActionCable.server.broadcast(RoomChannel.stream_for_room(@room.code), joined)
      # Sent by the player's own phone on the lobby page (one event per player, never the nickname).
      track_analytics("players_joined", **@room.analytics_params)


      # `joined` lets the lobby tell a browser that dropped the session cookie (player_or_host).
      redirect_to room_path(@room.code, joined: 1), notice: t("rooms.joined", nickname: nickname)
    else
      flash.now[:alert] = t("rooms.nickname_blank")
      render :join, status: :unprocessable_entity
    end
  end

  def start
    @room = Room.find_by!(code: params[:id].upcase)
    unless @room.enough_players?
      return redirect_to room_path(@room.code), alert: t("rooms.show.need_players", count: @room.game.min_players_to_start)
    end

    game_manager = GameFactory.build(@room)

    if game_manager.setup_game!
      render json: { status: "Game Started" }
    else
      render json: { error: "Failed to start" }, status: 422
    end
  end

  def playing
    current_player
    @room = Room.find_by!(code: params[:id].upcase)

    return redirect_to join_room_path(@room.code), alert: t("rooms.not_started") if @room.status == 'lobby'

    @game_state = @room.game_state
    @games      = Game.catalog
    prepare_join_qr if current_player.nil? # the host's Game Over screen (rooms/games/_change_game)

    render "playing"
  end

  def change_game
    @room = Room.find_by!(code: params[:id].upcase)

    # Broadcast to current game channel so all players redirect to the new lobby, and to the lobby's
    # (phones still waiting there reload with the new game)
    ActionCable.server.broadcast(@room.game_stream_name, { action: "game_changed", room_code: @room.code })
    ActionCable.server.broadcast("game_#{@room.code}", { action: "game_changed", room_code: @room.code })

    new_game = Game.find(params[:game_id])
    @room.update!(game: new_game, status: "lobby", game_state: starting_settings(new_game))

    # The host's in-game menu sends "Change game" here too (the game stops first), then to the games
    redirect_to(params[:next] == "games" ? games_path(room: @room.code) : edit_room_path(@room.code))
  end

  # Host only: the room's players for the "Players" panel on the lobby and game screens.
  def players
    room = Room.find_by!(code: params[:id].upcase)
    render json: room.players.order_by(created_at: :asc).map { |p|
      { id: p.id.to_s, nickname: p.nickname, connected: p.connected != false }
    }
  end

  # Host only: removes a player who isn't playing, so games that wait for everyone go on.
  # PlayerRemover cleans the game state and tells every screen; the removed phone goes to the join page.
  def remove_player
    room   = Room.find_by!(code: params[:id].upcase)
    player = room.players.where(id: params[:player_id]).first
    PlayerRemover.new(player).remove! if player
    head :no_content
  end

  # Host only: turns the players' emoji reactions on or off (the ⋯ menu on the game screen). The phones
  # show or hide their emoji button at once (RoomChannel → room_players_controller).
  def reactions
    enabled = params[:enabled] == "1"
    current_room.set(reactions_off: !enabled)
    ActionCable.server.broadcast(RoomChannel.stream_for_room(current_room.code), { action: "reactions", enabled: enabled })
    head :no_content
  end

  # A player's "Did you like it?" vote at game over (shared/_game_rating), for the admin Games page.
  # One per player per room and game: Play Again in the same room doesn't ask again either.
  def rating
    room   = current_room
    player = current_player
    return head(:forbidden) unless room && player&.room_id == room.id && room.status == "finished"
    return head(:unprocessable_entity) unless Event::RATINGS.include?(params[:rating])

    voted = Event.where(kind: "game_rated", room_id: room.id, game_id: room.game_id, player_id: player.id).exists?
    Event.record(:game_rated, room: room, rating: params[:rating], player_id: player.id) unless voted
    head :no_content
  end

  private

  def starting_settings(game)
    SiteSetting.christmas? ? CHRISTMAS_SETTINGS.fetch(game.code, {}).dup : {}
  end

  # Settings, start, change game and the players list: the host's screen only (see #host_of?).
  def host_only
    return if current_player.nil? && host_of?(current_room)

    # The settings page is a page: someone who isn't the host lands on the join page instead.
    action_name == "edit" && current_room ? redirect_to(join_room_path(current_room.code)) : head(:forbidden)
  end

  # Lobby and game screens: a player's, or the host's. Anyone else (a phone that lost its session,
  # someone with just the code) goes to the join page instead of getting the host's screen.
  def player_or_host
    return if current_player || host_of?(current_room) || current_room.nil?

    # Straight from Join with no player: this browser didn't keep the session cookie (some in-app
    # browsers, cookies blocked). Say so, rather than loop back to Join (room HFQT, 2026-11-21).
    redirect_to join_room_path(current_room.code, cookies: (params[:joined].present? ? "off" : nil))
  end

  # By code (most room pages) or by id (the settings form).
  def current_room
    @current_room ||= Room.where(code: (params[:id] || params[:code]).to_s.upcase).first ||
                      Room.where(id: params[:id]).first
  end

  def prepare_join_qr
    # The URL that other players will scan to join
    @join_url = join_room_url(code: @room.code)

    @svg = RQRCode::QRCode.new(@join_url).as_svg(
      color: "000",
      shape_rendering: "crispEdges",
      module_size: 11,
      standalone: true,
      use_path: true,
      viewbox: true # no fixed size: sized with CSS where it's shown
    )
  end

  # Lobby, join and game screens speak the room's language, so a phone that scans the QR code
  # sees the host's language. A new room takes the language of the page it was created from.
  def room_locale
    return if action_name == "create"

    current_room&.locale
  end

  # Players are deleted after staying disconnected too long (see ApplicationCable::Channel), but
  # their session still holds the old id. Without this they'd be treated as the host.
  def redirect_removed_player
    return if session[:player_id].blank? || current_player

    redirect_to join_room_path(params[:id].to_s.upcase),
                alert: t("rooms.removed")
  end

  def room_params
    params.require(:room).permit(game_state: {})
  end
end
