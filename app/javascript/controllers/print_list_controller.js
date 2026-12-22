import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    this.update = this.update.bind(this)
    document.addEventListener("turbo:frame-load", this.update)
    this.update()
  }

  disconnect() {
    document.removeEventListener("turbo:frame-load", this.update)
  }

  update() {
    const params = new URLSearchParams(window.location.search)
    params.delete("page")
    const query = params.toString()
    this.element.href = `${window.location.pathname.replace(/\.pdf$/, "")}.pdf${query ? `?${query}` : ""}`
  }
}
