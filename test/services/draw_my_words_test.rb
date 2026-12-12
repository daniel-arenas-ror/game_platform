require "test_helper"

class DrawMyWordsTest < ActiveSupport::TestCase
  DrawMyWords = GameServices::DrawMyWords

  setup do
    @game = Game.create!(name: "Draw My Words #{SecureRandom.hex(3)}", code: "draw_my_words", description: "x")
    @room = Room.create!(game: @game, game_state: { "rounds" => "3", "draw_time" => "60", "difficulty" => "hard" })
    @players = %w[Ana Bob Cleo].map { |name| @room.players.create!(nickname: name) }
    svc.setup_game!
  end

  teardown do
    ::DrawMyWords::Drawing.where(room_id: @room.id).delete_all
    Player.where(room_id: @room.id).delete_all
    Event.where(room_id: @room.id).delete_all
    @room.delete
    @game.delete
  end

  def svc = DrawMyWords.new(Room.find(@room.id))
  def state = @room.reload.game_state
  def stroke(id = 1) = { "id" => id, "color" => "#111827", "size" => 4, "points" => [ [ 0.1, 0.1 ] ] }
  def player(id) = @players.find { _1.id.to_s == id }
  def describer = player(state["describer"])
  def artists = @players - [ describer ]

  # Starts a turn where every artist draws something; returns the drawings' numbers by artist.
  def turn_with_drawings
    svc.start_turn!
    artists.each { |a| svc.save_stroke!(a.id, stroke) }
    assert_equal :vote, svc.end_drawing!
    svc.start_vote!(30)
    state["candidates"].each_with_index.to_h { |pid, i| [ pid, i + 1 ] }
  end

  test "setup reads the settings, falls back to the defaults and lines up every describer's turns" do
    assert_equal [ 3, 60, "hard" ], state.values_at("rounds", "draw_time", "difficulty")
    assert_equal state["order"] * 3, state["turns"]
    assert_equal @players.map { _1.id.to_s }.sort, state["order"].sort
    assert_equal [ 0 ], state["scores"].values.uniq

    room = Room.create!(game: @game, game_state: { "rounds" => "20", "draw_time" => "5", "difficulty" => "impossible" })
    DrawMyWords.new(room).setup_game!
    assert_equal [ 2, 90, "medium" ], room.reload.game_state.values_at("rounds", "draw_time", "difficulty")
  ensure
    room&.delete
  end

  test "only the describer's phone gets the picture while the others draw" do
    svc.start_turn!
    assert_equal state["order"].first, state["describer"]
    assert_includes svc.player_state(describer.id)["my_figure"], "<svg"
    artists.each do |a|
      assert svc.player_state(a.id)["drawing"]
      assert_nil svc.player_state(a.id)["my_figure"]
    end
    refute_includes svc.host_state.to_json, "<svg"
  end

  test "the pictures follow the host's difficulty" do
    svc.start_turn!
    assert_equal "hard", state.dig("figure", "traits", "difficulty")
    assert_operator state.dig("figure", "traits", "objects").size, :>=, 2
  end

  test "artists draw on their own page; the describer can't draw" do
    svc.start_turn!
    assert svc.save_stroke!(artists.first.id, stroke)
    refute svc.save_stroke!(artists.first.id, stroke) # the same stroke twice
    refute svc.save_stroke!(describer.id, stroke)
    svc.undo!(artists.first.id, 1)
    assert_empty svc.player_state(artists.first.id)["my_strokes"]
  end

  test "the paint bucket is capped per drawing" do
    svc.start_turn!
    artist = artists.first
    DrawMyWords::MAX_FILLS.times { |i| assert svc.save_stroke!(artist.id, stroke(i + 1).merge("fill" => true)) }
    refute svc.save_stroke!(artist.id, stroke(99).merge("fill" => true))
    assert svc.save_stroke!(artist.id, stroke(100)), "lines still go in"
  end

  test "the drawing is over when every artist is done" do
    svc.start_turn!
    refute svc.done!(describer.id)
    artists.each_with_index do |a, i|
      refute svc.drawing_over?
      assert svc.done!(a.id)
      refute svc.save_stroke!(a.id, stroke(i + 5)), "done locks the page"
    end
    assert svc.drawing_over?
    assert_equal artists.map { _1.id.to_s }.sort, svc.done_ids.sort
  end

  test "only drawings with strokes go to the vote, without names; nobody drawing skips it" do
    svc.start_turn!
    assert_equal :no_drawings, svc.end_drawing!

    svc.start_turn!
    svc.save_stroke!(artists.first.id, stroke)
    assert_equal :vote, svc.end_drawing!
    svc.start_vote!(30)
    assert_equal [ artists.first.id.to_s ], state["candidates"]
    assert_equal [ { "number" => 1, "strokes" => [ stroke ] } ], svc.drawings
    assert_includes svc.host_state["figure"], "<svg"
    refute svc.host_state.key?("candidates"), "who drew which number stays secret"
  end

  test "a vote is for someone else's drawing, once; each vote is a point for its artist" do
    numbers = turn_with_drawings
    first, second = artists
    refute svc.vote!(first.id, numbers[first.id.to_s]), "not your own"
    refute svc.vote!(first.id, 99)
    assert svc.vote!(first.id, numbers[second.id.to_s])
    refute svc.vote!(first.id, numbers[second.id.to_s]), "once"
    assert svc.vote!(second.id, numbers[first.id.to_s])
    refute svc.all_voted?
    assert svc.vote!(describer.id, numbers[first.id.to_s])
    assert svc.all_voted?

    svc.end_vote!
    svc.start_reveal!
    assert_equal({ first.id.to_s => 2, second.id.to_s => 1, describer.id.to_s => 0 }, state["scores"])
    assert_equal [ 2, 1 ], [ first, second ].map { |a| state["results"].find { _1["player_id"] == a.id.to_s }["votes"] }
    assert(svc.drawings.all? { _1["player_id"] }, "the reveal names the artists")
  end

  test "the only drawing's artist has nobody to vote for and doesn't hold the vote up" do
    svc.start_turn!
    svc.save_stroke!(artists.first.id, stroke)
    svc.end_drawing!
    svc.start_vote!(30)
    (@players - [ artists.first ]).each { |p| assert svc.vote!(p.id, 1) }
    assert svc.all_voted?
  end

  test "turns go through every describer once per round, then run out" do
    describers = []
    describers << state["describer"] while svc.start_turn!
    assert_equal state["order"] * 3, describers
    assert_equal 3, state["round"]
  end

  test "a describer who left is skipped; leaving mid-turn ends the turn without points" do
    svc.start_turn!
    leaving = player(state["turns"][1])
    PlayerRemover.new(leaving).remove!
    svc.start_turn!
    refute_equal leaving.id.to_s, state["describer"]

    gone = describer
    PlayerRemover.new(gone).remove!
    assert svc.drawing_over?
    assert_equal :void, svc.end_drawing!
  end

  test "too few players left ends the game" do
    svc.start_turn!
    PlayerRemover.new(@players.first).remove!
    refute svc.over?
    PlayerRemover.new(@players.second).remove!
    assert svc.over?
    assert_equal "too_few", state["ended"]
  end

  test "a player who joins mid-game draws from the next turn" do
    svc.start_turn!
    late = @room.players.create!(nickname: "Dan")
    assert_equal false, svc.player_state(late.id)["playing"]
    svc.start_turn!
    assert_includes state["drawers"], late.id.to_s
    assert_equal 0, state["scores"][late.id.to_s]
  end

  test "play again starts a new game id and clears the drawings" do
    turn_with_drawings
    old = state["game_id"]
    svc.setup_game!
    refute_equal old, state["game_id"]
    assert_equal 0, ::DrawMyWords::Drawing.where(room_id: @room.id).count
    assert_equal [ "waiting", 0 ], state.values_at("phase", "turn")
  end
end
