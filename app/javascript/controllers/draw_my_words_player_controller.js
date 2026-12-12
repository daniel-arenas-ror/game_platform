import { Controller } from "@hotwired/stimulus"
import * as DrawingTools from "./draw_my_words/drawing.js"

export default class extends Controller {
  static targets = ["canvas", "colorPicker", "brushSelector", "timerShow", "voteOptions", "scores"]

  connect() {
    this.roomId = this.element.dataset.roomId
    this.playerId = this.element.dataset.playerId
    this.canvas = document.getElementById("drawing-canvas")
    this.currentColor = DrawingTools.PALETTE[0]
    this.currentBrushSize = DrawingTools.BRUSH_SIZES[1]
    this.strokes = []
    this.isDrawing = false

    if (this.canvas) {
      DrawingTools.fitCanvas(this.canvas)
      this.setupDrawing()
    }

    this.subscribeToUpdates()
  }

  subscribeToUpdates() {
    App.cable.subscriptions.create(
      { channel: "Games::DrawMyWordsChannel", room_id: this.roomId, player_id: this.playerId },
      {
        received: (data) => this.handleMessage(data)
      }
    )
  }

  setupDrawing() {
    if (!this.canvas) return

    let currentStroke = null

    this.canvas.addEventListener("mousedown", (e) => {
      this.isDrawing = true
      currentStroke = {
        id: Date.now().toString(),
        color: this.currentColor,
        size: this.currentBrushSize,
        points: []
      }
    })

    this.canvas.addEventListener("mousemove", (e) => {
      if (!this.isDrawing || !currentStroke) return

      const rect = this.canvas.getBoundingClientRect()
      const x = (e.clientX - rect.left) / rect.width
      const y = (e.clientY - rect.top) / rect.height

      if (x >= 0 && x <= 1 && y >= 0 && y <= 1) {
        currentStroke.points.push([x, y])

        const pen = DrawingTools.createPen(this.canvas, this.currentColor, this.currentBrushSize)
        pen.add([[x, y]])
      }
    })

    this.canvas.addEventListener("mouseup", () => {
      if (this.isDrawing && currentStroke) {
        const pen = DrawingTools.createPen(this.canvas, this.currentColor, this.currentBrushSize)
        pen.end()
        this.strokes.push(currentStroke)

        // Send to server via ActionCable
        this.sendDrawing(this.strokes)
      }
      this.isDrawing = false
      currentStroke = null
    })
  }

  sendDrawing(strokes) {
    App.cable.subscriptions.subscriptions[0].send({
      action: "update_drawing",
      strokes: strokes
    })
  }

  handleMessage(data) {
    const { action, data: payload } = data

    switch(action) {
      case "drawing_update":
        this.updateRemoteCanvas(payload.strokes)
        break
      case "phase_changed":
        this.updatePhase(payload)
        break
      case "timer_tick":
        this.updateTimer(payload.seconds_left)
        break
    }
  }

  updateRemoteCanvas(strokes) {
    if (this.canvas) {
      DrawingTools.redraw(this.canvas, strokes)
    }
  }

  updatePhase(payload) {
    console.log("Phase changed:", payload.phase)
  }

  updateTimer(secondsLeft) {
    if (this.hasTimerShowTarget) {
      this.timerShowTarget.textContent = secondsLeft
    }
  }

  submitDrawing() {
    console.log("Drawing submitted:", this.strokes)
  }

  submitVote(event) {
    event.preventDefault()
    const selectedDrawing = document.querySelector('input[name="vote"]:checked')
    if (selectedDrawing) {
      App.cable.subscriptions.subscriptions[0].send({
        action: "submit_vote",
        drawing_player_id: selectedDrawing.value
      })
    }
  }

  eraser() {
    this.currentColor = DrawingTools.ERASER
  }

  undo() {
    this.strokes.pop()
    DrawingTools.redraw(this.canvas, this.strokes)
  }
}
