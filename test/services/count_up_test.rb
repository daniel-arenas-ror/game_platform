require "test_helper"

class CountUpTest < ActiveSupport::TestCase
  CountUp = GameServices::CountUp

  setup do
    @game = Game.create!(name: "Count Up #{SecureRandom.hex(3)}", code: "count_up", description: "x")
    @room = Room.create!(game: @game, game_state: { "grid_size" => "3", "total_rounds" => "1" })
    @ana  = @room.players.create!(nickname: "Ana")
    @bob  = @room.players.create!(nickname: "Bob")
    CountUp.new(@room).setup_game!
    svc.start_round!(1)
  end

  teardown do
    Player.where(room_id: @room.id).delete_all
    Event.where(room_id: @room.id).delete_all
    @room.delete
    @game.delete
  end

  def svc = CountUp.new(Room.find(@room.id))
  def state = @room.reload.game_state
  def tap(player, number) = svc.tap!(player.id, number)

  def finish(player)
    (1..9).each { |n| tap(player, n) }
  end

  test "setup reads the host's settings and falls back to the defaults" do
    assert_equal [ 3, 1, false ], state.values_at("grid_size", "total_rounds", "hard")
    assert_equal({ @ana.id.to_s => 0, @bob.id.to_s => 0 }, state["scores"])

    room = Room.create!(game: @game, game_state: { "grid_size" => "9", "total_rounds" => "7", "hard" => "1" })
    CountUp.new(room).setup_game!
    assert_equal [ 5, 3, true ], room.reload.game_state.values_at("grid_size", "total_rounds", "hard")
  ensure
    room&.delete
  end

  test "a round deals one shuffled grid of 1…N to everyone" do
    assert_equal (1..9).to_a, state["grid"].sort
    assert_equal "playing", state["phase"]
    assert_equal({ @ana.id.to_s => 0, @bob.id.to_s => 0 }, state["progress"])
    assert_in_delta Time.now.to_f + 30, state["phase_ends_at"], 2
  end

  test "the next number moves you on; an old one does nothing" do
    assert_equal [ :right, 1 ], tap(@ana, 1)
    assert_equal [ :right, 2 ], tap(@ana, "2")
    assert_equal [ :found, 2 ], tap(@ana, 1)
    assert_equal 2, state["progress"][@ana.id.to_s]
    assert_empty state["frozen_until"]
  end

  test "a wrong number freezes the phone for a second" do
    tap(@ana, 1)
    assert_equal [ :wrong, 1 ], tap(@ana, 5)
    assert_in_delta Time.now.to_f + CountUp::FREEZE_SECONDS, state["frozen_until"][@ana.id.to_s], 0.5
    assert_equal [ :frozen, 1 ], tap(@ana, 2), "even the right number waits for the freeze"
    assert_equal [ :right, 1 ], tap(@bob, 1), "other phones carry on"

    @room.atomic_set("game_state.frozen_until.#{@ana.id}" => Time.now.to_f - 0.1)
    assert_equal [ :right, 2 ], tap(@ana, 2)
  end

  test "taps outside the grid, outside a round or from strangers are turned away" do
    assert_equal :closed, tap(@ana, 10).first
    assert_equal :closed, tap(@ana, 0).first
    assert_equal :closed, tap(@ana, "x").first
    assert_equal :closed, svc.tap!(BSON::ObjectId.new, 1).first

    svc.score_round!
    assert_equal :closed, tap(@ana, 1).first
  end

  test "finishers are listed in order with their time, and the round ends when all have finished" do
    finish(@bob)
    assert_equal [ @bob.id.to_s ], state["finish_order"]
    assert_kind_of Float, state["finish_times"][@bob.id.to_s]
    assert_not svc.all_finished?

    finish(@ana)
    assert_equal [ @bob.id.to_s, @ana.id.to_s ], state["finish_order"]
    assert svc.all_finished?
  end

  test "points by finishing place; not finishing scores nothing" do
    cleo = @room.players.create!(nickname: "Cleo")
    svc.join!(cleo.id)
    finish(@bob)
    finish(@ana)
    tap(cleo, 1)

    assert svc.score_round!
    assert_equal({ @bob.id.to_s => 10, @ana.id.to_s => 8, cleo.id.to_s => 0 }, state["round_scores"])
    assert_equal 10, state["scores"][@bob.id.to_s]
    assert_equal "results", state["phase"]
    assert_not svc.score_round!, "a round is scored once"
  end

  test "places after the listed ones still get a point" do
    assert_equal [ 10, 8, 6, 5, 4, 3, 2, 1, 1 ], (1..9).map { CountUp.place_points(_1) }
  end

  test "a player who joins mid-game starts at 1 with no points" do
    cleo = @room.players.create!(nickname: "Cleo")
    assert svc.join!(cleo.id)
    assert_not svc.join!(cleo.id)
    assert_equal [ 0, 0 ], [ state["scores"][cleo.id.to_s], state["progress"][cleo.id.to_s] ]
    assert_equal [ :right, 1 ], tap(cleo, 1)
  end

  test "a player who leaves doesn't hold the round up or keep a place" do
    finish(@ana)
    tap(@bob, 1)
    assert_not svc.all_finished?

    PlayerRemover.new(@bob).remove!
    assert svc.all_finished?
    assert svc.score_round!
    assert_equal({ @ana.id.to_s => 10 }, state["round_scores"])
  end

  test "game over finishes the room" do
    svc.score_round!
    svc.finish_game!
    assert_equal [ "finished", "game_over" ], [ @room.reload.status, state["phase"] ]
  end

  test "the screens get the grid and the time left, never the loop's internals" do
    shown = svc.public_state
    assert_equal 9, shown["cells"]
    assert_includes 29..30, shown["seconds_left"]
    assert_not shown.key?("loop_id")
  end
end
