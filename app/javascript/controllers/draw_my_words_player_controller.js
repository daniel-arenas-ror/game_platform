import { Controller } from "@hotwired/stimulus"
import consumer from "channels/consumer"
import { t } from "controllers/shared/i18n"
import { celebrateWin, isTopScore } from "controllers/shared/celebration"
import { showGetReady, hideGetReady, secondsUntil } from "controllers/shared/get_ready"
import { startCountdown, stopCountdown } from "controllers/haunted_house/common"
import { PALETTE, ERASER, BRUSH_SIZES, fitCanvas, clearCanvas, createPen, redraw, floodFill, ASPECT } from "controllers/doodle_dash/drawing"

const MIN_STEP     = 0.002 // canvas fractions: smaller moves are skipped
const STROKE_LIMIT = 1000  // points per stroke (the server's max); longer lines continue as a new stroke
const MAX_FILLS    = 30    // paint bucket fills per drawing (the server's max)
const PANELS       = [ "panelMessage", "panelDescribe", "panelDraw", "panelVote" ]

// A phone. The describer sees the secret picture; everyone else draws what they hear. On the vote,
// the drawings have numbers instead of names, and your own isn't on the list.
export default class extends Controller {
  static values  = { roomCode: String, playerId: String }
  static targets = [
    "countdown", ...PANELS, "messageTitle", "messageHint", "myFigure",
    "canvas", "colors", "sizes", "doneButton", "voteFigure", "voteGrid", "voteButton",
    "phaseGameOver", "gameOverTitle", "gameOverHint"
  ]

  connect() {
    this.state     = null
    this.nicknames = {}
    this.drawings  = {} // number → strokes of this turn (from the vote on)
    this.strokes   = []
    this.lastId    = 0
    this.pointerId = null
    this.color     = PALETTE[0]
    this.size      = BRUSH_SIZES[1]
    this.tool      = "pen" // or "fill" (the paint bucket)
    this.locked    = true

    this.renderTools()
    this.keepAwake()
    this.onResize = () => this.fitDrawing()
    window.addEventListener("resize", this.onResize)

    this.channel = consumer.subscriptions.create(
      { channel: "Games::DrawMyWordsChannel", room_code: this.roomCodeValue, player_id: this.playerIdValue },
      {
        rejected: () => window.location.reload(),
        received: (data) => this.handleMessage(data)
      }
    )
  }

  disconnect() {
    window.removeEventListener("resize", this.onResize)
    document.removeEventListener("visibilitychange", this.onVisible)
    stopCountdown(this.countdownTarget)
    hideGetReady()
    this.wakeLock?.release().catch(() => {})
    this.channel?.unsubscribe()
  }

  handleMessage(data) {
    switch (data.action) {
      case "state":          this.onState(data); break
      case "get_ready":      showGetReady(data.seconds); break
      case "drawings":       this.keepDrawings(data.drawings); if (this.state?.phase === "vote") this.render(); break
      case "done_ok":        if (this.state) { this.state.my_done = true; this.render() } break
      case "voted":          if (this.state) { this.state.my_vote = data.number; this.render() } break
      case "player_left":    this.channel.perform("sync", {}); break
      case "game_restarted": window.location.reload(); break
      case "game_changed":   window.location.href = `/rooms/${this.roomCodeValue}`; break
    }
  }

  get me() { return this.playerIdValue }

  keepDrawings(drawings) {
    (drawings || []).forEach((d) => { this.drawings[d.number] = d.strokes })
  }

  // ── State ─────────────────────────────────────────────────────────────────

  onState({ state, nicknames }) {
    const previous = this.state
    this.state     = state
    this.nicknames = nicknames || {}
    if (previous?.turn !== state.turn) {
      // A new turn: a blank page, or the strokes the server already has (after a reload).
      this.drawings = {}
      this.strokes  = state.my_strokes || []
      this.lastId   = Math.max(0, ...this.strokes.map((s) => s.id))
      this.voteFor  = null
    }

    if (state.phase === "get_ready") { if (!previous) showGetReady(secondsUntil(state.ready_ends_at)) }
    else hideGetReady()

    if (state.phase === "game_over") stopCountdown(this.countdownTarget)
    else startCountdown(this.countdownTarget, state.seconds_left, (left) => { if (left <= 0) this.timeUp() })

    this.render()
    if (state.phase === "game_over" && previous && previous.phase !== "game_over" && this.won()) {
      celebrateWin(this.gameOverTitleTarget)
    }
  }

