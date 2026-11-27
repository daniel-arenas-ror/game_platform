import { Controller } from "@hotwired/stimulus"
import consumer from "channels/consumer"
import { t } from "controllers/shared/i18n"
import { avatar, avatarHtml } from "controllers/shared/avatar"
import { escapeHtml } from "controllers/shared/html"
import { confetti, pop } from "controllers/shared/celebration"
import { showGetReady, hideGetReady, secondsUntil } from "controllers/shared/get_ready"
import { startCountdown, stopCountdown } from "controllers/haunted_house/common"
import { fitCanvas, redraw, createPen, ASPECT } from "controllers/doodle_dash/drawing"
import { DrawImpostorSounds } from "controllers/draw_impostor/sounds"
import { ACCUSED_MS, RESULT_MS } from "controllers/draw_impostor/verdict"

const GAP     = 12 // px between drawings (gap-3)
const CAPTION = 44 // px under each drawing
const REPLAY_MS = 2600 // the gallery draws each picture again, stroke by stroke
const VOTE_MS   = 260  // between votes going up in the verdict

const calm = () => window.matchMedia("(prefers-reduced-motion: reduce)").matches

// The TV. The server sends the public state on every phase change ("state"); each drawing arrives
// when the gallery shows it ("drawing"). Nothing secret reaches it before its time.
export default class extends Controller {
  static values  = { roomCode: String }
  static targets = [
    "soundButton", "roundLabel", "chances", "countdown", "headline", "hint", "tiles", "drawings",
    "verdict", "verdictAvatar", "verdictTitle", "verdictHint", "verdictSentence", "verdictSentenceBox", "verdictVotes",
    "skipButton", "phaseGameOver", "finalAvatar", "finalTitle", "finalHint", "finalPeek", "finalDrawings"
  ]

