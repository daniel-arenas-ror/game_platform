import { Controller } from "@hotwired/stimulus"
import * as DrawingTools from "./draw_my_words/drawing.js"

export default class extends Controller {
  static targets = ["phaseDisplay", "timerDisplay", "canvas", "colorPicker", "voteButtons", "scores"]

  connect() {
    this.roomId = this.element.dataset.roomId
    this.canvas = document.getElementById("game-canvas")

    // Connect to ActionCable
    this.subscribeToUpdates()
  }

  subscribeToUpdates() {
    App.cable.subscriptions.create(
      { channel: "Games::DrawMyWordsChannel", room_id: this.roomId, player_id: "" },
      {
        received: (data) => this.handleMessage(data)
      }
    )
  }

  handleMessage(data) {
    const { action, data: payload } = data

    switch(action) {
      case "drawing_update":
        this.updateCanvas(payload.strokes)
        break
      case "vote_received":
        this.handleVoteReceived(payload)
        break
      case "phase_changed":
        this.updatePhaseDisplay(payload)
        break
    }
  }

  updateCanvas(strokes) {
    if (this.canvas && strokes) {
      DrawingTools.redraw(this.canvas, strokes)
    }
  }

  handleVoteReceived(payload) {
    console.log("Vote received:", payload)
  }

  updatePhaseDisplay(payload) {
    if (this.hasPhaseDisplayTarget) {
      this.phaseDisplayTarget.textContent = payload.phase
    }
  }

  startGame(event) {
    event.preventDefault()
    const form = event.target
    const rounds = form.querySelector('select[name="rounds"]').value
    const timePerTurn = form.querySelector('select[name="time_per_turn"]').value

    // Emit to ActionCable channel or HTTP request
    console.log("Starting game:", { rounds, timePerTurn })
  }

  playAgain() {
    console.log("Play again clicked")
  }
}
