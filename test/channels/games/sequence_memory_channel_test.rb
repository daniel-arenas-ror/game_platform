require "test_helper"

class Games::SequenceMemoryChannelTest < ActionCable::Channel::TestCase
  Channel = Games::SequenceMemoryChannel

  setup do
    @game = Game.create!(name: "Sequence Memory", code: "sequence_memory", description: "Repeat it")
    @room = Room.create!(game: @game, game_state: { "total_rounds" => "2" })
    @ana  = @room.players.create!(nickname: "Ana")
    GameServices::SequenceMemory.new(@room).setup_game!
  end

  teardown do
    @room.atomic_set("game_state.loop_id" => nil) # stops a loop still running
    Player.where(room_id: @room.id).delete_all
    Event.where(room_id: @room.id).delete_all
    @room.delete
    @game.delete
  end

  # Shrinks the game's timers for one test.
  def fast
    old = [ GameServices::Base::GET_READY_SECONDS, Channel::REVEAL_DURATION, Channel::GRACE_PERIOD, Channel::POLL_INTERVAL ]
    silence_warnings do
      GameServices::Base.const_set(:GET_READY_SECONDS, 0.05)
      Channel.const_set(:REVEAL_DURATION, 0.05)
      Channel.const_set(:GRACE_PERIOD, 0)
      Channel.const_set(:POLL_INTERVAL, 0.02)
    end
    yield
  ensure
    silence_warnings do
      GameServices::Base.const_set(:GET_READY_SECONDS, old[0])
      Channel.const_set(:REVEAL_DURATION, old[1])
      Channel.const_set(:GRACE_PERIOD, old[2])
      Channel.const_set(:POLL_INTERVAL, old[3])
    end
  end

  def stream = "sequence_memory_room_#{@room.code}"
  def messages = broadcasts(stream).map { JSON.parse(_1) }
  def actions = messages.map { _1["action"] }
  def state = @room.reload.game_state

  def wait_until(seconds = 5)
    Timeout.timeout(seconds) { sleep 0.02 until yield }
  end

  test "the game opens with the get-ready countdown before the first sequence" do
    fast do
      subscribe(room_code: @room.code, player_id: "")
      perform :start_game_loop
      wait_until { actions.include?("show_sequence") }
    end

    assert_equal %w[get_ready show_sequence], actions.first(2)
    assert state["ready_ends_at"]
  end

  test "a TV that reloads mid-game doesn't start a second game" do
    fast do
      subscribe(room_code: @room.code, player_id: "")
      perform :start_game_loop
      wait_until { state["status"] == "watching" }
      loop_id = state["loop_id"]

      perform :start_game_loop # the reloaded TV
      sleep 0.2
      assert_equal loop_id, state["loop_id"]
      assert_equal 1, actions.count("get_ready")
      assert_equal 1, actions.count("show_sequence")
    end
  end

  test "Play Again stops the old loop" do
    fast do
      subscribe(room_code: @room.code, player_id: "")
      perform :start_game_loop
      wait_until { state["status"] == "watching" }

      perform :restart_game
      assert_nil state["loop_id"]
      sleep 0.3
      assert_equal "waiting", state["status"]
      assert_equal 0, state["round"]
    end
  end

  test "a loop taking over from a dead one replays the round with the same sequence" do
    @room.atomic_set("game_state.round" => 1, "game_state.sequence" => [ 3 ], "game_state.status" => "input",
                     "game_state.loop_id" => "dead", "game_state.loop_beat" => Time.now.to_f - 60)
    fast do
      subscribe(room_code: @room.code, player_id: "")
      perform :start_game_loop
      wait_until { actions.include?("show_sequence") }
    end

    assert_not_includes actions, "get_ready"
    first = messages.find { _1["action"] == "show_sequence" }
    assert_equal [ 1, [ 3 ] ], [ first["round"], first["sequence"] ]
  end

  test "the reveal adds the first and streak bonuses to the round's points" do
    @bea = @room.players.create!(nickname: "Bea")
    @room.atomic_set("game_state.scores" => { @ana.id.to_s => 0, @bea.id.to_s => 0 },
                     "game_state.streaks" => { @ana.id.to_s => 1 })
    fast do
      subscribe(room_code: @room.code, player_id: "")
      perform :start_game_loop
      wait_until { state["status"] == "input" }
      sequence = state["sequence"]

      [ @bea, @ana ].each do |player|
        stub_connection
        subscribe(room_code: @room.code, player_id: player.id.to_s)
        perform :submit_sequence, sequence: sequence
      end
      wait_until(8) { actions.include?("reveal") }
    end

    reveal = messages.find { _1["action"] == "reveal" }
    assert_equal({ @bea.id.to_s => { "first" => 5 }, @ana.id.to_s => { "streak" => 10 } }, reveal["bonuses"])
    assert_equal({ @ana.id.to_s => 20, @bea.id.to_s => 15 }, reveal["round_scores"])
    assert_equal 2, reveal["streaks"][@ana.id.to_s]
  end

  test "only the host can start or restart" do
    subscribe(room_code: @room.code, player_id: @ana.id.to_s)
    perform :start_game_loop
    perform :restart_game
    assert_nil state["loop_id"]
    assert_empty messages
  end
end
