import { Controller } from "@hotwired/stimulus"
import consumer from "channels/consumer"
import { t } from "controllers/shared/i18n"
import { avatar } from "controllers/shared/avatar"
import { celebrateWin, pop } from "controllers/shared/celebration"
import { showGetReady, hideGetReady, secondsUntil } from "controllers/shared/get_ready"
import { startCountdown, stopCountdown } from "controllers/haunted_house/common"
import { PALETTE, ERASER, BRUSH_SIZES, fitCanvas, clearCanvas, createPen, redraw, ASPECT } from "controllers/doodle_dash/drawing"
import { RESULT_MS } from "controllers/draw_impostor/verdict"

const MIN_STEP     = 0.002 // canvas fractions: smaller moves are skipped
const STROKE_LIMIT = 1000  // points per stroke (the server's max); longer lines continue as a new stroke
const PANELS       = [ "panelMessage", "panelDraw", "panelVote" ]
const SECRET_IN    = [ "drawing", "gallery", "discussion", "vote" ]

// A phone. The role and the sentence (the impostor: the letters so far) only show while the button is
// held. Only the impostor's phone has the Peek button. The impostor's first Done is a fake one: the TV
// ticks them, but they keep drawing until they tap Done again.
export default class extends Controller {
  static values  = { roomCode: String, playerId: String }
  static targets = [
    "countdown", "secretBox", "secretButton", "secretCover", "secret", "role", "sentence",
    ...PANELS, "messageTitle", "messageHint", "canvas", "colors", "sizes", "doneButton", "fakeHint",
    "voteGrid", "voteButton", "peekButton", "peekSheet", "peekTitle", "peekHint", "peekList", "peekPaper", "peekCanvas",
    "phaseGameOver", "gameOverTitle", "gameOverHint"
  ]

  connect() {
    this.state     = null
    this.doneLabel = this.doneButtonTarget.textContent.trim()
    this.nicknames = {}
    this.drawings  = {} // player id → strokes of this round (from the gallery on)
    this.strokes   = []
    this.lastId    = 0
    this.pointerId = null
    this.color     = PALETTE[0]
    this.size      = BRUSH_SIZES[1]
    this.locked    = true

    this.renderTools()
    this.keepAwake()
    this.onResize = () => this.fitDrawing()
    window.addEventListener("resize", this.onResize)
    this.onHide = () => { if (document.visibilityState !== "visible") this.hideSecret() }
    document.addEventListener("visibilitychange", this.onHide)

    this.channel = consumer.subscriptions.create(
      { channel: "Games::DrawImpostorChannel", room_code: this.roomCodeValue, player_id: this.playerIdValue },
      {
        rejected: () => window.location.reload(),
        received: (data) => this.handleMessage(data)
      }
    )
  }

  disconnect() {
    window.removeEventListener("resize", this.onResize)
    document.removeEventListener("visibilitychange", this.onHide)
    document.removeEventListener("visibilitychange", this.onVisible)
    stopCountdown(this.countdownTarget)
    hideGetReady()
    clearInterval(this.peekTimer)
    clearTimeout(this.verdictTimer)
    this.wakeLock?.release().catch(() => {})
    this.channel?.unsubscribe()
  }

  handleMessage(data) {
    switch (data.action) {
      case "state":          this.onState(data); break
      case "get_ready":      showGetReady(data.seconds); break
      case "letters":        this.onLetters(data.sentence); break
      case "drawing":        this.keepDrawings([ data.drawing ]); break
      case "drawings":       this.keepDrawings(data.drawings); if (this.state?.phase === "vote") this.showVote(); break
      case "fake_done_ok":   if (this.state) { this.state.my_fake_done = true; this.render() } break
      case "done_ok":        if (this.state) { this.state.my_done = true; this.render() } break
      case "peek":           this.onPeek(data); break
      case "peek_blank":     this.peekHintTarget.textContent = t("draw_impostor.peek_blank", { name: this.nicknames[data.target_id] || "?" }); this.enablePeekList(true); break
      case "voted":          if (this.state) { this.state.my_vote = data.target_id; this.render() } break
      case "player_left":    this.channel.perform("sync", {}); break
      case "game_restarted": window.location.reload(); break
      case "game_changed":   window.location.href = `/rooms/${this.roomCodeValue}`; break
    }
  }

