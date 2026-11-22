require "test_helper"

class SoloGamesPagesTest < ActionDispatch::IntegrationTest
  setup do
    hex = SecureRandom.hex(3)
    @memory = Game.create!(name: "Sequence Memory #{hex}", code: "sequence_memory", description: "x", slug: "sequence-memory-#{hex}")
    @chain  = Game.create!(name: "Color Chain #{hex}", code: "color_chain", description: "x", slug: "color-chain-#{hex}")
    @live   = Challenge.create!(game: @memory, name: "Week #{hex}", starts_at: 1.day.ago, ends_at: 6.days.from_now)
    @old    = Challenge.create!(game: @memory, name: "Old #{hex}", starts_at: 15.days.ago, ends_at: 8.days.ago)
    { "Ana" => 120, "Bob" => 90 }.each_with_index do |(nickname, score), i|
      @live.entries.new(nickname:, device_token: "device-#{i}-#{hex}-xxxx").record_run!(score:, rounds: 4, time_ms: 9_000)
    end
    @old.entries.new(nickname: "Cleo", device_token: "device-old-#{hex}-xx").record_run!(score: 300, rounds: 8, time_ms: 30_000)
  end

  teardown do
    ids = Challenge.where(:game_id.in => [ @memory.id, @chain.id ]).pluck(:id)
    ChallengeEntry.where(:challenge_id.in => ids).delete_all
    Challenge.where(:id.in => ids).delete_all
    [ @memory, @chain ].each(&:delete)
  end

  test "/solo-games shows each game's challenge, its top players and the past weeks" do
    get solo_games_path

    assert_response :success
    assert_nil response.headers["X-Robots-Tag"], "the page is meant to be found"
    assert_select "h1", /Memory games for one/
    assert_select "a[href=?]", solo_game_path(@memory.slug)
    assert_select "a[href=?]", solo_game_path(@chain.slug)
    assert_select "li", /Ana/
    assert_select "[data-controller=time-left][data-time-left-ends-at-value=?]", @live.ends_at.iso8601
    assert_select "a[href=?]", solo_challenge_path(@live.code)
    assert_select "a[href=?]", solo_challenge_path(@old.code), /🥇 Cleo/
    assert_select "p", I18n.t("solo_games.index.no_challenge") # Color Chain has none
  end

  test "in Spanish, with its own share image" do
    get solo_games_path(locale: "es")
    assert_select "h2", "Los retos de esta semana"
    assert_select "meta[property='og:image'][content*='/solo-games/og-es.png']"
  end

  test "a challenge's page has its whole leaderboard, kept out of search results" do
    get solo_challenge_path(@live.code)

    assert_response :success
    assert_equal "noindex, nofollow", response.headers["X-Robots-Tag"]
    assert_equal %w[Ana Bob], css_select("ol li span.truncate").map(&:text)
    assert_select "a[href=?]", solo_game_path(@memory.slug), I18n.t("solo_games.challenge.play")

    get solo_challenge_path(@old.code)
    assert_select "a[href=?]", solo_game_path(@memory.slug), count: 0
    assert_select "p", /Finished/

    get solo_challenge_path("NOPE99")
    assert_response :not_found
  end

  test "the game page, the footer and the sitemap lead to solo play" do
    get game_path(@memory.slug)
    assert_select "a[href=?]", solo_game_path(@memory.slug)
    assert_select "footer a[href=?]", solo_games_path

    get sitemap_path
    assert_includes response.body, solo_games_url(locale: "es")
  end

  test "the play page links the challenge's leaderboard" do
    get solo_game_path(@memory.slug)
    assert_select "a[href=?]", solo_challenge_path(@live.code), minimum: 1
  end
end
