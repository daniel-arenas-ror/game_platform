require "test_helper"

class DrawImpostorTest < ActiveSupport::TestCase
  DrawImpostor = GameServices::DrawImpostor

  setup do
    @game = Game.create!(name: "Draw Impostor #{SecureRandom.hex(3)}", code: "draw_impostor", description: "x")
    @room = Room.create!(game: @game, game_state: { "chances" => "2", "draw_time" => "120" })
    @players = %w[Ana Bob Cleo Dan].map { |name| @room.players.create!(nickname: name) }
    svc.setup_game!
    @impostor = @players.find { _1.id.to_s == state["impostor"] }
    @artists  = @players - [ @impostor ]
    svc.start_round!
  end

  teardown do
    ::DrawImpostor::Drawing.where(room_id: @room.id).delete_all
    Player.where(room_id: @room.id).delete_all
    Event.where(room_id: @room.id).delete_all
    @room.delete
    @game.delete
  end

  def svc = DrawImpostor.new(Room.find(@room.id))
  def state = @room.reload.game_state
  def stroke(id = 1) = { "id" => id, "color" => "#111", "size" => 6, "points" => [ [ 0.1, 0.1 ] ] }
  def set(fields) = @room.atomic_set(fields.transform_keys { "game_state.#{_1}" })

  def vote_all(target, backup)
    svc.start_vote!(30)
    @players.each { |p| svc.vote!(p.id, (p == target ? backup : target).id) }
    svc.end_vote!
  end

  test "setup reads the settings, falls back to the defaults and picks one impostor" do
    assert_equal [ 2, 2, 120 ], state.values_at("chances", "chances_left", "draw_time")
    assert_includes @players.map { _1.id.to_s }, state["impostor"]

    room = Room.create!(game: @game, game_state: { "chances" => "9", "draw_time" => "5" })
    DrawImpostor.new(room).setup_game!
    assert_equal [ 3, 60 ], room.reload.game_state.values_at("chances", "draw_time")
  ensure
    room&.delete
  end

  test "each round has a new sentence, the same impostor, and sentences run out before one repeats" do
    count = DrawImpostor.sentences("en").size
    (count - 1).times { svc.start_round! }
    assert_equal DrawImpostor.sentences("en").sort, state["used"].sort
    assert_equal @impostor.id.to_s, state["impostor"]
    svc.start_round!
    assert_equal [ state["sentence"] ], state["used"]
  end

  test "play again keeps the sentences already played and gives everyone a fresh start" do
    first = state["sentence"]
    svc.save_stroke!(@artists.first.id, stroke)
    svc.setup_game!
    assert_includes state["used"], first
    assert_equal 0, ::DrawImpostor::Drawing.where(room_id: @room.id).count
    assert_nil state["winner"]
  end

  # ── Letters and secrets ───────────────────────────────────────────────────

  test "the mask hides letters (accents too) and keeps spaces" do
    assert_equal "_ _a_ __", DrawImpostor.mask("a cat on", [ 3 ])
    assert_equal "__ á____", DrawImpostor.mask("un árbol", [ 3 ])
  end

  test "letters start few, grow with the time and never go over 60%" do
    total = DrawImpostor.letter_order("a cat on the moon").size
    assert_equal 7, total # of 13
    shown = (0..60).map { DrawImpostor.letters_shown(total, _1, 60) }
    assert_equal shown.sort, shown
    assert_equal 2, shown.first
    assert_equal total, shown.last
    assert_equal total, DrawImpostor.letters_shown(total, 500, 60)
  end

  test "the impostor's phone never gets the sentence; the others do" do
    secret = state["sentence"]
    refute_includes svc.player_state(@impostor.id).to_json, secret
    assert_includes svc.player_state(@impostor.id)["my_sentence"], "_"
    assert_equal secret, svc.player_state(@artists.first.id)["my_sentence"]
    assert_equal true, svc.player_state(@impostor.id)["is_impostor"]
  end

  test "no letters are added once the drawing is over" do
    set("draw_started_at" => Time.now.to_f - 10)
    svc.start_gallery!
    before = svc.masked_sentence
    set("draw_started_at" => state["draw_started_at"] - 100, "draw_ended_at" => state["draw_ended_at"] - 100)
    assert_equal before, svc.masked_sentence
    assert_equal state["sentence"].length, before.length
  end

  test "the TV and the other phones never learn the impostor, the sentence or the votes before the count" do
    %w[get_ready drawing gallery discussion vote counting].each do |phase|
      set("phase" => phase, "votes" => { @artists.first.id.to_s => @impostor.id.to_s })
      tv = svc.host_state
      assert_empty tv.keys & %w[impostor sentence votes peeks letters verdict], phase
      refute_includes tv.to_json, state["sentence"]
      others = svc.player_state(@artists.first.id)
      assert_empty others.keys & %w[impostor votes peeks letters verdict], phase
      assert_equal false, others["is_impostor"]
    end
  end

  test "a wrong verdict shows the sentence but not the impostor" do
    vote_all(@artists.first, @impostor)
    tv = svc.host_state
    assert_equal state["sentence"], tv["sentence"]
    refute tv.key?("impostor")
  end

  # ── Drawing ───────────────────────────────────────────────────────────────

  test "strokes, undo and clear work in any order, and stop at Done" do
    ana = @artists.first.id
    assert svc.undo!(ana, 2)
    refute svc.save_stroke!(ana, stroke(2)), "undone before it arrived"
    assert svc.save_stroke!(ana, stroke(3))
    refute svc.save_stroke!(ana, stroke(3)), "once only"
    assert_equal [ 3 ], svc.player_state(ana)["my_strokes"].map { _1["id"] }
    svc.clear!(ana, 3)
    assert_empty svc.player_state(ana)["my_strokes"]

    assert svc.done!(ana)
    refute svc.save_stroke!(ana, stroke(9))
    assert_equal [ ana.to_s ], svc.done_ids
  end

  test "everyone done ends the drawing, but not before half the time" do
    @players.each { svc.done!(_1.id) }
    svc.done!(@impostor.id) # the second one is real
    refute svc.drawing_over?
    set("draw_started_at" => Time.now.to_f - 61)
    assert svc.drawing_over?
  end

  test "the impostor's first Done is fake: ticked on the TV, still drawing" do
    set("draw_started_at" => Time.now.to_f - 61)
    @artists.each { svc.done!(_1.id) }
    assert_equal :fake, svc.done!(@impostor.id)
    assert_equal @players.map { _1.id.to_s }.sort, svc.done_ids.sort, "every screen sees a tick"
    assert_equal svc.done_ids.sort, svc.public_state["done_ids"].sort
    refute svc.drawing_over?, "the drawing goes on"
    assert svc.save_stroke!(@impostor.id, stroke)
    assert_equal [ false, true ], svc.player_state(@impostor.id).values_at("my_done", "my_fake_done")
    assert_nil svc.player_state(@artists.first.id)["my_fake_done"], "only the impostor's phone knows"

    assert_equal true, svc.done!(@impostor.id)
    assert svc.drawing_over?
    refute svc.save_stroke!(@impostor.id, stroke(2))
    assert_equal @players.size, svc.done_ids.size

    svc.start_round!
    assert_equal false, svc.player_state(@impostor.id)["my_fake_done"], "a new fake each round"
  end

  test "a player who comes in mid-round watches, and draws from the next one" do
    eve = @room.players.create!(nickname: "Eve")
    seen = svc.player_state(eve.id)
    assert_equal false, seen["playing"]
    refute seen.key?("my_sentence")
    refute svc.save_stroke!(eve.id, stroke)
    svc.start_vote!(30)
    refute svc.vote!(eve.id, @impostor.id)
    svc.start_round!
    assert svc.save_stroke!(eve.id, stroke)
  end

  # ── Peek ──────────────────────────────────────────────────────────────────

  test "the impostor peeks at one drawing, once per round" do
    target = @artists.first
    svc.save_stroke!(target.id, stroke)
    result, strokes = svc.peek!(@impostor.id, target.id)
    assert_equal :peek, result
    assert_equal [ 1 ], strokes.map { _1["id"] }
    assert_equal target.id.to_s, svc.player_state(@impostor.id).dig("peeking", "target"), "a reload carries on"
    assert_nil svc.peek!(@impostor.id, @artists[1].id), "one per round"
    assert_equal true, svc.player_state(@impostor.id)["peek_used"]

    svc.start_round!
    assert_equal false, svc.player_state(@impostor.id)["peek_used"], "a new round, a new peek"
    assert_nil svc.player_state(@impostor.id)["peeking"]
    svc.save_stroke!(target.id, stroke)
    assert_equal :peek, svc.peek!(@impostor.id, target.id).first
    assert_nil svc.peek!(@impostor.id, target.id)
    assert_equal [ 1, 2 ], @room.reload.game_state["peeks"].map { _1["round"] }

    game = svc.tap(&:finish_game!)
    assert_equal [ { "round" => 1, "target" => target.id.to_s }, { "round" => 2, "target" => target.id.to_s } ],
                 game.public_state["peeks"], "the TV lists every peek at game over"
  end

  test "a blank page doesn't spend the peek" do
    assert_equal [ :blank, nil ], svc.peek!(@impostor.id, @artists.first.id)
    svc.save_stroke!(@artists.first.id, stroke)
    assert_equal :peek, svc.peek!(@impostor.id, @artists.first.id).first
  end

  test "only the impostor peeks, at somebody else, while drawing" do
    svc.save_stroke!(@artists[0].id, stroke)
    svc.save_stroke!(@impostor.id, stroke)
    assert_nil svc.peek!(@artists[1].id, @artists[0].id)
    assert_nil svc.peek!(@impostor.id, @impostor.id)
    assert_nil svc.peek!(@impostor.id, "nobody")
    svc.start_gallery!
    assert_nil svc.peek!(@impostor.id, @artists[0].id)
  end

  # ── Gallery and vote ──────────────────────────────────────────────────────

  test "the gallery shows one drawing after another, everyone's" do
    svc.save_stroke!(@artists.first.id, stroke)
    svc.start_gallery!
    assert_empty svc.drawings
    svc.show_drawing!(0)
    assert_equal 1, svc.drawings.size
    svc.start_discussion!(30)
    assert_equal @players.map { _1.id.to_s }.sort, svc.drawings.map { _1["player_id"] }.sort
  end

  test "one vote each, never for yourself, only in the vote" do
    ana, bob = @players
    refute svc.vote!(ana.id, bob.id)
    svc.start_vote!(30)
    refute svc.vote!(ana.id, ana.id)
    refute svc.vote!(ana.id, "nobody")
    assert svc.vote!(ana.id, bob.id)
    refute svc.vote!(ana.id, @players[2].id)
    assert_equal bob.id.to_s, state["votes"][ana.id.to_s]
    refute svc.all_voted?
  end

  test "the impostor caught: the players win and keep their chances" do
    vote_all(@impostor, @artists.first)
    assert_equal [ "players", "caught", 2 ], state.values_at("winner", "win_reason", "chances_left")
    assert_equal true, state["verdict"]["caught"]
    assert_equal @impostor.id.to_s, svc.host_state["impostor"]
  end

  test "wrong votes use the chances; with none left the impostor wins" do
    vote_all(@artists.first, @impostor)
    assert_nil state["winner"]
    assert_equal 1, state["chances_left"]
    assert_equal @artists.first.id.to_s, state["verdict"]["accused"]

    svc.start_round!
    vote_all(@artists.last, @impostor)
    assert_equal [ "impostor", "no_chances", 0 ], state.values_at("winner", "win_reason", "chances_left")
  end

  test "a tie, or no votes, accuses nobody and uses a chance" do
    svc.start_vote!(30)
    svc.vote!(@artists[0].id, @impostor.id)
    svc.vote!(@impostor.id, @artists[0].id)
    assert svc.end_vote!
    refute svc.end_vote!, "counted once"
    assert_nil state["verdict"]["accused"]
    assert_equal true, state["verdict"]["tie"]
    assert_equal 1, state["chances_left"]

    svc.start_round!
    svc.start_vote!(30)
    svc.end_vote!
    assert_equal [ nil, false ], state["verdict"].values_at("accused", "tie")
    assert_equal "impostor", state["winner"]
  end

  # ── Players leaving ───────────────────────────────────────────────────────

  test "the impostor leaving gives the players the game" do
    PlayerRemover.new(@impostor).remove!
    assert_equal [ "players", "impostor_left" ], state.values_at("winner", "win_reason")
  end

  test "an artist leaving holds nobody up; too few left ends the game" do
    PlayerRemover.new(@artists[0]).remove!
    assert_nil state["winner"]
    set("draw_started_at" => Time.now.to_f - 61)
    [ *@artists[1..], @impostor, @impostor ].each { svc.done!(_1.id) } # the impostor: fake, then real
    assert svc.drawing_over?

    PlayerRemover.new(@artists[1]).remove!
    assert_equal [ "impostor", "too_few" ], state.values_at("winner", "win_reason")
  end

  test "the host can skip a drawing on show and the discussion, nothing else" do
    refute svc.skip!
    svc.start_discussion!(30)
    assert svc.skip!
    assert svc.skipped?
    svc.start_vote!(30)
    refute svc.skipped?
  end

  test "both languages have the same number of sentences, none repeated, three words or more" do
    lists = %w[en es].map { DrawImpostor.sentences(_1) }
    assert_equal lists[0].size, lists[1].size
    lists.each do |list|
      assert_equal list.size, list.uniq.size
      assert_empty list.select { _1.split.size < 3 }
    end
  end
end
