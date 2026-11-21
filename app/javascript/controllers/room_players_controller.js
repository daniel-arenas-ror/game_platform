import { Controller } from "@hotwired/stimulus"
import consumer from "channels/consumer"
import { t } from "controllers/shared/i18n"
import { confirmRemove, removePlayer } from "controllers/shared/remove_player"
import { avatar } from "controllers/shared/avatar"
import { track } from "controllers/shared/analytics"
import { floatReaction } from "controllers/shared/reactions"

const MAX_REACTIONS = 20 // floating on a game screen at once

// The shared "Players" panel (shared/_room_players) on the lobby and every game screen.
// Host: lists the room's players and removes the ones who aren't playing.
// Player: listens on RoomChannel and goes to the join page when the host removes them.
// Host: also sends the room's Google Analytics events (game_started, play_again, game_finished).
// Players' emoji reactions during a game: the phone's button (room_reactions_controller) sends them
// through this subscription, and the TV floats them along its sides (#room-reactions-layer).
export default class extends Controller {
  static values  = { roomCode: String, playerId: String, playersUrl: String, removedUrl: String }
  static targets = ["dialog", "list", "count"]

  connect() {
    this.channel = consumer.subscriptions.create(
      { channel: "RoomChannel", room_code: this.roomCodeValue, player_id: this.playerIdValue },
      { received: (data) => this.received(data) }
    )
    if (this.isHost) {
      this.refresh()
      this.claimAnalytics()
    }
  }

  disconnect() {
    this.analyticsClaim?.abort()
    this.releaseAnalytics?.()
    this.channel?.unsubscribe()
  }

  // A host with the room open in two tabs hears every event twice: the tab holding this lock sends
  // them, and the next tab takes over when it closes. Browsers without locks just send.
  claimAnalytics() {
    if (!navigator.locks) { this.sendsAnalytics = true; return }

    this.analyticsClaim = new AbortController()
    navigator.locks.request(`analytics-${this.roomCodeValue}`, { signal: this.analyticsClaim.signal }, () => {
      this.sendsAnalytics = true
      return new Promise((resolve) => { this.releaseAnalytics = resolve })
    }).catch(() => {}) // aborted: the page left while waiting
  }

  get isHost() {
    return this.hasDialogTarget
  }

  received(data) {
    // Google Analytics funnel events (Room#broadcast_analytics): only the host sends them.
    if (data.action === "analytics") {
      if (this.isHost && this.sendsAnalytics) track(data.event, data.params)
      // Every screen: the phones' "did you like it?" card (game_rating_controller) listens for this.
      if (data.event === "game_finished") this.dispatch("finished", { detail: { params: data.params } })
      return
    }
    if (data.action === "reaction") {
      floatReaction(document.getElementById("room-reactions-layer"), data, { max: MAX_REACTIONS, edges: true, size: "text-5xl" })
      return
    }
    // The host turned reactions on or off: the phone's emoji button shows or hides.
    if (data.action === "reactions") {
      this.dispatch("reactions", { detail: { enabled: data.enabled } })
      return
    }
    if (data.action === "player_left" && data.player_id === this.playerIdValue) {
      window.location.href = this.removedUrlValue
      return
    }
    if (this.isHost && (data.action === "player_left" || data.action === "player_joined")) this.refresh()
  }

  // room_reactions_controller: a player tapped an emoji.
  react({ detail }) {
    this.channel?.perform("react", { emoji: detail.emoji })
  }

  open() {
    this.dialogTarget.showModal()
    this.refresh()
  }

  close() {
    this.dialogTarget.close()
  }

  // A click on the dimmed area around the panel lands on the <dialog> itself.
  backdropClose(event) {
    if (event.target === this.dialogTarget) this.close()
  }

  async refresh() {
    try {
      const response = await fetch(this.playersUrlValue, { headers: { Accept: "application/json" } })
      if (!response.ok) throw new Error(response.status)
      this.render(await response.json())
    } catch {
      this.listTarget.replaceChildren(this.message(t("room_players.error")))
    }
  }

  render(players) {
    this.countTarget.textContent = players.length || ""
    if (players.length === 0) {
      this.listTarget.replaceChildren(this.message(t("room_players.empty")))
      return
    }
    this.listTarget.replaceChildren(...players.map((player) => this.row(player)))
  }

  // Nicknames are typed by players: they go in as text, never as HTML.
  row(player) {
    const li = document.createElement("li")
    li.className = "flex items-center gap-3 rounded-2xl border-2 border-slate-700 bg-slate-800 p-3"

    const name = document.createElement("span")
    name.className = "min-w-0 flex-1"
    const nick = document.createElement("span")
    nick.className = "block truncate font-bold"
    nick.textContent = player.nickname
    name.append(nick)
    if (!player.connected) {
      const offline = document.createElement("span")
      offline.className = "block text-xs text-amber-400"
      offline.textContent = t("room_players.offline")
      name.append(offline)
    }

    const remove = document.createElement("button")
    remove.type = "button"
    remove.className = "shrink-0 rounded-lg border border-red-500/40 bg-red-500/10 px-3 py-1.5 text-sm font-bold text-red-300 hover:bg-red-500/20 disabled:opacity-50 focus-visible:outline-2 focus-visible:outline-red-400"
    remove.textContent = t("room_players.remove")
    remove.setAttribute("aria-label", t("room_players.remove_player", { name: player.nickname }))
    remove.addEventListener("click", () => this.remove(player, remove))

    li.append(avatar(player.nickname, "size-9"), name, remove)
    return li
  }

  message(text) {
    const li = document.createElement("li")
    li.className = "py-6 text-center text-sm text-slate-500"
    li.textContent = text
    return li
  }

  async remove(player, button) {
    if (!confirmRemove(player)) return

    button.disabled = true
    button.textContent = t("room_players.removing")
    try {
      await removePlayer(this.playersUrlValue, player)
    } finally {
      this.refresh()
    }
  }
}
