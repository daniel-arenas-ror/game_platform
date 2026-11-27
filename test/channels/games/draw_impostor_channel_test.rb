require "test_helper"

class Games::DrawImpostorChannelTest < ActionCable::Channel::TestCase
  DrawImpostor = GameServices::DrawImpostor

  setup do
    @game = Game.create!(name: "Draw Impostor #{SecureRandom.hex(3)}", code: "draw_impostor", description: "x")
    @room = Room.create!(game: @game, game_state: { "chances" => "2" })
    @players = %w[Ana Bob Cleo Dan].map { |name| @room.players.create!(nickname: name) }
    svc.setup_game!
    @impostor = @players.find { _1.id.to_s == state["impostor"] }
    @artists  = @players - [ @impostor ]
  end

  teardown do
    ::DrawImpostor::Drawing.where(room_id: @room.id).delete_all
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

  def fast(vote: 0.1, draw: 1, &)
    with_constants(GameServices::Base, GET_READY_SECONDS: 0.05) do
      with_constants(Games::DrawImpostorChannel, GALLERY_EACH: 0.05, DISCUSSION_DURATION: 0.05, VOTE_DURATION: vote,
                     VERDICT_DURATION: 0.05, GRACE_PERIOD: 0, EARLY_END_DELAY: 0, POLL_INTERVAL: 0.02) do
        @room.atomic_set("game_state.draw_time" => draw)
        yield
      end
    end
  end

  def svc = DrawImpostor.new(Room.find(@room.id))
  def state = @room.reload.game_state
  def stream(suffix = "") = "draw_impostor_room_#{@room.code}#{suffix}"
  def messages(suffix = "") = broadcasts(stream(suffix)).map { JSON.parse(_1) }
  def phone(player) = subscribe(room_code: @room.code, player_id: player.id.to_s)
  def sent(action) = transmissions.select { _1["action"] == action }

  def wait_until(seconds = 10)
    Timeout.timeout(seconds) { sleep 0.02 until yield }
  end

  test "each phone gets its own view on its own stream" do
    svc.start_round!
    phone(@impostor)
    assert_has_stream stream("_player_#{@impostor.id}")
    refute_includes transmissions.to_json, state["sentence"]
    unsubscribe

    phone(@artists.first)
    assert_equal state["sentence"], transmissions.last.dig("state", "my_sentence")
  end

  test "strokes are saved and shown to nobody" do
    svc.start_round!
    phone(@artists.first)
    perform :stroke_end, id: 1, points: [ [ 0.1, 0.2 ] ], color: GameServices::DoodleDash::PALETTE.first, size: GameServices::DoodleDash::BRUSH_SIZES.first
    perform :stroke_end, id: 2, points: "junk", color: "red", size: 1
    assert_equal [ 1 ], svc.player_state(@artists.first.id)["my_strokes"].map { _1["id"] }
    assert_empty messages + messages("_host")
  end

  test "the peek reaches only the impostor's phone" do
    svc.start_round!
    target = @artists.first
    phone(@impostor)
    perform :peek, target_id: target.id.to_s
    assert_equal 1, sent("peek_blank").size

    svc.save_stroke!(target.id, { "id" => 1, "color" => "#111", "size" => 6, "points" => [ [ 0, 0 ] ] })
    perform :peek, target_id: target.id.to_s
    perform :peek, target_id: target.id.to_s
    assert_equal 1, sent("peek").size
    assert_equal 4, sent("peek").first["seconds"]
    assert_empty messages + messages("_host")
  end

  test "done and voted tell everyone who, never for whom" do
    svc.start_round!
    phone(@artists.first)
    perform :done
    svc.start_vote!(30)
    perform :vote, target_id: @impostor.id.to_s
    assert_equal [ [ @artists.first.id.to_s ] ] * 2, messages.map { _1["ids"] }
    refute_includes messages.to_json, @impostor.id.to_s
    assert_equal @impostor.id.to_s, sent("voted").first["target_id"]
  end

  test "the impostor's fake Done ticks them for everyone; only their phone hears it was fake" do
    svc.start_round!
    phone(@impostor)
    perform :done
    assert_equal 1, sent("fake_done_ok").size
    assert_empty sent("done_ok")
    assert_equal [ [ @impostor.id.to_s ] ], messages.map { _1["ids"] }
    refute_includes messages.to_json, "fake"
    perform :done
    assert_equal 1, sent("done_ok").size
  end

  test "host actions are refused to a phone" do
    svc.start_round!
    svc.start_discussion!(30)
    phone(@artists.first)
    perform :skip
    perform :restart_game
    perform :start_game_loop
    refute svc.skipped?
    assert_nil state["loop_id"]
  end

  test "nobody votes: the rounds use up the chances and the impostor wins" do
    fast do
      subscribe(room_code: @room.code)
      perform :start_game_loop
      wait_until { @room.reload.status == "finished" && messages("_host").last.dig("state", "phase") == "game_over" }
    end

    phases = messages("_host").filter_map { _1.dig("state", "phase") }.chunk_while { _1 == _2 }.map(&:first)
    round  = %w[drawing gallery discussion vote verdict]
    assert_equal [ "get_ready", *round, *round, "game_over" ], phases
    assert_equal "impostor", messages("_host").last.dig("state", "winner")
    assert_equal 8, messages.count { _1["action"] == "drawing" }
    letters = messages("_player_#{@impostor.id}").select { _1["action"] == "letters" }
    assert_operator letters.size, :>, 2
    assert letters.all? { _1["sentence"].include?("_") }
    @artists.each { |a| assert_empty messages("_player_#{a.id}").select { _1["action"] == "letters" } }
  end

  test "the impostor caught in the first vote ends the game" do
    fast(vote: 5) do
      subscribe(room_code: @room.code)
      perform :start_game_loop
      wait_until { state["phase"] == "vote" }
      @players.each { |p| svc.vote!(p.id, (p == @impostor ? @artists.first : @impostor).id) }
      wait_until { @room.reload.status == "finished" }
    end
    assert_equal [ "players", 1 ], state.values_at("winner", "round")
  end

  test "the impostor leaving mid-drawing ends the game at once" do
    fast(draw: 30) do
      subscribe(room_code: @room.code)
      perform :start_game_loop
      wait_until { state["phase"] == "drawing" }
      PlayerRemover.new(@impostor).remove!
      wait_until(3) { @room.reload.status == "finished" }
    end
    assert_equal "impostor_left", state["win_reason"]
  end

  test "play again stops the old loop and starts over" do
    fast(draw: 30) do
      subscribe(room_code: @room.code)
      perform :start_game_loop
      wait_until { state["phase"] == "drawing" }
      perform :restart_game
      sleep 0.2
    end
    assert_equal [ "waiting", 0, nil ], state.values_at("phase", "round", "loop_id")
    assert_equal "game_restarted", messages.last["action"]
  end

  test "the impostor leaving as a phase starts doesn't wait it out" do
    fast(draw: 30) do
      subscribe(room_code: @room.code)
      service = DrawImpostor.instance_method(:start_round!)
      impostor = @impostor
      DrawImpostor.define_method(:start_round!) { service.bind_call(self).tap { PlayerRemover.new(impostor).remove! } }
      perform :start_game_loop
      wait_until(5) { @room.reload.status == "finished" }
    ensure
      DrawImpostor.define_method(:start_round!, service)
    end
    assert_equal "impostor_left", state["win_reason"]
  end
end
