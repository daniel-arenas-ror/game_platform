import { Controller } from "@hotwired/stimulus"
import consumer from "channels/consumer"
import { t } from "controllers/shared/i18n"
import { avatar, avatarHtml } from "controllers/shared/avatar"
import { escapeHtml } from "controllers/shared/html"
import { confetti } from "controllers/shared/celebration"
import { showGetReady, hideGetReady, secondsUntil } from "controllers/shared/get_ready"
import { startCountdown, stopCountdown } from "controllers/haunted_house/common"
import { fitCanvas, redraw, ASPECT } from "controllers/doodle_dash/drawing"

const GAP     = 12 // px between drawings (gap-3)
const CAPTION = 44 // px under each drawing

// The TV. The server sends the public state on every phase change ("state"); each drawing arrives
// when the gallery shows it ("drawing"). Nothing secret reaches it before its time.
export default class extends Controller {
  static values  = { roomCode: String }
  static targets = [
    "roundLabel", "chances", "countdown", "headline", "hint", "tiles", "drawings",
    "verdict", "verdictAvatar", "verdictTitle", "verdictHint", "verdictSentence", "verdictVotes",
    "skipButton", "phaseGameOver", "finalAvatar", "finalTitle", "finalHint", "finalPeek"
  ]

  connect() {
    this.state     = null
    this.nicknames = {}
    this.strokes   = {} // player id → strokes of this round
    this.ticked    = [] // who's done drawing / has voted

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
    this.channel?.unsubscribe()
  }

