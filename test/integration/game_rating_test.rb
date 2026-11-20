require "test_helper"

# shared/_game_rating: players' phones ask "did you like it?" when any game ends; the TV doesn't.
class GameRatingTest < ActionDispatch::IntegrationTest
  CARD = "section[data-controller=game-rating]".freeze

  setup do
    @game = Game.create!(name: "Count Birds", code: "count_birds", description: "x", slug: "count-birds-#{SecureRandom.hex(3)}")
    @room = Room.create!(game: @game, status: "playing")
  end

  teardown do
    Player.where(room_id: @room.id).delete_all
    Event.where(room_id: @room.id).delete_all
    Room.where(id: @room.id).delete_all
    Game.where(id: @game.id).delete_all
  end

  test "a player's game screen has the card, hidden until the game ends, with both votes and the social links" do
    post submit_join_path(@room.code), params: { nickname: "Ana" }
    get playing_room_path(@room.code)

    assert_select "#{CARD}[hidden][data-game-rating-finished-value=false]" do
      assert_select "h2", "Did you like Count Birds?"
      assert_select "button[data-rating=like]"
      assert_select "button[data-rating=dislike]"
      assert_select "a[href=?][target=_blank]", SeoHelper::SOCIAL_LINKS[:instagram]
      assert_select "a[href=?][target=_blank]", SeoHelper::SOCIAL_LINKS[:facebook]
    end
    params = JSON.parse(css_select(CARD).first["data-game-rating-params-value"])
    assert_equal({ "game" => @game.slug, "room_code" => @room.code }, params.slice("game", "room_code"))
    assert_not params.values.include?("Ana"), "never a nickname"
  end

  test "a phone that opens on the game-over screen shows it straight away" do
    post submit_join_path(@room.code), params: { nickname: "Ana" }
    @room.update!(status: "finished")
    get playing_room_path(@room.code)
    assert_select "#{CARD}[data-game-rating-finished-value=true]"
  end

  test "the TV doesn't get it" do
    get playing_room_path(@room.code)
    assert_select CARD, 0
  end
end
