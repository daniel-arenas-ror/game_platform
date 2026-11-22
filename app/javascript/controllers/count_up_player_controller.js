import { Controller } from "@hotwired/stimulus"
import consumer from "channels/consumer"
import { t, num, placeTitle } from "controllers/shared/i18n"
import { celebrateWin, isTopScore, pop } from "controllers/shared/celebration"
import { showGetReady, hideGetReady, secondsUntil } from "controllers/shared/get_ready"
import { startCountdown, stopCountdown } from "controllers/haunted_house/common"
import { CountUpSounds } from "controllers/count_up/sounds"

const FREEZE_MARGIN_MS = 100 // a touch longer than the server's freeze, so the next tap isn't refused
const ACK_TIMEOUT_MS   = 1500 // a tap's answer that never came: send the next one anyway
const TEXT_SIZE = { 3: "text-6xl", 4: "text-5xl", 5: "text-4xl" }

// A phone: the round's grid; tap 1, 2, 3… in order. The phone answers a tap at once (it knows the
// grid and its own progress) and the server, which checks every tap, has the last word (tap_result).
// A wrong tap freezes the grid for a moment. Taps go to the server one at a time (the next once the
// last is answered): ActionCable may run two messages from one phone at once, and "2" handled
// before "1" would count as a wrong tap.
export default class extends Controller {
  static values  = { roomCode: String, playerId: String }
  static targets = [
    "phaseMessage", "messageTitle", "messageHint", "messagePoints",
    "phaseGrid", "next", "found", "countdown", "grid", "freeze",
    "phaseGameOver", "gameOverTitle", "gameOverPoints"
  ]

  connect() {
    this.state = null
    this.round = null
    this.found = 0
    this.frozenUntil = 0
    this.queue = []
    this.sounds = new CountUpSounds()
    this.keepAwake()

    this.channel = consumer.subscriptions.create(
      { channel: "Games::CountUpChannel", room_code: this.roomCodeValue, player_id: this.playerIdValue },
      {
        rejected: () => window.location.reload(),
        received: (data) => this.handleMessage(data)
      }
    )
  }

  disconnect() {
    document.removeEventListener("visibilitychange", this.onVisible)
    stopCountdown(this.countdownTarget)
    hideGetReady()
    clearTimeout(this.freezeTimer)
    clearTimeout(this.ackTimer)
    this.sounds.close()
    this.wakeLock?.release().catch(() => {})
    this.channel?.unsubscribe()
  }

  handleMessage(data) {
    switch (data.action) {
      case "state":          this.onState(data.state); break
      case "get_ready":      showGetReady(data.seconds); break
      case "tap_result":     this.onTapResult(data); break
      case "progress":       this.onProgress(data); break
      case "player_left":    this.channel.perform("sync", {}); break
      case "game_restarted": window.location.reload(); break
      case "game_changed":   window.location.href = `/rooms/${this.roomCodeValue}`; break
    }
  }

  get me() { return this.playerIdValue }

  // ── Taps ──────────────────────────────────────────────────────────────────

  tap(event) {
    if (this.state?.phase !== "playing" || this.finished() || performance.now() < this.frozenUntil) return

    const cell = event.currentTarget
    const number = Number(cell.dataset.number)
    if (number <= this.found) return // already found: nothing happens

    if (number === this.found + 1) {
      this.found += 1
      navigator.vibrate?.(10)
      this.sounds.tap(this.found / this.state.cells)
      cell.animate([ { scale: 0.85 }, { scale: 1 } ], { duration: 140, easing: "ease-out" })
      this.renderGrid()
      pop(this.nextTarget)
      if (this.finished()) { this.sounds.finished(); this.render(); pop(this.messageTitleTarget) }
    } else {
      navigator.vibrate?.([ 60, 40, 60 ])
      this.sounds.wrong()
      cell.animate([ { backgroundColor: "#ef4444" }, { backgroundColor: "" } ], { duration: 500 })
      this.freeze(1000)
    }
    this.send(number)
  }

  send(number) {
    this.queue.push(number)
    if (!this.sending) this.sendNext()
  }

  sendNext() {
    clearTimeout(this.ackTimer)
    const number = this.queue.shift()
    this.sending = number !== undefined
    if (!this.sending) return

    this.channel.perform("tap", { number })
    this.ackTimer = setTimeout(() => this.sendNext(), ACK_TIMEOUT_MS)
  }

  // The server's word on a tap. When it refused one the phone counted (it was still frozen there),
  // the phone follows it, once nothing else is on its way.
  onTapResult({ result, found, frozen_seconds: frozen }) {
    if (result === "wrong") this.freeze(frozen * 1000)
    const refused = [ "wrong", "frozen", "found" ].includes(result)
    if (refused && this.queue.length === 0 && typeof found === "number" && found !== this.found) {
      this.found = found
      this.renderGrid()
      this.render()
    }
    this.sendNext()
  }

  onProgress({ player_id, place, time }) {
    if (player_id !== this.me || !place || !this.state) return
    this.state.finish_order = [ ...new Set([ ...(this.state.finish_order || []), this.me ]) ]
    this.state.finish_times = { ...this.state.finish_times, [this.me]: time }
    this.render()
  }

