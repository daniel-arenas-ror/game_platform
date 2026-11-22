import { Controller } from "@hotwired/stimulus"
import { t, num } from "controllers/shared/i18n"
import { celebrateWin } from "controllers/shared/celebration"
import { showGetReady, hideGetReady } from "controllers/shared/get_ready"
import { soundFile } from "controllers/shared/sound"
import { track } from "controllers/shared/analytics"
import { ChainSounds } from "controllers/color_chain/sounds"
import { sequence, length, allowedMs, roundPoints, compareRuns } from "controllers/solo/rules"

const GET_READY_SECONDS = 3
const LEAD_IN_MS    = 600  // before the first flash of a round
const FLASH_MS      = 600  // the same flash and gap as the group games' TV
const GAP_MS        = 250
const TAP_MS        = 150
const NEXT_ROUND_MS = 900  // the round's points, then the next sequence
const MISS_MS       = 1200 // the wrong tap and the right one, then game over
const BEST_KEPT     = 10

const DEVICE_KEY = "solo_device"   // this phone on the challenge leaderboards
const NICK_KEY   = "solo_nickname"
const bestKey    = (game) => `solo_best_${game}`

const SM_COLORS = { idle: "#1e3a5f", lit: "#facc15", right: "#22c55e", wrong: "#ef4444" }

// localStorage can be missing or full (private windows): the game still plays without it.
const store = {
  get(key) { try { return JSON.parse(localStorage.getItem(key)) } catch { return null } },
  set(key, value) { try { localStorage.setItem(key, JSON.stringify(value)) } catch {} }
}

// A solo game (SoloController): the phone flashes the sequence, then takes the taps. Play until the
// first wrong tap or until a round's time runs out; each round scores round × 10 + a speed bonus
// (controllers/solo/rules, the same formula the server checks). The best 10 runs stay on the phone.
// During a weekly challenge the sequence comes from its seed and every run goes to its leaderboard.
export default class extends Controller {
  static values  = { game: String, rules: Object, challenge: Object, entriesUrl: String, playedUrl: String }
  static targets = [
    "startScreen", "playScreen", "overScreen",
    "nickname", "nicknameError", "timeLeft", "bestList",
    "round", "score", "status", "gain", "timeBar", "cell",
    "overReason", "overTitle", "overScore", "overStats", "challengeResult"
  ]

  connect() {
    this.colorChain = this.gameValue === "color_chain"
    this.sounds = this.colorChain ? new ChainSounds() : null
    this.click  = this.colorChain ? null : soundFile("/games/sounds/click.mp3")
    this.timers = []
    if (this.hasNicknameTarget) this.nicknameTarget.value = store.get(NICK_KEY) || ""
    this.renderBest()
    this.renderTimeLeft()
    this.clock = setInterval(() => this.renderTimeLeft(), 30_000)
    this.keepAwake()
  }

  disconnect() {
    this.stop()
    clearInterval(this.clock)
    hideGetReady()
    document.removeEventListener("visibilitychange", this.onVisible)
    this.wakeLock?.release().catch(() => {})
    this.sounds?.close()
  }

  get challenge() {
    return this.hasChallengeValue && this.challengeValue.code ? this.challengeValue : null
  }

  // ── A run ─────────────────────────────────────────────────────────────────

  async play() {
    if (this.challenge && !this.checkNickname()) return

    this.stop()
    const rules = this.rulesValue
    const seed  = this.challenge ? this.challenge.seed : Math.floor(Math.random() * 2 ** 32)
    const run   = { times: [], round: 0, score: 0, steps: sequence(rules, seed, length(rules, rules.max_rounds)) }
    this.run = run
    this.showScreen("play")
    this.renderPlay()
    track("solo_started", this.analyticsParams())
    this.statusTarget.textContent = ""

    await showGetReady(GET_READY_SECONDS)
    if (this.run === run) this.nextRound()
  }

