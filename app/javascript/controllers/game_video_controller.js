import { Controller } from "@hotwired/stimulus"

// The YouTube video behind the game page's header (games/_video_hero), muted and on a loop.
// Only on screens where the header shows (768px+), never with reduced motion, and only once the
// page has loaded, so the video's player doesn't slow the page down. youtube-nocookie.com: no
// YouTube cookies until someone plays a video on YouTube itself. The iframe is bigger than the
// header and fades in late, which crops and hides most of YouTube's own title and logo.
const WIDE      = "(min-width: 768px)"
const FADE_IN_MS = 1500

export default class extends Controller {
  static values  = { id: String, title: String }
  static targets = [ "frame" ]

  connect() {
    if (!window.matchMedia(WIDE).matches) return
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return

    if (document.readyState === "complete") this.load()
    else {
      this.onLoad = () => this.load()
      window.addEventListener("load", this.onLoad, { once: true })
    }
  }

  disconnect() {
    if (this.onLoad) window.removeEventListener("load", this.onLoad)
    clearTimeout(this.fadeTimer)
    this.frameTarget.innerHTML = ""
  }

  load() {
    const id = this.idValue
    const params = new URLSearchParams({
      autoplay: 1, mute: 1, loop: 1, playlist: id, // a loop needs the video as its own playlist
      controls: 0, playsinline: 1, rel: 0, disablekb: 1, iv_load_policy: 3, fs: 0
    })
    const iframe = document.createElement("iframe")
    iframe.src = `https://www.youtube-nocookie.com/embed/${encodeURIComponent(id)}?${params}`
    iframe.title = this.titleValue
    iframe.allow = "autoplay; encrypted-media; picture-in-picture"
    iframe.tabIndex = -1
    iframe.referrerPolicy = "strict-origin-when-cross-origin"
    // Covers the header like background-size: cover (16:9), plus 20% to crop YouTube's edges.
    iframe.style.cssText = `
      position: absolute; top: 50%; left: 50%; border: 0; pointer-events: none;
      width: max(100cqw, 177.78cqh); height: max(100cqh, 56.25cqw);
      transform: translate(-50%, -50%) scale(1.2); opacity: 0; transition: opacity 1s ease;`
    iframe.addEventListener("load", () => {
      this.fadeTimer = setTimeout(() => { iframe.style.opacity = "1" }, FADE_IN_MS)
    }, { once: true })
    this.frameTarget.appendChild(iframe)
  }
}
