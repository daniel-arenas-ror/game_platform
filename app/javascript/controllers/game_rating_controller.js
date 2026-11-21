import { Controller } from "@hotwired/stimulus"
import { track } from "controllers/shared/analytics"

const SHOW_AFTER = 4000 // ms after the game ends, so the winner's celebration plays first

// shared/_game_rating on players' phones: "Did you like it?" when a game ends, then the social
// links. Saves the vote (rooms#rating, the admin Games page) and sends "game_rating" (rating: like / dislike) and "social_follow" to Google Analytics with
// the room's usual parameters. Asks once per room and game on each phone.
export default class extends Controller {
  static values  = { params: Object, finished: Boolean, url: String }
  static targets = [ "ask", "thanks" ]

  connect() {
    if (this.finishedValue) this.show() // the phone opened or reloaded on the game-over screen
  }

  disconnect() {
    clearTimeout(this.timer)
  }

  // room_players_controller heard the room finish a game (its "game_finished" analytics message).
  finished({ detail }) {
    if (detail?.params) this.paramsValue = detail.params
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.show(), SHOW_AFTER)
  }

  show() {
    if (this.answered()) return
    this.askTarget.hidden = false
    this.thanksTarget.hidden = true
    this.element.hidden = false
  }

  vote(event) {
    const rating = event.currentTarget.dataset.rating
    track("game_rating", { ...this.paramsValue, rating })
    this.save(rating)
    this.remember(rating)
    this.askTarget.hidden = true
    this.thanksTarget.hidden = false
  }

  // Also kept on our side, for the counts on the admin Games page. A failed save is only a lost vote.
  save(rating) {
    const token = document.querySelector("meta[name='csrf-token']")?.content
    fetch(this.urlValue, {
      method: "POST",
      headers: { "X-CSRF-Token": token, "Content-Type": "application/json" },
      body: JSON.stringify({ rating })
    }).catch(() => {})
  }

  follow(event) {
    track("social_follow", { ...this.paramsValue, network: event.currentTarget.dataset.network, placement: "game_over" })
  }

  close() {
    this.element.hidden = true
    if (!this.answered()) this.remember("closed")
  }

  get key() {
    return `game_rating:${this.paramsValue.room_code}:${this.paramsValue.game}`
  }

  answered() {
    try { return !!localStorage.getItem(this.key) } catch { return false }
  }

  remember(value) {
    try { localStorage.setItem(this.key, value) } catch {}
  }
}
