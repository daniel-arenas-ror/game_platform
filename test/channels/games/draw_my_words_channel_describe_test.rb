require "test_helper"

class Games::DrawMyWordsChannelDescribeTest < ActionCable::Channel::TestCase
  tests Games::DrawMyWordsChannel

  setup do
    @game = Game.create!(code: "draw_my_words", name: "Draw My Words", slug: "draw-my-words")
    @room = Room.create!(game: @game)
    @player = Player.create!(room: @room, nickname: "Test Player")
  end

  test "describe phase scaffold initializes correctly" do
    GameServices::DrawMyWords.new(@room).setup_game!

    subscribe(room_id: @room.id.to_s, player_id: @player.id.to_s)

    assert subscription.confirmed?

    # Verify service and channel are initialized
    assert_respond_to subscription.instance_variable_get("@service"), :start_describe_phase!
  end
end
