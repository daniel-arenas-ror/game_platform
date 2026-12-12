// Draw My Words' sounds, on the TV only. go(), tick(), done(), show(), vote() and win() are Draw Impostor's.
import { DrawImpostorSounds } from "controllers/draw_impostor/sounds"

export class DrawMyWordsSounds extends DrawImpostorSounds {
  // The reveal: the drawing with the most votes.
  best() { [ 523.25, 659.25, 783.99, 1046.5 ].forEach((f, i) => this.note(f, i === 3 ? 0.6 : 0.18, i * 0.09)) }
}
