require "test_helper"

class DrawMyWordsFullFlowTest < ActionDispatch::IntegrationTest
  setup do
    @game = Game.create!(code: "draw_my_words", name: "Draw My Words", slug: "draw-my-words")
    @room = Room.create!(game: @game)
    @players = 3.times.map do |i|
      Player.create!(room: @room, nickname: "Player #{i + 1}")
    end
  end

  test "game setup initializes correct state" do
    service = GameServices::DrawMyWords.new(@room)
    service.setup_game!

    state = @room.reload.game_state
    assert_equal "waiting", state["phase"]
    assert_equal 0, state["round"]
    assert_equal 0, state["turn"]
    assert_equal 2, state["total_rounds"]
    assert_equal 90, state["time_per_turn"]
  end

  test "figures generate creates unique svgs each time" do
    results = Array.new(5) { GameServices::DrawMyWords::Figures.generate }

    svgs = results.map { |r| r["svg_code"] }
    categories = results.map { |r| r["category"] }

    # At least some variation in SVGs
    assert svgs.uniq.length > 1

    # All results have required fields
    results.each do |result|
      assert result.key?("svg_code")
      assert result.key?("category")
      assert result.key?("traits")
      assert result["svg_code"].include?("<svg")
      assert %w[animals landscapes cars motorcycles].include?(result["category"])
    end
  end

  test "drawing model stores strokes correctly" do
    drawing = DrawMyWords::Drawing.create!(
      room_id: @room.id,
      game_id: "test_game_id",
      turn: 1,
      player_id: @players[0].id.to_s,
      strokes: [
        { id: "1", color: "#000", size: 10, points: [[0.1, 0.2], [0.3, 0.4]] }
      ]
    )

    reloaded = DrawMyWords::Drawing.find(drawing.id)
    assert_equal 1, reloaded.strokes.length
    assert_equal "1", reloaded.strokes[0]["id"]
    assert_equal 2, reloaded.strokes[0]["points"].length
  end

  test "game state can be updated with votes" do
    service = GameServices::DrawMyWords.new(@room)
    service.setup_game!

    state = @room.game_state
    state["votes"] ||= {}
    state["votes"][@players[0].id.to_s] = @players[1].id.to_s

    @room.update!(game_state: state)

    reloaded_state = @room.reload.game_state
    assert_equal @players[1].id.to_s, reloaded_state["votes"][@players[0].id.to_s]
  end

  test "scores persist and update correctly" do
    service = GameServices::DrawMyWords.new(@room)
    service.setup_game!

    state = @room.game_state
    player_id = @players[0].id.to_s

    state["scores"][player_id] = 5
    @room.update!(game_state: state)

    reloaded_state = @room.reload.game_state
    assert_equal 5, reloaded_state["scores"][player_id]
  end
end