  freeze(ms) {
    this.frozenUntil = performance.now() + ms + FREEZE_MARGIN_MS
    this.freezeTarget.classList.remove("hidden")
    clearTimeout(this.freezeTimer)
    this.freezeTimer = setTimeout(() => this.freezeTarget.classList.add("hidden"), ms + FREEZE_MARGIN_MS)
  }

  // ── State ─────────────────────────────────────────────────────────────────

  onState(state) {
    const previous = this.state?.phase
    const server   = state.progress?.[this.me] ?? 0
    if (state.round !== this.round) {
      this.round = state.round
      this.found = server
      this.frozenUntil = 0
      this.queue = []
      this.sending = false
      this.freezeTarget.classList.add("hidden")
      this.state = state
      this.buildGrid()
    } else {
      this.found = Math.max(this.found, server) // taps still on their way count
      this.state = state
    }

    if (state.phase === "get_ready") { if (!previous) showGetReady(secondsUntil(state.ready_ends_at)) }
    else hideGetReady()

    if (state.phase === "playing") startCountdown(this.countdownTarget, state.seconds_left)
    else stopCountdown(this.countdownTarget)

    this.render()
    if (previous && previous !== state.phase && state.phase === "game_over" && isTopScore(state.scores, this.me)) {
      celebrateWin(this.gameOverTitleTarget)
    }
  }

  finished() {
    return (this.state?.finish_order || []).includes(this.me) || (this.state?.cells > 0 && this.found >= this.state.cells)
  }

  // ── Rendering ─────────────────────────────────────────────────────────────

  render() {
    const { phase } = this.state
    const grid = phase === "playing" && !this.finished()
    this.phaseGridTarget.classList.toggle("hidden", !grid)
    this.phaseMessageTarget.classList.toggle("hidden", grid || phase === "game_over")
    this.phaseGameOverTarget.classList.toggle("hidden", phase !== "game_over")

    const points = t("shared.pts", { points: num(this.myPoints()) })
    this.messagePointsTarget.textContent  = points
    this.gameOverPointsTarget.textContent = points

    if (grid) this.renderGrid()
    else if (phase === "game_over") this.showGameOver()
    else this.showMessage()
  }

  buildGrid() {
    const { grid = [], grid_size: size = 5 } = this.state
    this.gridTarget.style.gridTemplateColumns = `repeat(${size}, minmax(0, 1fr))`
    this.gridTarget.replaceChildren(...grid.map((number) => {
      const cell = document.createElement("button")
      cell.type = "button"
      cell.dataset.number = number
      cell.dataset.action = "pointerdown->count-up-player#tap"
      cell.textContent = number
      cell.className = `rounded-xl font-black tabular-nums transition-colors cursor-pointer ${TEXT_SIZE[size] || "text-4xl"}`
      return cell
    }))
    this.renderGrid()
  }

  // Found numbers fade out, unless the host picked Hard.
  renderGrid() {
    const marked = !this.state?.hard
    this.gridTarget.querySelectorAll("button").forEach((cell) => {
      const done = marked && Number(cell.dataset.number) <= this.found
      cell.classList.toggle("bg-slate-800", !done)
      cell.classList.toggle("text-white", !done)
      cell.classList.toggle("bg-slate-900", done)
      cell.classList.toggle("text-slate-700", done)
    })
    const cells = this.state?.cells || 0
    this.nextTarget.textContent  = Math.min(this.found + 1, cells)
    this.foundTarget.textContent = `${this.found} / ${cells}`
  }

  showMessage() {
    const { phase, round_scores: won = {}, finish_order: order = [], finish_times: times = {}, cells } = this.state
    const place = order.indexOf(this.me) + 1
    const finish = place
      ? t("count_up.your_place", { place, seconds: tenths(times[this.me]) })
      : t("count_up.not_finished", { found: this.found, cells })

    const messages = {
      playing: [ t("count_up.finished"), place ? finish : t("count_up.wait_others") ],
      results: [ `+${num(won[this.me] || 0)}`, finish ]
    }
    const [ title, hint ] = messages[phase] ?? [ t("count_up.get_ready"), t("count_up.look_tv") ]
    this.messageTitleTarget.textContent = title
    this.messageHintTarget.textContent  = hint
  }

  showGameOver() {
    const scores = Object.values(this.state.scores || {})
    this.gameOverTitleTarget.textContent = placeTitle(1 + scores.filter((points) => points > this.myPoints()).length)
  }

  myPoints() {
    return this.state.scores?.[this.me] ?? 0
  }

  // The screen stays on during the game.
  async keepAwake() {
    if (!("wakeLock" in navigator)) return
    const request = async () => { try { this.wakeLock = await navigator.wakeLock.request("screen") } catch {} }
    this.onVisible = () => { if (document.visibilityState === "visible") request() }
    document.addEventListener("visibilitychange", this.onVisible)
    request()
  }
}

// 15.49 → "15.5", in the room's number format.
function tenths(seconds) {
  return num(Math.round((seconds || 0) * 10) / 10)
}
