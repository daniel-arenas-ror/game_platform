require "test_helper"

class Games::SequenceMemoryChannelTest < ActionCable::Channel::TestCase
  setup do
    @game = Game.create!(name: "Sequence Memory", code: "sequence_memory", description: "Repeat it")
    @room = Room.create!(game: @game, game_state: { "total_rounds" => "1" })
    @ana  = @room.players.create!(nickname: "Ana")
    GameServices::SequenceMemory.new(@room).setup_game!
  end

  teardown do
    Player.where(room_id: @room.id).delete_all
    Event.where(room_id: @room.id).delete_all
    @room.delete
    @game.delete
  end

  test "the game opens with the get-ready countdown before the first sequence" do
    silence_warnings { GameServices::Base.const_set(:GET_READY_SECONDS, 0.05) }
    subscribe(room_code: @room.code, player_id: "")
    perform :start_game_loop

    Timeout.timeout(5) { sleep 0.02 until broadcasts("sequence_memory_room_#{@room.code}").size >= 2 }
    first, second = broadcasts("sequence_memory_room_#{@room.code}").first(2).map { JSON.parse(_1) }
    assert_equal({ "action" => "get_ready", "seconds" => 0.05 }, first)
    assert_equal "show_sequence", second["action"]
    assert @room.reload.game_state["ready_ends_at"]
  ensure
    silence_warnings { GameServices::Base.const_set(:GET_READY_SECONDS, 5) }
  end
end