  get me() { return this.playerIdValue }

  keepDrawings(drawings) {
    (drawings || []).forEach((d) => { if (d) this.drawings[d.player_id] = d.strokes })
  }

  // ── State ─────────────────────────────────────────────────────────────────

  onState({ state, nicknames }) {
    const previous = this.state
    this.state     = state
    this.nicknames = nicknames || {}
    if (previous?.round !== state.round) {
      // A new round: a blank page, or the strokes the server already has (after a reload).
      this.drawings = {}
      this.strokes  = state.my_strokes || []
      this.lastId   = Math.max(0, ...this.strokes.map((s) => s.id))
      this.voteFor  = null
      this.hideSecret()
    }

    if (state.phase === "get_ready") { if (!previous) showGetReady(secondsUntil(state.ready_ends_at)) }
    else hideGetReady()

    if (state.phase === "game_over") stopCountdown(this.countdownTarget)
    else startCountdown(this.countdownTarget, state.seconds_left, (left) => { if (left <= 0) this.timeUp() })

    // The result waits for the TV; a phone that loads during the verdict shows it at once.
    if (state.phase === "verdict" && previous && previous.phase !== "verdict") {
      this.suspense = true
      this.verdictTimer = setTimeout(() => { this.suspense = false; this.render() }, RESULT_MS)
    } else if (state.phase !== "verdict") {
      clearTimeout(this.verdictTimer)
      this.suspense = false
    }

    this.render()
    if (state.phase === "game_over" && previous && previous.phase !== "game_over" && this.won()) celebrateWin(this.gameOverTitleTarget)
  }

  render() {
    const { phase, playing, my_done: done, my_vote: vote, round } = this.state
    this.locked = phase !== "drawing" || !playing || !!done
    this.phaseGameOverTarget.classList.toggle("hidden", phase !== "game_over")
    this.secretBoxTarget.classList.toggle("hidden", !playing || !SECRET_IN.includes(phase))
    this.renderSecret()
    if (this.locked) { this.endStroke(); this.closePeek() }

    if (phase === "game_over") return this.showGameOver()
    if (round && !playing) return this.message(t("draw_impostor.watching"), t("draw_impostor.watching_hint"))

    switch (phase) {
      case "drawing":
        if (done) return this.message(t("draw_impostor.done_wait"), t("draw_impostor.done_hint"))
        this.doneButtonTarget.disabled = false
        this.peekButtonTarget.classList.toggle("hidden", !this.state.is_impostor)
        this.renderDoneButton()
        this.show("panelDraw")
        this.fitDrawing()
        this.onPeeking()
        break
      case "discussion": this.message(t("draw_impostor.discuss"), t("draw_impostor.discuss_hint")); break
      case "vote":
        if (vote) this.message(t("draw_impostor.you_voted", { name: this.nicknames[vote] || "?" }), t("draw_impostor.wait_others"))
        else this.showVote()
        break
      case "verdict": this.showVerdict(); break
      default: this.message(t(phase === "gallery" ? "draw_impostor.gallery" : "draw_impostor.get_ready"), t("draw_impostor.look_tv"))
    }
  }

  timeUp() {
    if (this.state?.phase !== "drawing") return
    this.endStroke() // saved within the server's grace
    this.locked = true
  }

  // ── The secret ────────────────────────────────────────────────────────────

  showSecret(event) {
    event.preventDefault()
    this.secretCoverTarget.classList.add("hidden")
    this.secretTarget.classList.remove("hidden")
  }

  hideSecret() {
    this.secretCoverTarget.classList.remove("hidden")
    this.secretTarget.classList.add("hidden")
  }

  block(event) { event.preventDefault() }

  renderSecret() {
    const { is_impostor: impostor, my_sentence: sentence = "" } = this.state
    this.roleTarget.textContent     = t(impostor ? "draw_impostor.role_impostor" : "draw_impostor.role_artist")
    this.sentenceTarget.textContent = sentence || ""
    this.sentenceTarget.classList.toggle("font-mono", !!impostor)
    this.sentenceTarget.classList.toggle("tracking-[0.2em]", !!impostor)
  }

