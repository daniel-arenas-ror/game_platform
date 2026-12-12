require "test_helper"

class DrawMyWordsTest < ActiveSupport::TestCase
  setup do
    @game = Game.create!(code: "draw_my_words", name: "Draw My Words", slug: "draw-my-words")
    @room = Room.create!(game: @game)
    @players = 3.times.map do |i|
      Player.create!(room: @room, nickname: "Player #{i + 1}")
    end
  end

  test "setup_game initializes game state correctly" do
    service = GameServices::DrawMyWords.new(@room)
    service.setup_game!

    state = @room.reload.game_state
    assert_equal "waiting", state["phase"]
    assert_equal 0, state["turn"]
    assert_equal 0, state["round"]
    assert_equal 2, state["total_rounds"] # default
    assert_equal 90, state["time_per_turn"] # default
    assert state["turn_order"].is_a?(Array)
    assert_equal 3, state["turn_order"].length
    assert state["scores"].is_a?(Hash)
    assert_equal 3, state["scores"].length
  end
end
