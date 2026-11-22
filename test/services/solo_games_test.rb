require "test_helper"

class SoloGamesTest < ActiveSupport::TestCase
  # Made with the JavaScript mulberry32: the phone and the server must draw the same sequence.
  test "the seeded sequence matches the JavaScript one" do
    JSON.parse(file_fixture("solo_sequences.json").read).each do |row|
      random = SoloGames.mulberry32(row["seed"])
      assert_equal row["floats"], Array.new(row["floats"].size) { random.call }, "seed #{row['seed']}"
      assert_equal row["sequence_memory"], SoloGames.sequence("sequence_memory", row["seed"], row["floats"].size)
      assert_equal row["color_chain"], SoloGames.sequence("color_chain", row["seed"], row["floats"].size)
    end
  end

  test "sequences start at one cell for Sequence Memory and three colours for Color Chain" do
    assert_equal [ 1, 2, 5 ], [ 1, 2, 5 ].map { SoloGames.length("sequence_memory", _1) }
    assert_equal [ 3, 4, 7 ], [ 1, 2, 5 ].map { SoloGames.length("color_chain", _1) }
  end

  test "a round is worth round × 10 plus a speed bonus of up to the same again" do
    # Round 5 of Sequence Memory: 5 steps, 8.5 s allowed.
    assert_equal 100, SoloGames.round_points(5, 5, 0)
    assert_equal 50 + 32, SoloGames.round_points(5, 5, 3_000)
    assert_equal 50, SoloGames.round_points(5, 5, 8_500)
    assert_equal (10 + 5) + (20 + 15) + (30 + 15), SoloGames.score("sequence_memory", [ 1_250, 1_000, 2_750 ])
  end

  test "times a person couldn't have played are flagged" do
    assert_nil SoloGames.implausible("sequence_memory", [ 900, 1_200, 2_000 ])
    assert_equal "no rounds", SoloGames.implausible("sequence_memory", [])
    assert_equal "no rounds", SoloGames.implausible("sequence_memory", nil)
    assert_equal "bad time", SoloGames.implausible("sequence_memory", [ 900, "x" ])
    assert_equal "round 2 too fast", SoloGames.implausible("sequence_memory", [ 900, 200 ])
    assert_equal "round 1 too slow", SoloGames.implausible("color_chain", [ 5_501 ])
    assert_equal "too many rounds", SoloGames.implausible("sequence_memory", Array.new(101, 1_000))
  end
end
