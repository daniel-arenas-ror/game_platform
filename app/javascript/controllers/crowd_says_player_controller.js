import { Controller } from "@hotwired/stimulus"
import consumer from "channels/consumer"
import { t, num, placeTitle } from "controllers/shared/i18n"
import { celebrateWin } from "controllers/shared/celebration"
import { showGetReady, hideGetReady, secondsUntil } from "controllers/shared/get_ready"
import { startCountdown, stopCountdown } from "controllers/haunted_house/common"
import { flipDelay, ALL_FLIPPED_MS, TEAM_STYLE, teamName, CrowdSounds } from "controllers/crowd_says/common"

const SEND_MARGIN = 300 // ms before the time runs out: what's typed is sent, so it still counts

// A phone. Shows the question and a box for one guess. The phone only hears that the guess was
// sent; whether it's on the board shows when the TV turns that answer over, so the reveal stays a
// surprise. Whatever is typed when the time runs out is sent too.
export default class extends Controller {
  static values  = { roomCode: String, playerId: String }
  static targets = [
    "team", "phaseMessage", "messageTitle", "messageHint", "messagePoints",
    "phaseGuess", "countdown", "question", "input",
    "phaseGameOver", "gameOverTitle", "gameOverPoints"
  ]

  connect() {
    this.state    = null
    this.round    = null
    this.sent     = null  // the text this player sent this round
    this.verdict  = false // true once the TV has turned this player's answer over
    this.sounds   = new CrowdSounds()
    this.keepAwake()

    this.channel = consumer.subscriptions.create(
      { channel: "Games::CrowdSaysChannel", room_code: this.roomCodeValue, player_id: this.playerIdValue },
      {
        rejected: () => window.location.reload(),
        received: (data) => this.handleMessage(data)
      }
    )
  }

  disconnect() {
    document.removeEventListener("visibilitychange", this.onVisible)
    stopCountdown(this.countdownTarget)
    clearTimeout(this.sendTimer)
    clearTimeout(this.verdictTimer)
    hideGetReady()
    this.wakeLock?.release().catch(() => {})
    this.sounds.close()
    this.channel?.unsubscribe()
  }

  handleMessage(data) {
    switch (data.action) {
      case "state":          this.onState(data.state); break
      case "get_ready":      showGetReady(data.seconds); break
      case "guess_sent":     this.onSent(data); break
      case "player_left":    this.channel.perform("sync", {}); break
      case "game_restarted": window.location.reload(); break
      case "game_changed":   window.location.href = `/rooms/${this.roomCodeValue}`; break
    }
  }

  send(event) {
    event?.preventDefault()
    const text = this.inputTarget.value.trim()
    if (this.sent || this.state?.phase !== "question" || !text) return

    this.sent = text
    this.sounds.unlock()
    clearTimeout(this.sendTimer)
    this.inputTarget.blur()
    this.channel.perform("guess", { text })
    this.render()
  }

  onSent({ text }) {
    this.sent = text
    this.sounds.sent()
    navigator.vibrate?.(40)
    this.render()
  }

  onState(state) {
    const previous = this.state?.phase
    if (state.round !== this.round) {
      this.round   = state.round
      this.sent    = null
      this.verdict = false
      this.inputTarget.value = ""
    }
    this.state = state
    const mine = state.guesses?.[this.playerIdValue]
    if (mine) this.sent = mine.text
    else if ((state.guessed || []).includes(this.playerIdValue) && !this.sent) this.sent = "…"

    // A phone that opens during the countdown shows what's left of it.
    if (!previous && state.phase === "get_ready") showGetReady(secondsUntil(state.ready_ends_at))
    if (state.phase !== "get_ready") hideGetReady()

    clearTimeout(this.sendTimer)
    if (state.phase === "question" && !this.sent) {
      startCountdown(this.countdownTarget, state.seconds_left)
      this.sendTimer = setTimeout(() => this.send(), state.seconds_left * 1000 - SEND_MARGIN)
    } else {
      stopCountdown(this.countdownTarget)
    }

    if (state.phase === "reveal" && previous !== "reveal") this.waitForVerdict(previous === "question" || previous === "scoring")
    if (state.phase !== "reveal") clearTimeout(this.verdictTimer)
    this.render()

    if (previous === state.phase || !previous) return
    if (state.phase === "question" && !this.sent) this.inputTarget.focus()
    if (state.phase === "game_over" && this.won()) celebrateWin(this.gameOverTitleTarget)
  }

  // The verdict shows when the TV turns this player's answer over (a miss: once all ten are).
  waitForVerdict(animate) {
    clearTimeout(this.verdictTimer)
    const rank = this.state.guesses?.[this.playerIdValue]?.rank
    const wait = !animate ? 0 : rank != null ? flipDelay(rank) : ALL_FLIPPED_MS
    this.verdict = false
    this.verdictTimer = setTimeout(() => {
      this.verdict = true
      const mine = this.state.guesses?.[this.playerIdValue]
      if (mine?.rank != null) { this.sounds.found(); navigator.vibrate?.([ 40, 30, 80 ]) }
      else if (mine) { this.sounds.miss(); navigator.vibrate?.(200) }
      this.render()
    }, wait)
  }

