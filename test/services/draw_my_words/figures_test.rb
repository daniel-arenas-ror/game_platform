require "test_helper"

class GameServices::DrawMyWords::FiguresTest < ActiveSupport::TestCase
  test "figures generate returns valid svg hash" do
    result = GameServices::DrawMyWords::Figures.generate

    assert result.is_a?(Hash)
    assert result.key?("svg_code")
    assert result.key?("category")
    assert result.key?("traits")

    assert_match %r{<svg}, result["svg_code"]
    assert_includes %w[animals landscapes cars motorcycles], result["category"]
    assert result["traits"].is_a?(Hash)
  end

  test "figures generate produces varied output" do
    results = 5.times.map { GameServices::DrawMyWords::Figures.generate }

    svgs = results.map { |r| r["svg_code"] }
    assert svgs.uniq.length > 1, "Should generate varied SVGs"
  end
end