  onLetters(sentence) {
    if (!this.state) return
    this.state.my_sentence = sentence
    this.renderSecret()
  }

  // ── Peek ──────────────────────────────────────────────────────────────────

  openPeek() {
    if (this.locked || !this.state.is_impostor) return
    this.endStroke()
    const { peek_used: used, players = [] } = this.state
    this.peekTitleTarget.textContent = t("draw_impostor.peek_title")
    this.peekHintTarget.textContent  = t(used ? "draw_impostor.peek_used" : "draw_impostor.peek_once")
    this.peekPaperTarget.classList.add("hidden")
    this.peekListTarget.replaceChildren(...players.filter((id) => id !== this.me && this.nicknames[id]).map((id) => {
      const button = document.createElement("button")
      button.type = "button"
      button.className = "flex items-center gap-3 rounded-2xl bg-slate-800 border border-slate-700 px-4 py-3 text-left font-bold cursor-pointer disabled:opacity-50"
      const name = document.createElement("span")
      name.className   = "truncate"
      name.textContent = this.nicknames[id]
      button.append(avatar(this.nicknames[id], "size-9"), name)
      button.addEventListener("click", () => this.peek(id))
      return button
    }))
    this.enablePeekList(!used)
    this.peekSheetTarget.classList.remove("hidden")
  }

  closePeek() {
    clearInterval(this.peekTimer)
    this.peekSheetTarget.classList.add("hidden")
  }

  enablePeekList(on) {
    this.peekListTarget.querySelectorAll("button").forEach((b) => { b.disabled = !on })
    this.peekListTarget.classList.remove("hidden")
  }

  peek(id) {
    this.enablePeekList(false)
    this.channel.perform("peek", { target_id: id })
  }

  onPeek({ target_id: id, strokes, seconds }) {
    this.state.peek_used = true
    this.showPeek(this.nicknames[id] || "?", strokes, seconds)
  }

  // A phone that reloaded in the middle of its peek sees the rest of it.
  onPeeking() {
    const peeking = this.state.peeking
    if (!peeking) return
    this.state.peeking = null
    this.showPeek(this.nicknames[peeking.target] || "?", peeking.strokes, peeking.seconds)
  }

  showPeek(title, strokes, seconds) {
    this.peekTitleTarget.textContent = title
    this.peekListTarget.classList.add("hidden")
    this.peekPaperTarget.classList.remove("hidden")
    this.peekSheetTarget.classList.remove("hidden")
    fitCanvas(this.peekCanvasTarget)
    redraw(this.peekCanvasTarget, strokes || [])

    const ends = performance.now() + seconds * 1000
    const tick = () => {
      const left = Math.ceil((ends - performance.now()) / 1000)
      this.peekHintTarget.textContent = String(Math.max(left, 0))
      if (left <= 0) this.closePeek()
    }
    clearInterval(this.peekTimer)
    this.peekTimer = setInterval(tick, 100)
    tick()
  }

  // ── Drawing ───────────────────────────────────────────────────────────────

  fitDrawing() {
    if (this.panelDrawTarget.classList.contains("hidden") || this.pointerId !== null) return
    fitCanvas(this.canvasTarget)
    redraw(this.canvasTarget, this.strokes)
  }

