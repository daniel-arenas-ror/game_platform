import { Controller } from "@hotwired/stimulus"

// The host's game menu (shared/_host_game_menu, a <details>) in the top-right corner, where many games
// show the room code or the round. Like a video player's controls it shows when the screen opens and
// when the host moves the mouse, taps or presses a key, and fades out after IDLE_MS of nothing (never
// while it's open). Closes on a click outside it or Escape.
const IDLE_MS = 3000

export default class extends Controller {
  connect() {
    this.wake = () => this.show()
    this.events = [ "pointermove", "pointerdown", "keydown" ]
    this.events.forEach((name) => document.addEventListener(name, this.wake, { passive: true }))
    this.show()
  }

  disconnect() {
    this.events.forEach((name) => document.removeEventListener(name, this.wake))
    this.unlisten()
    clearTimeout(this.idle)
  }

  show() {
    this.element.classList.remove("opacity-0", "pointer-events-none")
    clearTimeout(this.idle)
    this.idle = setTimeout(() => this.hide(), IDLE_MS)
  }

  hide() {
    if (this.element.open || this.element.contains(document.activeElement)) return this.show()
    this.element.classList.add("opacity-0", "pointer-events-none")
  }

  toggle() {
    this.unlisten()
    if (!this.element.open) return this.show()

    this.onOutside = (event) => { if (!this.element.contains(event.target)) this.element.open = false }
    this.onKey = (event) => { if (event.key === "Escape") this.element.open = false }
    document.addEventListener("click", this.onOutside)
    document.addEventListener("keydown", this.onKey)
  }

  unlisten() {
    document.removeEventListener("click", this.onOutside)
    document.removeEventListener("keydown", this.onKey)
  }
}
