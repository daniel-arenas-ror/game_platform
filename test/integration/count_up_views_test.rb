require "test_helper"

class CountUpViewsTest < ActionDispatch::IntegrationTest
  setup do
    @game = Game.create!(name: "Count Up #{SecureRandom.hex(3)}", code: "count_up", description: "Find 1 to 25")
    @room = Room.create!(game: @game)
  end

  teardown do
    Player.where(room_id: @room.id).delete_all
    Event.where(room_id: @room.id).delete_all
    @room.delete
    @game.delete
  end

  test "the settings screen offers the grid, the rounds and the level, with the defaults picked" do
    get edit_room_path(@room.code)
    assert_response :success
    assert_select "input[name='room[game_state][grid_size]']", 3
    assert_select "input[name='room[game_state][grid_size]'][value='5'][checked]"
    assert_select "input[name='room[game_state][total_rounds]'][value='3'][checked]"
    assert_select "input[name='room[game_state][hard]'][value='0'][checked]"
  end

  test "the host's choices reach the game" do
    patch room_path(@room.id), params: { room: { game_state: { grid_size: "4", total_rounds: "1", hard: "1" } } }
    GameServices::CountUp.new(@room.reload).setup_game!
    assert_equal [ 4, 1, true ], @room.reload.game_state.values_at("grid_size", "total_rounds", "hard")
  end

  test "host and player screens render" do
    GameServices::CountUp.new(@room).setup_game!

    get playing_room_path(@room.code)
    assert_response :success
    assert_select "[data-controller='count-up-host'] [data-count-up-host-target=lanes]"

    post submit_join_path(@room.code), params: { nickname: "Ana" }
    get playing_room_path(@room.code)
    assert_response :success
    assert_select "[data-controller='count-up-player'] [data-count-up-player-target=grid]"
  end
end