  // The impostor's Done after the fake one says so.
  renderDoneButton() {
    const faked = this.state.is_impostor && this.state.my_fake_done
    this.doneButtonTarget.textContent = faked ? t("draw_impostor.fake_done") : this.doneLabel
    this.fakeHintTarget.textContent   = faked ? t("draw_impostor.fake_done_hint") : ""
    this.fakeHintTarget.classList.toggle("hidden", !faked)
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
      button.setAttribute("aria-label", color === ERASER ? t("draw_impostor.eraser") : t("draw_impostor.color", { color }))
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
      button.setAttribute("aria-label", t("draw_impostor.brush", { size }))
      button.className = "size-11 rounded-xl bg-slate-800 border-2 border-slate-700 cursor-pointer grid place-items-center"
      const dot = document.createElement("span")
      dot.className = "block rounded-full bg-white"
      dot.style.width = dot.style.height = `${4 + size * 0.8}px`
      button.append(dot)
      button.addEventListener("click", () => { this.size = size; this.markTools() })
      return button
    }))
    this.markTools()
  }

  markTools() {
    this.colorsTarget.querySelectorAll("[data-color]").forEach((button) => {
      const on = button.dataset.color === this.color
      button.classList.toggle("ring-4", on)
      button.classList.toggle("ring-rose-400", on)
      button.setAttribute("aria-pressed", on)
    })
    this.sizesTarget.querySelectorAll("[data-size]").forEach((button) => {
      const on = Number(button.dataset.size) === this.size
      button.classList.toggle("border-rose-400", on)
      button.classList.toggle("border-slate-700", !on)
      button.setAttribute("aria-pressed", on)
    })
  }

  // ── Vote, verdict, the end ────────────────────────────────────────────────

  // Everyone else's drawing: pick one, then confirm (a vote can't be changed).
  showVote() {
    if (this.state.my_vote || !this.state.playing) return
    const ids = (this.state.gallery || []).filter((id) => id !== this.me && this.nicknames[id] && this.state.players.includes(id))
    if (!ids.includes(this.voteFor)) this.voteFor = null
    this.show("panelVote")
    this.voteGridTarget.replaceChildren(...ids.map((id) => {
      const button = document.createElement("button")
      button.type = "button"
      button.dataset.id = id
      button.className = "rounded-2xl border-4 border-slate-700 bg-slate-800 p-2 cursor-pointer"
      const canvas = document.createElement("canvas")
      canvas.className = "block w-full rounded-xl bg-white"
      canvas.style.aspectRatio = String(ASPECT)
      const name = document.createElement("span")
      name.className   = "mt-2 block truncate font-bold"
      name.textContent = this.nicknames[id]
      button.append(canvas, name)
      button.addEventListener("click", () => { this.voteFor = id; this.markVote() })
      return button
    }))
    this.voteGridTarget.querySelectorAll("button").forEach((button) => {
      const canvas = button.querySelector("canvas")
      fitCanvas(canvas)
      redraw(canvas, this.drawings[button.dataset.id] || [])
    })
    this.markVote()
  }

  markVote() {
    this.voteGridTarget.querySelectorAll("button").forEach((button) => {
      const on = button.dataset.id === this.voteFor
      button.classList.toggle("border-rose-400", on)
      button.classList.toggle("border-slate-700", !on)
      button.setAttribute("aria-pressed", on)
    })
    this.voteButtonTarget.disabled = !this.voteFor
  }

  vote() {
    if (!this.voteFor) return
    this.voteButtonTarget.disabled = true
    navigator.vibrate?.(20)
    this.channel.perform("vote", { target_id: this.voteFor })
  }

  showVerdict() {
    if (this.suspense) return this.message(t("draw_impostor.votes_in"), t("draw_impostor.look_tv"))
    const { verdict, sentence } = this.state
    const name = this.nicknames[verdict?.accused] || "?"
    const title = !verdict?.accused ? t(verdict?.tie ? "draw_impostor.tie" : "draw_impostor.no_votes")
      : t(verdict.caught ? "draw_impostor.was_impostor" : "draw_impostor.not_impostor", { name })
    this.message(title, t("draw_impostor.sentence_was", { sentence: sentence || "" }))
    pop(this.messageTitleTarget)
  }

  won() {
    const { playing, is_impostor: impostor, winner } = this.state
    return !!playing && (impostor ? winner === "impostor" : winner === "players")
  }

  showGameOver() {
    const { winner, win_reason: reason, impostor, playing } = this.state
    this.gameOverTitleTarget.textContent = playing
      ? t(this.won() ? "draw_impostor.you_win" : "draw_impostor.you_lose")
      : t(winner === "players" ? "draw_impostor.players_win" : "draw_impostor.impostor_wins")
    this.gameOverHintTarget.textContent = reason === "impostor_left" ? t("draw_impostor.impostor_left")
      : impostor === this.me ? t("draw_impostor.you_were")
      : t("draw_impostor.impostor_was", { name: this.nicknames[impostor] || "?" })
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
