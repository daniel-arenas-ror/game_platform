require "test_helper"

class Games::CountUpChannelTest < ActionCable::Channel::TestCase
  CountUp = GameServices::CountUp

  setup do
    @game = Game.create!(name: "Count Up #{SecureRandom.hex(3)}", code: "count_up", description: "x")
    @room = Room.create!(game: @game, game_state: { "grid_size" => "3", "total_rounds" => "3" })
    @ana  = @room.players.create!(nickname: "Ana")
    CountUp.new(@room).setup_game!
  end

  teardown do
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

  def fast(round_seconds: 5, &)
    with_constants(GameServices::Base, GET_READY_SECONDS: 0.05) do
      with_constants(CountUp, ROUND_SECONDS: { 3 => round_seconds, 4 => round_seconds, 5 => round_seconds }) do
        with_constants(Games::CountUpChannel, RESULTS_DURATION: 0.05, GRACE_PERIOD: 0, EARLY_END_DELAY: 0, POLL_INTERVAL: 0.02, &)
      end
    end
  end

  def room_stream = "count_up_room_#{@room.code}"
  def messages = broadcasts(room_stream).map { JSON.parse(_1) }
  def phases = messages.filter_map { _1.dig("state", "phase") }.chunk_while { _1 == _2 }.map(&:first)
  def state = @room.reload.game_state

  def wait_until(seconds = 8)
    Timeout.timeout(seconds) { sleep 0.02 until yield }
  end

  test "a phone joins the game and gets the state" do
    subscribe(room_code: @room.code, player_id: @ana.id.to_s)
    assert_has_stream room_stream
    assert_equal "state", transmissions.last["action"]
    assert_equal 0, transmissions.last.dig("state", "scores", @ana.id.to_s)
  end

  test "a phone that joins mid-game is announced to every screen, so the TV adds its lane" do
    CountUp.new(@room.reload).start_round!(1)
    cleo = @room.players.create!(nickname: "Cleo")
    subscribe(room_code: @room.code, player_id: cleo.id.to_s)

    announced = messages.last
    assert_equal "state", announced["action"]
    assert_equal 0, announced.dig("state", "progress", cleo.id.to_s)
    assert_equal "Cleo", announced.dig("nicknames", cleo.id.to_s)

    unsubscribe
    subscribe(room_code: @room.code, player_id: cleo.id.to_s)
    assert_equal 1, messages.count { _1["action"] == "state" }, "a phone that's back is only told itself"
    assert_equal "state", transmissions.last["action"]
  end

  test "a tap: the phone hears how it went, every screen hears a step forward" do
    CountUp.new(@room.reload).start_round!(1)
    subscribe(room_code: @room.code, player_id: @ana.id.to_s)

    perform :tap, number: 1
    assert_equal({ "action" => "tap_result", "result" => "right", "number" => 1, "found" => 1 }, transmissions.last)
    assert_equal({ "action" => "progress", "player_id" => @ana.id.to_s, "found" => 1 }, messages.last)

    perform :tap, number: 5
    assert_equal [ "wrong", CountUp::FREEZE_SECONDS ], transmissions.last.values_at("result", "frozen_seconds")
    assert_equal 1, messages.count { _1["action"] == "progress" }, "a wrong tap moves nobody"
  end

  test "finishing tells everyone the place and time" do
    CountUp.new(@room.reload).start_round!(1)
    subscribe(room_code: @room.code, player_id: @ana.id.to_s)
    (1..9).each { perform :tap, number: _1 }

    assert_equal "finished", transmissions.last["result"]
    assert_equal [ 9, 1 ], messages.last.values_at("found", "place")
    assert_kind_of Float, messages.last["time"]
  end

  test "the host can't tap; a phone can't run the game" do
    subscribe(room_code: @room.code, player_id: @ana.id.to_s)
    perform :start_game_loop
    assert_nil state["loop_id"]

    unsubscribe
    subscribe(room_code: @room.code, player_id: "")
    CountUp.new(@room.reload).start_round!(1)
    perform :tap, number: 1
    assert_equal 0, state["progress"].values.sum
  end

  test "a whole game: get ready, rounds that end when everyone has finished, results, game over" do
    fast(round_seconds: 30) do
      subscribe(room_code: @room.code, player_id: "")
      perform :start_game_loop

      3.times do |i|
        wait_until { state["phase"] == "playing" && state["round"] == i + 1 }
        (1..9).each { CountUp.new(@room.reload).tap!(@ana.id, _1) }
        wait_until { state["phase"] != "playing" }
      end
      wait_until { phases.last == "game_over" } # the room finishes a moment before the state goes out
    end

    assert_equal %w[get_ready playing results playing results playing results game_over], phases
    assert_equal 30, state["scores"][@ana.id.to_s]
    assert_equal({ "action" => "get_ready", "seconds" => 0.05 }, messages.find { _1["action"] == "get_ready" })
  end

  test "the time runs out on a round nobody finished" do
    @room.atomic_set("game_state.total_rounds" => 1)
    fast(round_seconds: 0.2) do
      subscribe(room_code: @room.code, player_id: "")
      perform :start_game_loop
      wait_until { @room.reload.status == "finished" }
    end
    assert_equal({ @ana.id.to_s => 0 }, state["round_scores"])
  end

  test "play again starts over and stops the old loop" do
    fast(round_seconds: 30) do
      subscribe(room_code: @room.code, player_id: "")
      perform :start_game_loop
      wait_until { state["phase"] == "playing" }

      perform :restart_game
      assert_equal "game_restarted", messages.last["action"]
      assert_equal [ "waiting", 0, nil ], state.values_at("phase", "round", "loop_id")
      sleep 0.2
      assert_equal "waiting", state["phase"], "the old loop doesn't carry on"
    end
  end
end
