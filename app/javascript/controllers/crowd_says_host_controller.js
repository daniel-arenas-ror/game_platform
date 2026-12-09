import { Controller } from "@hotwired/stimulus"
import consumer from "channels/consumer"
import { t, num } from "controllers/shared/i18n"
import { avatarHtml } from "controllers/shared/avatar"
import { escapeHtml } from "controllers/shared/html"
import { confetti } from "controllers/shared/celebration"
import { showGetReady, hideGetReady, secondsUntil } from "controllers/shared/get_ready"
import { startCountdown, stopCountdown } from "controllers/haunted_house/common"
import { ANSWERS, flipDelay, TEAM_STYLE, teamName, CrowdSounds } from "controllers/crowd_says/common"

const SCORES_SIZE = 8  // players listed beside the board
const TICK_FROM   = 5  // seconds left when the countdown starts ticking
const MISSES      = 8  // wrong guesses shown under the board at the reveal; the rest are counted
const FACES       = 12 // avatars of who has guessed, next to the countdown

// The TV. Shows the question and the board of 10 hidden answers; at the reveal it goes down the
// board from #10 up to #1 and opens the answers someone found, with their avatars. The server never
// sends the answers nobody found, so they stay secret for the next time the question comes up. The server sends the state on every phase
// change ("state") and each guess as it comes in ("guessed"). Teams mode lists the teams' points.
export default class extends Controller {
  static values  = { roomCode: String }
  static targets = [
    "soundButton", "roundLabel", "question", "countdown", "status", "guessed", "board", "misses",
    "scoresTitle", "scores", "phaseGameOver", "winner", "finalScores"
  ]

  connect() {
    this.state      = null
    this.nicknames  = {}
    this.flipped    = -1 // how many answers are turned over in this reveal
    this.sounds     = new CrowdSounds()
    this.soundLabel = this.soundButtonTarget.textContent.trim().replace(/^\S+\s*/, "")

    this.channel = consumer.subscriptions.create(
      { channel: "Games::CrowdSaysChannel", room_code: this.roomCodeValue, player_id: "" },
      {
        connected: () => this.channel.perform("start_game_loop", {}),
        received:  (data) => this.handleMessage(data)
      }
    )
  }

  disconnect() {
    stopCountdown(this.countdownTarget)
    this.stopFlips()
    hideGetReady()
    this.sounds.close()
    this.channel?.unsubscribe()
  }

  handleMessage(data) {
    switch (data.action) {
      case "state":          this.onState(data); break
      case "get_ready":      showGetReady(data.seconds); break
      case "guessed":        this.onGuessed(data); break
      case "player_left":    this.channel.perform("sync", {}); break
      case "game_restarted": window.location.reload(); break
      case "game_changed":   window.location.href = `/rooms/${this.roomCodeValue}`; break
      case "game_error":     this.questionTarget.textContent = t("crowd_says.error"); break
    }
  }

  restart(event) {
    event.currentTarget.disabled = true
    this.channel.perform("restart_game", {})
  }

  toggleSound() {
    const on = this.sounds.toggle()
    this.soundButtonTarget.textContent = `${on ? "🔊" : "🔇"} ${this.soundLabel}`
    this.soundButtonTarget.classList.toggle("opacity-50", !on)
  }

  onState({ state, nicknames }) {
    const previous = this.state?.phase
    this.state     = state
    this.nicknames = nicknames || {}

    // A TV that opens during the countdown shows what's left of it.
    if (!previous && state.phase === "get_ready") showGetReady(secondsUntil(state.ready_ends_at))
    if (state.phase !== "get_ready") hideGetReady()

    this.roundLabelTarget.textContent = state.round ? t("crowd_says.round_of", { round: state.round, total: state.total_rounds }) : ""
    if (state.phase === "question") startCountdown(this.countdownTarget, state.seconds_left, (left) => this.onTick(left))
    else stopCountdown(this.countdownTarget)

    if (state.phase === "reveal" && previous !== "reveal") this.startFlips(previous === "question" || previous === "scoring")
    if (state.phase !== "reveal") { this.stopFlips(); this.flipped = state.phase === "game_over" ? ANSWERS : -1 }

    this.renderQuestion()
    this.renderBoard()
    this.renderMisses()
    this.renderScores()
    this.phaseGameOverTarget.classList.toggle("hidden", state.phase !== "game_over")
    if (state.phase === "game_over") this.renderGameOver()

    if (previous === state.phase || !previous) return
    if (state.phase === "question") this.sounds.question()
    if (state.phase === "game_over") { this.sounds.win(); confetti(80) }
  }

