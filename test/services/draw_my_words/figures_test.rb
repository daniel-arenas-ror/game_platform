require "test_helper"

class GameServices::DrawMyWords::FiguresTest < ActiveSupport::TestCase
  Figures = GameServices::DrawMyWords::Figures

  def parse(svg) = Nokogiri::XML(svg) { |config| config.strict }

  test "every level makes a valid 4:3 svg with the objects, extras and scenery it promises" do
    { "easy" => [ 1..1, 0..1, 0 ], "medium" => [ 1..1, 2..2, 1 ], "hard" => [ 2..3, 2..3, 2 ] }.each do |level, (objects, extras, scenery)|
      40.times do |seed|
        figure = Figures.generate(level, random: Random.new(seed))
        traits = figure["traits"]
        doc    = parse(figure["svg_code"])

        assert_equal "0 0 400 300", doc.root["viewBox"], level
        assert_equal level, traits["difficulty"]
        assert_includes objects, traits["objects"].size, level
        assert(traits["objects"].all? { extras.include?(_1["extras"].size) }, level)
        assert_equal scenery, traits["scenery"].size, level
        assert_equal traits["objects"].size, traits["objects"].map { _1["kind"] }.uniq.size, "no object twice in a scene"
      end
    end
  end

  test "every object draws with all its extras" do
    Figures::OBJECTS.each do |kind|
      20.times do |seed|
        traits, svg = Figures.new("easy", Random.new(seed)).draw(kind, 4)
        assert_equal kind, traits["kind"]
        assert parse(%(<svg xmlns="http://www.w3.org/2000/svg">#{svg}</svg>)), kind
      end
    end
  end

  test "only colours the players can draw with (plus window glass and grey hubs and smoke)" do
    fills = 30.times.flat_map { Figures.generate("hard", random: Random.new(_1))["svg_code"].scan(/(?:fill|stroke)="(#[0-9a-f]{6})"/).flatten }.uniq
    drawable = GameServices::DoodleDash::PALETTE + [ Figures::GLASS, "#d1d5db" ]
    assert_empty fills - drawable
  end

  test "pictures rarely repeat, and the same seed gives the same picture" do
    svgs = 30.times.map { Figures.generate("easy")["svg_code"] }
    assert_operator svgs.uniq.size, :>=, 27
    assert_equal Figures.generate("hard", random: Random.new(5)), Figures.generate("hard", random: Random.new(5))
  end

  test "an unknown difficulty falls back to medium" do
    assert_equal "medium", Figures.generate("impossible")["traits"]["difficulty"]
  end
end
