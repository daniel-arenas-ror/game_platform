require "test_helper"

class AdminChallengesTest < ActionDispatch::IntegrationTest
  PASSWORD = "correct horse battery".freeze

  setup do
    Admin::SessionsController::RATE_LIMIT_STORE.clear
    @admin = AdminUser.create!(email: "admin-#{SecureRandom.hex(4)}@example.com", password: PASSWORD)
    @game  = Game.create!(name: "Seq #{SecureRandom.hex(3)}", code: "sequence_memory", description: "x")
    @challenge = Challenge.create!(game: @game, name: "Week #{SecureRandom.hex(2)}", starts_at: 1.day.ago, ends_at: 6.days.from_now)
    @ana = @challenge.entries.new(nickname: "Ana", device_token: "a" * 20)
    @ana.record_run!(score: 120, rounds: 4, time_ms: 9_500)
  end

  teardown do
    Event.where(game_id: @game.id).delete_all
    ids = Challenge.where(game_id: @game.id).pluck(:id)
    ChallengeEntry.where(:challenge_id.in => ids).delete_all
    Challenge.where(game_id: @game.id).delete_all
    @game.delete
    @admin.delete
  end

  def log_in
    post admin_user_session_path, params: { admin_user: { email: @admin.email, password: PASSWORD } }
  end

  test "the challenge pages need a login" do
    get admin_challenges_path
    assert_redirected_to new_admin_user_session_path
    post admin_challenges_path, params: { challenge: { name: "x" } }
    assert_redirected_to new_admin_user_session_path
  end

  test "lists every challenge with its players and leader" do
    log_in
    get admin_challenges_path
    assert_response :success
    assert_select "nav[aria-label=Admin] a[aria-current=page]", "Challenges"
    assert_select "td a[href=?]", admin_challenge_path(@challenge.code), @challenge.name
    assert_select "td", "Ana · 120"
  end

  test "counts the solo runs per game, practice and challenge" do
    2.times { Event.record_solo(game: @game, rounds: 3) }
    Event.record_solo(game: @game, rounds: 5, challenge: @challenge)
    Event.create!(kind: "solo_played", game_id: @game.id, rounds: 1, created_at: 40.days.ago)

    log_in
    get admin_challenges_path
    row = css_select("#solo-runs ~ table tr").find { _1.text.include?(@game.name) }
    assert_equal [ "3 (2 / 1)", "3 (2 / 1)", "3 (2 / 1)", "4 (3 / 1)" ], row.css("td")[1..].map { _1.text.squish }
  end

  test "creates the next week's challenge" do
    log_in
    starts = @challenge.ends_at + 1.minute # the form has whole minutes
    assert_difference -> { Challenge.where(game_id: @game.id).count } do
      post admin_challenges_path, params: { challenge: { game_id: @game.id, name: "Next week",
                                                         starts_at: starts.iso8601, ends_at: (starts + 7.days).iso8601 } }
    end
    created = Challenge.where(game_id: @game.id, name: "Next week").sole
    assert_redirected_to admin_challenge_path(created.code)
    assert_equal "upcoming", created.status
  end

  test "an overlapping challenge shows why it wasn't made" do
    log_in
    post admin_challenges_path, params: { challenge: { game_id: @game.id, name: "Clash",
                                                       starts_at: Time.current.iso8601, ends_at: 2.days.from_now.iso8601 } }
    assert_response :unprocessable_entity
    assert_select "[role=alert]", /Overlaps/
  end

  test "shows the leaderboard and removes an entry" do
    log_in
    get admin_challenge_path(@challenge.code)
    assert_response :success
    assert_select "td", "Ana"
    assert_select "td", "0:09.5"

    delete admin_challenge_entry_path(@challenge, @ana)
    assert_redirected_to admin_challenge_path(@challenge.code)
    assert_equal 0, @challenge.entries.count
  end
end
