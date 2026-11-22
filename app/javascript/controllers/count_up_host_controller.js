import { Controller } from "@hotwired/stimulus"
import consumer from "channels/consumer"
import { t, num } from "controllers/shared/i18n"
import { avatarHtml } from "controllers/shared/avatar"
import { escapeHtml } from "controllers/shared/html"
import { confetti } from "controllers/shared/celebration"
import { showGetReady, hideGetReady, secondsUntil } from "controllers/shared/get_ready"
import { startCountdown, stopCountdown } from "controllers/haunted_house/common"
import { CountUpSounds } from "controllers/count_up/sounds"

const MEDALS = [ "🥇", "🥈", "🥉" ]
const COMPACT_FROM = 12 // players: from here the lanes get smaller text

// The TV: a race, one lane per player, each avatar moving along as its phone finds the numbers.
// The server sends the state on every phase change ("state") and every right tap ("progress").
export default class extends Controller {
  static values  = { roomCode: String }
  static targets = [ "soundButton", "roundLabel", "countdown", "status", "lanes", "results", "resultsTitle", "resultsBoard",
                     "phaseGameOver", "finalBoard" ]

  connect() {
    this.state     = null
    this.nicknames = {}
    this.sounds    = new CountUpSounds()
    this.soundLabel = this.soundButtonTarget.textContent.trim().replace(/^\S+\s*/, "")

    this.channel = consumer.subscriptions.create(
      { channel: "Games::CountUpChannel", room_code: this.roomCodeValue, player_id: "" },
      {
        connected: () => this.channel.perform("start_game_loop", {}),
        received:  (data) => this.handleMessage(data)
      }
    )
  }

  disconnect() {
    stopCountdown(this.countdownTarget)
    hideGetReady()
    this.sounds.close()
    this.channel?.unsubscribe()
  }

  handleMessage(data) {
    switch (data.action) {
      case "state":          this.onState(data); break
      case "get_ready":      showGetReady(data.seconds); break
      case "progress":       this.onProgress(data); break
      case "player_left":    this.channel.perform("sync", {}); break
      case "game_restarted": window.location.reload(); break
      case "game_changed":   window.location.href = `/rooms/${this.roomCodeValue}`; break
      case "game_error":     this.statusTarget.textContent = t("count_up.error"); break
    }
  }

  toggleSound() {
    const on = this.sounds.toggle()
    this.soundButtonTarget.textContent = `${on ? "🔊" : "🔇"} ${this.soundLabel}`
    this.soundButtonTarget.classList.toggle("opacity-50", !on)
  }

  restart(event) {
    event.currentTarget.disabled = true
    this.channel.perform("restart_game", {})
  }

  onState({ state, nicknames }) {
    const previous = this.state?.phase
    this.state     = state
    this.nicknames = nicknames || {}

    // A TV that opens or reloads during the countdown shows what's left of it.
    if (state.phase === "get_ready") { if (!previous) showGetReady(secondsUntil(state.ready_ends_at)) }
    else hideGetReady()

    this.roundLabelTarget.textContent = state.round ? t("shared.round_of", { round: state.round, total: state.total_rounds }) : ""
    if (state.phase === "playing") startCountdown(this.countdownTarget, state.seconds_left)
    else stopCountdown(this.countdownTarget)

    this.renderStatus()
    this.renderLanes()
    this.renderResults()
    this.phaseGameOverTarget.classList.toggle("hidden", state.phase !== "game_over")
    if (state.phase === "game_over") this.finalBoardTarget.innerHTML = this.totalsHtml()

    if (!previous || previous === state.phase) return
    if (state.phase === "playing") this.sounds.go()
    if (state.phase === "game_over") { this.sounds.win(); confetti(80) }
  }

  onProgress({ player_id, found, place, time }) {
    if (!this.state) return
    this.state.progress = { ...this.state.progress, [player_id]: found }
    if (place) {
      this.sounds.someoneFinished(place)
      this.state.finish_order = [ ...new Set([ ...(this.state.finish_order || []), player_id ]) ]
      this.state.finish_times = { ...this.state.finish_times, [player_id]: time }
    }
    this.updateLane(player_id, true)
    this.renderStatus()
  }

  // ── Rendering ─────────────────────────────────────────────────────────────

  // Players the TV has a name for, in the order they joined (the lanes never jump around).
  players() {
    return Object.keys(this.state.scores || {}).filter((id) => this.nicknames[id])
  }

  renderStatus() {
    const { phase, cells, finish_order: done = [] } = this.state
    const messages = {
      playing: done.length
        ? t("count_up.finished_count", { done: done.length, total: this.players().length })
        : t("count_up.race", { cells }),
      results: t("count_up.round_results", { round: this.state.round })
    }
    this.statusTarget.textContent = messages[phase] ?? (phase === "game_over" ? "" : t("count_up.get_ready"))
  }

