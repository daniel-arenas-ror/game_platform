require "test_helper"

class CrowdSaysTest < ActiveSupport::TestCase
  CS = GameServices::CrowdSays

  setup do
    @game = Game.create!(name: "Crowd Says", code: "crowd_says", description: "Top answers")
    @room = Room.create!(game: @game, game_state: { "rounds" => "5", "answer_time" => "20" })
    @ana, @beto, @cata, @dani = %w[Ana Beto Cata Dani].map { |n| @room.players.create!(nickname: n) }
    CS.new(@room).setup_game!
  end

  teardown do
    # Only this test's records: tests run in parallel against one database.
    Player.where(room_id: @room.id).delete_all
    Event.where(room_id: @room.id).delete_all
    @room.delete
    @game.delete
  end

  # Each player's channel loads its own copy of the room.
  def svc = CS.new(Room.find(@room.id))
  def state = @room.reload.game_state
  def answers = svc.current_question["answers"]
  def answer(rank) = answers[rank].first
  def ids(*players) = players.map { _1.id.to_s }

  def teams_game(teams)
    @room.update!(status: "lobby", game_state: { "mode" => "teams" })
    CS.new(@room).setup_game!
    @room.atomic_set("game_state.teams" => teams.transform_keys { _1.id.to_s },
                     "game_state.team_scores" => teams.values.uniq.to_h { [ _1, 0 ] })
    svc.start_round!(1)
  end

  test "every question in every pack and language has 10 answers, and no form names two of them" do
    CS::QUESTIONS.each do |locale, packs|
      packs.each do |pack, questions|
        assert questions.any?, "#{locale} #{pack}"
        questions.each do |q|
          where = "#{locale} #{pack}: #{q["question"]}"
          assert q["question"].present?, where
          assert_equal CS::ANSWERS, q["answers"].size, where
          forms = q["answers"].map { |a| Array(a).map { WordMatch.bare(_1.to_s, locale) }.uniq }
          dupes = forms.flatten.tally.select { |_, n| n > 1 }.keys
          assert_empty dupes, "#{where}: the same form under two answers"
        end
      end
    end
  end

  test "setup: settings fall back to the defaults, questions are picked and hidden" do
    @room.update!(status: "lobby", game_state: { "rounds" => "99", "answer_time" => "7", "mode" => "x", "pack" => "nope" })
    CS.new(@room).setup_game!

    assert_equal [ 5, 30, "individual", "general" ], state.values_at("rounds", "answer_time", "mode", "pack")
    assert_equal 5, state["questions"].size
    assert_equal 5, state["questions"].map { _1["question"] }.uniq.size
    assert_equal({}, state["teams"])
    shown = svc.public_state
    assert_not shown.key?("questions")
    assert_not shown.key?("loop_id")
  end

  test "match: accents, case, articles, plurals, other forms and one typo; exact beats a typo" do
    list = [ %w[Burger hamburger], [ "Fries", "french fries" ], [ "Hot dog" ], %w[Pizza], %w[Pizzas2] ]
    assert_equal 0, CS.match("  The BURGERS! ", list, "en")
    assert_equal 0, CS.match("hamburguer", list, "en") # one typo on a long word
    assert_equal 1, CS.match("French fries", list, "en")
    assert_equal 2, CS.match("hotdog", list, "en")
    assert_equal 3, CS.match("pizza", list, "en")
    assert_nil CS.match("salad", list, "en")
    assert_nil CS.match("fris", list, "en") # short words need it exact
    assert_nil CS.match("", list, "en")
    assert_equal 0, CS.match("las hamburguesas", [ %w[Hamburguesa] ], "es")
    assert_equal 0, CS.match("sandia", [ %w[Sandía] ], "es")
    assert_equal 1, CS.match("basebal", [ %w[Basketball], %w[Baseball] ], "en"), "the closest answer, not the first"
    assert_equal 0, CS.match("basetball", [ %w[Basketball], %w[Baseball] ], "en"), "a tie goes to the more popular one"
  end

  test "points: 10 for #1 down to 1 for #10, 0 off the board" do
    assert_equal [ 10, 9, 1, 0 ], [ CS.points_for(0), CS.points_for(1), CS.points_for(9), CS.points_for(nil) ]
  end

  test "individual: one guess each while the question is up, scored at the reveal" do
    assert_not svc.guess!(@ana.id, answer(0)), "no guesses before the question"
    svc.start_round!(1)

    assert svc.guess!(@ana.id, answer(0))
    assert_not svc.guess!(@ana.id, answer(1)), "one guess only"
    assert_not svc.guess!(@beto.id, "   ")
    assert svc.guess!(@beto.id, answer(3))
    assert svc.guess!(@cata.id, "definitely not on the list")
    assert_not svc.all_guessed?
    assert svc.guess!(@dani.id, answer(0))
    assert svc.all_guessed?

    shown = svc.public_state
    assert_equal ids(@ana, @beto, @cata, @dani).sort, shown["guessed"].sort
    assert_not shown.key?("board"), "the answers stay hidden while guessing"
    assert_not shown.key?("guesses")

    assert svc.score_round!
    assert_not svc.score_round!, "only once"
    assert_not svc.guess!(@ana.id, answer(2)), "closed"

    assert_equal({ ids(@ana)[0] => 10, ids(@beto)[0] => 7, ids(@cata)[0] => 0, ids(@dani)[0] => 10 }, state["round_points"])
    assert_equal 10, state["scores"][@ana.id.to_s]

    board = svc.public_state["board"]
    assert_equal 10, board.size
    assert_equal [ answer(0), 10 ], board[0].values_at("answer", "points")
    assert_equal [ nil, 9 ], board[1].values_at("answer", "points"), "answers nobody found stay secret"
    assert_equal 8, board.count { _1["answer"].nil? }
    assert_equal ids(@ana, @dani).sort, board[0]["found_by"].sort
    assert_equal ids(@beto), board[3]["found_by"]
    assert_nil svc.public_state["guesses"][@cata.id.to_s]["rank"]
  end

  test "teams: members guess alone, each answer counts once per team, and every member gets the points" do
    teams_game(@ana => "red", @beto => "red", @cata => "blue", @dani => "blue")

    svc.guess!(@ana.id, answer(0))  # red: #1
    svc.guess!(@beto.id, answer(0)) # red: #1 again, counts once
    svc.guess!(@cata.id, answer(1)) # blue: #2
    svc.guess!(@dani.id, answer(4)) # blue: #5
    svc.score_round!

    assert_equal({ "red" => 10, "blue" => 15 }, state["team_scores"])
    assert_equal [ 10, 10, 15, 15 ], ids(@ana, @beto, @cata, @dani).map { state["scores"][_1] }
  end

  test "teams split evenly: 2 teams, 3 from 8 players, 4 from 12" do
    assert_equal 2, CS.split(%w[a b c d e f g]).values.uniq.size
    assert_equal 3, CS.split(%w[a b c d e f g h]).values.uniq.size
    assert_equal 4, CS.split((1..13).map(&:to_s)).values.uniq.size
    assert_equal [ 3, 3 ], CS.split(%w[a b c d e f]).values.tally.values
  end

  test "a late joiner plays at once; in teams they join the smallest team with its score" do
    eva = @room.players.create!(nickname: "Eva")
    svc.join!(eva.id)
    assert_equal 0, state["scores"][eva.id.to_s]

    teams_game(@ana => "red", @beto => "red", @cata => "blue")
    @room.atomic_set("game_state.team_scores" => { "red" => 20, "blue" => 12 })
    fede = @room.players.create!(nickname: "Fede")
    svc.join!(fede.id)
    assert_equal "blue", state["teams"][fede.id.to_s]
    assert_equal 12, state["scores"][fede.id.to_s]
  end

  test "game over ranks the players by points" do
    @room.atomic_set("game_state.scores" => ids(@ana, @beto, @cata, @dani).zip([ 5, 30, 10, 0 ]).to_h)
    svc.finish_game!

    assert_equal "finished", @room.reload.status
    assert_equal ids(@beto, @cata, @ana, @dani), svc.public_state["ranking"]
  end

  test "Spanish rooms get Spanish questions" do
    @room.update!(status: "lobby", locale: "es", game_state: {})
    CS.new(@room).setup_game!
    spanish = CS::QUESTIONS["es"]["general"].map { _1["question"] }
    assert(state["questions"].all? { spanish.include?(_1["question"]) })
  end
end