  onGuessed({ player_id }) {
    if (!this.state) return
    this.state.guessed = [ ...new Set([ ...(this.state.guessed || []), player_id ]) ]
    this.renderQuestion()
    this.renderScores()
  }

  onTick(left) {
    if (left === this.lastTick) return
    this.lastTick = left
    if (left > 0 && left <= TICK_FROM) this.sounds.tick()
  }

  // ── The reveal ────────────────────────────────────────────────────────────

  // Turns the answers over one by one, #10 first. A TV that opens mid-reveal shows them all at once.
  startFlips(animate) {
    this.stopFlips()
    if (!animate) { this.flipped = ANSWERS; return }

    this.flipped = 0
    for (let i = 1; i <= ANSWERS; i++) {
      const rank = ANSWERS - i
      this.flipTimers.push(setTimeout(() => {
        this.flipped = i
        const found = this.state.board?.[rank]?.found_by?.length > 0
        if (!found) this.sounds.nobody()
        else rank === 0 ? this.sounds.top() : this.sounds.found()
        this.renderBoard()
        this.renderScores()
        if (i === ANSWERS) this.renderMisses()
      }, flipDelay(rank)))
    }
  }

  stopFlips() {
    (this.flipTimers || []).forEach(clearTimeout)
    this.flipTimers = []
  }

  isOpen(rank) {
    return this.flipped >= ANSWERS - rank
  }

  // ── Rendering ─────────────────────────────────────────────────────────────

  renderQuestion() {
    const { phase, question, guessed = [], scores = {} } = this.state
    const total = Object.keys(scores).length
    this.questionTarget.textContent = question && phase !== "game_over" ? question
      : phase === "game_over" ? "" : t("crowd_says.get_ready")

    this.statusTarget.textContent = phase === "question" ? t("crowd_says.guessed", { done: guessed.length, total }) : ""
    this.guessedTarget.innerHTML = phase === "question"
      ? guessed.slice(0, FACES).map((id) => this.nicknames[id] ? avatarHtml(this.nicknames[id], "size-9 ring-2 ring-slate-950") : "").join("")
      : ""
  }

  renderBoard() {
    const board = this.state.board || []
    const slots = Array.from({ length: ANSWERS }, (_, rank) => {
      const entry = board[rank]
      const open  = entry && this.isOpen(rank) && entry.answer
      const found = !!open
      const passed = entry && this.isOpen(rank) && !entry.answer // nobody found it: stays closed, dimmed
      const look  = found ? "border-amber-400 bg-amber-400/15"
        : passed ? "border-slate-800 bg-slate-900 opacity-60"
        : "border-slate-700 bg-slate-800"
      const faces = open ? entry.found_by.slice(0, 6).map((id) => this.nicknames[id] ? avatarHtml(this.nicknames[id], "size-8 ring-2 ring-slate-900") : "").join("") : ""
      const more  = open && entry.found_by.length > 6 ? `<span class="text-xs font-bold text-slate-300 pl-3">+${entry.found_by.length - 6}</span>` : ""
      const answer = open ? `<span class="flex-1 min-w-0 truncate font-black text-2xl lg:text-3xl uppercase text-white">${escapeHtml(entry.answer)}</span>`
        : `<span class="flex-1"></span>`

      return `<div class="flex items-center gap-3 rounded-2xl border-2 ${look} px-4 min-h-0 transition-colors duration-300">
        <span class="flex size-11 shrink-0 items-center justify-center rounded-xl ${found ? "bg-amber-400 text-slate-950" : "bg-slate-700 text-white"} font-black text-2xl tabular-nums">${rank + 1}</span>
        ${answer}
        <span class="flex -space-x-2 items-center">${faces}${more}</span>
        <span class="shrink-0 font-black tabular-nums text-xl ${found ? "text-amber-300" : "text-slate-500"}">${ANSWERS - rank}</span>
      </div>`
    })
    this.boardTarget.innerHTML = slots.join("")
  }

  // The guesses that weren't on the board, each with who typed it (player text: escaped).
  renderMisses() {
    const { phase, guesses = {} } = this.state
    const misses = Object.entries(guesses).filter(([ , guess ]) => guess.rank == null)
    const show   = phase === "reveal" && this.flipped >= ANSWERS && misses.length > 0
    this.missesTarget.classList.toggle("hidden", !show)
    if (!show) return

    const chip = (html) => `<span class="rounded-full border border-red-500/40 bg-red-500/10 px-3 py-1 text-sm font-bold text-red-300">${html}</span>`
    const shown = misses.slice(0, MISSES).map(([ id, guess ]) => chip(
      `<span class="line-through decoration-2">${escapeHtml(guess.text)}</span> <span class="font-normal text-slate-400">· ${escapeHtml(this.nicknames[id] || "?")}</span>`
    ))
    if (misses.length > MISSES) shown.push(chip(t("crowd_says.more", { count: misses.length - MISSES })))
    this.missesTarget.innerHTML = `<span class="self-center text-xs font-bold uppercase tracking-widest text-slate-400">${t("crowd_says.not_on_board")}</span>${shown.join("")}`
  }

