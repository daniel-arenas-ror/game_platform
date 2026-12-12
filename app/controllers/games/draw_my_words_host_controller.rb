class Games::DrawMyWordsHostController < ApplicationController
  def show
    @room = Room.find(params[:room_id])
    @game = @room.game
    @service = GameServices::DrawMyWords.new(@room)
    @state = @service.public_state
    render "show"
  end

  def config
    @room = Room.find(params[:room_id])
    rounds = params[:rounds].to_i.clamp(2, 8)
    time = params[:time_per_turn].to_i

    service = GameServices::DrawMyWords.new(@room)
    service.setup_game!(total_rounds: rounds, time_per_turn: time)
    service.start_describe_phase!(time)

    ActionCable.server.broadcast("draw_my_words_room_#{@room.id}", {
      action: "game_started",
      state: service.public_state
    })
    head :ok
  end

  def tick
    @room = Room.find(params[:room_id])
    service = GameServices::DrawMyWords.new(@room)
    service.tick!

    ActionCable.server.broadcast("draw_my_words_room_#{@room.id}", {
      action: "tick",
      state: service.public_state,
      seconds_left: service.seconds_left
    })
    head :ok
  end
end
