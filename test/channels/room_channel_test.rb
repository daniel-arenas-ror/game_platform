require "test_helper"

class RoomChannelTest < ActionCable::Channel::TestCase
  setup do
    @game   = Game.create!(name: "Mind Match", code: "mind_match", description: "x")
    @room   = Room.create!(game: @game)
    @player = @room.players.create!(nickname: "Ana")
  end

  teardown do
    Player.where(room_id: @room.id).delete_all
    [ @room, @game ].each(&:delete)
  end

  test "a player listens without counting as connected" do
    subscribe room_code: @room.code, player_id: @player.id.to_s
    assert subscription.confirmed?
    assert_has_stream "room_#{@room.code}"
    assert_equal 0, @player.reload.connections
  end

  test "rejects a player who was removed" do
    id = @player.id.to_s
    @player.destroy
    subscribe room_code: @room.code, player_id: id
    assert subscription.rejected?
  end

  def reactions = broadcasts("room_#{@room.code}_host").map { JSON.parse(_1) }

  test "a player's game reaction goes to the TV alone, with their name" do
    @room.update!(status: "playing")
    subscribe room_code: @room.code, player_id: @player.id.to_s
    assert_not_includes subscription.streams, "room_#{@room.code}_host", "phones don't hear every emoji"
    perform :react, emoji: "🔥"
    assert_equal [ { "action" => "reaction", "emoji" => "🔥", "nickname" => "Ana" } ], reactions
  end

  test "the TV hears them" do
    subscribe room_code: @room.code, player_id: ""
    assert_has_stream "room_#{@room.code}_host"
  end

  test "only the listed emojis, not too fast, only in a game, not while the host has them off" do
    subscribe room_code: @room.code, player_id: @player.id.to_s
    perform :react, emoji: "🔥"
    assert_empty reactions, "still in the lobby"

    @room.update!(status: "playing")
    subscription.instance_variable_set(:@last_reaction_at, nil)
    perform :react, emoji: "<b>x</b>"
    perform :react, emoji: "🔥"
    perform :react, emoji: "🔥" # within the cooldown
    assert_equal 1, reactions.size

    @room.update!(reactions_off: true)
    subscription.instance_variable_set(:@last_reaction_at, nil)
    perform :react, emoji: "🔥"
    assert_equal 1, reactions.size
  end

  test "a player of another room can't send to this one" do
    other = Room.create!(game: @game, status: "playing")
    stranger = other.players.create!(nickname: "Beto")
    @room.update!(status: "playing")
    subscribe room_code: @room.code, player_id: stranger.id.to_s
    perform :react, emoji: "🔥"
    assert_empty reactions
  ensure
    Player.where(room_id: other&.id).delete_all
    other&.delete
  end
end
