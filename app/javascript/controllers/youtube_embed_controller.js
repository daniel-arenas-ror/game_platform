import { Controller } from "@hotwired/stimulus"

// A YouTube video that loads only when someone presses play (games/_how_to_play_video): until then
// the page shows the thumbnail, so the heavy player never slows the page down. youtube-nocookie.com,
// like the game page's header video.
export default class extends Controller {
  static values = { id: String, title: String }

  play() {
    const params = new URLSearchParams({ autoplay: 1, rel: 0, playsinline: 1, modestbranding: 1 })
    const iframe = document.createElement("iframe")
    iframe.src = `https://www.youtube-nocookie.com/embed/${encodeURIComponent(this.idValue)}?${params}`
    iframe.title = this.titleValue
    iframe.allow = "autoplay; encrypted-media; picture-in-picture; fullscreen"
    iframe.allowFullscreen = true
    iframe.referrerPolicy = "strict-origin-when-cross-origin"
    iframe.className = "absolute inset-0 size-full border-0"
    this.element.replaceChildren(iframe)
  }
}
