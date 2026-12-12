import { Controller } from "@hotwired/stimulus"
import consumer from "channels/consumer"
import { t } from "controllers/shared/i18n"
import { avatar, avatarHtml } from "controllers/shared/avatar"
import { escapeHtml } from "controllers/shared/html"
import { confetti, pop } from "controllers/shared/celebration"
import { showGetReady, hideGetReady, secondsUntil } from "controllers/shared/get_ready"
import { startCountdown, stopCountdown } from "controllers/haunted_house/common"
import { fitCanvas, redraw, ASPECT, MEDALS } from "controllers/doodle_dash/drawing"
import { DrawMyWordsSounds } from "controllers/draw_my_words/sounds"

const GAP     = 12 // px between drawings (gap-3)
const CAPTION = 44 // px under each drawing

// The TV. The server sends the public state on every phase change ("state"); the drawings arrive
// with the vote (numbers only) and again with the reveal (with their artists).
export default class extends Controller {
  static values  = { roomCode: String }
  static targets = [
    "soundButton", "roundLabel", "countdown", "headline", "hint", "drawingBoard", "describer", "tiles",
    "board", "figure", "drawings", "skipButton", "phaseGameOver", "finalTitle", "finalHint", "ranking"
  ]

  connect() {
    this.state     = null
    this.nicknames = {}
    this.drawings  = {} // number → { strokes, player_id } of this turn
    this.ticked    = [] // who's done drawing / has voted
    this.sounds    = new DrawMyWordsSounds()
    this.soundLabel = this.soundButtonTarget.textContent.trim().replace(/^\S+\s*/, "")

    this.onResize = () => this.renderDrawings()
    window.addEventListener("resize", this.onResize)
    this.channel = consumer.subscriptions.create(
      { channel: "Games::DrawMyWordsChannel", room_code: this.roomCodeValue, player_id: "" },
      {
        connected: () => this.channel.perform("start_game_loop", {}),
        received:  (data) => this.handleMessage(data)
      }
    )
  }

  disconnect() {
    window.removeEventListener("resize", this.onResize)
    stopCountdown(this.countdownTarget)
    hideGetReady()
    this.sounds.close()
    this.channel?.unsubscribe()
  }

  handleMessage(data) {
    switch (data.action) {
      case "state":          this.onState(data); break
      case "get_ready":      showGetReady(data.seconds); break
      case "drawings":       this.keepDrawings(data.drawings); this.renderDrawings(); break
      case "progress":       this.onProgress(data.ids || []); break
      case "player_left":    this.channel.perform("sync", {}); break
      case "game_restarted": window.location.reload(); break
      case "game_changed":   window.location.href = `/rooms/${this.roomCodeValue}`; break
      case "game_error":     this.headlineTarget.textContent = t("draw_my_words.error"); break
    }
  }

  toggleSound() {
    const on = this.sounds.toggle()
    this.soundButtonTarget.textContent = `${on ? "🔊" : "🔇"} ${this.soundLabel}`
    this.soundButtonTarget.classList.toggle("opacity-50", !on)
  }

  skip() {
    this.skipButtonTarget.disabled = true
    this.channel.perform("skip", {})
  }

  restart(event) {
    event.currentTarget.disabled = true
    this.channel.perform("restart_game", {})
  }

  keepDrawings(drawings) {
    (drawings || []).forEach((d) => { this.drawings[d.number] = d })
  }

  onProgress(ids) {
    const fresh = ids.filter((id) => !this.ticked.includes(id))
    this.ticked = ids
    this.renderTicks()
    if (fresh.length) this.sounds.done()
  }

  // ── State ─────────────────────────────────────────────────────────────────

