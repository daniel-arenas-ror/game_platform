require "test_helper"

class DrawImpostorViewsTest < ActionDispatch::IntegrationTest
  setup do
    @game = Game.create!(name: "Draw Impostor #{SecureRandom.hex(3)}", code: "draw_impostor", description: "x")
    @room = Room.create!(game: @game)
  end

  teardown do
    Player.where(room_id: @room.id).delete_all
    Event.where(room_id: @room.id).delete_all
    @room.delete
    @game.delete
  end

  test "the settings screen offers the chances and the drawing time, with the defaults picked" do
    get edit_room_path(@room.code)
    assert_response :success
    assert_select "input[name='room[game_state][chances]']", 3
    assert_select "input[name='room[game_state][chances]'][value='3'][checked]"
    assert_select "input[name='room[game_state][draw_time]'][value='60'][checked]"
  end

  test "the host's choices reach the game" do
    patch room_path(@room.id), params: { room: { game_state: { chances: "1", draw_time: "90" } } }
    GameServices::DrawImpostor.new(@room.reload).setup_game!
    assert_equal [ 1, 90 ], @room.reload.game_state.values_at("chances", "draw_time")
  end

  test "host and player screens render, with no secret in the page" do
    3.times { |i| @room.players.create!(nickname: "P#{i}") }
    post submit_join_path(@room.code), params: { nickname: "Ana" }
    GameServices::DrawImpostor.new(@room.reload).setup_game!
    GameServices::DrawImpostor.new(@room.reload).start_round!
    secret = @room.reload.game_state["sentence"]

    get playing_room_path(@room.code)
    assert_response :success
    assert_select "[data-controller='draw-impostor-player'] [data-draw-impostor-player-target=canvas]"
    refute_includes response.body, secret

    reset!
    get playing_room_path(@room.code)
    assert_response :success
    assert_select "[data-controller='draw-impostor-host'] [data-draw-impostor-host-target=drawings]"
    refute_includes response.body, secret
  end
end
