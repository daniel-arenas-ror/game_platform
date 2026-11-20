require "test_helper"

# The host is the browser that created the room (ApplicationController#host_of?). A screen with no
# player and no host mark (a phone that lost its session, someone with just the code) goes to the
# join page, never to the host's screen. Room N77A, 2026-11-20: a phone back from the background
# had lost its cookie and got the TV's screen.
class HostScreenTest < ActionDispatch::IntegrationTest
  MENU = "details[data-controller=host-game-menu]".freeze

  setup do
    @game = Game.create!(name: "Count Birds", code: "count_birds", description: "x", slug: "count-birds-#{SecureRandom.hex(3)}")
    @host = open_session
    @host.post rooms_path, params: { game_id: @game.id }
    @room = Room.order_by(created_at: :desc).find_by(game_id: @game.id)
  end

  teardown do
    Player.where(:room_id.in => Room.where(game_id: @game.id).pluck(:id)).delete_all
    Event.where(:room_id.in => Room.where(game_id: @game.id).pluck(:id)).delete_all
    Room.where(game_id: @game.id).delete_all
    Game.where(id: @game.id).delete_all
  end

  def playing! = @room.update!(status: "playing")

  test "the browser that created the room gets the host's screens" do
    assert @room.hosted
    @host.get room_path(@room.code)
    @host.assert_select "[data-game-subscription-host-value=true]"

    playing!
    @host.get playing_room_path(@room.code)
    @host.assert_select MENU
    @host.get players_room_path(@room.code), as: :json
    @host.assert_response :success
  end

  test "a screen with no player and no host mark goes to the join page" do
    get room_path(@room.code)
    assert_redirected_to join_room_path(@room.code)
    get edit_room_path(@room.code)
    assert_redirected_to join_room_path(@room.code)

    playing!
    get playing_room_path(@room.code)
    assert_redirected_to join_room_path(@room.code)
  end

  test "no host mark, no host actions" do
    other = Game.create!(name: "Other", code: "color_chain", description: "x", slug: "other-#{SecureRandom.hex(3)}")
    get players_room_path(@room.code), as: :json
    assert_response :forbidden
    post start_room_path(@room.code)
    assert_response :forbidden
    post change_game_room_path(@room.code), params: { game_id: other.id }
    assert_response :forbidden
    patch room_path(@room.id), params: { room: { game_state: { rounds: "3" } } }
    assert_response :forbidden
    assert_equal @game.id, @room.reload.game_id

    get games_path(room: @room.code)
    assert_select "form[action=?]", change_game_room_path(@room.code), 0
  ensure
    other&.delete
  end

  test "a player keeps the player's screens, also after the game starts" do
    post submit_join_path(@room.code), params: { nickname: "Ana" }
    get room_path(@room.code)
    assert_select "[data-game-subscription-host-value=false]"

    playing!
    get playing_room_path(@room.code)
    assert_response :success
    assert_select MENU, 0
    get players_room_path(@room.code), as: :json
    assert_response :forbidden
  end

  test "a room from before the host mark still treats a screen without a player as the host" do
    @room.unset(:hosted)
    get room_path(@room.code)
    assert_select "[data-game-subscription-host-value=true]"
  end

  test "the session keeps the last 10 rooms it created" do
    rooms = Array.new(10) do
      @host.post rooms_path, params: { game_id: @game.id }
      Room.order_by(created_at: :desc).find_by(game_id: @game.id)
    end
    @host.get room_path(@room.code)
    @host.assert_redirected_to join_room_path(@room.code)
    @host.get room_path(rooms.last.code)
    @host.assert_response :success
  end
end
