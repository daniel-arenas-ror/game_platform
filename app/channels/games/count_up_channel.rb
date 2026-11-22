class Games::CountUpChannel < ApplicationCable::Channel
  include ApplicationCable::ClaimedLoop

  STREAM_PREFIX = "count_up_room_"

  RESULTS_DURATION = 6
  GRACE_PERIOD     = 0.5 # after the time limit, for taps already on their way
  EARLY_END_DELAY  = 1.0 # so the last finisher shows on the TV before the results
  POLL_INTERVAL    = 0.25

  def subscribed
    @room   = Room.find_by(code: params[:room_code])
    @player = find_player
    return if subscription_rejected?

    track_player_subscribed(@player)
    stream_from room_stream

    # A phone new to the game (it joined from the QR mid-game): every screen hears, so the TV adds its lane.
    if @player && (svc = service).join!(@player.id)
      send_state(svc)
    else
      sync
    end
  end

  def unsubscribed
    track_player_unsubscribed(@player)
  end

  # Everything this screen may see right now: on connecting and whenever a screen asks again.
  def sync(_data = nil)
    transmit({ action: "state", state: service.public_state, nicknames: nicknames_map })
  end

  # ── Host actions ──────────────────────────────────────────────────────────

  def start_game_loop(_data = nil)
    return unless host?

    loop_id = claim_loop
    return unless loop_id

    Thread.new do
      run_game(loop_id)
    rescue => e
      Rails.logger.error("[CountUpChannel] game loop crashed in room #{@room&.code}: #{e.message}\n#{e.backtrace.first(3).join("\n")}")
      broadcast({ action: "game_error" }) rescue nil
      @room&.update!(status: "finished") rescue nil
    end
  end

  def restart_game(_data = nil)
    return unless host?

    GameServices::CountUp.new(Room.find_by(code: params[:room_code])).setup_game!
    broadcast({ action: "game_restarted" })
  end

  # ── Player actions ────────────────────────────────────────────────────────

  # { number: 7 }. The phone hears how it went; every screen hears a step forward.
  def tap(data)
    return unless @player

    result, found = service.tap!(@player.id, data["number"])
    pid = @player.id.to_s
    transmit({ action: "tap_result", result: result.to_s, number: data["number"].to_i, found: found,
               frozen_seconds: (GameServices::CountUp::FREEZE_SECONDS if result == :wrong) }.compact)
    return unless %i[right finished].include?(result)

    progress = { action: "progress", player_id: pid, found: found }
    if result == :finished
      state = @room.reload.game_state
      progress.merge!(place: state["finish_order"].to_a.index(pid).to_i + 1, time: state.dig("finish_times", pid))
    end
    broadcast(progress)
  end

  private

  # Get ready (first round only) → for each round: race → results. Then game over. A loop that
  # takes over from a dead one replays the current round.
  def run_game(loop_id)
    svc   = GameServices::CountUp.new(Room.find_by(code: params[:room_code]))
    state = svc.room.game_state

    if state["round"].to_i.zero?
      seconds = GameServices::Base::GET_READY_SECONDS
      phase(svc, loop_id, seconds) do
        svc.start_get_ready!(seconds)
        broadcast({ action: "get_ready", seconds: seconds })
      end or return
    end

    ([ state["round"].to_i, 1 ].max..state["total_rounds"].to_i).each do |round|
      seconds = GameServices::CountUp.round_seconds(state["grid_size"].to_i) + GRACE_PERIOD
      phase(svc, loop_id, seconds, early: -> { svc.all_finished? }) { svc.start_round!(round) } or return
      phase(svc, loop_id, RESULTS_DURATION) { svc.score_round! } or return
    end

    return unless current_loop?(loop_id)

    svc.finish_game!
    send_state(svc)
  end

  # Starts a phase (the block), tells every screen, then waits for its timer, for `early` or for
  # the loop to be replaced. Returns false when the loop must stop.
  def phase(svc, loop_id, seconds, early: nil)
    return false unless current_loop?(loop_id) # Play Again may have replaced this loop meanwhile

    yield
    send_state(svc)

    deadline = monotonic_now + seconds
    while monotonic_now < deadline
      return false unless current_loop?(loop_id)
      if early&.call
        sleep EARLY_END_DELAY
        break
      end

      sleep POLL_INTERVAL
    end
    current_loop?(loop_id)
  end

  def send_state(svc)
    svc.room.reload
    broadcast({ action: "state", state: svc.public_state, nicknames: nicknames_map(svc.room) })
  end

  def service
    GameServices::CountUp.new(@room.reload)
  end

  def host?
    @player.nil?
  end

  def room_stream
    "#{STREAM_PREFIX}#{@room.code}"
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