  render() {
    const { phase, playing, describing, drawing, my_done: done, my_vote: vote } = this.state
    this.locked = phase !== "drawing" || !drawing || !!done
    this.phaseGameOverTarget.classList.toggle("hidden", phase !== "game_over")
    if (this.locked) this.endStroke()

    if (phase === "game_over") return this.showGameOver()
    if (this.state.turn && !playing) return this.message(t("draw_my_words.watching"), t("draw_my_words.look_tv"))

    switch (phase) {
      case "drawing":
        if (describing) return this.showDescribe()
        if (!drawing) return this.message(t("draw_my_words.watching"), t("draw_my_words.next_turn"))
        if (done) return this.message(t("draw_my_words.done_wait"), t("draw_my_words.look_tv"))
        this.doneButtonTarget.disabled = false
        this.show("panelDraw")
        this.fitDrawing()
        break
      case "vote":
        if (vote) this.message(t("draw_my_words.you_voted", { number: vote }), t("draw_my_words.wait_others"))
        else this.showVote()
        break
      case "counting":
      case "reveal": this.showReveal(); break
      default: this.message(t("draw_my_words.get_ready"), t("draw_my_words.look_tv"))
    }
  }

  timeUp() {
    if (this.state?.phase !== "drawing") return
    this.endStroke() // saved within the server's grace
    this.locked = true
  }

  showDescribe() {
    this.myFigureTarget.innerHTML = this.state.my_figure || "" // our own SVG, made on the server
    this.show("panelDescribe")
  }

  // ── Drawing ───────────────────────────────────────────────────────────────

  fitDrawing() {
    if (this.panelDrawTarget.classList.contains("hidden") || this.pointerId !== null) return
    fitCanvas(this.canvasTarget)
    redraw(this.canvasTarget, this.strokes)
  }

  done() {
    if (this.locked) return
    this.endStroke()
    this.doneButtonTarget.disabled = true
    this.channel.perform("done", {})
  }

  penDown(event) {
    if (this.locked || this.pointerId !== null) return
    event.preventDefault()
    if (this.tool === "fill") return this.fillAt(this.pointFrom(event))
    this.canvasTarget.setPointerCapture(event.pointerId)
    this.pointerId = event.pointerId
    this.startStroke(this.pointFrom(event))
  }

  startStroke(point) {
    this.stroke = { id: ++this.lastId, color: this.color, size: this.size, points: [ point ] }
    this.pen    = createPen(this.canvasTarget, this.color, this.size)
    this.pen.add([ point ])
    this.last   = point
  }

  penMove(event) {
    if (event.pointerId !== this.pointerId) return
    event.preventDefault()
    const events = event.getCoalescedEvents?.() || []
    ;(events.length ? events : [ event ]).forEach((e) => {
      const point = this.pointFrom(e)
      if (Math.hypot(point[0] - this.last[0], point[1] - this.last[1]) < MIN_STEP) return
      this.pen.add([ point ])
      this.last = point
      this.stroke.points.push(point)
      if (this.stroke.points.length >= STROKE_LIMIT) { this.finishStroke(); this.startStroke(point) }
    })
  }

  penUp(event) {
    if (event.pointerId === this.pointerId) this.endStroke()
  }

  endStroke() {
    if (this.pointerId === null) return
    this.finishStroke()
    this.pointerId = null
    this.stroke = null
  }

  // A paint bucket tap: fills here at once; every other screen fills again from the one point.
  fillAt(point) {
    if (this.strokes.filter((s) => s.fill).length >= MAX_FILLS) return
    const stroke = { id: ++this.lastId, color: this.color, size: this.size, points: [ point ], fill: true }
    floodFill(this.canvasTarget, point, this.color)
    this.strokes.push(stroke)
    this.channel.perform("stroke_end", stroke)
    navigator.vibrate?.(15)
  }

  // Each finished stroke is saved on the server at once, so nothing is lost when time runs out.
  finishStroke() {
    this.pen.end()
    this.channel.perform("stroke_end", this.stroke)
    this.strokes.push(this.stroke)
  }

  pointFrom(event) {
    const rect  = this.canvasTarget.getBoundingClientRect()
    const clamp = (v) => Math.round(Math.min(Math.max(v, 0), 1) * 10000) / 10000
    return [ clamp((event.clientX - rect.left) / rect.width), clamp((event.clientY - rect.top) / rect.height) ]
  }

  undo() {
    if (this.locked || !this.strokes.length) return
    this.endStroke()
    const { id } = this.strokes.pop()
    redraw(this.canvasTarget, this.strokes)
    this.channel.perform("undo", { id })
  }

  clear() {
    if (this.locked || !this.strokes.length) return
    this.endStroke()
    this.strokes = []
    clearCanvas(this.canvasTarget)
    this.channel.perform("clear", { upto: this.lastId })
  }

  renderTools() {
    this.colorsTarget.replaceChildren(...PALETTE.map((color) => {
      const button = document.createElement("button")
      button.type = "button"
      button.dataset.color = color
      button.setAttribute("aria-label", color === ERASER ? t("draw_my_words.eraser") : t("draw_my_words.color", { color }))
      button.className = "size-9 rounded-full border-2 border-slate-600 cursor-pointer grid place-items-center"
      button.style.background = color
      button.textContent = color === ERASER ? "🧽" : ""
      button.addEventListener("click", () => { this.color = color; this.markTools() })
      return button
    }))
    this.sizesTarget.replaceChildren(...BRUSH_SIZES.map((size) => {
      const button = document.createElement("button")
      button.type = "button"
      button.dataset.size = size
      button.setAttribute("aria-label", t("draw_my_words.brush", { size }))
      button.className = "size-11 rounded-xl bg-slate-800 border-2 border-slate-700 cursor-pointer grid place-items-center"
      const dot = document.createElement("span")
      dot.className = "block rounded-full bg-white"
      dot.style.width = dot.style.height = `${4 + size * 0.8}px`
      button.append(dot)
      button.addEventListener("click", () => { this.size = size; this.tool = "pen"; this.markTools() })
      return button
    }), this.bucketButton())
    this.markTools()
  }

