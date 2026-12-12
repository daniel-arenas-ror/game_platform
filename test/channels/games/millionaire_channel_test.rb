require "test_helper"

class Games::MillionaireChannelTest < ActionCable::Channel::TestCase
  setup do
    @question = HowWantBeBillionare::Question.create!(text: "Q #{SecureRandom.hex(3)}?", points: 100, topic: "T",
                                                      answers: [ { text: "A", correct: true }, { text: "B", correct: false } ])
    @game = Game.create!(name: "Billionaire", code: "how_want_be_billionare", description: "x")
    @room = Room.create!(game: @game, game_state: { "total_rounds" => 1, "time_per_round" => 1, "advance" => "manual" })
    @room.players.create!(nickname: "Ana")
    GameServices::HowWantBeBillionare.new(@room).setup_game!
    # setup_game! samples any question, maybe another parallel test's that gets deleted mid-game: use ours.
    @room.atomic_set("game_state.question_id" => @question.id, "game_state.question" => @question.text,
                     "game_state.answers" => @question.answers)
  end

  teardown do
    Player.where(room_id: @room.id).delete_all
    [ @room, @game, @question ].each(&:delete)
  end

  def stream = "millionaire_room_#{@room.code}"
  def actions = broadcasts(stream).map { |b| JSON.parse(b) }

  test "in manual mode the game waits for the host's Next" do
    subscribe(room_code: @room.code, player_id: "")
    perform :start_game_loop

    Timeout.timeout(5) { sleep 0.05 until actions.any? { |a| a["action"] == "reveal_answer" } }
    reveal = actions.find { |a| a["action"] == "reveal_answer" }
    assert_equal "manual", reveal["advance"]
    assert reveal["last"]

    sleep 1.5
    assert_not(actions.any? { |a| a["action"] == "show_leaderboard" }, "must not move on by itself")

    perform :next_question
    Timeout.timeout(5) { sleep 0.05 until actions.any? { |a| a["action"] == "show_leaderboard" } }
  end

  test "in auto mode the reveal says when the next question comes" do
    @room.atomic_set("game_state.advance" => "auto")
    subscribe(room_code: @room.code, player_id: "")
    perform :start_game_loop

    Timeout.timeout(5) { sleep 0.05 until actions.any? { |a| a["action"] == "reveal_answer" } }
    reveal = actions.find { |a| a["action"] == "reveal_answer" }
    assert_equal [ "auto", Games::MillionaireChannel::REVEAL_DURATION ], reveal.values_at("advance", "next_in")
    unsubscribe # ends the loop instead of waiting the 5 seconds
  end

  test "the reveal comes as soon as every connected player has answered, with speed and streaks" do
    @room.atomic_set("game_state.time_per_round" => 30)
    ana = @room.players.first
    ana.set(connected: true)
    subscribe(room_code: @room.code, player_id: "")
    perform :start_game_loop
    Timeout.timeout(5) { sleep 0.05 until actions.any? { |a| a["action"] == "send_question" } }
    question = actions.find { |a| a["action"] == "send_question" }
    assert question["final"], "the only question is the final one"

    @room.reload
    GameServices::HowWantBeBillionare.new(@room).add_answer(ana.id, 0)
    reveal = Timeout.timeout(5) { sleep 0.05 until (r = actions.find { |a| a["action"] == "reveal_answer" }); r }

    assert_equal 1, reveal["streaks"][ana.id.to_s]
    assert reveal["round_details"][ana.id.to_s]["seconds"]
    assert_operator reveal["round_scores"][ana.id.to_s], :>, 100, "final question counts double"
    unsubscribe
  end

  test "before the final question everyone bets; once all bets are in the question comes" do
    @room.atomic_set("game_state.total_rounds" => 2)
    ana = @room.players.first
    ana.set(connected: true)
    subscribe(room_code: @room.code, player_id: "")
    perform :start_game_loop

    Timeout.timeout(5) { sleep 0.05 until actions.any? { |a| a["action"] == "reveal_answer" } }
    @room.atomic_set("game_state.user_points.#{ana.id}" => 300)
    perform :next_question
    bets = Timeout.timeout(5) { sleep 0.05 until (b = actions.find { |a| a["action"] == "place_bets" }); b }
    assert_equal GameServices::HowWantBeBillionare::BET_FRACTIONS, bets["fractions"]

    GameServices::HowWantBeBillionare.new(@room.reload).place_bet!(ana.id, 0.5)
    Timeout.timeout(3) { sleep 0.05 until actions.count { |a| a["action"] == "send_question" } == 2 }
    assert actions.select { |a| a["action"] == "send_question" }.last["final"]
    unsubscribe
  end

  test "players can't skip the question" do
    subscribe(room_code: @room.code, player_id: @room.players.first.id.to_s)
    assert_nothing_raised { perform :next_question }
  end

  test "a phone that connects after the question went out still gets it, with the time left" do
    ana = @room.players.first
    @room.update!(status: "playing")
    @room.atomic_set("game_state.screen" => { "action" => "send_question", "round" => 1, "total" => 1, "text" => @question.text,
                                              "options" => @question.answers.as_json, "duration" => 10,
                                              "ends_at" => Time.current.to_f + 7.5 })

    subscribe(room_code: @room.code, player_id: ana.id.to_s)
    question = transmissions.find { |m| m["action"] == "send_question" }
    assert_equal [ @question.text, 7, nil ], question.values_at("text", "duration", "my_choice")
  end

  test "a phone that reconnects after answering sees its answer locked" do
    ana = @room.players.first
    @room.update!(status: "playing")
    @room.atomic_set("game_state.answers_history" => { @question.id.to_s => { ana.id.to_s => 1 } },
                     "game_state.screen" => { "action" => "send_question", "ends_at" => Time.current.to_f + 5 })

    subscribe(room_code: @room.code, player_id: ana.id.to_s)
    assert_equal 1, transmissions.find { |m| m["action"] == "send_question" }["my_choice"]
  end

  test "a question whose time is up isn't sent again, but the reveal is" do
    ana = @room.players.first
    @room.update!(status: "playing")
    @room.atomic_set("game_state.screen" => { "action" => "send_question", "ends_at" => Time.current.to_f - 1 })
    subscribe(room_code: @room.code, player_id: ana.id.to_s)
    assert_empty transmissions
    unsubscribe

    @room.atomic_set("game_state.screen" => { "action" => "reveal_answer", "advance" => "manual", "ends_at" => nil })
    subscribe(room_code: @room.code, player_id: ana.id.to_s)
    assert_equal "reveal_answer", transmissions.last["action"]
  end

  test "the game loop saves each screen for late phones" do
    subscribe(room_code: @room.code, player_id: "")
    perform :start_game_loop

    Timeout.timeout(5) { sleep 0.05 until actions.any? { |a| a["action"] == "send_question" } }
    Timeout.timeout(5) { sleep 0.05 until @room.reload.game_state.dig("screen", "action") }
    assert_includes %w[send_question reveal_answer], @room.game_state["screen"]["action"]
    unsubscribe
  end

  test "50:50 and spy show on the TV; only the spy's phone sees the answer" do
    ana  = @room.players.first
    beto = @room.players.create!(nickname: "Beto", connected: true)
    @room.update!(status: "playing")
    @room.atomic_set("game_state.screen" => { "action" => "send_question", "ends_at" => Time.current.to_f + 20 })
    GameServices::HowWantBeBillionare.new(@room).add_answer(beto.id, 1)

    subscribe(room_code: @room.code, player_id: ana.id.to_s)
    perform :spy_list
    assert_equal [ [ "Beto", true ] ], transmissions.last["players"].map { _1.values_at("name", "answered") }

    perform :use_spy, target_id: beto.id.to_s
    assert_equal [ "spy_result", 1, "Beto" ], transmissions.last.values_at("action", "choice", "name")
    help = actions.find { |a| a["action"] == "help_used" }
    assert_equal [ "spy", "Ana", "Beto" ], help.values_at("kind", "name", "target_name")
    assert_not help.key?("choice"), "the TV never learns the answer"

    perform :use_fifty
    assert(actions.any? { |a| a["action"] == "help_used" && a["kind"] == "fifty" })
  ensure
    beto&.delete
  end
end
