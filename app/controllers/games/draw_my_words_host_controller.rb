class Games::DrawMyWordsHostController < ApplicationController
  def show
    @room = Room.find(params[:room_id])
    @game = @room.game
    @state = @room.game_state

    render "show"
  end
end
