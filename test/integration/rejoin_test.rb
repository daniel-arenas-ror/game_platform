require "test_helper"

# Room HFQT (2026-11-21): the same names joined again and again and every copy stayed on the TV.
class RejoinTest < ActionDispatch::IntegrationTest
  setup do
    @game = Game.create!(name: "Count Birds", code: "count_birds", description: "x", slug: "count-birds-#{SecureRandom.hex(3)}")
    @room = Room.create!(game: @game, hosted: true)
    @scheduled = []
    @original = PlayerRemover.method(:schedule)
    scheduled = @scheduled
    PlayerRemover.define_singleton_method(:schedule) { |id, check: :remove_if_disconnected| scheduled << [ id, check ] }
  end

  teardown do
    PlayerRemover.define_singleton_method(:schedule, @original)
    Player.where(room_id: @room.id).delete_all
    Event.where(room_id: @room.id).delete_all
    Room.where(id: @room.id).delete_all
    Game.where(id: @game.id).delete_all
  end

  test "joining again from the same phone keeps one player" do
    post submit_join_path(@room.code, locale: nil), params: { nickname: "Ana" }
    post submit_join_path(@room.code, locale: nil), params: { nickname: "Anita" }

    assert_redirected_to room_path(@room.code, locale: nil)
    assert_equal [ "Anita" ], @room.players.pluck(:nickname)
  end

  test "a new player is removed later if no screen ever connects for it" do
    post submit_join_path(@room.code, locale: nil), params: { nickname: "Ana" }

    assert_equal [ [ @room.players.first.id, :remove_if_never_connected ] ], @scheduled
  end

  test "a browser that dropped the cookie is told so instead of looping back to Join" do
    post submit_join_path(@room.code, locale: nil), params: { nickname: "Ana" }
    reset!  # the cookie is gone

    get room_path(@room.code, joined: 1, locale: nil)
    assert_redirected_to join_room_path(@room.code, cookies: "off", locale: nil)
    follow_redirect!
    assert_select "[role=alert]", text: I18n.t("rooms.no_cookies")
  end

  test "someone with just the code still goes to Join without the cookie message" do
    get room_path(@room.code, locale: nil)
    assert_redirected_to join_room_path(@room.code, locale: nil)
  end
end
