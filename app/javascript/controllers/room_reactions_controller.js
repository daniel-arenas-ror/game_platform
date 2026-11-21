import { Controller } from "@hotwired/stimulus"
import { pop } from "controllers/shared/celebration"

const PAUSE   = 500  // ms between two reactions from this phone (the server has its own)
const CLOSE_AFTER = 5000 // ms without a tap before the column of emojis closes

// shared/_room_reactions on players' phones during every game: the emoji button opens a column of
// reactions, and each tap goes to the TV through room_players_controller's RoomChannel subscription.
export default class extends Controller {
  static targets = [ "tray", "toggle" ]

  disconnect() {
    clearTimeout(this.timer)
  }

  open() {
    this.trayTarget.hidden ? this.expand() : this.collapse()
  }

  expand() {
    this.trayTarget.hidden = false
    this.toggleTarget.setAttribute("aria-expanded", "true")
    this.closeLater()
  }

  collapse() {
    clearTimeout(this.timer)
    this.trayTarget.hidden = true
    this.toggleTarget.setAttribute("aria-expanded", "false")
  }

  closeLater() {
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.collapse(), CLOSE_AFTER)
  }

  // A tap anywhere else (the game) closes it.
  outside(event) {
    if (!this.trayTarget.hidden && !this.element.contains(event.target)) this.collapse()
  }

  send(event) {
    const button = event.currentTarget
    const now = Date.now()
    this.closeLater()
    if (this.last && now - this.last < PAUSE) return

    this.last = now
    this.dispatch("send", { detail: { emoji: button.dataset.emoji } })
    pop(button)
    navigator.vibrate?.(15)
  }

  // The host turned reactions on or off (room_players_controller).
  toggle({ detail }) {
    this.element.hidden = !detail.enabled
    if (!detail.enabled) this.collapse()
  }
}
