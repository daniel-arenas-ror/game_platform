// Shared by the TV and the phones: the reveal's timing, the team colours and the game's sounds.
import { t } from "controllers/shared/i18n"
import { Sounds } from "controllers/haunted_house/common"

// The TV turns the answers over from #10 up to #1, one every FLIP_MS (the server's REVEAL_DURATION
// leaves time for all ten plus a few seconds on the full board). A phone waits for its answer's turn.
export const ANSWERS = 10
export const FLIP_MS = 700
export const flipDelay = (rank) => (ANSWERS - 1 - rank) * FLIP_MS + FLIP_MS // ms after the reveal starts
export const ALL_FLIPPED_MS = ANSWERS * FLIP_MS + FLIP_MS

export const TEAM_STYLE = {
  red:    { chip: "bg-red-500 text-white",      ring: "border-red-400",    text: "text-red-400" },
  blue:   { chip: "bg-sky-500 text-white",      ring: "border-sky-400",    text: "text-sky-400" },
  green:  { chip: "bg-green-500 text-white",    ring: "border-green-400",  text: "text-green-400" },
  yellow: { chip: "bg-yellow-400 text-slate-950", ring: "border-yellow-300", text: "text-yellow-300" }
}
export const teamName = (team) => t(`crowd_says.teams.${team}`)

export class CrowdSounds extends Sounds {
  note(frequency, seconds, delay = 0, type = "triangle", volume = 0.35) {
    if (!this.ready) return
    const ctx = this.ctx, now = ctx.currentTime + delay
    const osc = ctx.createOscillator(), gain = ctx.createGain()
    osc.type = type
    osc.frequency.value = frequency
    gain.gain.setValueAtTime(0.0001, now)
    gain.gain.exponentialRampToValueAtTime(volume, now + 0.02)
    gain.gain.exponentialRampToValueAtTime(0.0001, now + seconds)
    osc.connect(gain).connect(this.master)
    osc.start(now); osc.stop(now + seconds + 0.02)
  }

  question() { this.note(659.25, 0.15); this.note(987.77, 0.3, 0.12) }
  tick()     { this.note(1200, 0.06, 0, "square", 0.08) }
  sent()     { this.note(880, 0.12) }
  // The reveal (one answer every FLIP_MS, so each stays under 0.7 s): a bright rising "ding-ding"
  // with a sparkle when someone found the answer, a low falling "bwomp" when nobody did.
  found()    {
    this.note(880, 0.18, 0, "triangle", 0.4); this.note(1318.5, 0.35, 0.1, "triangle", 0.4)
    this.note(2637, 0.25, 0.18, "sine", 0.12)
  }
  nobody()   { this.note(233.08, 0.2, 0, "square", 0.12); this.note(174.61, 0.4, 0.18, "square", 0.12) }
  top()      { [ 523.25, 659.25, 783.99, 1046.5 ].forEach((f, i) => this.note(f, 0.3, i * 0.09)) }
  miss()     { this.note(196, 0.35, 0, "sawtooth", 0.15) }

  win() {
    [ 523.25, 659.25, 783.99, 1046.5, 1318.5 ].forEach((frequency, i) => this.note(frequency, 0.4, i * 0.14))
  }
}
