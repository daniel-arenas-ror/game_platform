require "test_helper"

class Games::DrawMyWordsChannelTest < ActionCable::Channel::TestCase
  tests Games::DrawMyWordsChannel
  setup do
    @game = Game.create!(code: "draw_my_words", name: "Draw My Words", slug: "draw-my-words")
    @room = Room.create!(game: @game)
    @player = Player.create!(room: @room, nickname: "Test Player")
  end

  test "subscribed confirms subscription" do
    subscribe(room_id: @room.id.to_s, player_id: @player.id.to_s)

    assert subscription.confirmed?
  end
end
