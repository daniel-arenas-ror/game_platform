require "test_helper"

class SoloGameTest < ActionDispatch::IntegrationTest
  setup do
    hex = SecureRandom.hex(3)
    @memory = Game.create!(name: "Sequence Memory #{hex}", code: "sequence_memory", description: "x", slug: "sequence-memory-#{hex}")
    @chain  = Game.create!(name: "Color Chain #{hex}", code: "color_chain", description: "x", slug: "color-chain-#{hex}")
    @trivia = Game.create!(name: "Trivia #{hex}", code: "how_want_be_billionare", description: "x", slug: "trivia-#{hex}")
  end

  teardown do
    games = [ @memory, @chain, @trivia ]
    Event.where(:game_id.in => games.map(&:id)).delete_all
    Challenge.where(:game_id.in => games.map(&:id)).delete_all
    games.each(&:delete)
  end

  def strings
    JSON.parse(css_select("#i18n-strings").first.text)
  end

  test "practice: the board, the rules for the page's JS and no leaderboard" do
    get solo_game_path(@memory.slug)

    assert_response :success
    assert_equal "noindex, nofollow", response.headers["X-Robots-Tag"]
    root = css_select("[data-controller=solo-game]").first
    assert_equal "sequence_memory", root["data-solo-game-game-value"]
    assert_equal SoloGames.rules("sequence_memory").stringify_keys, JSON.parse(root["data-solo-game-rules-value"])
    assert_nil root["data-solo-game-challenge-value"]
    assert_select "[data-solo-game-target=cell]", 16
    assert_select "[data-solo-game-target=nickname]", 0
    assert_select "a[href=?]", game_path(@memory.slug), minimum: 1
    assert strings.key?("solo"), "the solo strings go to the page"
  end

  test "during a challenge the page plays its sequence and asks for a nickname" do
    challenge = Challenge.create!(game: @chain, name: "Week 47", starts_at: 1.hour.ago, ends_at: 6.days.from_now)
    get solo_game_path(@chain.slug)

    root = css_select("[data-controller=solo-game]").first
    data = JSON.parse(root["data-solo-game-challenge-value"])
    assert_equal [ challenge.code, "Week 47", challenge.seed ], data.values_at("code", "name", "seed")
    assert_equal challenge_entries_path(challenge.code, locale: nil), root["data-solo-game-entries-url-value"]
    assert_select "[data-solo-game-target=cell][data-color]", 4
    assert_select "[data-solo-game-target=nickname]"
  end

  test "in Spanish" do
    get solo_game_path(@chain.slug, locale: "es")
    assert_select "h2", "Tus mejores resultados"
    assert_equal "¡Tu turno!", strings.dig("solo", "your_turn")
  end

  test "only solo games have a solo page, and other pages don't get its strings" do
    get solo_game_path(@trivia.slug)
    assert_response :not_found

    get game_path(@memory.slug)
    assert_not strings.key?("solo")
  end

  test "a finished practice run is counted for the stats, with only the game and the rounds" do
    SoloController::RATE_LIMIT_STORE.clear
    post solo_played_path(@memory.slug, locale: nil), params: { rounds: 7 }, as: :json
    assert_response :no_content
    event = Event.where(game_id: @memory.id).sole
    assert_equal [ "solo_played", 7, nil, nil ], [ event.kind, event.rounds, event.challenge_id, event.room_id ]

    post solo_played_path(@memory.slug, locale: nil), params: { rounds: 0 }, as: :json
    assert_response :unprocessable_entity
    post solo_played_path(@trivia.slug, locale: nil), params: { rounds: 3 }, as: :json
    assert_response :not_found
    assert_equal 1, Event.where(kind: "solo_played", :game_id.in => [ @memory.id, @trivia.id ]).count
  end
end
