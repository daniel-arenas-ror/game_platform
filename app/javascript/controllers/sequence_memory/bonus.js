import { t } from "controllers/shared/i18n"

// The round's bonuses under a player's points: first to get it right, perfect rounds in a row.
export function bonusLines(bonus, streak, css) {
  if (!bonus) return ""
  const lines = []
  if (bonus.first)  lines.push(t("sequence_memory.first_bonus", { points: bonus.first }))
  if (bonus.streak) lines.push(t("sequence_memory.streak_bonus", { count: streak, points: bonus.streak }))
  return lines.map(line => `<p class="${css}">${line}</p>`).join("")
}
