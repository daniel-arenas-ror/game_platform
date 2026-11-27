class Games::DrawImpostorChannel < ApplicationCable::Channel
  include ApplicationCable::ClaimedLoop

  STREAM_PREFIX = "draw_impostor_room_"

  # Seconds each phase lasts (drawing: a room setting). The host can skip a drawing on show and the
  # discussion; the vote ends once everyone has voted.
  GALLERY_EACH        = 6 # per drawing (the TV replays it in under 3)
  DISCUSSION_DURATION = 10 # the drawings stay on the TV and the phones through the vote
  VOTE_DURATION       = 30
  VERDICT_DURATION    = 12 # the TV takes 6 to get to the result (draw_impostor/verdict.js)
  GRACE_PERIOD        = 1.5 # after the drawing or the vote runs out, for what's still on its way
  EARLY_END_DELAY     = 1
  POLL_INTERVAL       = 0.25

  def subscribed
    @room   = Room.find_by(code: params[:room_code])
    @player = find_player
    return if subscription_rejected?

    track_player_subscribed(@player)
    stream_from room_stream
    # Each screen's own view of every phase: the TV's has no secrets, a phone's has its sentence.
    stream_from host? ? host_stream : player_stream(@player.id)

    sync
  end

  def unsubscribed
    track_player_unsubscribed(@player)
  end

  # Everything this screen may see right now: on connecting and whenever a screen asks again.
  def sync(_data = nil)
    svc   = service
    phase = svc.room.game_state["phase"]
    transmit({ action: "state", state: host? ? svc.host_state : svc.player_state(@player.id), nicknames: nicknames_map })
    transmit({ action: "drawings", drawings: svc.drawings }) if %w[gallery discussion vote verdict game_over].include?(phase)
  end

  # ── Host actions ──────────────────────────────────────────────────────────

  def start_game_loop(_data = nil)
    return unless host?

    loop_id = claim_loop
    return unless loop_id

    Thread.new do
      run_game(loop_id)
    rescue => e
      Rails.logger.error("[DrawImpostorChannel] game loop crashed in room #{@room&.code}: #{e.message}\n#{e.backtrace.first(3).join("\n")}")
      broadcast({ action: "game_error" }) rescue nil
      @room&.update!(status: "finished") rescue nil
    end
  end

  def skip(_data = nil)
    service.skip! if host?
  end

  # Play Again: a new impostor, same settings. Clears the loop id, so a loop still running stops.
  def restart_game(_data = nil)
    return unless host?

    GameServices::DrawImpostor.new(Room.find_by(code: params[:room_code])).setup_game!
    broadcast({ action: "game_restarted" })
  end

  # ── Player actions ────────────────────────────────────────────────────────

  # A finished stroke: { id:, points: [[x, y], …], color:, size: }. Saved at once; nobody sees it
  # before the gallery (but for the impostor's peek).
  def stroke_end(data)
    return unless @player

    id     = GameServices::DoodleDash.clean_stroke_id(data["id"])
    points = GameServices::DoodleDash.clean_points(data["points"], GameServices::DrawImpostor::MAX_STROKE_POINTS)
    style  = GameServices::DoodleDash.clean_style(data["color"], data["size"])
    return unless id && points && style

    service.save_stroke!(@player.id, style.merge("id" => id, "points" => points))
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
    result = svc.done!(@player.id)
    return unless result

    transmit({ action: result == :fake ? "fake_done_ok" : "done_ok" })
    broadcast({ action: "progress", ids: svc.done_ids })
  end

  # The impostor's one peek of the game. Only that phone hears about it.
  def peek(data)
    return unless @player

    result, strokes = service.peek!(@player.id, data["target_id"])
    case result
    when :peek
      transmit({ action: "peek", target_id: data["target_id"].to_s, strokes: strokes, seconds: GameServices::DrawImpostor::PEEK_SECONDS })
    when :blank
      transmit({ action: "peek_blank", target_id: data["target_id"].to_s })
    end
  end

  def vote(data)
    return unless @player

    svc = service
    return unless svc.vote!(@player.id, data["target_id"])

    transmit({ action: "voted", target_id: data["target_id"].to_s })
    broadcast({ action: "progress", ids: svc.voted_ids })
  end

  private

  # Get ready (first round only) → for each round: drawing → gallery → discussion → vote → verdict,
  # until a side wins. A loop that takes over from a dead one starts a new round.
  def run_game(loop_id)
    svc = GameServices::DrawImpostor.new(Room.find_by(code: params[:room_code]))

    if svc.room.game_state["round"].to_i.zero?
      seconds = GameServices::Base::GET_READY_SECONDS
      phase(svc, loop_id, seconds) do
        svc.start_get_ready!(seconds)
        broadcast({ action: "get_ready", seconds: seconds })
      end or return
    end

    until svc.winner
      play_round(svc, loop_id) or return
    end
    return unless current_loop?(loop_id)

    svc.finish_game!
    send_state(svc)
  end

  # False when the loop must stop. A round left early (someone leaving decided the game) is true.
  def play_round(svc, loop_id)
    draw_time = svc.room.game_state["draw_time"].to_i
    letters   = nil
    phase(svc, loop_id, draw_time + GRACE_PERIOD, early: -> { svc.drawing_over? },
          each_poll: -> { letters = send_letters(svc, letters) }) { svc.start_round! } or return false
    return true if svc.winner

    svc.start_gallery!
    svc.gallery_size.times do |index|
      phase(svc, loop_id, GALLERY_EACH, early: -> { svc.skipped? }) do
        broadcast({ action: "drawing", drawing: svc.show_drawing!(index) })
      end or return false
      return true if svc.winner
    end

    phase(svc, loop_id, DISCUSSION_DURATION, early: -> { svc.skipped? }) { svc.start_discussion!(DISCUSSION_DURATION) } or return false
    return true if svc.winner

    phase(svc, loop_id, VOTE_DURATION + GRACE_PERIOD, early: -> { svc.all_voted? }) { svc.start_vote!(VOTE_DURATION) } or return false
    return true if svc.winner

    svc.end_vote!
    phase(svc, loop_id, VERDICT_DURATION)
  end

  # Starts a phase (the block), tells every screen, then waits for its timer, for `early`, for a
  # winner (a player leaving can end the game at any time) or for the loop to be replaced.
  # Returns false when the loop must stop.
  def phase(svc, loop_id, seconds, early: nil, each_poll: nil)
    return false unless current_loop?(loop_id) # Play Again may have replaced this loop meanwhile

    yield if block_given?
    send_state(svc)
    verdict = svc.room.game_state["phase"] == "verdict" # one that settles the game still shows in full

    deadline = monotonic_now + seconds
    while monotonic_now < deadline
      return false unless current_loop?(loop_id)
      break if !verdict && svc.winner
      if early&.call
        sleep EARLY_END_DELAY
        break
      end

      each_poll&.call
      sleep POLL_INTERVAL
    end
    current_loop?(loop_id)
  end

  # The impostor's phone hears each new letter; nobody else does.
  def send_letters(svc, last)
    sentence = svc.masked_sentence
    if sentence != last
      ActionCable.server.broadcast(player_stream(svc.impostor_id), { action: "letters", sentence: sentence })
    end
    sentence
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
    GameServices::DrawImpostor.new(@room.reload)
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
