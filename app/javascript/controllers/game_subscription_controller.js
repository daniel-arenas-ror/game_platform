import { Controller } from "@hotwired/stimulus"
import consumer from "channels/consumer"
import { t } from "controllers/shared/i18n"
import { confirmRemove, removePlayer } from "controllers/shared/remove_player"
import { avatar } from "controllers/shared/avatar"
import { pop } from "controllers/shared/celebration"
import { floatReaction } from "controllers/shared/reactions"

const REACTION_PAUSE = 300 // ms between two reactions from this phone
const MAX_REACTIONS  = 40  // floating on the TV at once

// The ✕ on a TV tile (same as rooms/_lobby_player)
const REMOVE_CLASS = "absolute -top-1 right-1 grid size-7 place-items-center rounded-full border border-slate-600 bg-slate-900 text-sm font-black text-slate-300 opacity-40 transition-opacity group-hover:opacity-100 hover:border-red-400 hover:text-red-300 focus-visible:opacity-100 focus-visible:outline-2 focus-visible:outline-red-400 disabled:opacity-50 cursor-pointer"

export default class extends Controller {
  static values = { roomCode: String, userId: String, host: Boolean, playersUrl: String, minPlayers: Number }

  connect() {
    this.subscribe()
  }

  disconnect() {
    if (this.channel) {
      this.channel.unsubscribe()
    }
  }

  subscribe() {
    console.log(`Subscribing to game channel for room: ${this.roomCodeValue}`)

    this.channel = consumer.subscriptions.create({
      channel: "GameChannel",
      room_code: this.roomCodeValue,
      player_id: this.userIdValue
    }, {
      connected: () => {
        console.log("Connected to game channel!")
      },
      // Our player was removed after being disconnected too long — send them back to join.
      rejected: () => {
        window.location.href = `/join/${this.roomCodeValue}`
      },
      received: (data) => {
        console.log("Received data on game channel:", data)

        switch (data.action) {
          case "game_started":
            window.location.reload();
            break;
          case "game_changed":
            window.location.reload();
            break;
          case "player_joined":
            this.addPlayer(data)
            break;
          case "reaction":
            if (this.hostValue) this.showReaction(data)
            break;
          case "player_left":
            document.getElementById(`player-${data.player_id}`)?.remove();
            this.updateCount()
            break;
          default:
            console.warn(`Unhandled action: ${data.action}`, data);
        }
      }
    })
  }

  // Same tile as rooms/_lobby_player (phone, or the TV's with a ✕ to remove); it pops in at the end.
  // Nicknames are typed by players, so they go in as text, never as HTML.
  addPlayer(data) {
    const playerList = document.getElementById("player-list")
    if (!playerList || document.getElementById(`player-${data.player_id}`)) return

    const tv = playerList.dataset.tiles === "tv"
    const tile = document.createElement("div")
    tile.id = `player-${data.player_id}`
    tile.className = `${tv ? "group relative " : ""}flex min-w-0 flex-col items-center gap-1 motion-safe:animate-pop-in`
    const label = document.createElement("span")
    label.className = `w-full truncate text-center ${tv ? "text-base text-white" : "text-xs text-slate-200"} font-bold`
    label.textContent = data.nickname
    tile.append(avatar(data.nickname, tv ? "size-16" : "size-12"), label)
    if (tv && this.hostValue) tile.append(this.removeButton(data))
    playerList.append(tile)
    this.updateCount()
  }

  // A phone's emoji button: sends it to the TV. A short pause between taps (the server has its own).
  react(event) {
    const button = event.currentTarget
    const now = Date.now()
    if (this.lastReaction && now - this.lastReaction < REACTION_PAUSE) return

    this.lastReaction = now
    this.channel?.perform("react", { emoji: button.dataset.emoji })
    pop(button)
    navigator.vibrate?.(15)
  }

  // The TV: the emoji floats up from the bottom with the player's name under it.
  showReaction(data) {
    floatReaction(document.getElementById("lobby-reactions-layer"), data, { max: MAX_REACTIONS })
  }

  updateCount() {
    const count = this.playerCount()
    const badge = document.getElementById("player-count")
    if (badge) badge.textContent = t("room_players.players_count", { count })
    if (count >= this.minPlayersValue) document.getElementById("start-warning")?.classList.add("hidden")
  }

  playerCount() {
    return document.querySelectorAll("#player-list > [id^='player-']").length
  }

  // Host's Start Game: with too few players, say so instead of starting an empty game.
  // The server checks again (rooms#start), so this is only the quick answer.
  start(event) {
    if (this.playerCount() >= this.minPlayersValue) return

    event.preventDefault()
    const warning = document.getElementById("start-warning")
    warning?.classList.remove("hidden")
    pop(warning)
  }

  removeButton(data) {
    const button = document.createElement("button")
    button.type = "button"
    button.className = REMOVE_CLASS
    button.dataset.action = "game-subscription#remove"
    button.dataset.playerId = data.player_id
    button.dataset.nickname = data.nickname
    const label = t("room_players.remove_player", { name: data.nickname })
    button.setAttribute("aria-label", label)
    button.title = label
    button.textContent = "✕"
    return button
  }

  // Host only. The row goes away when the "player_left" broadcast arrives.
  async remove(event) {
    const button = event.currentTarget
    const player = { id: button.dataset.playerId, nickname: button.dataset.nickname }
    if (!confirmRemove(player)) return

    button.disabled = true
    button.textContent = t("room_players.removing")
    try {
      const response = await removePlayer(this.playersUrlValue, player)
      if (!response.ok) throw new Error(response.status)
    } catch {
      button.disabled = false
      button.textContent = t("room_players.remove")
    }
  }
}