  handleMessage(data) {
    switch (data.action) {
      case "state":          this.onState(data); break
      case "get_ready":      showGetReady(data.seconds); break
      case "drawing":        this.keepDrawings([ data.drawing ]); break
      case "drawings":       this.keepDrawings(data.drawings); this.renderDrawings(); break
      case "progress":       this.ticked = data.ids || []; this.renderTicks(); break
      case "player_left":    this.channel.perform("sync", {}); break
      case "game_restarted": window.location.reload(); break
      case "game_changed":   window.location.href = `/rooms/${this.roomCodeValue}`; break
      case "game_error":     this.headlineTarget.textContent = t("draw_impostor.error"); break
    }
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

    // A TV that opens or reloads during the countdown shows what's left of it.
    if (phase === "get_ready") { if (!previous) showGetReady(secondsUntil(state.ready_ends_at)) }
    else hideGetReady()

    if (phase === "game_over") stopCountdown(this.countdownTarget)
    else startCountdown(this.countdownTarget, state.seconds_left)

    this.roundLabelTarget.textContent = state.round ? t("shared.round", { round: state.round }) : ""
    this.chancesTarget.textContent    = t("draw_impostor.chances_left", { count: state.chances_left })
    this.renderHeadline()

    this.tilesTarget.classList.toggle("hidden", phase !== "drawing")
    this.drawingsTarget.classList.toggle("hidden", ![ "gallery", "discussion", "vote" ].includes(phase))
    this.verdictTarget.classList.toggle("hidden", phase !== "verdict")
    this.phaseGameOverTarget.classList.toggle("hidden", phase !== "game_over")
    this.skipButtonTarget.classList.toggle("hidden", ![ "gallery", "discussion" ].includes(phase))
    this.skipButtonTarget.disabled    = false
    this.skipButtonTarget.textContent = t(phase === "discussion" ? "draw_impostor.vote_now" : "draw_impostor.next")

    if (phase === "drawing") this.renderTiles()
    this.renderDrawings()
    if (phase === "verdict") this.renderVerdict()
    if (phase === "game_over") this.renderGameOver(previous && previous.phase !== phase)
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
        <span data-tick class="hidden absolute -top-3 -right-3 grid size-10 place-items-center rounded-full bg-emerald-500 font-black text-xl text-slate-950">✓</span>
      </div>`).join("")
    this.renderTicks()
  }

  // Who's done drawing, or has voted (never for whom).
  renderTicks() {
    this.element.querySelectorAll("[data-player]").forEach((tile) => {
      tile.querySelector("[data-tick]")?.classList.toggle("hidden", !this.ticked.includes(tile.dataset.player))
    })
    const done = this.ticked.filter((id) => this.players().includes(id)).length
    if (this.state?.phase === "vote") this.hintTarget.textContent = t("draw_impostor.voted_count", { done, total: this.players().length })
  }

  // The gallery's drawing alone, or every one of them as big as they fit.
  renderDrawings() {
    const phase = this.state?.phase
    if (![ "gallery", "discussion", "vote" ].includes(phase)) return

    const ids = phase === "gallery" ? [ this.galleryId() ] : (this.state.gallery || [])
    const shown = ids.filter((id) => this.strokes[id] && this.nicknames[id])
    const width = this.drawingWidth(shown.length)
    this.drawingsTarget.replaceChildren(...shown.map((id) => {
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
      caption.append(avatar(this.nicknames[id], "size-8"), name)
      const tick = document.createElement("span")
      tick.dataset.tick = ""
      tick.className    = "hidden font-black text-emerald-400"
      tick.textContent  = "✓"
      caption.append(tick)
      card.append(caption)
      return card
    }))
    this.drawingsTarget.querySelectorAll("figure").forEach((card) => {
      const canvas = card.querySelector("canvas")
      fitCanvas(canvas)
      redraw(canvas, this.strokes[card.dataset.player])
    })
    this.renderTicks()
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

  renderVerdict() {
    const { verdict, sentence, chances_left: left } = this.state
    if (!verdict) return
    const name = this.nicknames[verdict.accused]
    this.verdictAvatarTarget.replaceChildren(...(name ? [ avatar(name, "size-40") ] : []))
    this.verdictTitleTarget.textContent = !verdict.accused
      ? t(verdict.tie ? "draw_impostor.tie" : "draw_impostor.no_votes")
      : t(verdict.caught ? "draw_impostor.was_impostor" : "draw_impostor.not_impostor", { name: name || "?" })
    this.verdictTitleTarget.classList.toggle("text-emerald-400", verdict.caught)
    this.verdictTitleTarget.classList.toggle("text-rose-400", !verdict.caught)
    this.verdictHintTarget.textContent = verdict.caught ? "" : t("draw_impostor.chances_left", { count: left })
    this.verdictSentenceTarget.textContent = sentence || ""
    this.verdictVotesTarget.innerHTML = Object.entries(verdict.votes || {})
      .filter(([ from, to ]) => this.nicknames[from] && this.nicknames[to])
      .map(([ from, to ]) => `<span class="flex items-center gap-2 text-slate-300">${avatarHtml(this.nicknames[from], "size-7")}
        ${escapeHtml(this.nicknames[from])} → <b class="text-white">${escapeHtml(this.nicknames[to])}</b></span>`).join("")
  }

  renderGameOver(justNow) {
    const { winner, win_reason: reason, impostor, peek } = this.state
    const name = this.nicknames[impostor]
    this.finalAvatarTarget.replaceChildren(...(name ? [ avatar(name, "size-32") ] : []))
    this.finalTitleTarget.textContent = t(winner === "players" ? "draw_impostor.players_win" : "draw_impostor.impostor_wins")
    this.finalTitleTarget.classList.toggle("text-emerald-400", winner === "players")
    this.finalTitleTarget.classList.toggle("text-rose-400", winner !== "players")
    this.finalHintTarget.textContent = reason === "impostor_left" ? t("draw_impostor.impostor_left")
      : reason === "too_few" ? t("draw_impostor.too_few", { name: name || "?" })
      : t("draw_impostor.impostor_was", { name: name || "?" })
    const target = this.nicknames[peek?.target]
    this.finalPeekTarget.textContent = target ? t("draw_impostor.peeked", { name: target, round: peek.round }) : ""
    if (justNow) confetti(80)
  }
}
