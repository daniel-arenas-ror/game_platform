require "test_helper"

class Games::DrawMyWordsChannelTest < ActionCable::Channel::TestCase
  DrawMyWords = GameServices::DrawMyWords

  setup do
    @game = Game.create!(name: "Draw My Words #{SecureRandom.hex(3)}", code: "draw_my_words", description: "x")
    @room = Room.create!(game: @game, game_state: { "rounds" => "2" })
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

  def with_constants(mod, **values)
    old = values.to_h { |name, _| [ name, mod.const_get(name) ] }
    silence_warnings { values.each { |name, value| mod.const_set(name, value) } }
    yield
  ensure
    silence_warnings { old.each { |name, value| mod.const_set(name, value) } }
  end

  def fast(vote: 0.1, draw: 0.1, &)
    with_constants(GameServices::Base, GET_READY_SECONDS: 0.05) do
      with_constants(Games::DrawMyWordsChannel, VOTE_DURATION: vote, REVEAL_DURATION: 0.05,
                     GRACE_PERIOD: 0, EARLY_END_DELAY: 0, POLL_INTERVAL: 0.02) do
        @room.atomic_set("game_state.draw_time" => draw)
        yield
      end
    end
  end

  def svc = DrawMyWords.new(Room.find(@room.id))
  def state = @room.reload.game_state
  def stream(suffix = "") = "draw_my_words_room_#{@room.code}#{suffix}"
  def messages(suffix = "") = broadcasts(stream(suffix)).map { JSON.parse(_1) }
  def phone(player) = subscribe(room_code: @room.code, player_id: player.id.to_s)
  def sent(action) = transmissions.select { _1["action"] == action }
  def player(id) = @players.find { _1.id.to_s == id }
  def describer = player(state["describer"])
  def artists = @players - [ describer ]
  def stroke(id = 1) = { id: id, points: [ [ 0.1, 0.2 ] ], color: GameServices::DoodleDash::PALETTE.first, size: GameServices::DoodleDash::BRUSH_SIZES.first }
  def phases(suffix = "_host") = messages(suffix).filter_map { _1.dig("state", "phase") }.chunk_while { _1 == _2 }.map(&:first)

  def wait_until(seconds = 10)
    Timeout.timeout(seconds) { sleep 0.02 until yield }
  end

  test "each screen gets its own view on its own stream: only the describer's has the picture" do
    svc.start_turn!
    phone(describer)
    assert_has_stream stream("_player_#{describer.id}")
    assert_includes transmissions.last.dig("state", "my_figure"), "<svg"
    unsubscribe

    phone(artists.first)
    refute_includes transmissions.to_json, "<svg"
    unsubscribe

    subscribe(room_code: @room.code)
    assert_has_stream stream("_host")
    refute_includes transmissions.to_json, "<svg"
  end

  test "strokes are saved and shown to nobody" do
    svc.start_turn!
    phone(artists.first)
    perform :stroke_end, **stroke
    perform :stroke_end, id: 2, points: "junk", color: "red", size: 1
    assert_equal [ 1 ], svc.player_state(artists.first.id)["my_strokes"].map { _1["id"] }
    assert_empty messages + messages("_host")
  end

  test "a paint bucket tap is kept as a one-point fill; a longer line can't pose as one" do
    svc.start_turn!
    phone(artists.first)
    perform :stroke_end, **stroke(1), fill: true
    perform :stroke_end, **stroke(2).merge(points: [ [ 0.1, 0.1 ], [ 0.2, 0.2 ] ]), fill: true
    perform :stroke_end, **stroke(3), fill: "yes"
    assert_equal [ [ 1, true ], [ 2, nil ], [ 3, nil ] ],
                 svc.player_state(artists.first.id)["my_strokes"].map { [ _1["id"], _1["fill"] ] }
  end

  test "done and voted tell everyone who, never for what" do
    svc.start_turn!
    first, second = artists
    svc.save_stroke!(second.id, stroke.stringify_keys)
    phone(first)
    perform :done
    assert_equal 1, sent("done_ok").size
    svc.end_drawing!
    svc.start_vote!(30)
    perform :vote, number: 1
    assert_equal [ [ first.id.to_s ] ] * 2, messages.map { _1["ids"] }
    assert_equal 1, sent("voted").first["number"]
  end

  test "host actions are refused to a phone" do
    phone(@players.first)
    perform :skip
    perform :restart_game
    perform :start_game_loop
    assert_nil state["loop_id"]
    assert_equal "waiting", state["phase"]
  end

  test "nobody draws: every turn goes straight to the reveal, then the game is over" do
    fast do
      subscribe(room_code: @room.code)
      perform :start_game_loop
      wait_until { @room.reload.status == "finished" && messages("_host").last.dig("state", "phase") == "game_over" }
    end

    assert_equal [ "get_ready", *(%w[drawing reveal] * 6), "game_over" ], phases
    assert_equal 6, state["turn"]
  end

  test "a full turn: artists draw, everyone votes, the reveal names the artists and gives the points" do
    fast(draw: 30, vote: 30) do
      subscribe(room_code: @room.code)
      perform :start_game_loop
      wait_until { state["phase"] == "drawing" }
      first, second = artists
      [ first, second ].each { |a| svc.save_stroke!(a.id, stroke.stringify_keys) && svc.done!(a.id) }

      wait_until { state["phase"] == "vote" }
      vote_drawings = messages.select { _1["action"] == "drawings" }.last["drawings"]
      assert(vote_drawings.none? { _1.key?("player_id") }, "no names on the vote")
      number = state["candidates"].index(first.id.to_s) + 1
      [ second, describer ].each { |p| svc.vote!(p.id, number) }
      svc.vote!(first.id, 3 - number)

      wait_until { state["phase"] == "reveal" }
      assert_equal({ first.id.to_s => 2, second.id.to_s => 1 }, state["scores"].slice(first.id.to_s, second.id.to_s))
      reveal_drawings = messages.select { _1["action"] == "drawings" }.last["drawings"]
      assert_equal [ first, second ].map { _1.id.to_s }.sort, reveal_drawings.map { _1["player_id"] }.sort
      perform :restart_game
    end
  end

  test "the describer leaving mid-turn ends the turn at once, with no vote" do
    fast(draw: 30) do
      @room.players.create!(nickname: "Dan")
      subscribe(room_code: @room.code)
      perform :start_game_loop
      wait_until { state["phase"] == "drawing" }
      gone = describer
      PlayerRemover.new(gone).remove!
      wait_until(3) { state["turn"] == 2 }
      refute_equal gone.id.to_s, state["describer"]
      perform :restart_game
    end
    refute_includes phases, "vote"
  end

  test "too few players left ends the game" do
    fast(draw: 30) do
      subscribe(room_code: @room.code)
      perform :start_game_loop
      wait_until { state["phase"] == "drawing" }
      @players.first(2).each { PlayerRemover.new(_1).remove! }
      wait_until(3) { @room.reload.status == "finished" }
    end
    assert_equal [ "game_over", "too_few" ], state.values_at("phase", "ended")
  end

  test "play again stops the old loop and starts over" do
    fast(draw: 30) do
      subscribe(room_code: @room.code)
      perform :start_game_loop
      wait_until { state["phase"] == "drawing" }
      perform :restart_game
      sleep 0.2
    end
    assert_equal [ "waiting", 0, nil ], state.values_at("phase", "turn", "loop_id")
    assert_equal "game_restarted", messages.last["action"]
  end
end
