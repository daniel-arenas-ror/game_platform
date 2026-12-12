class Games::DrawMyWordsPlayerController < ApplicationController
  def show
    @room = Room.find(params[:room_id])
    @game = @room.game
    @state = @room.game_state
    @player_id = params[:player_id] || session[:player_id]
    render "show"
  end

  def drawing
    @room = Room.find(params[:room_id])
    player_id = params[:player_id]
    strokes = params[:strokes] || []

    drawing = DrawMyWords::Drawing.find_or_initialize_by(
      room_id: @room.id,
      game_id: @room.game_state["game_id"],
      turn: @room.game_state["turn"],
      player_id: player_id
    )
    drawing.strokes ||= []
    drawing.strokes.concat(strokes)
    drawing.save!

    ActionCable.server.broadcast("draw_my_words_room_#{@room.id}", {
      action: "drawing_update",
      player_id: player_id,
      strokes: strokes
    })
    head :ok
  end

  def vote
    @room = Room.find(params[:room_id])
    player_id = params[:player_id]
    drawing_player_id = params[:drawing_player_id]

    state = @room.game_state
    state["votes"] ||= {}
    state["votes"][player_id] = drawing_player_id
    @room.update!(game_state: state)

    ActionCable.server.broadcast("draw_my_words_room_#{@room.id}", {
      action: "vote_received",
      voter_id: player_id
    })
    head :ok
  end

  def done
    @room = Room.find(params[:room_id])
    head :ok
  end
end
