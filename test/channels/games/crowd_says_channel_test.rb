require "test_helper"

class Games::CrowdSaysChannelTest < ActionCable::Channel::TestCase
  CS = GameServices::CrowdSays

  setup do
    @game = Game.create!(name: "Crowd Says", code: "crowd_says", description: "Top answers")
    @room = Room.create!(game: @game, game_state: { "answer_time" => "20" })
    @ana  = @room.players.create!(nickname: "Ana")
    CS.new(@room).setup_game!
  end

  teardown do
    @room.atomic_set("game_state.loop_id" => nil) # stops a loop still running
    Player.where(room_id: @room.id).delete_all
    Event.where(room_id: @room.id).delete_all
    @room.delete
    @game.delete
  end

  # Shrinks the game's timers for one test.
  def with_constants(mod, **values)
    old = values.to_h { |name, _| [ name, mod.const_get(name) ] }
    silence_warnings { values.each { |name, value| mod.const_set(name, value) } }
    yield
  ensure
    silence_warnings { old.each { |name, value| mod.const_set(name, value) } }
  end

  def fast(&)
    with_constants(GameServices::Base, GET_READY_SECONDS: 0.05) do
      with_constants(Games::CrowdSaysChannel, REVEAL_DURATION: 0.05, GRACE_PERIOD: 0, EARLY_END_DELAY: 0, POLL_INTERVAL: 0.02, &)
    end
  end

  def room_stream = "crowd_says_room_#{@room.code}"
  def messages = broadcasts(room_stream).map { JSON.parse(_1) }
  def phases = messages.filter_map { _1.dig("state", "phase") }
  def state = @room.reload.game_state
  def svc = CS.new(Room.find(@room.id))

  def wait_until(seconds = 8)
    Timeout.timeout(seconds) { sleep 0.02 until yield }
  end

  test "a whole game: get ready, every question, the reveal shows the board, the room finishes" do
    @room.atomic_set("game_state.questions" => state["questions"].first(2))

    fast do
      subscribe(room_code: @room.code, player_id: "")
      perform :start_game_loop

      [ 1, 2 ].each do |round|
        wait_until { state["round"] == round && state["phase"] == "question" }
        svc.guess!(@ana.id, svc.current_question["answers"][0][0])
        wait_until { state["round"] != round || %w[reveal game_over].include?(state["phase"]) }
      end
      wait_until { phases.include?("game_over") }
    end

    assert_equal "finished", @room.reload.status
    assert_equal 20, state["scores"][@ana.id.to_s]
    assert_equal "get_ready", messages.first["action"]
    assert_equal %w[get_ready question reveal game_over], phases.uniq
    questions = messages.select { _1.dig("state", "phase") == "question" }
    assert(questions.none? { _1["state"].key?("board") }, "no answers while guessing")
    assert(messages.none? { _1["state"]&.key?("questions") })
    reveal = messages.find { _1.dig("state", "phase") == "reveal" }
    assert_equal [ @ana.id.to_s ], reveal["state"]["board"][0]["found_by"]
  end

  test "a second TV connection doesn't start a second loop, and Play Again stops the old one" do
    fast do
      subscribe(room_code: @room.code, player_id: "")
      perform :start_game_loop
      wait_until { state["phase"] == "question" }
      old_loop = state["loop_id"]

      perform :start_game_loop
      assert_equal old_loop, state["loop_id"]

      perform :restart_game
      assert_nil state["loop_id"]
      assert_equal "waiting", state["phase"]
      sleep 0.2
      assert_equal "waiting", state["phase"]
    end
  end

  test "the phone hears its guess was sent, not whether it's on the board; every screen hears it guessed" do
    svc.start_round!(1)
    subscribe(room_code: @room.code, player_id: @ana.id.to_s)

    perform :guess, text: ""
    assert_empty messages

    perform :guess, text: svc.current_question["answers"][0][0]
    assert_equal [ { "action" => "guessed", "player_id" => @ana.id.to_s } ], messages
    assert_equal "guess_sent", transmissions.last["action"]
    assert_not transmissions.last.key?("rank")
  end

  test "only the host can start or restart" do
    subscribe(room_code: @room.code, player_id: @ana.id.to_s)
    perform :start_game_loop
    perform :restart_game
    assert_nil state["loop_id"]
    assert_empty messages
  end
end
