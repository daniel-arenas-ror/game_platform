import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    this.roomId = this.element.dataset.roomId
    this.startPolling()
  }

  startPolling() {
    this.interval = setInterval(() => this.tick(), 500)
  }

  tick() {
    fetch(`/rooms/${this.roomId}/draw-my-words/tick`, { method: 'POST' })
      .catch(e => console.error('Tick failed', e))
  }

  startGame(e) {
    e.preventDefault()
    const form = e.target
    const rounds = form.querySelector('[name=rounds]').value
    const time = form.querySelector('[name=time_per_turn]').value
    
    fetch(`/rooms/${this.roomId}/draw-my-words/config`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'X-CSRF-Token': document.querySelector('meta[name=csrf-token]').content },
      body: JSON.stringify({ rounds, time_per_turn: time })
    }).catch(e => console.error('Config failed', e))
  }

  disconnect() {
    clearInterval(this.interval)
  }
}
