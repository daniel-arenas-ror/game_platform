require "test_helper"

# A game with a YouTube video: the TV lobby gets a small "Watch how to play" link (YouTube, new tab) and
# the phones get the video itself to play right there, in place of the written steps.
class LobbyVideoLinkTest < ActionDispatch::IntegrationTest
  setup do
    @game = Game.create!(name: "Trivia", code: "how_want_be_billionare", description: "Trivia")
    @room = Room.create!(game: @game)
  end

  teardown do
    Player.where(room_id: @room.id).delete_all
    Room.where(id: @room.id).delete_all
    @game.delete
  end

  def link = "a[href='https://www.youtube.com/watch?v=dQw4w9WgXcQ'][target=_blank][rel~=noopener]"

  test "no video, no link" do
    get room_path(@room.code)
    assert_select "a[href*='youtube.com/watch']", 0
  end

  test "the TV gets the link" do
    @game.update!(video_url: "https://youtu.be/dQw4w9WgXcQ")
    get room_path(@room.code)
    assert_select link, text: /Watch how to play/
  end

  test "a player's phone plays the video instead of the steps" do
    @game.update!(video_url: "https://youtu.be/dQw4w9WgXcQ", how_to_play: [ "Answer fast" ])
    @room.update!(locale: "es")
    post submit_join_path(@room.code), params: { nickname: "Ana" }
    get room_path(@room.code)
    assert_select "[data-controller='youtube-embed'][data-youtube-embed-id-value='dQw4w9WgXcQ'] button", text: /Mira cómo se juega/
    assert_select "ol li", 0
    assert_select "img[src*='/games/']", 0
  end

  test "without a video the phone shows the steps, and no picture" do
    @game.update!(how_to_play: [ "Answer fast", "Win" ])
    post submit_join_path(@room.code), params: { nickname: "Ana" }
    get room_path(@room.code)
    assert_select "[data-controller='youtube-embed']", 0
    assert_select "ol li", 2
    assert_select "img[src*='/games/']", 0
  end
end
