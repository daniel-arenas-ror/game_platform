// The "Get ready!" countdown every game shows on the TV and the phones before its first round
// (GameServices::Base::GET_READY_SECONDS, 5 s), so everyone is looking at their screen when it starts.
// A full-screen overlay with the seconds counting down and a tick each second; it removes itself.
//
//   import { showGetReady } from "controllers/shared/get_ready"
//   case "get_ready": showGetReady(data.seconds); break
//
// Late joiners and reloads: pass what's left (from the state snapshot) and it shows only that.

import { t } from "controllers/shared/i18n"
import { audioContext, soundOn } from "controllers/shared/sound"
import { pop } from "controllers/shared/celebration"

const OVERLAY_ID = "shared-get-ready"

let timer = null

function tick(last) {
  if (!soundOn()) return
  const ctx = audioContext(), now = ctx.currentTime
  const osc = ctx.createOscillator(), gain = ctx.createGain()
  osc.type = "triangle"
  osc.frequency.value = last ? 1318.5 : 880
  gain.gain.setValueAtTime(0.0001, now)
  gain.gain.exponentialRampToValueAtTime(0.3, now + 0.02)
  gain.gain.exponentialRampToValueAtTime(0.0001, now + (last ? 0.5 : 0.15))
  osc.connect(gain).connect(ctx.destination)
  osc.start(now); osc.stop(now + 0.6)
}

export function hideGetReady() {
  clearInterval(timer)
  document.getElementById(OVERLAY_ID)?.remove()
}

// Shows the countdown for `seconds` (rounded up). Resolves when it ends.
export function showGetReady(seconds) {
  hideGetReady()
  let left = Math.ceil(seconds)
  if (left <= 0) return Promise.resolve()

  const overlay = document.createElement("div")
  overlay.id = OVERLAY_ID
  overlay.className = "fixed inset-0 z-50 flex flex-col items-center justify-center gap-4 bg-slate-950/95 text-center px-6"
  overlay.innerHTML = `
    <p class="text-white font-black text-4xl sm:text-6xl">${t("shared.get_ready")}</p>
    <p class="text-slate-400 font-mono text-sm sm:text-lg tracking-widest uppercase">${t("shared.starts_in")}</p>
    <p data-number class="text-yellow-400 font-black tabular-nums text-8xl sm:text-[12rem] leading-none"></p>`
  document.body.appendChild(overlay)
  const number = overlay.querySelector("[data-number]")

  const show = () => { number.textContent = left; pop(number); tick(false) }
  show()

  return new Promise((resolve) => {
    timer = setInterval(() => {
      left -= 1
      if (left > 0) return show()
      tick(true)
      hideGetReady()
      resolve()
    }, 1000)
  })
}

// Seconds left of a countdown that ends at `endsAt` (server time, seconds since the epoch).
export const secondsUntil = (endsAt) => Math.max(0, endsAt - Date.now() / 1000)
