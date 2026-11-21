// Players' emojis floating up on the TV: the lobby (game_subscription_controller) and every game
// screen (room_players_controller). The name under it is typed by the player, so it goes in as text.
// Capped by `max`, so a crowd tapping fast can't flood the screen. `edges` keeps them to the left and
// right sides, so the game in the middle stays readable.
export function floatReaction(layer, { emoji, nickname }, { max = 40, edges = false, size = "text-6xl" } = {}) {
  if (!layer || layer.childElementCount >= max) return

  const bubble = document.createElement("div")
  bubble.className = "absolute bottom-0 flex flex-col items-center gap-1"
  const left = edges ? (Math.random() < 0.5 ? 1 : 87) + Math.random() * 9 : 5 + Math.random() * 85
  bubble.style.left = `${left}%`
  const face = document.createElement("span")
  face.className = `${size} drop-shadow-lg select-none`
  face.textContent = emoji
  const name = document.createElement("span")
  name.className = "max-w-40 truncate rounded-full bg-slate-950/80 px-3 py-0.5 text-sm font-bold text-white"
  name.textContent = nickname || ""
  bubble.append(face, name)
  layer.append(bubble)

  const rise = layer.clientHeight * (0.6 + Math.random() * 0.3)
  const drift = (Math.random() - 0.5) * (edges ? 40 : 120)
  const reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches
  const frames = reduced
    ? [ { opacity: 0 }, { opacity: 1, offset: 0.2 }, { opacity: 0 } ]
    : [ { transform: "translate(0, 20px) scale(.5)", opacity: 0 },
        { transform: `translate(${drift / 4}px, -${rise * 0.15}px) scale(1.15)`, opacity: 1, offset: 0.15 },
        { transform: `translate(${drift}px, -${rise}px) scale(1)`, opacity: 0 } ]
  bubble.animate(frames, { duration: 3200, easing: "ease-out" }).finished.then(() => bubble.remove(), () => bubble.remove())
}
