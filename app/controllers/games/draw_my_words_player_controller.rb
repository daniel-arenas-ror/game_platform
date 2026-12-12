class Games::DrawMyWordsPlayerController < ApplicationController
  def show
    @room = Room.find(params[:room_id])
    @game = @room.game
    @state = @room.game_state
    @player_id = params[:player_id] || session[:player_id]

    render "show"
  end
end