  onState({ state, nicknames }) {
    const previous = this.state
    if (previous && previous.turn !== state.turn) this.drawings = {}
    this.state     = state
    this.nicknames = nicknames || {}
    this.ticked    = state.done_ids || state.voted_ids || []
    const { phase } = state
    const changed = previous?.phase !== phase

    // A TV that opens or reloads during the countdown shows what's left of it.
    if (phase === "get_ready") { if (!previous) showGetReady(secondsUntil(state.ready_ends_at)) }
    else hideGetReady()

    if (phase === "game_over") stopCountdown(this.countdownTarget)
    else startCountdown(this.countdownTarget, state.seconds_left, (left) => this.countdown(left))

    this.roundLabelTarget.textContent = state.round ? t("draw_my_words.round_of", { round: state.round, rounds: state.rounds }) : ""
    this.drawingBoardTarget.classList.toggle("hidden", phase !== "drawing")
    this.boardTarget.classList.toggle("hidden", ![ "vote", "reveal" ].includes(phase))
    this.phaseGameOverTarget.classList.toggle("hidden", phase !== "game_over")
    this.skipButtonTarget.classList.toggle("hidden", phase !== "reveal")
    this.skipButtonTarget.disabled = false

    this.renderHeadline()
    if (phase === "drawing") this.renderDrawingBoard()
    if ([ "vote", "reveal" ].includes(phase)) {
      this.figureTarget.innerHTML = state.figure || "" // our own SVG, made on the server
      this.renderDrawings()
    }
    if (phase === "game_over") this.renderGameOver(changed && !!previous)

    if (!changed || !previous) return
    if (phase === "drawing") this.sounds.go()
    if (phase === "vote") this.sounds.show()
    if (phase === "reveal" && this.best().length) { this.sounds.best(); pop(this.figureTarget) }
  }

  // Ticks for the last seconds to draw or vote.
  countdown(left) {
    if (left === this.lastTick) return
    this.lastTick = left
    if (left >= 1 && left <= 5 && [ "drawing", "vote" ].includes(this.state?.phase)) this.sounds.tick(left === 1)
  }

  name(id) { return this.nicknames[id] || "?" }

  // The numbers with the most votes (none when nobody voted).
  best() {
    const results = this.state?.results || []
    const top = Math.max(0, ...results.map((r) => r.votes))
    return top ? results.filter((r) => r.votes === top).map((r) => r.number) : []
  }

  renderHeadline() {
    const { phase, describer, count } = this.state
    let headline = "", hint = ""
    if (phase === "drawing") {
      headline = t("draw_my_words.describing", { name: this.name(describer) })
      hint     = t("draw_my_words.draw_hint")
    } else if (phase === "vote") {
      headline = t("draw_my_words.vote_title")
    } else if (phase === "reveal") {
      const best = this.best()
      const results = this.state.results || []
      headline = !count ? t("draw_my_words.no_drawings")
        : !best.length ? t("draw_my_words.no_votes")
        : best.length > 1 ? t("draw_my_words.tie")
        : t("draw_my_words.best_match", { name: this.name(results.find((r) => r.number === best[0])?.player_id) })
      hint = t("draw_my_words.described_by", { name: this.name(describer) })
    } else return
    this.headlineTarget.textContent = headline
    this.hintTarget.textContent     = hint
    this.renderTicks()
  }

  // ── Rendering ─────────────────────────────────────────────────────────────

  renderDrawingBoard() {
    const { describer, drawers = [] } = this.state
    this.describerTarget.innerHTML = `${avatarHtml(this.name(describer), "size-16")}
      <span class="text-3xl font-black">${escapeHtml(this.name(describer))}</span><span aria-hidden="true" class="dmw-talk text-4xl">🗣️</span>`
    this.tilesTarget.innerHTML = drawers.filter((id) => this.nicknames[id]).map((id) => `
      <div data-player="${escapeHtml(id)}" class="relative flex w-36 flex-col items-center gap-2 rounded-2xl border-2 border-slate-700 bg-slate-800 p-4">
        ${avatarHtml(this.nicknames[id], "size-16")}
        <span class="w-full truncate text-center text-lg font-bold">${escapeHtml(this.nicknames[id])}</span>
        <span data-tick class="hidden absolute -top-3 -right-3 grid size-10 place-items-center rounded-full bg-emerald-500 font-black text-xl text-slate-950">✓</span>
      </div>`).join("")
    this.renderTicks()
  }

  // Who's done drawing, or how many have voted (never for what).
  renderTicks() {
    this.tilesTarget.querySelectorAll("[data-player]").forEach((tile) => {
      const on = this.ticked.includes(tile.dataset.player)
      tile.querySelector("[data-tick]").classList.toggle("hidden", !on)
      tile.classList.toggle("border-emerald-500", on)
    })
    if (this.state?.phase === "vote") {
      const players = (this.state.players || []).filter((id) => this.nicknames[id])
      const done = this.ticked.filter((id) => players.includes(id)).length
      this.hintTarget.textContent = t("draw_my_words.voted_count", { done, total: players.length })
    }
  }