  nextRound() {
    const rules = this.rulesValue, run = this.run
    if (run.round >= rules.max_rounds) return this.finish("max")

    run.round += 1
    this.target = run.steps.slice(0, length(rules, run.round))
    this.tapped = []
    this.phase  = "watch"
    this.renderPlay()
    this.statusTarget.textContent = t("solo.watch")
    this.setDim(true)
    this.resetBar()

    this.target.forEach((symbol, i) => this.later(LEAD_IN_MS + i * (FLASH_MS + GAP_MS), () => this.flash(symbol)))
    this.later(LEAD_IN_MS + this.target.length * (FLASH_MS + GAP_MS), () => this.openInput())
  }

  openInput() {
    this.phase = "input"
    this.setDim(false)
    this.statusTarget.textContent = t("solo.your_turn")
    this.allowed    = allowedMs(this.rulesValue, this.target.length)
    this.inputStart = performance.now()
    this.runBar(this.allowed)
    this.timeUp = this.later(this.allowed, () => this.miss(null))
  }

  tap(event) {
    if (this.phase !== "input") return

    const index = Number(event.currentTarget.dataset.index)
    navigator.vibrate?.(15)
    this.tapSound(index)
    this.light(index, TAP_MS)

    if (index !== this.target[this.tapped.length]) return this.miss(index)
    this.tapped.push(index)
    if (this.tapped.length === this.target.length) this.roundDone()
  }

  roundDone() {
    clearTimeout(this.timeUp)
    const run = this.run
    const ms  = Math.min(Math.round(performance.now() - this.inputStart), this.allowed)
    const points = roundPoints(this.rulesValue, run.round, ms)
    run.times.push(ms)
    run.score += points
    this.phase = "between"
    this.stopBar()
    this.renderPlay()
    this.showGain(points)
    this.later(NEXT_ROUND_MS, () => this.nextRound())
  }

  // A wrong tap (index), or the time running out (null): show the right cell, then game over.
  miss(index) {
    clearTimeout(this.timeUp)
    this.phase = "over"
    this.stopBar()
    navigator.vibrate?.([ 80, 50, 80 ])
    const expected = this.target[this.tapped.length]
    this.statusTarget.textContent = index === null ? t("solo.time_up") : t("solo.wrong")
    this.mark(expected, "right")
    if (index !== null) this.mark(index, "wrong")
    this.later(MISS_MS, () => this.finish(index === null ? "time" : "wrong"))
  }

  finish(reason) {
    this.stop()
    const run    = this.run
    const result = { score: run.score, rounds: run.times.length, time_ms: run.times.reduce((a, b) => a + b, 0), at: Date.now() }
    const place  = result.rounds > 0 ? this.saveBest(result) : -1

    this.overReasonTarget.textContent = t(`solo.over_${reason}`)
    this.overTitleTarget.textContent  = place === 0 ? t("solo.new_record") : t("solo.game_over")
    this.overScoreTarget.textContent  = t("shared.pts", { points: num(result.score) })
    this.overStatsTarget.textContent  = `${t("solo.rounds", { count: result.rounds })} · ${duration(result.time_ms)}`
    this.challengeResultTarget.classList.add("hidden")
    this.renderBest(result.at)
    this.showScreen("over")

    if (place === 0) { celebrateWin(this.overTitleTarget); this.sounds?.win() }
    track("solo_finished", { ...this.analyticsParams(), rounds: result.rounds, score: result.score })
    if (result.rounds === 0) return
    if (this.challenge) this.submit(run.times)
    else this.countPractice(result.rounds)
  }

  // Google Analytics: the game and how it's played, never the nickname.
  analyticsParams() {
    return { game: this.gameValue, mode: "solo", challenge: this.challenge ? "yes" : "no",
             game_language: document.documentElement.lang || "en" }
  }

  // A practice run for the admin stats (challenge runs are counted when they're sent).
  countPractice(rounds) {
    fetch(this.playedUrlValue, {
      method: "POST", keepalive: true,
      headers: { "Content-Type": "application/json", "X-CSRF-Token": csrfToken() },
      body: JSON.stringify({ rounds })
    }).catch(() => {})
  }

  // Cancels every pending flash, timer and round.
  stop() {
    this.timers.forEach(clearTimeout)
    this.timers = []
    this.phase  = null
    this.stopBar()
  }