  renderLanes() {
    const text = this.players().length >= COMPACT_FROM ? "text-sm" : "text-lg"
    this.lanesTarget.classList.toggle("gap-2", this.players().length < COMPACT_FROM)
    this.lanesTarget.classList.toggle("gap-1", this.players().length >= COMPACT_FROM)
    this.lanesTarget.innerHTML = this.players().map((id) => {
      const name = this.nicknames[id]
      return `<div data-lane="${escapeHtml(id)}" class="flex items-center gap-4 flex-1 min-h-4 max-h-16 ${text}">
        <div class="flex w-48 shrink-0 items-center gap-2 h-full">
          <span class="min-w-0 truncate font-bold">${escapeHtml(name)}</span>
        </div>
        <div class="relative flex-1 h-full rounded-full bg-slate-800">
          <div data-fill class="absolute inset-y-0 left-0 rounded-full bg-fuchsia-500/30 transition-[width] duration-300"></div>
          <div aria-hidden="true" class="absolute inset-y-1 right-3 w-1 rounded-full bg-slate-500"></div>
          <div data-runner class="absolute inset-y-0.5 aspect-square -translate-x-1/2 transition-[left] duration-300">${avatarHtml(name, "size-full")}</div>
        </div>
        <span data-note class="w-32 shrink-0 text-right font-black tabular-nums"></span>
      </div>`
    }).join("")
    this.players().forEach((id) => this.updateLane(id))
  }

  // moved: a step forward just now (a little hop on the runner).
  updateLane(id, moved = false) {
    const lane = this.lanesTarget.querySelector(`[data-lane="${CSS.escape(id)}"]`)
    if (!lane) return

    const { cells = 1, progress = {}, finish_order: order = [], finish_times: times = {} } = this.state
    const share = Math.min(1, (progress[id] || 0) / cells)
    lane.querySelector("[data-fill]").style.width = `${share * 100}%`
    const runner = lane.querySelector("[data-runner]")
    runner.style.left = `calc(1.5rem + (100% - 3rem) * ${share})`
    if (moved) runner.animate([ { scale: 1 }, { scale: 1.25 }, { scale: 1 } ], { duration: 220, easing: "ease-out" })

    const place = order.indexOf(id) + 1
    lane.querySelector("[data-note]").textContent = place
      ? `${MEDALS[place - 1] || `#${place}`} ${t("count_up.seconds", { seconds: tenths(times[id]) })}`
      : `${Math.round(share * 100)}%`
  }

  renderResults() {
    const showing = this.state.phase === "results"
    this.resultsTarget.classList.toggle("hidden", !showing)
    if (!showing) return

    const { finish_order: order = [], finish_times: times = {}, progress = {}, round_scores: won = {}, cells } = this.state
    const ids = this.players()
    const rows = [ ...order.filter((id) => ids.includes(id)), ...ids.filter((id) => !order.includes(id))
      .sort((a, b) => (progress[b] || 0) - (progress[a] || 0)) ]

    this.resultsTitleTarget.textContent = t("count_up.round_results", { round: this.state.round })
    this.resultsBoardTarget.innerHTML = rows.slice(0, 10).map((id) => {
      const place = order.indexOf(id) + 1
      const detail = place ? t("count_up.seconds", { seconds: tenths(times[id]) }) : `${progress[id] || 0} / ${cells}`
      return this.rowHtml(id, place ? (MEDALS[place - 1] || `#${place}`) : "—", detail, `+${num(won[id] || 0)}`)
    }).join("")
    // One row after another, first place first.
    ;[ ...this.resultsBoardTarget.children ].forEach((row, i) => row.animate(
      [ { opacity: 0, transform: "translateY(12px)" }, { opacity: 1, transform: "none" } ],
      { duration: 250, delay: i * 90, fill: "backwards", easing: "ease-out" }))
  }

  totalsHtml() {
    const scores = this.state.scores || {}
    return this.players().sort((a, b) => scores[b] - scores[a])
      .map((id, i) => this.rowHtml(id, MEDALS[i] || `#${i + 1}`, "", t("shared.pts", { points: num(scores[id]) })))
      .join("")
  }

  rowHtml(id, place, detail, points) {
    const name = this.nicknames[id]
    return `<div class="flex items-center gap-3 rounded-xl border border-slate-700 bg-slate-800 px-4 py-2 text-xl">
      <span class="w-10 text-center font-black">${place}</span>
      ${avatarHtml(name, "size-9")}
      <span class="flex-1 min-w-0 truncate font-bold">${escapeHtml(name)}</span>
      <span class="text-slate-400 font-semibold tabular-nums">${escapeHtml(detail)}</span>
      <span class="w-28 text-right font-black text-fuchsia-300 tabular-nums">${escapeHtml(points)}</span>
    </div>`
  }
}

// 15.49 → "15.5", in the room's number format.
function tenths(seconds) {
  return num(Math.round((seconds || 0) * 10) / 10)
}
