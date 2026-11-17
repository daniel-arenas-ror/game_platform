require "test_helper"

class SequenceMemoryTest < ActiveSupport::TestCase
  SM  = GameServices::SequenceMemory
  SEQ = [ 1, 5, 2, 7 ].freeze

  def bonuses(submissions, order, streaks = {}, players = %w[ana bea cai])
    SM.round_bonuses(SEQ, submissions, order, streaks, players)
  end

  test "the first perfect sequence gets 5 points a step; a faster wrong one doesn't" do
    subs = { "ana" => [ 1, 5, 2, 0 ], "bea" => SEQ, "cai" => SEQ }
    result, = bonuses(subs, %w[ana bea cai])
    assert_equal({ "bea" => { "first" => 20 } }, result)
  end

  test "nobody right, no first bonus" do
    result, streaks = bonuses({ "ana" => [ 0 ] }, %w[ana])
    assert_empty result
    assert_equal({ "ana" => 0, "bea" => 0, "cai" => 0 }, streaks)
  end

  test "perfect rounds in a row add 10, 20… up to 50; a miss resets the streak" do
    subs = { "ana" => SEQ, "bea" => SEQ, "cai" => [ 1 ] }
    result, streaks = bonuses(subs, %w[bea ana], { "ana" => 1, "bea" => 7, "cai" => 4 })
    assert_equal({ "ana" => { "streak" => 10 }, "bea" => { "first" => 20, "streak" => 50 } }, result)
    assert_equal({ "ana" => 2, "bea" => 8, "cai" => 0 }, streaks)
  end
end