  menu() {
    this.stop()
    this.run = null
    this.showScreen("start")
  }

  later(ms, fn) {
    const id = setTimeout(fn, ms)
    this.timers.push(id)
    return id
  }

  // ── The challenge ─────────────────────────────────────────────────────────

  checkNickname() {
    const nickname = this.nicknameTarget.value.trim()
    this.nicknameErrorTarget.classList.toggle("hidden", nickname !== "")
    if (!nickname) { this.nicknameTarget.focus(); return false }
    store.set(NICK_KEY, nickname)
    return true
  }

  async submit(times) {
    const box = this.challengeResultTarget
    box.textContent = t("solo.sending")
    box.classList.remove("hidden")
    try {
      const response = await fetch(this.entriesUrlValue, {
        method: "POST",
        headers: { "Content-Type": "application/json", "Accept": "application/json",
                   "X-CSRF-Token": csrfToken() },
        body: JSON.stringify({ device_token: deviceToken(), nickname: store.get(NICK_KEY) || "", times })
      })
      const data = await response.json().catch(() => ({}))
      if (response.ok) {
        const name = this.challenge.name
        box.textContent = data.best
          ? t("solo.challenge_best", { rank: data.rank, players: data.players, name })
          : t("solo.challenge_kept", { points: num(data.best_score), rank: data.rank, players: data.players, name })
      } else {
        box.textContent = t(data.error === "closed" ? "solo.challenge_closed" : "solo.challenge_rejected")
      }
    } catch {
      box.textContent = t("solo.challenge_offline")
    }
  }

  // ── Rendering ─────────────────────────────────────────────────────────────

  showScreen(name) {
    this.startScreenTarget.classList.toggle("hidden", name !== "start")
    this.playScreenTarget.classList.toggle("hidden", name !== "play")
    this.overScreenTarget.classList.toggle("hidden", name !== "over")
    this.element.scrollTop = 0
  }

  renderPlay() {
    this.roundTarget.textContent = t("solo.round", { round: this.run.round || 1 })
    this.scoreTarget.textContent = t("shared.pts", { points: num(this.run.score) })
    this.cellTargets.forEach((cell) => this.paint(cell, "idle"))
  }

  showGain(points) {
    this.gainTarget.textContent = `+${num(points)}`
    this.gainTarget.classList.remove("hidden")
    this.statusTarget.classList.add("invisible")
    this.gainTarget.animate([ { transform: "scale(0.6)", opacity: 0 }, { transform: "scale(1)", opacity: 1 } ], { duration: 200 })
    this.later(NEXT_ROUND_MS - 100, () => {
      this.gainTarget.classList.add("hidden")
      this.statusTarget.classList.remove("invisible")
    })
  }

  renderTimeLeft() {
    if (!this.hasTimeLeftTarget || !this.challenge) return
    const minutes = Math.floor((new Date(this.challenge.ends_at) - Date.now()) / 60_000)
    const days = Math.floor(minutes / 1440), hours = Math.floor((minutes % 1440) / 60)
    this.timeLeftTarget.textContent =
      minutes <= 0 ? t("solo.ended")
        : days > 0 ? t("solo.ends_in_days", { days, hours })
          : t("solo.ends_in_hours", { hours, minutes: minutes % 60 })
  }

  // The best runs on this phone, the one just played highlighted.
  renderBest(highlight = null) {
    const runs = store.get(bestKey(this.gameValue)) || []
    this.bestListTargets.forEach((list) => {
      list.replaceChildren()
      if (runs.length === 0) {
        const empty = document.createElement("li")
        empty.className = "text-slate-400"
        empty.textContent = t("solo.no_results")
        return list.append(empty)
      }
      runs.forEach((run, i) => {
        const row = document.createElement("li")
        row.className = `flex items-baseline gap-3 rounded-lg px-2 py-1 ${run.at === highlight ? "bg-amber-400/15 text-amber-100" : ""}`
        row.innerHTML = `<span class="w-6 font-bold text-slate-400">${i + 1}</span>
          <span class="font-black">${t("shared.pts", { points: num(run.score) })}</span>
          <span class="flex-1 text-slate-300">${t("solo.rounds", { count: run.rounds })} · ${duration(run.time_ms)}</span>
          <span class="text-xs text-slate-500">${new Date(run.at).toLocaleDateString(document.documentElement.lang || "en", { day: "numeric", month: "short" })}</span>`
        list.append(row)
      })
    })
  }