  connect() {
    this.state     = null
    this.nicknames = {}
    this.strokes   = {} // player id → strokes of this round
    this.ticked    = [] // who's done drawing / has voted
    this.timers    = [] // the verdict's steps
    this.sounds    = new DrawImpostorSounds()
    this.soundLabel = this.soundButtonTarget.textContent.trim().replace(/^\S+\s*/, "")

    this.onResize = () => this.renderDrawings()
    window.addEventListener("resize", this.onResize)
    this.channel = consumer.subscriptions.create(
      { channel: "Games::DrawImpostorChannel", room_code: this.roomCodeValue, player_id: "" },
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
    this.stopSteps()
    cancelAnimationFrame(this.replayFrame)
    this.sounds.close()
    this.channel?.unsubscribe()
  }

  handleMessage(data) {
    switch (data.action) {
      case "state":          this.onState(data); break
      case "get_ready":      showGetReady(data.seconds); break
      case "drawing":        this.keepDrawings([ data.drawing ]); break
      case "drawings":       this.keepDrawings(data.drawings); this.renderDrawings(); if (this.state?.phase === "game_over") this.renderFinalDrawings(); break
      case "progress":       this.onProgress(data.ids || []); break
      case "player_left":    this.channel.perform("sync", {}); break
      case "game_restarted": window.location.reload(); break
      case "game_changed":   window.location.href = `/rooms/${this.roomCodeValue}`; break
      case "game_error":     this.headlineTarget.textContent = t("draw_impostor.error"); break
    }
  }

  toggleSound() {
    const on = this.sounds.toggle()
    this.soundButtonTarget.textContent = `${on ? "🔊" : "🔇"} ${this.soundLabel}`
    this.soundButtonTarget.classList.toggle("opacity-50", !on)
  }

  onProgress(ids) {
    const before = this.ticked
    this.ticked  = ids
    this.renderTicks()
    const fresh = ids.filter((id) => !before.includes(id))
    if (fresh.length) this.sounds.done()
    fresh.forEach((id) => this.element.querySelector(`[data-player="${CSS.escape(id)}"] [data-tick]`)
      ?.animate([ { scale: 0 }, { scale: 1.4 }, { scale: 1 } ], { duration: 350, easing: "ease-out" }))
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
    (drawings || []).forEach((d) => { if (d) this.strokes[d.player_id] = d.strokes })
  }

  // ── State ─────────────────────────────────────────────────────────────────

  onState({ state, nicknames }) {
    const previous = this.state
    if (previous && previous.round !== state.round) this.strokes = {}
    this.state     = state
    this.nicknames = nicknames || {}
    this.ticked    = state.done_ids || state.voted_ids || []
    const { phase } = state
    const changed = previous && previous.phase !== phase
    if (changed) this.stopSteps()

    // A TV that opens or reloads during the countdown shows what's left of it.
    if (phase === "get_ready") { if (!previous) showGetReady(secondsUntil(state.ready_ends_at)) }
    else hideGetReady()

    if (phase === "game_over") stopCountdown(this.countdownTarget)
    else startCountdown(this.countdownTarget, state.seconds_left, (left) => this.countdown(left))

    this.roundLabelTarget.textContent = state.round ? t("shared.round", { round: state.round }) : ""
    if (phase !== "verdict") this.renderChances(state.chances_left)
    this.renderHeadline()

    this.tilesTarget.classList.toggle("hidden", phase !== "drawing")
    this.drawingsTarget.classList.toggle("hidden", ![ "gallery", "discussion", "vote" ].includes(phase))
    this.verdictTarget.classList.toggle("hidden", phase !== "verdict")
    this.phaseGameOverTarget.classList.toggle("hidden", phase !== "game_over")
    this.skipButtonTarget.classList.toggle("hidden", ![ "gallery", "discussion" ].includes(phase))
    this.skipButtonTarget.disabled    = false
    this.skipButtonTarget.textContent = t(phase === "discussion" ? "draw_impostor.vote_now" : "draw_impostor.next")
    this.skipButtonTarget.classList.toggle("di-hop", phase === "discussion") // Vote now hops a little

    if (phase === "drawing") this.renderTiles()
    const next = phase === "gallery" && previous?.on_show !== state.on_show
    this.renderDrawings(next && !!previous)
    if (phase === "verdict") this.renderVerdict(changed)
    if (phase === "game_over") this.renderGameOver(changed)

    if (changed && phase === "drawing") this.sounds.go()
    if (changed && [ "discussion", "vote" ].includes(phase)) this.sounds.suspense()
    if (next && previous) this.sounds.show()
  }

  // Ticks for the last seconds to draw or vote.
  countdown(left) {
    if (left === this.lastTick) return
    this.lastTick = left
    if (left >= 1 && left <= 5 && [ "drawing", "vote" ].includes(this.state?.phase)) this.sounds.tick(left === 1)
  }

  renderChances(left) {
    const total = this.state.chances || 0
    this.chancesTarget.setAttribute("aria-label", t("draw_impostor.chances_left", { count: left }))
    this.chancesTarget.innerHTML = Array.from({ length: total }, (_, i) =>
      `<span class="inline-block text-2xl ${i < left ? "" : "opacity-25 grayscale"}">🔎</span>`).join(" ")
  }

  // Players in the game the TV has a name for.
  players() {
    return (this.state?.players || []).filter((id) => this.nicknames[id])
  }

  renderHeadline() {
    const { phase, gallery_index: index, gallery_size: total } = this.state
    const shown = {
      drawing:    [ t("draw_impostor.draw_now"), t("draw_impostor.draw_hint") ],
      gallery:    [ t("draw_impostor.drawing_of", { index: index + 1, total }), "" ],
      discussion: [ t("draw_impostor.discuss"), t("draw_impostor.discuss_hint") ],
      vote:       [ t("draw_impostor.vote_title"), "" ],
      verdict:    [ "", "" ]
    }[phase]
    if (!shown) return
    this.headlineTarget.textContent = shown[0]
    this.hintTarget.textContent     = shown[1]
    this.renderTicks()
  }

  // The player whose drawing the gallery is on.
  galleryId() {
    return this.state.on_show
  }

  // ── Rendering ─────────────────────────────────────────────────────────────

  renderTiles() {
    this.tilesTarget.innerHTML = this.players().map((id) => `
      <div data-player="${escapeHtml(id)}" class="relative flex w-40 flex-col items-center gap-2 rounded-2xl border-2 border-slate-700 bg-slate-800 p-4">
        ${avatarHtml(this.nicknames[id], "size-20")}
        <span class="w-full truncate text-center text-lg font-bold">${escapeHtml(this.nicknames[id])}</span>
        <span aria-hidden="true" class="di-pencil absolute -bottom-3 -right-2 text-3xl" style="animation-delay:-${(id.charCodeAt(id.length - 1) % 7) / 5}s">✏️</span>
        <span data-tick class="hidden absolute -top-3 -right-3 grid size-10 place-items-center rounded-full bg-emerald-500 font-black text-xl text-slate-950">✓</span>
      </div>`).join("")
    this.renderTicks()
  }

  // Who's done drawing, or has voted (never for whom).
  renderTicks() {
    this.element.querySelectorAll("[data-player]").forEach((tile) => {
      const on = this.ticked.includes(tile.dataset.player)
      tile.querySelector("[data-tick]")?.classList.toggle("hidden", !on)
      tile.querySelector(".di-pencil")?.classList.toggle("hidden", on)
      tile.classList.toggle("border-emerald-500", on && this.state?.phase === "drawing")
    })
    const done = this.ticked.filter((id) => this.players().includes(id)).length
    if (this.state?.phase === "vote") this.hintTarget.textContent = t("draw_impostor.voted_count", { done, total: this.players().length })
  }

  // The gallery's drawing alone, or every one of them as big as they fit.
  // `fresh`: the gallery just moved on, so the drawing slides in and draws itself.
  renderDrawings(fresh = false) {
    const phase = this.state?.phase
    cancelAnimationFrame(this.replayFrame)
    if (![ "gallery", "discussion", "vote" ].includes(phase)) return

    const ids = phase === "gallery" ? [ this.galleryId() ] : (this.state.gallery || [])
    const shown = ids.filter((id) => this.strokes[id] && this.nicknames[id])
    const width = this.drawingWidth(shown.length)
    this.drawingsTarget.replaceChildren(...shown.map((id) => this.card(id, width)))
    this.paint(this.drawingsTarget)
    this.renderTicks()

    if (!fresh || calm()) return
    const card = this.drawingsTarget.querySelector("figure")
    if (!card) return
    card.animate([ { opacity: 0, transform: "translateY(60px) rotate(-3deg)" }, { opacity: 1, transform: "none" } ],
      { duration: 400, easing: "cubic-bezier(.22, 1, .36, 1)" })
    this.replay(card.querySelector("canvas"), this.strokes[card.dataset.player])
  }

  card(id, width) {
    const card = document.createElement("figure")
    card.dataset.player = id
    card.className   = "relative"
    card.style.width = `${width}px`
    const canvas = document.createElement("canvas")
    canvas.className = "block w-full rounded-2xl bg-white"
    canvas.style.aspectRatio = String(ASPECT)
    card.append(canvas)

    const caption = document.createElement("figcaption")
    caption.className = "flex items-center justify-center gap-2 text-xl font-bold"
    caption.style.height = `${CAPTION}px`
    const name = document.createElement("span")
    name.className   = "truncate"
    name.textContent = this.nicknames[id]
    const tick = document.createElement("span")
    tick.dataset.tick = ""
    tick.className    = "hidden font-black text-emerald-400"
    tick.textContent  = "✓"
    caption.append(avatar(this.nicknames[id], "size-8"), name, tick)
    card.append(caption)
    return card
  }

  // Draws the cards in `box` (sized by now, since they're in the page).
  paint(box) {
    box.querySelectorAll("figure").forEach((card) => {
      const canvas = card.querySelector("canvas")
      fitCanvas(canvas)
      redraw(canvas, this.strokes[card.dataset.player])
    })
  }

  // Draws the strokes again point by point, the whole picture in REPLAY_MS.
  replay(canvas, strokes) {
    const points = strokes.flatMap((stroke, s) => stroke.points.map((point) => [ s, point ]))
    if (!points.length) return

    redraw(canvas, [])
    const start = performance.now()
    let at = 0, pen = null, current = -1
    const step = (now) => {
      const until = Math.ceil(points.length * Math.min(1, (now - start) / REPLAY_MS))
      for (; at < until; at++) {
        const [ s, point ] = points[at]
        if (s !== current) {
          pen?.end()
          pen = createPen(canvas, strokes[s].color, strokes[s].size)
          current = s
        }
        pen.add([ point ])
      }
      if (at < points.length) this.replayFrame = requestAnimationFrame(step)
      else pen.end()
    }
    this.replayFrame = requestAnimationFrame(step)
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

  // The votes go up one by one, then who they accuse, then whether it's the impostor. A TV that
  // reloads in the middle of it shows the result at once.
  renderVerdict(staged) {
    const { verdict, chances_left: left } = this.state
    if (!verdict || (!staged && this.timers.length)) return // already on its way

    const votes = Object.entries(verdict.votes || {}).filter(([ from, to ]) => this.nicknames[from] && this.nicknames[to])
    this.verdictVotesTarget.innerHTML = votes.map(([ from, to ]) =>
      `<span class="flex items-center gap-2 text-slate-300">${avatarHtml(this.nicknames[from], "size-7")}
        ${escapeHtml(this.nicknames[from])} → <b class="text-white">${escapeHtml(this.nicknames[to])}</b></span>`).join("")
    if (!staged) return this.showResult(false)

    this.renderChances(left + (verdict.caught ? 0 : 1))
    this.verdictAvatarTarget.replaceChildren()
    this.verdictTitleTarget.className   = "font-black text-6xl text-balance"
    this.verdictTitleTarget.textContent = t("draw_impostor.votes_in")
    this.verdictHintTarget.textContent  = ""
    this.verdictSentenceBoxTarget.classList.add("invisible")
    ;[ ...this.verdictVotesTarget.children ].forEach((row, i) => {
      row.animate([ { opacity: 0, transform: "translateY(16px)" }, { opacity: 1, transform: "none" } ],
        { duration: 250, delay: i * VOTE_MS, fill: "backwards", easing: "ease-out" })
      this.after(i * VOTE_MS, () => this.sounds.vote())
    })
    this.after(ACCUSED_MS, () => {
      this.showAccused()
      this.sounds.drumroll((RESULT_MS - ACCUSED_MS) / 1000 - 0.2)
    })
    this.after(RESULT_MS, () => this.showResult(true))
  }

  showAccused() {
    const name = this.nicknames[this.state.verdict.accused]
    this.verdictAvatarTarget.replaceChildren(...(name ? [ avatar(name, "size-40") ] : []))
    this.verdictTitleTarget.textContent = name ? t("draw_impostor.accused", { name }) : "…"
    pop(this.verdictAvatarTarget)
  }

  showResult(withSound) {
    const { verdict, sentence, chances_left: left } = this.state
    const { caught, accused, tie } = verdict
    if (!withSound) this.showAccused()
    this.verdictTitleTarget.textContent = !accused ? t(tie ? "draw_impostor.tie" : "draw_impostor.no_votes")
      : t(caught ? "draw_impostor.was_impostor" : "draw_impostor.not_impostor", { name: this.nicknames[accused] || "?" })
    this.verdictTitleTarget.classList.add(caught ? "text-emerald-400" : "text-rose-400")
    pop(this.verdictTitleTarget)
    this.verdictHintTarget.textContent = caught ? "" : t("draw_impostor.chances_left", { count: left })
    this.verdictSentenceTarget.textContent = sentence || ""
    this.verdictSentenceBoxTarget.classList.remove("invisible")
    this.renderChances(left)
    if (!caught) this.chancesTarget.children[left]?.animate(
      [ { transform: "none" }, { transform: "scale(1.8) rotate(-20deg)" }, { transform: "scale(1.4) rotate(20deg)" }, { transform: "none" } ], { duration: 700 })
    if (!withSound) return
    if (caught) { this.sounds.caught(); confetti() }
    else this.sounds.wrong()
  }

  after(ms, step) {
    this.timers.push(setTimeout(step, ms))
  }

  stopSteps() {
    this.timers.forEach(clearTimeout)
    this.timers = []
  }

  renderGameOver(justNow) {
    const { winner, win_reason: reason, impostor, peeks = [] } = this.state
    const name = this.nicknames[impostor]
    this.finalAvatarTarget.replaceChildren(...(name ? [ avatar(name, "size-32") ] : []))
    this.finalTitleTarget.textContent = t(winner === "players" ? "draw_impostor.players_win" : "draw_impostor.impostor_wins")
    this.finalTitleTarget.classList.toggle("text-emerald-400", winner === "players")
    this.finalTitleTarget.classList.toggle("text-rose-400", winner !== "players")
    this.finalHintTarget.textContent = reason === "impostor_left" ? t("draw_impostor.impostor_left")
      : reason === "too_few" ? t("draw_impostor.too_few", { name: name || "?" })
      : t("draw_impostor.impostor_was", { name: name || "?" })
    // Every peek of the game, round by round: "Peeked at: Ana (round 1), Ben (round 3)".
    const list = peeks.filter((p) => this.nicknames[p.target])
      .map((p) => t("draw_impostor.peeked_item", { name: this.nicknames[p.target], round: p.round })).join(", ")
    this.finalPeekTarget.textContent = list ? t("draw_impostor.peeked", { list }) : ""
    this.renderFinalDrawings()
    if (!justNow) return
    pop(this.finalTitleTarget)
    confetti(80)
    if (winner === "players") this.sounds.win()
    else this.sounds.impostorWins()
  }

  // The last round's drawings, the impostor's marked.
  renderFinalDrawings() {
    const { gallery = [], impostor } = this.state
    const ids = gallery.filter((id) => this.strokes[id] && this.nicknames[id])
    this.finalDrawingsTarget.replaceChildren(...ids.map((id) => {
      const card = this.card(id, 200)
      if (id === impostor) {
        card.querySelector("canvas").classList.add("ring-4", "ring-rose-400")
        card.querySelector("figcaption").classList.add("text-rose-400")
      }
      return card
    }))
    this.paint(this.finalDrawingsTarget)
  }
}

if (!document.getElementById("draw-impostor-styles")) {
  const style = document.createElement("style")
  style.id = "draw-impostor-styles"
  style.textContent = `
    .di-pencil { animation: di-pencil 1.4s ease-in-out infinite; }
    @keyframes di-pencil { 0%, 100% { transform: rotate(0) } 25% { transform: rotate(-14deg) translateX(-4px) } 75% { transform: rotate(10deg) translateX(4px) } }
    .di-hop { animation: di-hop 1.6s ease-in-out infinite; }
    @keyframes di-hop { 0%, 60%, 100% { transform: translateY(0) } 70% { transform: translateY(-8px) } 80% { transform: translateY(0) } 88% { transform: translateY(-3px) } }
    @media (prefers-reduced-motion: reduce) { .di-pencil, .di-hop { animation: none; } }
  `
  document.head.appendChild(style)
}
