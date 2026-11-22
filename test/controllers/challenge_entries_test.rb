require "test_helper"

class ChallengeEntriesTest < ActionDispatch::IntegrationTest
  setup do
    ChallengeEntriesController::RATE_LIMIT_STORE.clear
    @game = Game.create!(name: "Chain #{SecureRandom.hex(3)}", code: "color_chain", description: "x")
    @challenge = Challenge.create!(game: @game, name: "Week", starts_at: 1.day.ago, ends_at: 6.days.from_now)
    @device = SecureRandom.uuid
  end

  teardown do
    Event.where(game_id: @game.id).delete_all
    ids = Challenge.where(game_id: @game.id).pluck(:id)
    ChallengeEntry.where(:challenge_id.in => ids).delete_all
    Challenge.where(game_id: @game.id).delete_all
    @game.delete
  end

  def send_run(times, nickname: "Ana", device: @device, code: @challenge.code, score: nil)
    post challenge_entries_path(code), params: { device_token: device, nickname:, times:, score: }.compact, as: :json
  end

  test "the server works out the score from the times, whatever the phone says" do
    send_run([ 2_000, 3_000 ], score: 999_999)

    assert_response :created
    expected = SoloGames.score("color_chain", [ 2_000, 3_000 ])
    assert_equal({ "score" => expected, "rounds" => 2, "best" => true, "best_score" => expected, "rank" => 1, "players" => 1 }, response.parsed_body)
    entry = @challenge.entries.first
    assert_equal [ "Ana", expected, 2, 5_000, 1 ], [ entry.nickname, entry.score, entry.rounds, entry.time_ms, entry.attempts ]
    event = Event.where(game_id: @game.id).sole
    assert_equal [ "solo_played", 2, @challenge.id ], [ event.kind, event.rounds, event.challenge_id ]
  end

  test "a worse run counts as a try but keeps the best one, and the nickname can change" do
    send_run([ 2_000, 3_000, 3_000 ])
    send_run([ 2_000 ], nickname: "Anita")

    assert_response :created
    assert_equal false, response.parsed_body["best"]
    entry = @challenge.entries.sole
    assert_equal [ "Anita", 3, 2 ], [ entry.nickname, entry.rounds, entry.attempts ]
  end

  test "each device is its own row, ranked" do
    send_run([ 2_000 ])
    send_run([ 2_000, 3_000 ], nickname: "Bob", device: SecureRandom.uuid)

    assert_equal 1, response.parsed_body["rank"]
    assert_equal %w[Bob Ana], @challenge.leaderboard.map(&:nickname)
  end

  test "impossible times, finished challenges, unknown codes and bad nicknames are turned away" do
    send_run([ 100 ])
    assert_response :unprocessable_entity
    assert_equal "rejected", response.parsed_body["error"]

    send_run([ 2_000 ], nickname: " ")
    assert_response :unprocessable_entity
    assert_equal [ "nickname" ], response.parsed_body["fields"]

    send_run([ 2_000 ], code: "NOPE00")
    assert_response :not_found

    @challenge.update!(starts_at: 8.days.ago, ends_at: 1.day.ago)
    send_run([ 2_000 ])
    assert_response :unprocessable_entity
    assert_equal "closed", response.parsed_body["error"]
    assert_equal 0, @challenge.entries.count
    assert_equal 0, Event.where(game_id: @game.id).count, "turned-away runs aren't counted"
  end
end
