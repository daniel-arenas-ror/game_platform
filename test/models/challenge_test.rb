require "test_helper"

class ChallengeTest < ActiveSupport::TestCase
  setup do
    @game = Game.create!(name: "Seq #{SecureRandom.hex(3)}", code: "sequence_memory", description: "x")
    @now  = Time.utc(2031, 3, 5, 12)
    @challenge = Challenge.create!(game: @game, name: "Week 1", starts_at: @now - 1.day, ends_at: @now + 6.days)
  end

  teardown do
    ids = Challenge.where(game_id: @game.id).pluck(:id)
    ChallengeEntry.where(:challenge_id.in => ids).delete_all
    Challenge.where(game_id: @game.id).delete_all
    @game.delete
  end

  test "gets a seed and a short code" do
    assert_kind_of Integer, @challenge.seed
    assert_match(/\A[A-Z2-9]{6}\z/, @challenge.code)
    assert_equal SoloGames.sequence("sequence_memory", @challenge.seed, 5), @challenge.sequence(5)
  end

  test "knows whether it's upcoming, live or finished, and which one is current" do
    assert_equal "upcoming", @challenge.status(@now - 2.days)
    assert_equal "live",     @challenge.status(@now)
    assert_equal "finished", @challenge.status(@now + 6.days)
    assert_equal @challenge, Challenge.current_for(@game, @now)
    assert_nil Challenge.current_for(@game, @now + 7.days)
  end

  test "a game can't have two challenges at once, but the next week can follow on" do
    clash = Challenge.new(game: @game, name: "Week 1b", starts_at: @now, ends_at: @now + 8.days)
    assert_not clash.valid?
    assert_match "Overlaps", clash.errors.full_messages.join

    assert Challenge.new(game: @game, name: "Week 2", starts_at: @now + 6.days, ends_at: @now + 13.days).valid?
  end

  test "only solo games, and the end comes after the start" do
    other = Game.new(name: "Trivia", code: "how_want_be_billionare")
    assert_not Challenge.new(game: other, name: "x", starts_at: @now, ends_at: @now + 1.day).valid?
    assert_not Challenge.new(game: @game, name: "x", starts_at: @now + 20.days, ends_at: @now + 19.days).valid?
  end

  test "an entry keeps its best run and counts every run" do
    entry = @challenge.entries.new(nickname: "Ana", device_token: "a" * 20)
    assert entry.record_run!(score: 100, rounds: 4, time_ms: 9_000)
    assert_not entry.record_run!(score: 80, rounds: 5, time_ms: 9_000)
    assert entry.record_run!(score: 100, rounds: 4, time_ms: 8_000) # same score, faster
    entry.reload
    assert_equal [ 100, 4, 8_000, 3 ], [ entry.score, entry.rounds, entry.time_ms, entry.attempts ]
  end

  test "the leaderboard and ranks go by score, then rounds, then time" do
    ana = @challenge.entries.new(nickname: "Ana", device_token: "a" * 20).tap { _1.record_run!(score: 100, rounds: 4, time_ms: 9_000) }
    bob = @challenge.entries.new(nickname: "Bob", device_token: "b" * 20).tap { _1.record_run!(score: 100, rounds: 4, time_ms: 7_000) }
    cleo = @challenge.entries.new(nickname: "Cleo", device_token: "c" * 20).tap { _1.record_run!(score: 150, rounds: 5, time_ms: 9_000) }

    assert_equal %w[Cleo Bob Ana], @challenge.leaderboard.map(&:nickname)
    assert_equal [ 1, 2, 3 ], [ cleo, bob, ana ].map(&:rank)
  end
end
