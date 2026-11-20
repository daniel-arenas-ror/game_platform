require "test_helper"

# A phone's player lives in the session cookie. Without an expiry date the cookie stays only in
# memory, and iPhones lose it when iOS closes Safari in the background (config/initializers/session_store.rb).
class SessionCookieTest < ActionDispatch::IntegrationTest
  setup do
    @game = Game.create!(name: "Count Birds", code: "count_birds", description: "x", slug: "count-birds-#{SecureRandom.hex(3)}")
    @room = Room.create!(game: @game)
  end

  teardown do
    Player.where(room_id: @room.id).delete_all
    Event.where(room_id: @room.id).delete_all
    Room.where(id: @room.id).delete_all
    Game.where(id: @game.id).delete_all
  end

  test "joining sets a session cookie that lasts about a week" do
    post submit_join_path(@room.code), params: { nickname: "Ana" }

    cookie = Array(response.headers["Set-Cookie"]).join("\n").lines.find { _1.start_with?("_game_platform_session=") }
    assert cookie, "no session cookie"
    expires = Time.httpdate(cookie[/expires=([^;]+)/i, 1])
    assert_in_delta 1.week.from_now, expires, 1.minute
  end
end
