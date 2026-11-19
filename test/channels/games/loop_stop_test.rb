require "test_helper"

# The older game loops (no ClaimedLoop) also stop once the room leaves the game: the host's in-game
# menu (Change settings / Change game) sends the room back to the lobby while a loop may be running.
class Games::LoopStopTest < ActionCable::Channel::TestCase
  tests Games::CountBirdsChannel

  setup do
    @game = Game.create!(name: "Count Birds", code: "count_birds", description: "Birds")
    @room = Room.create!(game: @game, status: "playing")
  end

  teardown do
    @room.delete
    @game.delete
  end

  test "stopped? is true once the room is no longer playing, or after Play Again" do
    subscribe room_code: @room.code, player_id: ""
    assert_not subscription.send(:stopped?)

    @room.update!(status: "lobby")
    assert subscription.send(:stopped?)

    @room.update!(status: "playing")
    subscription.instance_variable_set(:@stop_loop, true)
    assert subscription.send(:stopped?)
  end
end
