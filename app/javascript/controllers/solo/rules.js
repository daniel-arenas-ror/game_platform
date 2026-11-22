// Solo play's rules, the JavaScript half of SoloGames (app/services/solo_games.rb). The numbers come
// from the server (the page's rules value), so only the formulas live here. No imports, so Node can
// check it against test/fixtures/files/solo_sequences.json.

// A seeded generator of floats in [0, 1): mulberry32, the same steps as SoloGames.mulberry32.
export function mulberry32(seed) {
  let a = seed >>> 0
  return () => {
    a = (a + 0x6D2B79F5) | 0
    let t = Math.imul(a ^ (a >>> 15), 1 | a)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

// The first `count` steps of a seed's sequence: indexes into the game's cells or colours.
export function sequence(rules, seed, count) {
  const random = mulberry32(seed)
  return Array.from({ length: count }, () => Math.floor(random() * rules.symbols))
}

export const length    = (rules, round) => rules.start_length + round - 1
export const allowedMs = (rules, steps) => rules.base_ms + rules.ms_per_step * steps

export function roundPoints(rules, round, ms) {
  const top   = round * rules.points_per_round
  const bonus = Math.min(top, Math.max(0, Math.round(top * (1 - ms / allowedMs(rules, length(rules, round))))))
  return top + bonus
}

export const score = (rules, times) => times.reduce((sum, ms, i) => sum + roundPoints(rules, i + 1, ms), 0)

// Best runs first: score, then the higher round, then the faster time (as the challenge leaderboard).
export const compareRuns = (a, b) => (b.score - a.score) || (b.rounds - a.rounds) || (a.time_ms - b.time_ms)