  // Every drawing as big as they fit, by number; at the reveal with the artist and the votes.
  renderDrawings() {
    if (![ "vote", "reveal" ].includes(this.state?.phase)) return
    const reveal = this.state.phase === "reveal"
    const results = Object.fromEntries((this.state.results || []).map((r) => [ r.number, r ]))
    const best = reveal ? this.best() : []
    const shown = Object.values(this.drawings).sort((a, b) => a.number - b.number)
    const width = this.drawingWidth(shown.length)

    this.drawingsTarget.replaceChildren(...shown.map((d) => {
      const card = document.createElement("figure")
      card.className   = "relative"
      card.style.width = `${width}px`
      const canvas = document.createElement("canvas")
      canvas.className = `block w-full rounded-2xl bg-white ${best.includes(d.number) ? "ring-8 ring-sky-400" : ""}`
      canvas.style.aspectRatio = String(ASPECT)
      const badge = document.createElement("span")
      badge.className   = "absolute left-2 top-2 grid size-10 place-items-center rounded-full bg-slate-900 font-black text-xl"
      badge.textContent = d.number
      const caption = document.createElement("figcaption")
      caption.className = "flex items-center justify-center gap-2 text-xl font-bold"
      caption.style.height = `${CAPTION}px`
      if (reveal && d.player_id) {
        const name = document.createElement("span")
        name.className   = "truncate"
        name.textContent = this.name(d.player_id)
        const votes = document.createElement("span")
        votes.className   = "shrink-0 text-sky-300"
        votes.textContent = t("draw_my_words.votes", { count: results[d.number]?.votes || 0 })
        caption.append(avatar(this.name(d.player_id), "size-8"), name, votes)
      }
      card.append(canvas, badge, caption)
      return card
    }))
    this.drawingsTarget.querySelectorAll("canvas").forEach((canvas, i) => {
      fitCanvas(canvas)
      redraw(canvas, shown[i].strokes || [])
    })
  }

  // The widest drawing that lets `count` of them fit: tries every number of columns.
  drawingWidth(count) {
    const { clientWidth: w, clientHeight: h } = this.drawingsTarget
    let best = 0
    for (let columns = 1; columns <= count; columns++) {
      const rows   = Math.ceil(count / columns)
      const across = (w - GAP * (columns - 1)) / columns
      const down   = ((h - GAP * (rows - 1)) / rows - CAPTION) * ASPECT
      best = Math.max(best, Math.min(across, down))
    }
    return Math.floor(best)
  }

  renderGameOver(justNow) {
    const { scores = {}, ended } = this.state
    const ranked = Object.entries(scores).filter(([ id ]) => this.nicknames[id]).sort((a, b) => b[1] - a[1])
    const top = ranked[0]?.[1] ?? 0
    const winners = ranked.filter(([, points]) => points === top)
    this.finalTitleTarget.textContent = !top ? t("draw_my_words.game_over")
      : winners.length > 1 ? t("draw_my_words.tie_win") : t("draw_my_words.wins", { name: this.name(winners[0][0]) })
    this.finalHintTarget.textContent = ended === "too_few" ? t("draw_my_words.too_few") : ""

    let place = 0, last = null
    this.rankingTarget.innerHTML = ranked.map(([ id, points ], i) => {
      if (points !== last) { place = i + 1; last = points }
      return `<li class="flex items-center gap-4 rounded-2xl bg-slate-800 px-5 py-3 text-2xl font-bold ${points === top && top ? "ring-2 ring-sky-400" : ""}">
        <span class="w-10 text-center">${MEDALS[place] || place}</span>${avatarHtml(this.nicknames[id], "size-10")}
        <span class="flex-1 truncate text-left">${escapeHtml(this.nicknames[id])}</span>
        <span class="tabular-nums text-sky-300">${t("draw_my_words.points", { count: points })}</span></li>`
    }).join("")
    if (!justNow) return
    pop(this.finalTitleTarget)
    confetti(80)
    this.sounds.win()
  }
}

if (!document.getElementById("draw-my-words-styles")) {
  const style = document.createElement("style")
  style.id = "draw-my-words-styles"
  style.textContent = `
    .dmw-talk { animation: dmw-talk 0.9s ease-in-out infinite; transform-origin: left center; }
    @keyframes dmw-talk { 0%, 100% { transform: scale(1) } 50% { transform: scale(1.15) rotate(-6deg) } }
    @media (prefers-reduced-motion: reduce) { .dmw-talk { animation: none; } }
  `
  document.head.appendChild(style)
}
