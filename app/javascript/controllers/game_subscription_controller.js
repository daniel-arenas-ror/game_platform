import { Controller } from "@hotwired/stimulus"
import consumer from "channels/consumer"
import { t } from "controllers/shared/i18n"
import { confirmRemove, removePlayer } from "controllers/shared/remove_player"
import { avatar } from "controllers/shared/avatar"
import { pop } from "controllers/shared/celebration"

const REACTION_PAUSE = 300 // ms between two reactions from this phone
const MAX_REACTIONS  = 40  // floating on the TV at once

const REMOVE_CLASS = "shrink-0 rounded-lg border border-red-500/40 bg-red-500/10 px-3 py-1.5 text-sm font-bold text-red-300 hover:bg-red-500/20 disabled:opacity-50 focus-visible:outline-2 focus-visible:outline-red-400"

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

  // Same row as rooms/_lobby_player; it pops in at the top of the list (on a phone, a tile at the end).
  // Nicknames are typed by players, so they go in as text, never as HTML.
  addPlayer(data) {
    const playerList = document.getElementById("player-list")
    if (!playerList || document.getElementById(`player-${data.player_id}`)) return

    // The phone's list is avatar tiles (rooms/_lobby_player, compact)
    if (playerList.dataset.compact) {
      const tile = document.createElement("div")
      tile.id = `player-${data.player_id}`
      tile.className = "flex min-w-0 flex-col items-center gap-1 motion-safe:animate-pop-in"
      const label = document.createElement("span")
      label.className = "w-full truncate text-center text-xs font-bold text-slate-200"
      label.textContent = data.nickname
      tile.append(avatar(data.nickname, "size-12"), label)
      playerList.append(tile)
      this.updateCount()
      return
    }

    const row = document.createElement("div")
    row.id = `player-${data.player_id}`
    row.className = "flex items-center gap-3 rounded-2xl border-2 border-purple-400 bg-slate-900 p-3 motion-safe:animate-pop-in transition-colors duration-1000"

    const name = document.createElement("span")
    name.className = "flex-1 min-w-0 truncate font-bold text-white"
    name.textContent = data.nickname

    row.append(avatar(data.nickname, "size-10 text-lg"), name)
    if (this.hostValue) row.append(this.removeButton(data))
    playerList.prepend(row)
    // Lit purple as it arrives, then settles like the others
    setTimeout(() => row.classList.replace("border-purple-400", "border-slate-700"), 1200)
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

  // The TV: the emoji floats up from the bottom with the player's name under it (typed by the
  // player, so it goes in as text). Capped, so a crowd tapping fast can't flood the screen.
  showReaction({ emoji, nickname }) {
    const layer = document.getElementById("lobby-reactions-layer")
    if (!layer || layer.childElementCount >= MAX_REACTIONS) return

    const bubble = document.createElement("div")
    bubble.className = "absolute bottom-0 flex flex-col items-center gap-1"
    bubble.style.left = `${5 + Math.random() * 85}%`
    const face = document.createElement("span")
    face.className = "text-6xl drop-shadow-lg select-none"
    face.textContent = emoji
    const name = document.createElement("span")
    name.className = "max-w-40 truncate rounded-full bg-slate-950/80 px-3 py-0.5 text-sm font-bold text-white"
    name.textContent = nickname || ""
    bubble.append(face, name)
    layer.append(bubble)

    const rise = layer.clientHeight * (0.6 + Math.random() * 0.3)
    const drift = (Math.random() - 0.5) * 120
    const reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    const frames = reduced
      ? [ { opacity: 0 }, { opacity: 1, offset: 0.2 }, { opacity: 0 } ]
      : [ { transform: "translate(0, 20px) scale(.5)", opacity: 0 },
          { transform: `translate(${drift / 4}px, -${rise * 0.15}px) scale(1.15)`, opacity: 1, offset: 0.15 },
          { transform: `translate(${drift}px, -${rise}px) scale(1)`, opacity: 0 } ]
    bubble.animate(frames, { duration: 3200, easing: "ease-out" }).finished.then(() => bubble.remove(), () => bubble.remove())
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
    button.setAttribute("aria-label", t("room_players.remove_player", { name: data.nickname }))
    button.textContent = t("room_players.remove")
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
