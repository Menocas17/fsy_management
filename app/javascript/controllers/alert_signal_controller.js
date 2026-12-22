import { Controller } from "@hotwired/stimulus"

const SPREAD_MS = 8000

export default class extends Controller {
  static values = { id: Number }

  connect() {
    if (document.documentElement.hasAttribute("data-turbo-preview")) return

    this.timer = setTimeout(() => {
      window.dispatchEvent(new CustomEvent("alerts:changed", { detail: { id: this.idValue } }))
    }, Math.random() * SPREAD_MS)
  }

  disconnect() {
    clearTimeout(this.timer)
  }
}
