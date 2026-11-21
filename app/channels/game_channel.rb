class GameChannel < ApplicationCable::Channel
  # Emojis a phone can send from the lobby; they float up on the TV (game_subscription_controller).
  LOBBY_REACTIONS = %w[👋 🎉 😂 🔥 😍 🙌].freeze
  REACTION_COOLDOWN = 0.3 # seconds between two reactions from the same phone

  def subscribed
    @player = find_player
    return if subscription_rejected?

    track_player_subscribed(@player)
    stream_from "game_#{params[:room_code]}"
  end

  def unsubscribed
    track_player_unsubscribed(@player)
  end

  # { emoji: "🎉" } from a player's phone while the room waits in the lobby.
  def react(data)
    return unless @player

    emoji = data["emoji"].to_s
    return unless LOBBY_REACTIONS.include?(emoji)

    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    return if @last_reaction_at && now - @last_reaction_at < REACTION_COOLDOWN

    @last_reaction_at = now
    return unless Room.where(code: params[:room_code], status: "lobby", :reactions_off.ne => true).exists?

    ActionCable.server.broadcast("game_#{params[:room_code]}",
                                 { action: "reaction", emoji: emoji, player_id: @player.id.to_s, nickname: @player.nickname })
  end
end
