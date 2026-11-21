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

  def votes = Event.where(kind: "game_rated", room_id: @room.id)

  test "a player's vote is saved once per room and game, only after the game ends" do
    post submit_join_path(@room.code), params: { nickname: "Ana" }
    post rating_room_path(@room.code), params: { rating: "like" }
    assert_response :forbidden, "still playing"

    @room.update!(status: "finished")
    post rating_room_path(@room.code), params: { rating: "meh" }
    assert_response :unprocessable_entity
    post rating_room_path(@room.code), params: { rating: "like" }
    assert_response :no_content
    post rating_room_path(@room.code), params: { rating: "dislike" }
    assert_equal [ [ "like", @game.id ] ], votes.pluck(:rating, :game_id)
  end

  test "the TV and players of another room can't vote" do
    @room.update!(status: "finished")
    post rating_room_path(@room.code), params: { rating: "like" }
    assert_response :forbidden

    other = Room.create!(game: @game, status: "playing")
    post submit_join_path(other.code), params: { nickname: "Beto" }
    post rating_room_path(@room.code), params: { rating: "like" }
    assert_response :forbidden
    assert_equal 0, votes.count
  ensure
    Player.where(room_id: other&.id).delete_all
    Event.where(room_id: other&.id).delete_all
    other&.delete
  end
end
