require "test_helper"

# A game with a YouTube video gets a small "Watch how to play" link in the lobby, on the TV and the
# phones, opening YouTube in a new tab. Games without a video show nothing.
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

  test "a player's phone gets it too, in the room's language" do
    @game.update!(video_url: "https://youtu.be/dQw4w9WgXcQ")
    @room.update!(locale: "es")
    post submit_join_path(@room.code), params: { nickname: "Ana" }
    get room_path(@room.code)
    assert_select link, text: /Mira cómo se juega/
  end
end