  // ── Rendering ─────────────────────────────────────────────────────────────

  render() {
    const { phase } = this.state
    const guessing = phase === "question" && !this.sent
    this.phaseGuessTarget.classList.toggle("hidden", !guessing)
    this.phaseMessageTarget.classList.toggle("hidden", guessing || phase === "game_over")
    this.phaseGameOverTarget.classList.toggle("hidden", phase !== "game_over")
    this.renderTeam()
    this.messagePointsTarget.textContent = this.summary()

    if (guessing) this.questionTarget.textContent = this.state.question
    else if (phase === "game_over") this.showGameOver()
    else this.showMessage()
  }

  renderTeam() {
    const team = this.myTeam()
    this.teamTarget.classList.toggle("hidden", !team)
    if (!team) return
    const style = TEAM_STYLE[team] || TEAM_STYLE.red
    this.teamTarget.className = `absolute top-4 inset-x-0 mx-auto w-fit rounded-full px-4 py-1 text-sm font-black ${style.chip}`
    this.teamTarget.textContent = teamName(team)
  }

  showMessage() {
    const { phase } = this.state
    let title = t("crowd_says.get_ready"), hint = t("crowd_says.look_tv"), tone = null

    if (phase === "question") {
      title = t("crowd_says.sent", { text: this.sent })
      hint  = t("crowd_says.wait_reveal")
    } else if (phase === "reveal" || phase === "scoring") {
      const mine = this.state.guesses?.[this.playerIdValue]
      if (!this.verdict) {
        title = t("crowd_says.watch_tv")
        hint  = mine ? t("crowd_says.you_said", { text: mine.text }) : ""
      } else if (mine?.rank != null) {
        title = t("crowd_says.on_board", { rank: mine.rank + 1 })
        hint  = this.pointsHint()
        tone  = "text-green-400"
      } else {
        title = mine ? t("crowd_says.not_on_board_mine") : t("crowd_says.time_up")
        hint  = this.myTeam() ? this.pointsHint() : (mine ? t("crowd_says.you_said", { text: mine.text }) : "")
        tone  = mine ? "text-red-400" : null
      }
    }
    this.messageTitleTarget.textContent = title
    this.messageHintTarget.textContent  = hint
    this.messageTitleTarget.classList.toggle("text-green-400", tone === "text-green-400")
    this.messageTitleTarget.classList.toggle("text-red-400", tone === "text-red-400")
  }

  // This round's points: the player's, or the team's in teams mode.
  pointsHint() {
    const points = this.state.round_points?.[this.playerIdValue] || 0
    return this.myTeam() ? t("crowd_says.team_round", { points: num(points) }) : `+${num(points)}`
  }

  showGameOver() {
    const team = this.myTeam()
    if (team) {
      const best = Math.max(...Object.values(this.state.team_scores || {}))
      this.gameOverTitleTarget.textContent = this.won() ? t("crowd_says.your_team_wins") : t("crowd_says.team_wins", { team: teamName(this.bestTeam()) })
      this.gameOverPointsTarget.textContent = t("shared.pts", { points: num(this.state.team_scores?.[team] ?? best) })
    } else {
      this.gameOverTitleTarget.textContent = placeTitle(this.place())
      this.gameOverPointsTarget.textContent = t("shared.pts", { points: num(this.state.scores?.[this.playerIdValue]) })
    }
  }

  // The total; until the TV turns this player's answer over, without this round's points.
  summary() {
    const team = this.myTeam()
    const total = team ? this.state.team_scores?.[team] : this.state.scores?.[this.playerIdValue]
    const early = this.state.phase === "reveal" && !this.verdict
    const points = (total || 0) - (early ? this.state.round_points?.[this.playerIdValue] || 0 : 0)
    return this.state.phase === "waiting" || this.state.phase === "get_ready" ? "" : t("shared.pts", { points: num(points) })
  }

  myTeam() {
    return this.state?.mode === "teams" ? this.state.teams?.[this.playerIdValue] : null
  }

  bestTeam() {
    return Object.entries(this.state.team_scores || {}).sort((a, b) => b[1] - a[1])[0]?.[0]
  }

  won() {
    const team = this.myTeam()
    if (team) {
      const scores = this.state.team_scores || {}
      return scores[team] === Math.max(...Object.values(scores))
    }
    return this.place() === 1
  }

  // 1 + the players with more points. Tied players share a place.
  place() {
    const scores = this.state.scores || {}
    const mine = scores[this.playerIdValue] || 0
    return 1 + Object.values(scores).filter((points) => points > mine).length
  }

  // The phone stays awake while it waits for the TV.
  async keepAwake() {
    if (!("wakeLock" in navigator)) return
    const request = async () => { try { this.wakeLock = await navigator.wakeLock.request("screen") } catch {} }
    this.onVisible = () => { if (document.visibilityState === "visible") request() }
    document.addEventListener("visibilitychange", this.onVisible)
    request()
  }
}
