require "test_helper"

class HowWantBeBillionareTest < ActiveSupport::TestCase
  setup do
    @questions = 3.times.map do |i|
      HowWantBeBillionare::Question.create!(text: "Q#{i}?", points: 100, topic: "T",
                                             answers: [ { text: "A", correct: true }, { text: "B", correct: false } ])
    end
    @game = Game.create!(name: "Billionaire", code: "how_want_be_billionare", description: "x")
    @room = Room.create!(game: @game, game_state: { "total_rounds" => 10, "time_per_round" => 20 })
    @ana  = @room.players.create!(nickname: "Ana")
  end

  teardown do
    Player.where(room_id: @room.id).delete_all
    [ @room, @game, *@questions ].each(&:delete)
  end

  test "play again resets points, keeps settings and skips questions already asked" do
    svc = GameServices::HowWantBeBillionare.new(@room)
    assert svc.setup_game!
    first_id = @room.reload.game_state["question_id"].to_s
    @room.atomic_set("game_state.user_points.#{@ana.id}" => 700)

    assert GameServices::HowWantBeBillionare.new(@room.reload).setup_game!(keep_asked_questions: true)

    state = @room.reload.game_state
    assert_equal 0, state["user_points"][@ana.id.to_s]
    assert_equal [ 10, 20 ], state.values_at("total_rounds", "time_per_round")
    assert_not_equal first_id, state["question_id"].to_s
    assert_includes state["asked_question_ids"], first_id
  end

  # Ana answers right on every question; question_id is fixed so other tests' questions don't matter.
  def answer_round(svc, round, seconds:, right: true)
    q = @questions.first
    @room.atomic_set("game_state.question_id" => q.id, "game_state.question_points" => 100,
                     "game_state.question_duration" => 20,
                     "game_state.answers_history.#{q.id}" => { @ana.id.to_s => right ? 0 : 1 },
                     "game_state.answer_seconds.#{q.id}"  => { @ana.id.to_s => seconds })
    svc.score_round!(round)
  end

  test "faster right answers earn more, down to half at the buzzer" do
    svc = GameServices::HowWantBeBillionare.new(@room)
    svc.setup_game!

    assert_equal 100, answer_round(svc, 0, seconds: 0)[:round_scores][@ana.id.to_s]
    @room.atomic_set("game_state.streaks" => {})
    assert_equal 80, answer_round(svc, 1, seconds: 8)[:round_scores][@ana.id.to_s]
    @room.atomic_set("game_state.streaks" => {})
    assert_equal 50, answer_round(svc, 2, seconds: 20)[:round_scores][@ana.id.to_s]
  end

  test "3 right in a row pays ×1.5, 5 in a row ×2, and a miss starts over" do
    svc = GameServices::HowWantBeBillionare.new(@room)
    svc.setup_game!

    scores = 5.times.map { |round| answer_round(svc, round, seconds: 0)[:round_scores][@ana.id.to_s] }
    assert_equal [ 100, 100, 150, 150, 200 ], scores

    result = answer_round(svc, 5, seconds: 0, right: false)
    assert_equal 0, result[:streaks][@ana.id.to_s]
    assert_nil result[:round_scores][@ana.id.to_s]
    assert_equal 100, answer_round(svc, 6, seconds: 0)[:round_scores][@ana.id.to_s]
  end

  test "the final question counts double" do
    svc = GameServices::HowWantBeBillionare.new(@room)
    svc.setup_game!
    assert svc.final_round?(9)
    assert_equal 200, answer_round(svc, 9, seconds: 0)[:round_scores][@ana.id.to_s]
  end

  test "questions climb the points ladder" do
    svc = GameServices::HowWantBeBillionare.new(@room)
    assert_equal [ 100, 200, 300, 400, 500, 600, 700, 800, 900, 1000 ],
                 10.times.map { |round| svc.send(:ladder_points, round) }
  end

  test "an answer remembers how long it took" do
    svc = GameServices::HowWantBeBillionare.new(@room)
    svc.setup_game!
    svc.start_question!(20)
    @room.atomic_set("game_state.question_started_at" => Time.current.to_f - 3)
    svc.add_answer(@ana.id, 0)

    seconds = @room.reload.game_state.dig("answer_seconds", @room.game_state["question_id"].to_s, @ana.id.to_s)
    assert_in_delta 3, seconds, 0.5
  end

  test "the round can end early once every connected player answered" do
    svc = GameServices::HowWantBeBillionare.new(@room)
    svc.setup_game!
    @ana.set(connected: true)
    assert_not svc.everyone_answered?

    svc.add_answer(@ana.id, 0)
    assert svc.everyone_answered?
  end

  test "the reveal counts the picks, keeps the old totals and names a new leader" do
    beto = @room.players.create!(nickname: "Beto")
    svc  = GameServices::HowWantBeBillionare.new(@room)
    svc.setup_game!
    @room.atomic_set("game_state.user_points" => { @ana.id.to_s => 0, beto.id.to_s => 50 })
    q = @questions.first
    @room.atomic_set("game_state.question_id" => q.id, "game_state.question_points" => 100,
                     "game_state.question_duration" => 20,
                     "game_state.answers_history.#{q.id}" => { @ana.id.to_s => 0, beto.id.to_s => 1 },
                     "game_state.answer_seconds.#{q.id}"  => { @ana.id.to_s => 0 })

    result = svc.score_round!(0)
    assert_equal [ 1, 1 ], result[:answer_counts]
    assert_equal 50, result[:previous_points][beto.id.to_s]
    assert_equal @ana.id.to_s, result[:new_leader]
  ensure
    beto&.delete
  end

  test "no new leader when the leader stays or it's a tie" do
    svc = GameServices::HowWantBeBillionare.new(@room)
    assert_nil svc.send(:new_leader, { "a" => 100, "b" => 0 }, { "a" => 200, "b" => 100 })
    assert_nil svc.send(:new_leader, { "a" => 100, "b" => 0 }, { "a" => 100, "b" => 100 })
    assert_nil svc.send(:new_leader, { "a" => 0 }, { "a" => 0 })
  end

  test "a bet on the final question is won on a right answer and lost on a wrong one" do
    beto = @room.players.create!(nickname: "Beto")
    svc  = GameServices::HowWantBeBillionare.new(@room)
    svc.setup_game!
    @room.atomic_set("game_state.user_points" => { @ana.id.to_s => 400, beto.id.to_s => 400 })

    assert_equal 200, svc.place_bet!(@ana.id, 0.5)
    assert_equal 400, svc.place_bet!(beto.id, 1)
    assert_nil svc.place_bet!(@ana.id, 1), "one bet each"
    assert_nil svc.place_bet!(beto.id, 0.3), "only the offered shares"

    q = @questions.first
    @room.atomic_set("game_state.question_id" => q.id, "game_state.question_points" => 100,
                     "game_state.question_duration" => 20,
                     "game_state.answers_history.#{q.id}" => { @ana.id.to_s => 0, beto.id.to_s => 1 },
                     "game_state.answer_seconds.#{q.id}"  => { @ana.id.to_s => 0 })
    result = svc.score_round!(9) # final: 100 × 2 + the bet

    assert_equal 400 + 200 + 200, result[:user_points][@ana.id.to_s]
    assert_equal 200, result[:round_details][@ana.id.to_s]["bet"]
    assert_equal 0, result[:user_points][beto.id.to_s]
    assert_equal(-400, result[:round_details][beto.id.to_s]["bet"])
  ensure
    beto&.delete
  end

  test "everyone with points has bet" do
    svc = GameServices::HowWantBeBillionare.new(@room)
    svc.setup_game!
    @ana.set(connected: true)
    assert svc.everyone_bet?, "no points, nothing to wait for"

    @room.atomic_set("game_state.user_points.#{@ana.id}" => 300)
    assert_not svc.everyone_bet?
    svc.place_bet!(@ana.id, 0)
    assert svc.everyone_bet?
  end

  test "50:50 takes away up to two wrong answers, once per game, before answering" do
    svc = GameServices::HowWantBeBillionare.new(@room)
    svc.setup_game!
    @room.atomic_set("game_state.answers" => [ { "text" => "A", "correct" => true }, { "text" => "B", "correct" => false },
                                              { "text" => "C", "correct" => false }, { "text" => "D", "correct" => false } ])

    removed = svc.use_fifty!(@ana.id)
    assert_equal 2, removed.size
    assert_not_includes removed, 0
    assert_equal removed, svc.fifty_removed(@ana.id)
    assert_nil svc.use_fifty!(@ana.id), "only once"

    beto = @room.players.create!(nickname: "Beto")
    @room.atomic_set("game_state.answers" => [ { "text" => "A", "correct" => true }, { "text" => "B", "correct" => true },
                                              { "text" => "C", "correct" => false }, { "text" => "D", "correct" => false } ])
    assert_equal 1, svc.use_fifty!(beto.id).size, "one wrong answer always stays"
  ensure
    beto&.delete
  end

  test "awards: fastest answer, longest streak and the biggest comeback" do
    svc = GameServices::HowWantBeBillionare.new(@room)
    svc.setup_game!
    @room.atomic_set("game_state.fastest" => { "a" => 2.5, "b" => 0.9 },
                     "game_state.best_streaks" => { "a" => 5, "b" => 2 },
                     "game_state.worst_ranks" => { "a" => 1, "b" => 2, "c" => 4 },
                     "game_state.user_points" => { "a" => 500, "b" => 300, "c" => 400 })

    awards = svc.awards.index_by { _1["key"] }
    assert_equal [ "b", 0.9 ], awards["fastest"].values_at("player_id", "seconds")
    assert_equal [ "a", 5 ], awards["streak"].values_at("player_id", "count")
    assert_equal [ "c", 4, 2 ], awards["comeback"].values_at("player_id", "from", "to")
  end

  test "spy: once per game, before answering, only on a player who already answered" do
    beto = @room.players.create!(nickname: "Beto", connected: true)
    svc  = GameServices::HowWantBeBillionare.new(@room)
    svc.setup_game!

    assert_equal [ [ "Beto", false ] ], svc.spy_targets(@ana.id).map { _1.values_at("name", "answered") }
    assert_equal :not_yet, svc.use_spy!(@ana.id, beto.id), "nothing to see yet, and it isn't spent"
    assert_nil svc.use_spy!(@ana.id, @ana.id), "not on yourself"

    svc.add_answer(beto.id, 1)
    assert_equal 1, svc.use_spy!(@ana.id, beto.id)
    assert_equal [ beto.id.to_s, 1 ], svc.spy_result(@ana.id).values_at("target", "choice")
    assert_nil svc.use_spy!(@ana.id, beto.id), "only once"

    svc.add_answer(@ana.id, 0)
    assert_nil svc.use_spy!(beto.id, @ana.id), "not after answering"
  ensure
    beto&.delete
  end

  test "the reveal's callouts: nobody got it, a quick wrong answer, the last one in, and who used a help" do
    beto = @room.players.create!(nickname: "Beto")
    svc  = GameServices::HowWantBeBillionare.new(@room)
    svc.setup_game!
    q = @questions.first
    @room.atomic_set("game_state.question_id" => q.id, "game_state.question_duration" => 20,
                     "game_state.answers_history.#{q.id}" => { @ana.id.to_s => 1, beto.id.to_s => 1 },
                     "game_state.answer_seconds.#{q.id}"  => { @ana.id.to_s => 0.4, beto.id.to_s => 19 },
                     "game_state.fifty.#{beto.id}" => { "question_id" => q.id.to_s, "removed" => [] })

    result   = svc.score_round!(0)
    callouts = result[:callouts].index_by { _1["key"] }
    assert callouts["nobody"]
    assert_equal [ @ana.id.to_s, 0.4 ], callouts["fast_wrong"].values_at("player_id", "seconds")
    assert_equal [ beto.id.to_s, false ], callouts["slowest"].values_at("player_id", "correct")
    assert_equal({ beto.id.to_s => [ "fifty" ] }, result[:round_helps])

    @room.atomic_set("game_state.answers_history.#{q.id}" => { @ana.id.to_s => 0, beto.id.to_s => 0 },
                     "game_state.answer_seconds.#{q.id}"  => { @ana.id.to_s => 8, beto.id.to_s => 9 })
    assert_equal [ "everyone" ], svc.score_round!(0)[:callouts].map { _1["key"] }
  ensure
    beto&.delete
  end

  test "funny awards: confidently wrong, slowest finger, lucky guesser, no help needed" do
    svc = GameServices::HowWantBeBillionare.new(@room)
    svc.setup_game!
    @room.atomic_set("game_state.fastest_wrong" => { "a" => 1.2, "b" => 0.3 },
                     "game_state.answer_times" => { "a" => { "sum" => 30, "count" => 3 }, "b" => { "sum" => 12, "count" => 3 },
                                                    "c" => { "sum" => 19, "count" => 1 } },
                     "game_state.last_second" => { "a" => 2 },
                     "game_state.fifty" => { "a" => { "question_id" => "x", "removed" => [] } },
                     "game_state.user_points" => { "a" => 900, "b" => 300, "c" => 400 })

    awards = svc.awards.index_by { _1["key"] }
    assert_equal [ "b", 0.3 ], awards["confident_wrong"].values_at("player_id", "seconds")
    assert_equal [ "a", 10.0 ], awards["slowest"].values_at("player_id", "seconds"), "c answered too few"
    assert_equal [ "a", 2 ], awards["lucky"].values_at("player_id", "count")
    assert_equal "c", awards["no_help"]["player_id"], "a used a help; c beats b"
  end

  test "the round's answers feed the funny awards" do
    svc = GameServices::HowWantBeBillionare.new(@room)
    svc.setup_game!
    q = @questions.first
    @room.atomic_set("game_state.question_id" => q.id, "game_state.question_duration" => 20,
                     "game_state.answers_history.#{q.id}" => { @ana.id.to_s => 0 },
                     "game_state.answer_seconds.#{q.id}"  => { @ana.id.to_s => 18 })
    svc.score_round!(0)

    state = @room.reload.game_state
    assert_equal 1, state.dig("last_second", @ana.id.to_s)
    assert_equal({ "sum" => 18.0, "count" => 1 }, state.dig("answer_times", @ana.id.to_s))
  end

  test "a picked pack only asks its questions" do
    xmas = HowWantBeBillionare::Question.create!(text: "Xmas #{SecureRandom.hex(3)}?", points: 100, topic: "T", pack: "christmas",
                                                 answers: [ { text: "A", correct: true }, { text: "B", correct: false } ])
    @room.atomic_set("game_state.pack" => "christmas")
    GameServices::HowWantBeBillionare.new(@room).setup_game!
    pack = HowWantBeBillionare::Question.find(@room.reload.game_state["question_id"]).pack
    assert_equal "christmas", pack
  ensure
    xmas&.delete
  end
end
