// Count Up's sounds, all Web Audio on the page's shared context (controllers/shared/sound).
// Phone: a blip per right tap that climbs as you get closer to the end, a buzz for a wrong one and a
// short run up when you finish. TV: a "go" when a round starts, a chime per finisher (lower for later
// places) and a tune at game over.
import { Sounds } from "controllers/haunted_house/common"
import { soundOn } from "controllers/shared/sound"

const C5 = 523.25, E5 = 659.25, G5 = 783.99, C6 = 1046.5

export class CountUpSounds extends Sounds {
  note(frequency, seconds, delay = 0, type = "triangle", volume = 0.35) {
    if (!this.ready) return
    const ctx = this.ctx, now = ctx.currentTime + delay
    const osc = ctx.createOscillator(), gain = ctx.createGain()
    osc.type = type
    osc.frequency.value = frequency
    gain.gain.setValueAtTime(0.0001, now)
    gain.gain.exponentialRampToValueAtTime(volume, now + 0.01)
    gain.gain.exponentialRampToValueAtTime(0.0001, now + seconds)
    osc.connect(gain).connect(this.master)
    osc.start(now); osc.stop(now + seconds + 0.02)
  }

  // A phone's first tap is the one that turns the sound on, so its sound waits for it to start.
  onPhone(play) {
    this.unlock()
    if (soundOn()) play()
    else this.ctx?.resume().then(play).catch(() => {})
  }

  // share: how far along the grid (0–1); the pitch climbs an octave and a half on the way.
  tap(share) {
    this.onPhone(() => this.note(440 * 2 ** (share * 1.5), 0.09, 0, "triangle", 0.3))
  }

  wrong() {
    this.onPhone(() => { this.note(160, 0.22, 0, "square", 0.12); this.note(120, 0.25, 0.09, "square", 0.12) })
  }

  finished() {
    this.onPhone(() => [ C5, E5, G5, C6 ].forEach((f, i) => this.note(f, 0.25, i * 0.07)))
  }

  go() {
    this.note(880, 0.18, 0, "square", 0.12)
    this.note(1318.5, 0.3, 0.12, "square", 0.12)
  }

  // First place rings highest.
  someoneFinished(place) {
    const base = place === 1 ? C6 : place === 2 ? G5 : place === 3 ? E5 : C5
    this.note(base, 0.5, 0, "sine", 0.4)
    this.note(base * 1.5, 0.4, 0.06, "sine", 0.2)
  }

  win() {
    [ C5, E5, G5, C6, G5, C6 ].forEach((f, i) => this.note(f, i === 5 ? 0.6 : 0.22, i * 0.13))
  }
}
