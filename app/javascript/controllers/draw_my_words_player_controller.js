import { Controller } from "@hotwired/stimulus"

const PALETTE = ["#000000", "#FF0000", "#00FF00", "#0000FF", "#FFFF00", "#FF00FF"]
const BRUSH_SIZES = [2, 5, 10, 15]

export default class extends Controller {
  connect() {
    this.roomId = this.element.dataset.roomId
    this.playerId = this.element.dataset.playerId
    this.canvas = this.element.querySelector('[data-canvas-drawing]')
    this.setupCanvas()
    this.setupTools()
    this.startSyncTimer()
  }

  setupCanvas() {
    if (!this.canvas) return
    
    this.ctx = this.canvas.getContext('2d')
    this.isDrawing = false
    this.strokes = []
    this.currentColor = '#000000'
    this.currentSize = 5
    
    this.canvas.addEventListener('mousedown', (e) => this.startStroke(e))
    this.canvas.addEventListener('mousemove', (e) => this.draw(e))
    this.canvas.addEventListener('mouseup', () => this.endStroke())
    this.canvas.addEventListener('mouseout', () => this.endStroke())
    
    this.canvas.addEventListener('touchstart', (e) => this.startStroke(e))
    this.canvas.addEventListener('touchmove', (e) => this.draw(e))
    this.canvas.addEventListener('touchend', () => this.endStroke())
  }

  setupTools() {
    // Color palette
    const colorDiv = this.element.querySelector('[data-color-picker]')
    if (colorDiv) {
      PALETTE.forEach(color => {
        const btn = document.createElement('button')
        btn.style.backgroundColor = color
        btn.onclick = () => this.selectColor(color)
        colorDiv.appendChild(btn)
      })
    }
    
    // Brush sizes
    const brushDiv = this.element.querySelector('[data-brush-selector]')
    if (brushDiv) {
      BRUSH_SIZES.forEach(size => {
        const btn = document.createElement('button')
        btn.textContent = size
        btn.onclick = () => this.selectSize(size)
        brushDiv.appendChild(btn)
      })
    }
  }

  startStroke(e) {
    if (!this.canvas) return
    this.isDrawing = true
    const pos = this.getPos(e)
    this.lastX = pos.x
    this.lastY = pos.y
  }

  draw(e) {
    if (!this.isDrawing || !this.canvas) return
    
    const pos = this.getPos(e)
    this.ctx.strokeStyle = this.currentColor
    this.ctx.lineWidth = this.currentSize
    this.ctx.lineCap = 'round'
    this.ctx.beginPath()
    this.ctx.moveTo(this.lastX, this.lastY)
    this.ctx.lineTo(pos.x, pos.y)
    this.ctx.stroke()
    
    this.strokes.push({
      x: this.lastX,
      y: this.lastY,
      x2: pos.x,
      y2: pos.y,
      color: this.currentColor,
      size: this.currentSize
    })
    
    this.lastX = pos.x
    this.lastY = pos.y
  }

  endStroke() {
    this.isDrawing = false
  }

  getPos(e) {
    const rect = this.canvas.getBoundingClientRect()
    const x = (e.clientX || e.touches?.[0].clientX) - rect.left
    const y = (e.clientY || e.touches?.[0].clientY) - rect.top
    return { x, y }
  }

  selectColor(color) {
    this.currentColor = color
  }

  selectSize(size) {
    this.currentSize = size
  }

  eraser() {
    this.ctx.clearRect(0, 0, this.canvas.width, this.canvas.height)
    this.strokes = []
  }

  undo() {
    if (this.strokes.length > 0) {
      this.strokes.pop()
      this.redraw()
    }
  }

  redraw() {
    this.ctx.clearRect(0, 0, this.canvas.width, this.canvas.height)
    this.strokes.forEach(stroke => {
      this.ctx.strokeStyle = stroke.color
      this.ctx.lineWidth = stroke.size
      this.ctx.beginPath()
      this.ctx.moveTo(stroke.x, stroke.y)
      this.ctx.lineTo(stroke.x2, stroke.y2)
      this.ctx.stroke()
    })
  }

  startSyncTimer() {
    this.syncInterval = setInterval(() => this.syncDrawing(), 500)
  }

  syncDrawing() {
    if (this.strokes.length === 0) return
    
    fetch(`/rooms/${this.roomId}/draw-my-words/drawing`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-CSRF-Token': document.querySelector('meta[name=csrf-token]').content
      },
      body: JSON.stringify({ strokes: this.strokes })
    }).catch(e => console.error('Sync failed', e))
    
    this.strokes = []
  }

  submitDrawing() {
    this.syncDrawing()
    fetch(`/rooms/${this.roomId}/draw-my-words/done`, {
      method: 'POST',
      headers: { 'X-CSRF-Token': document.querySelector('meta[name=csrf-token]').content }
    }).catch(e => console.error('Submit failed', e))
  }

  submitVote(e) {
    const drawingId = e.target.dataset.drawingId
    fetch(`/rooms/${this.roomId}/draw-my-words/vote`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-CSRF-Token': document.querySelector('meta[name=csrf-token]').content
      },
      body: JSON.stringify({ drawing_player_id: drawingId })
    }).catch(e => console.error('Vote failed', e))
  }

  disconnect() {
    clearInterval(this.syncInterval)
  }
}

  selectDrawing(e) {
    this.selectedDrawingId = e.currentTarget.dataset.drawingId
    document.querySelectorAll('.drawing-option').forEach(el => {
      el.classList.remove('selected')
    })
    e.currentTarget.classList.add('selected')
  }

  submitVote() {
    if (!this.selectedDrawingId) {
      alert('Please select a drawing to vote for')
      return
    }
    
    fetch(`/rooms/${this.roomId}/draw-my-words/vote`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-CSRF-Token': document.querySelector('meta[name=csrf-token]').content
      },
      body: JSON.stringify({ drawing_player_id: this.selectedDrawingId })
    }).catch(e => console.error('Vote failed', e))
  }
