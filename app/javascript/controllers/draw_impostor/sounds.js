// Draw Impostor's sounds, all Web Audio on the page's shared context (controllers/shared/sound), on
// the TV only: a phone that made a sound could give the impostor away.
import { CountUpSounds } from "controllers/count_up/sounds"

// note(), go() and win() are Count Up's; drumroll() is Haunted House's.
export class DrawImpostorSounds extends CountUpSounds {
  tick(last) { this.note(last ? 1318.5 : 880, last ? 0.3 : 0.1, 0, "square", 0.08) }

  // Someone finished drawing, or voted.
  done() { this.note(659.25, 0.12); this.note(987.77, 0.2, 0.07) }

  // A drawing goes up.
  show() { this.note(392, 0.15, 0, "sine"); this.note(587.33, 0.3, 0.1, "sine") }

  vote() { this.note(330, 0.1, 0, "triangle", 0.25) }

  suspense() { [ 220, 207.65, 196 ].forEach((f, i) => this.note(f, 0.6, i * 0.35, "sawtooth", 0.08)) }

  caught() { [ 523.25, 659.25, 783.99, 1046.5 ].forEach((f, i) => this.note(f, i === 3 ? 0.7 : 0.2, i * 0.1)) }

  wrong() { [ 311.13, 293.66, 277.18, 261.63 ].forEach((f, i) => this.note(f, i === 3 ? 0.9 : 0.28, i * 0.26, "sawtooth", 0.1)) }

  impostorWins() { [ 220, 261.63, 311.13, 440 ].forEach((f, i) => this.note(f, i === 3 ? 1 : 0.25, i * 0.18, "sawtooth", 0.12)) }
}