  // Keeps the run if it's in the top 10; returns its place (0 = new best) or -1.
  saveBest(result) {
    const runs = [ ...(store.get(bestKey(this.gameValue)) || []), result ].sort(compareRuns).slice(0, BEST_KEPT)
    store.set(bestKey(this.gameValue), runs)
    return runs.indexOf(result)
  }

  // ── The board ─────────────────────────────────────────────────────────────

  flash(index) {
    this.light(index, FLASH_MS)
    if (this.colorChain) this.sounds.color(this.cellTargets[index].dataset.color, FLASH_MS / 1000)
    else this.playClick()
  }

  tapSound(index) {
    if (this.colorChain) this.sounds.tap(this.cellTargets[index].dataset.color)
    else this.playClick()
  }

  playClick() {
    this.click.currentTime = 0
    this.click.play().catch(() => {})
  }

  light(index, ms) {
    const cell = this.cellTargets[index]
    this.paint(cell, "lit")
    this.later(ms, () => { if (this.phase !== "over") this.paint(cell, this.phase === "watch" ? "dim" : "idle") })
  }

  mark(index, how) {
    this.paint(this.cellTargets[index], how)
  }

  // Color Chain dims its blocks while the sequence plays, like the TV; Sequence Memory's cells stay put.
  setDim(dim) {
    this.cellTargets.forEach((cell) => this.paint(cell, dim ? "dim" : "idle"))
  }

  paint(cell, how) {
    if (this.colorChain) {
      cell.style.opacity = how === "dim" ? "0.25" : how === "wrong" ? "0.15" : "1"
      cell.style.scale   = how === "lit" || how === "right" ? "1.04" : "1"
      cell.style.outline = how === "right" ? "6px solid white" : ""
    } else {
      cell.style.backgroundColor = SM_COLORS[how] || SM_COLORS.idle
      cell.style.scale = how === "lit" ? "1.08" : "1"
    }
  }

  resetBar() {
    const bar = this.timeBarTarget
    bar.style.transition = "none"
    bar.style.width = "100%"
    bar.classList.replace("bg-amber-400", "bg-slate-600")
  }

  runBar(ms) {
    const bar = this.timeBarTarget
    bar.classList.replace("bg-slate-600", "bg-amber-400")
    bar.style.transition = "none"
    bar.style.width = "100%"
    void bar.offsetWidth
    bar.style.transition = `width ${ms}ms linear`
    bar.style.width = "0%"
  }

  stopBar() {
    if (!this.hasTimeBarTarget) return
    const bar = this.timeBarTarget
    bar.style.width = getComputedStyle(bar).width
    bar.style.transition = "none"
  }

  // The screen stays on while playing.
  async keepAwake() {
    if (!("wakeLock" in navigator)) return
    const request = async () => { try { this.wakeLock = await navigator.wakeLock.request("screen") } catch {} }
    this.onVisible = () => { if (document.visibilityState === "visible") request() }
    document.addEventListener("visibilitychange", this.onVisible)
    request()
  }
}

const csrfToken = () => document.querySelector("meta[name=csrf-token]")?.content || ""

// "1:52.4" from milliseconds.
function duration(ms) {
  const minutes = Math.floor(ms / 60_000)
  const seconds = ((ms % 60_000) / 1000).toFixed(1).padStart(4, "0")
  return `${minutes}:${seconds}`
}

// A random id for this phone on the challenge leaderboards (no account), kept in localStorage.
function deviceToken() {
  let token = store.get(DEVICE_KEY)
  if (!token) {
    token = crypto.randomUUID?.() ?? Array.from(crypto.getRandomValues(new Uint8Array(16)), (b) => b.toString(16).padStart(2, "0")).join("")
    store.set(DEVICE_KEY, token)
  }
  return token
}
