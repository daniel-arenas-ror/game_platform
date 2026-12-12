class Games::DrawMyWordsChannel < ApplicationCable::Channel
  def subscribed
    @room = Room.find(params[:room_id])
    @player = Player.find(params[:player_id]) rescue nil
    @service = GameServices::DrawMyWords.new(@room)

    stream_from "draw_my_words_room_#{@room.id}"
    sync
  end

  def unsubscribed
    broadcast_to_room(:disconnected, timestamp: Time.now.to_f)
  end

  def sync
    broadcast_to_room(:state_update, @service.state_for_player(@player&.id))
  end

  def tick
    @service.tick!
    broadcast_to_room(:tick, {
      seconds_left: @service.seconds_left,
      phase: @room.reload.game_state["phase"]
    })
  end

    def update_drawing(data)
      room = Room.find(params[:room_id])
      player_id = params[:player_id].to_s
      strokes = data["strokes"]

      # Save drawing to DrawMyWords::Drawing model
      turn = room.game_state["turn"].to_i
      game_id = room.game_state["game_id"]

      drawing = DrawMyWords::Drawing.find_or_initialize_by(
        room_id: room.id,
        game_id: game_id,
        turn: turn,
        player_id: player_id
      )
      drawing.strokes = strokes
      drawing.save!

      # Broadcast updated drawing to all subscribers
      broadcast_to_room(:drawing_update, {
        player_id: player_id,
        strokes: strokes,
        timestamp: Time.now.to_f
      })
    end

    def submit_vote(data)
      room = Room.find(params[:room_id])
      player_id = params[:player_id].to_s
      drawing_player_id = data["drawing_player_id"]

      # Record vote in game_state
      state = room.game_state
      state["votes"] ||= {}
      state["votes"][player_id] = drawing_player_id
      room.update!(game_state: state)

      # Broadcast vote received
      broadcast_to_room(:vote_received, {
        voter_id: player_id,
        timestamp: Time.now.to_f
      })
    end

    def skip_phase
      room = Room.find(params[:room_id])
      state = room.game_state
      state["skip"] = true
      room.update!(game_state: state)

      broadcast_to_room(:phase_skipped, timestamp: Time.now.to_f)
    end

    private

    def broadcast_to_room(action, data = {})
      ActionCable.server.broadcast("draw_my_words_room_#{params[:room_id]}", {
        action: action,
        data: data
      })
    end
end
