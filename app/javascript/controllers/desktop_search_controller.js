import { Controller } from "@hotwired/stimulus"

// La barra de búsqueda del escritorio: mientras se escribe pide el menú de jóvenes y staff
// (SearchesController#suggestions) a su turbo-frame; ↑ ↓ recorren las opciones, Enter abre la elegida
// (sin ninguna, el formulario va a la lista de jóvenes como siempre) y Esc o un clic afuera lo cierran.
export default class extends Controller {
  static targets = ["input", "menu", "option"]
  static values = { url: String }

  disconnect() {
    clearTimeout(this.timer)
  }

  search() {
    clearTimeout(this.timer)
    const query = this.inputTarget.value.trim()
    if (query.length < 2) {
      this.close()
      this.menuTarget.innerHTML = ""
      return
    }
    this.timer = setTimeout(() => {
      const url = new URL(this.urlValue, window.location.origin)
      url.searchParams.set("q", query)
      this.menuTarget.src = url.toString()
    }, 200)
  }

  loaded() {
    this.active = -1
    this.highlight()
    if (document.activeElement === this.inputTarget) this.open()
  }

  open() {
    const filled = this.menuTarget.querySelector("[data-desktop-search-results]")
    this.menuTarget.hidden = !filled || this.inputTarget.value.trim().length < 2
    this.inputTarget.setAttribute("aria-expanded", String(!this.menuTarget.hidden))
  }

  close() {
    this.menuTarget.hidden = true
    this.inputTarget.setAttribute("aria-expanded", "false")
    this.active = -1
    this.highlight()
  }

  clickOutside(event) {
    if (!this.element.contains(event.target)) this.close()
  }

  navigate(event) {
    if (this.menuTarget.hidden || !this.optionTargets.length) return

    if (event.key === "ArrowDown" || event.key === "ArrowUp") {
      event.preventDefault()
      const count = this.optionTargets.length
      const step = event.key === "ArrowDown" ? 1 : -1
      this.active = ((this.active ?? -1) + step + count) % count
      this.highlight()
    } else if (event.key === "Enter" && this.active >= 0) {
      event.preventDefault()
      const option = this.optionTargets[this.active]
      this.close()
      window.Turbo.visit(option.href)
    }
  }

  highlight() {
    this.optionTargets.forEach((option, index) => option.setAttribute("aria-selected", String(index === this.active)))
    const option = this.optionTargets[this.active]
    if (option) {
      this.inputTarget.setAttribute("aria-activedescendant", option.id || "")
      option.scrollIntoView({ block: "nearest" })
    } else {
      this.inputTarget.removeAttribute("aria-activedescendant")
    }
  }
}