  // Beside the board: the players (or the teams) and their points. The round's points show once the
  // whole board is turned over, so they don't give the answers away.
  renderScores() {
    const teams = this.state.mode === "teams"
    this.scoresTitleTarget.textContent = t(teams ? "crowd_says.teams_points" : "crowd_says.points")
    this.scoresTarget.innerHTML = teams ? this.teamsHtml() : this.playersHtml(this.ranking().slice(0, SCORES_SIZE))
  }

  renderGameOver() {
    const teams = this.state.mode === "teams"
    if (teams) {
      const [ best ] = this.teamRanking()
      this.winnerTarget.textContent = best ? t("crowd_says.team_wins", { team: teamName(best.team) }) : ""
      this.finalScoresTarget.innerHTML = this.teamsHtml()
    } else {
      this.winnerTarget.textContent = ""
      this.finalScoresTarget.innerHTML = this.playersHtml(this.ranking())
    }
  }

  roundShown() {
    return this.state.phase === "reveal" && this.flipped >= ANSWERS
  }

  // While the answers are still turning over, the scores leave out this round's points: the totals
  // (and their order) would give the board away.
  hiding() {
    return this.state.phase === "reveal" && !this.roundShown()
  }

  // Players the TV has no name for yet (just joined) wait for the next state.
  ranking() {
    const { scores = {}, round_points: won = {}, ranking } = this.state
    const points = (id) => (scores[id] || 0) - (this.hiding() ? won[id] || 0 : 0)
    const ids = ranking || Object.keys(scores).sort((a, b) => points(b) - points(a))
    return ids.filter((id) => this.nicknames[id]).map((id) => ({ id, name: this.nicknames[id], points: points(id) }))
  }

  teamRanking() {
    const { team_scores = {}, teams = {}, round_points: won = {} } = this.state
    return Object.entries(team_scores)
      .map(([ team, total ]) => {
        const members = Object.keys(teams).filter((id) => teams[id] === team && this.nicknames[id])
        const points  = total - (this.hiding() && members.length ? won[members[0]] || 0 : 0)
        return { team, points, members }
      })
      .sort((a, b) => b.points - a.points)
  }

  playersHtml(rows) {
    const { phase, guessed = [], round_points: won = {} } = this.state
    return rows.map(({ id, name, points }) => {
      const note = phase === "question" && guessed.includes(id) ? `<span class="text-slate-300">✓</span>`
        : this.roundShown() && won[id] ? `<span class="text-amber-300">+${num(won[id])}</span>` : ""
      return `<div class="flex items-center gap-3 rounded-xl border border-slate-700 bg-slate-800 px-3 py-2">
        ${avatarHtml(name, "size-8")}
        <span class="flex-1 min-w-0 truncate font-bold">${escapeHtml(name)}</span>
        <span class="font-bold tabular-nums">${note}</span>
        <span class="font-black tabular-nums text-amber-400">${t("shared.pts", { points: num(points) })}</span>
      </div>`
    }).join("")
  }

  teamsHtml() {
    const { guessed = [] } = this.state
    const won = this.state.round_points || {}
    return this.teamRanking().map(({ team, points, members }) => {
      const style = TEAM_STYLE[team] || TEAM_STYLE.red
      const round = this.roundShown() && members.length ? won[members[0]] : 0
      const faces = members.map((id) => {
        const done = this.state.phase === "question" && guessed.includes(id)
        return `<span class="relative">${avatarHtml(this.nicknames[id], "size-8 ring-2 ring-slate-800")}${done ? `<span class="absolute -right-1 -bottom-1 text-xs">✓</span>` : ""}</span>`
      }).join("")
      return `<div class="rounded-xl border-2 ${style.ring} bg-slate-800 px-3 py-2">
        <div class="flex items-center gap-2">
          <span class="flex-1 font-black ${style.text}">${teamName(team)}</span>
          ${round ? `<span class="font-bold text-amber-300 tabular-nums">+${num(round)}</span>` : ""}
          <span class="font-black tabular-nums text-white">${t("shared.pts", { points: num(points) })}</span>
        </div>
        <div class="mt-2 flex flex-wrap gap-1">${faces}</div>
      </div>`
    }).join("")
  }
}

