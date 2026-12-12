class Games::DrawMyWordsChannel < ApplicationCable::Channel
  include ApplicationCable::ClaimedLoop

  STREAM_PREFIX = "draw_my_words_room_"

  # Seconds each phase lasts (drawing: a room setting). The drawing ends once every artist is done,
  # the vote once everyone has voted; the host can skip the reveal.
  VOTE_DURATION   = 30
  REVEAL_DURATION = 12
  GRACE_PERIOD    = 1.5 # after the drawing or the vote runs out, for what's still on its way
  EARLY_END_DELAY = 1
  POLL_INTERVAL   = 0.25

  def subscribed
    @room   = Room.find_by(code: params[:room_code])
    @player = find_player
    return if subscription_rejected?

    track_player_subscribed(@player)
    stream_from room_stream
    # Each screen's own view of every phase: the TV's has no secrets, the describer's phone has the picture.
    stream_from host? ? host_stream : player_stream(@player.id)

    sync
  end

  def unsubscribed
    track_player_unsubscribed(@player)
  end

  # Everything this screen may see right now: on connecting and whenever a screen asks again.
  def sync(_data = nil)
    svc = service
    transmit({ action: "state", state: host? ? svc.host_state : svc.player_state(@player.id), nicknames: nicknames_map })
    drawings = svc.drawings
    transmit({ action: "drawings", drawings: drawings }) if drawings.any?
  end

  # ── Host actions ──────────────────────────────────────────────────────────

  def start_game_loop(_data = nil)
    return unless host?

    loop_id = claim_loop
    return unless loop_id

    Thread.new do
      run_game(loop_id)
    rescue => e
      Rails.logger.error("[DrawMyWordsChannel] game loop crashed in room #{@room&.code}: #{e.message}\n#{e.backtrace.first(3).join("\n")}")
      broadcast({ action: "game_error" }) rescue nil
      @room&.update!(status: "finished") rescue nil
    end
  end

  def skip(_data = nil)
    service.skip! if host?
  end

  # Play Again: a new turn order, same settings. Clears the loop id, so a loop still running stops.
  def restart_game(_data = nil)
    return unless host?

    GameServices::DrawMyWords.new(Room.find_by(code: params[:room_code])).setup_game!
    broadcast({ action: "game_restarted" })
  end

  # ── Player actions ────────────────────────────────────────────────────────

  # A finished stroke: { id:, points: [[x, y], …], color:, size: }. Saved at once; nobody sees it
  # before the vote. A paint bucket tap comes here too, as one point with fill: true.
  def stroke_end(data)
    return unless @player

    id     = GameServices::DoodleDash.clean_stroke_id(data["id"])
    points = GameServices::DoodleDash.clean_points(data["points"], GameServices::DrawMyWords::MAX_STROKE_POINTS)
    style  = GameServices::DoodleDash.clean_style(data["color"], data["size"])
    return unless id && points && style

    stroke = style.merge("id" => id, "points" => points)
    stroke["fill"] = true if data["fill"] == true && points.size == 1
    service.save_stroke!(@player.id, stroke)
  end

  def undo(data)
    id = GameServices::DoodleDash.clean_stroke_id(data["id"])
    service.undo!(@player.id, id) if @player && id
  end

  def clear(data)
    upto = GameServices::DoodleDash.clean_stroke_id(data["upto"])
    service.clear!(@player.id, upto) if @player && upto
  end

  def done(_data = nil)
    return unless @player

    svc = service
    return unless svc.done!(@player.id)

    transmit({ action: "done_ok" })
    broadcast({ action: "progress", ids: svc.done_ids })
  end

  # A vote for a drawing's number (the drawings have no names until the reveal).
  def vote(data)
    return unless @player

    svc = service
    return unless svc.vote!(@player.id, data["number"])

    transmit({ action: "voted", number: data["number"] })
    broadcast({ action: "progress", ids: svc.voted_ids })
  end

  private

  # Get ready (first turn only) → for each turn: drawing → vote → reveal, until the turns run out or
  # too few players are left. A loop that takes over from a dead one starts a new turn.
  def run_game(loop_id)
    svc = GameServices::DrawMyWords.new(Room.find_by(code: params[:room_code]))

    if svc.room.game_state["turn"].to_i.zero?
      seconds = GameServices::Base::GET_READY_SECONDS
      phase(svc, loop_id, seconds) do
        svc.start_get_ready!(seconds)
        broadcast({ action: "get_ready", seconds: seconds })
      end or return
    end

    while !svc.over? && current_loop?(loop_id) && svc.start_turn!
      play_turn(svc, loop_id) or return
    end
    return unless current_loop?(loop_id)

    svc.finish_game!
    send_state(svc)
  end

  # False when the loop must stop.
  def play_turn(svc, loop_id)
    draw_time = svc.room.game_state["draw_time"].to_i
    phase(svc, loop_id, draw_time + GRACE_PERIOD, early: -> { svc.drawing_over? }) or return false
    return true if svc.over?

    case svc.end_drawing!
    when :void then return true
    when :vote
      phase(svc, loop_id, VOTE_DURATION + GRACE_PERIOD, early: -> { svc.all_voted? }) do
        svc.start_vote!(VOTE_DURATION)
        broadcast({ action: "drawings", drawings: svc.drawings })
      end or return false
      return true if svc.over?

      svc.end_vote!
    end

    phase(svc, loop_id, REVEAL_DURATION, early: -> { svc.skipped? }) do
      svc.start_reveal!
      broadcast({ action: "drawings", drawings: svc.drawings })
    end
  end

  # Starts a phase (the block), tells every screen, then waits for its timer, for `early`, for the
  # game to end (too few players) or for the loop to be replaced. Returns false when the loop must stop.
  def phase(svc, loop_id, seconds, early: nil)
    return false unless current_loop?(loop_id) # Play Again may have replaced this loop meanwhile

    yield if block_given?
    send_state(svc)

    deadline = monotonic_now + seconds
    while monotonic_now < deadline
      return false unless current_loop?(loop_id)
      break if svc.over?
      if early&.call
        sleep EARLY_END_DELAY
        break
      end

      sleep POLL_INTERVAL
    end
    current_loop?(loop_id)
  end

  # Every screen gets the phase on its own stream, each phone with its own secret.
  def send_state(svc)
    room = svc.room.reload
    nicknames = nicknames_map(room)
    ActionCable.server.broadcast(host_stream, { action: "state", state: svc.host_state, nicknames: nicknames })
    room.players.each do |player|
      ActionCable.server.broadcast(player_stream(player.id), { action: "state", state: svc.player_state(player.id), nicknames: nicknames })
    end
  end

  def service
    GameServices::DrawMyWords.new(@room.reload)
  end

  def host?
    @player.nil?
  end

  def room_stream
    "#{STREAM_PREFIX}#{@room.code}"
  end

  def host_stream
    "#{STREAM_PREFIX}#{@room.code}_host"
  end

  def player_stream(player_id)
    "#{STREAM_PREFIX}#{@room.code}_player_#{player_id}"
  end

  def broadcast(payload)
    ActionCable.server.broadcast(room_stream, payload)
  end

  def nicknames_map(room = @room)
    room.players.to_h { |p| [ p.id.to_s, p.nickname ] }
  end

  def monotonic_now
    Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end
end
