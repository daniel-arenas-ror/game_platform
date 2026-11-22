import { Controller } from "@hotwired/stimulus"
import { t } from "controllers/shared/i18n"

// "Ends in 2 d 4 h" for a weekly challenge, counted on the visitor's clock (the server's page is
// cached for a minute). <span data-controller="time-left" data-time-left-ends-at-value="ISO time">
export default class extends Controller {
  static values = { endsAt: String }

  connect() {
    this.render()
    this.timer = setInterval(() => this.render(), 30_000)
  }

  disconnect() {
    clearInterval(this.timer)
  }

  render() {
    const minutes = Math.floor((new Date(this.endsAtValue) - Date.now()) / 60_000)
    const days = Math.floor(minutes / 1440), hours = Math.floor((minutes % 1440) / 60)
    this.element.textContent =
      minutes <= 0 ? t("solo.ended")
        : days > 0 ? t("solo.ends_in_days", { days, hours })
          : t("solo.ends_in_hours", { hours, minutes: minutes % 60 })
  }
}