  bucketButton() {
    const button = document.createElement("button")
    button.type = "button"
    button.dataset.fill = ""
    button.setAttribute("aria-label", t("draw_my_words.fill"))
    button.className = "size-11 rounded-xl bg-slate-800 border-2 border-slate-700 cursor-pointer grid place-items-center text-xl"
    button.textContent = "🪣"
    button.addEventListener("click", () => { this.tool = this.tool === "fill" ? "pen" : "fill"; this.markTools() })
    return button
  }

  markTools() {
    this.colorsTarget.querySelectorAll("[data-color]").forEach((button) => {
      const on = button.dataset.color === this.color
      button.classList.toggle("ring-4", on)
      button.classList.toggle("ring-sky-400", on)
      button.setAttribute("aria-pressed", on)
    })
    this.sizesTarget.querySelectorAll("[data-size], [data-fill]").forEach((button) => {
      const on = "fill" in button.dataset ? this.tool === "fill" : this.tool === "pen" && Number(button.dataset.size) === this.size
      button.classList.toggle("border-sky-400", on)
      button.classList.toggle("border-slate-700", !on)
      button.setAttribute("aria-pressed", on)
    })
  }

  // ── Vote, reveal, the end ─────────────────────────────────────────────────

  // Every drawing but your own, by number: pick one, then confirm (a vote can't be changed).
  showVote() {
    const numbers = Array.from({ length: this.state.count || 0 }, (_, i) => i + 1).filter((n) => n !== this.state.my_number)
    if (!numbers.length) return this.message(t("draw_my_words.only_drawing"), t("draw_my_words.wait_others"))
    if (!numbers.includes(this.voteFor)) this.voteFor = null
    this.voteFigureTarget.innerHTML = this.state.figure || ""
    this.show("panelVote")
    this.voteGridTarget.replaceChildren(...numbers.map((n) => {
      const button = document.createElement("button")
      button.type = "button"
      button.dataset.number = n
      button.className = "relative rounded-2xl border-4 border-slate-700 bg-slate-800 p-2 cursor-pointer"
      const canvas = document.createElement("canvas")
      canvas.className = "block w-full rounded-xl bg-white"
      canvas.style.aspectRatio = String(ASPECT)
      const label = document.createElement("span")
      label.className   = "absolute left-3 top-3 grid size-8 place-items-center rounded-full bg-slate-900 font-black"
      label.textContent = n
      button.append(canvas, label)
      button.addEventListener("click", () => { this.voteFor = n; this.markVote() })
      return button
    }))
    this.voteGridTarget.querySelectorAll("button").forEach((button) => {
      const canvas = button.querySelector("canvas")
      fitCanvas(canvas)
      redraw(canvas, this.drawings[button.dataset.number] || [])
    })
    this.markVote()
  }

  markVote() {
    this.voteGridTarget.querySelectorAll("button").forEach((button) => {
      const on = Number(button.dataset.number) === this.voteFor
      button.classList.toggle("border-sky-400", on)
      button.classList.toggle("border-slate-700", !on)
      button.setAttribute("aria-pressed", on)
    })
    this.voteButtonTarget.disabled = !this.voteFor
  }

  vote() {
    if (!this.voteFor) return
    this.voteButtonTarget.disabled = true
    navigator.vibrate?.(20)
    this.channel.perform("vote", { number: this.voteFor })
  }

  showReveal() {
    const { results, my_number: mine, describing } = this.state
    const votes = (results || []).find((r) => r.number === mine)?.votes
    if (mine && votes !== undefined) return this.message(t("draw_my_words.your_votes", { count: votes }), t("draw_my_words.look_tv"))
    this.message(t(describing ? "draw_my_words.thanks_describer" : "draw_my_words.results"), t("draw_my_words.look_tv"))
  }

  // Top score, ties included; nobody wins a game where nobody got a vote.
  won() {
    const scores = this.state.scores || {}
    return isTopScore(scores, this.me) && Math.max(...Object.values(scores)) > 0
  }

  showGameOver() {
    const points = (this.state.scores || {})[this.me]
    this.gameOverTitleTarget.textContent = t(this.won() ? "draw_my_words.you_win" : "draw_my_words.game_over")
    this.gameOverHintTarget.textContent  = points === undefined ? "" : t("draw_my_words.your_points", { count: points })
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  message(title, hint = "") {
    this.messageTitleTarget.textContent = title
    this.messageHintTarget.textContent  = hint
    this.show("panelMessage")
  }

  show(panel) {
    PANELS.forEach((p) => this[`${p}Target`].classList.toggle("hidden", p !== panel))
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
