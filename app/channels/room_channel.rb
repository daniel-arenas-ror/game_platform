# Room-wide news for the shared "Players" panel (shared/_room_players), on the lobby and on every
# game screen: players joining and leaving. A removed player's phone hears it here and leaves.
# It doesn't count towards a player's presence; the lobby and game channels do that.
# Also the players' emoji reactions during a game (shared/_room_reactions): they go to the TV alone.
class RoomChannel < ApplicationCable::Channel
  # Emojis a phone can send during a game (the lobby has its own, GameChannel::LOBBY_REACTIONS).
  REACTIONS = %w[👏 😂 😮 🔥 😱 🎉].freeze
  REACTION_COOLDOWN = 0.5 # seconds between two reactions from the same phone

  def self.stream_for_room(code)
    "room_#{code}"
  end

  # The TV only: phones don't need every emoji the room sends.
  def self.host_stream(code)
    "room_#{code}_host"
  end

  def subscribed
    @player = find_player
    return if subscription_rejected?

    stream_from self.class.stream_for_room(params[:room_code])
    stream_from self.class.host_stream(params[:room_code]) unless @player
  end

  # { emoji: "🔥" } from a player's phone while a game runs or at its game over, unless the host
  # turned reactions off.
  def react(data)
    emoji = data["emoji"].to_s
    return unless @player && REACTIONS.include?(emoji)

    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    return if @last_reaction_at && now - @last_reaction_at < REACTION_COOLDOWN

    @last_reaction_at = now
    return unless Room.where(_id: @player.room_id, code: params[:room_code], :status.in => %w[playing finished],
                             :reactions_off.ne => true).exists?

    ActionCable.server.broadcast(self.class.host_stream(params[:room_code]),
                                 { action: "reaction", emoji: emoji, nickname: @player.nickname })
  end
end
