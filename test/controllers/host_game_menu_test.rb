require "test_helper"

# The host's menu on every game screen: end the game and change its settings, or pick another game,
# keeping the room. Players don't get it.
class HostGameMenuTest < ActionDispatch::IntegrationTest
  setup do
    @game  = Game.create!(name: "Trivia", code: "letter_wheel", description: "Clues")
    @other = Game.create!(name: "Crowd", code: "crowd_says", description: "Top answers")
    @room  = Room.create!(game: @game, status: "playing", game_state: { "phase" => "clue" })
  end

  teardown do
    Player.where(room_id: @room.id).delete_all
    Event.where(room_id: @room.id).delete_all
    Room.where(id: @room.id).delete_all
    Game.where(:id.in => [ @game.id, @other.id ]).delete_all
  end

  test "the host's game screen has the menu with both choices, asking first" do
    get playing_room_path(@room.code)
    assert_select "details[data-controller=host-game-menu]" do
      assert_select "form[action=?][data-turbo-confirm] input[name=game_id][value=?]", change_game_room_path(@room.code), @game.id.to_s, count: 2
      assert_select "form input[name=next][value=games]"
    end
  end

  test "players don't get the menu" do
    post submit_join_path(@room.code), params: { nickname: "Ana" }
    get playing_room_path(@room.code)
    assert_select "details[data-controller=host-game-menu]", 0
  end

  test "Change settings ends the game and opens this game's settings; phones go to the lobby" do
    assert_broadcasts("game_#{@room.code}", 1) do
      post change_game_room_path(@room.code), params: { game_id: @game.id }
    end
    assert_redirected_to edit_room_path(@room.code)
    assert_equal "lobby", @room.reload.status
  end

  test "Change game ends the game and opens the games for this room" do
    post change_game_room_path(@room.code), params: { game_id: @game.id, next: "games" }
    assert_redirected_to games_path(room: @room.code)
    assert_equal [ "lobby", @game ], [ @room.reload.status, @room.game ]
  end
end
