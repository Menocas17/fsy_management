import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "frame", "company", "auxiliarCompany" ]
  static values = { url: String }

  connect() {
    this.refresh()
  }

  disconnect() {
    clearTimeout(this.timer)
  }

  refresh() {
    if (!this.hasFrameTarget) return

    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.load(), 300)
  }

  load() {
    const value = (name) => this.element.elements[`participant[${name}]`]?.value || ""
    const role = value("rol") || "joven"
    const branch = role === "auxiliar" || role === "consejero_asistente"
    const shown = branch ? this.hasAuxiliarCompanyTarget && !value("auxiliar_company_id")
                         : (role === "joven" || (role === "consejero" && this.isNew)) && !value("company_id")
    this.frameTarget.hidden = !shown
    if (!shown) return

    const params = new URLSearchParams({ fecha: value("birth_date"), genero: value("gender"), barrio: value("ward") })
    if (role !== "joven") params.set("rol", role)
    if (this.frameTarget.dataset.participantId) params.set("participant_id", this.frameTarget.dataset.participantId)
    const src = `${this.urlValue}?${params}`
    if (this.frameTarget.getAttribute("src") !== src) this.frameTarget.setAttribute("src", src)
  }

  get isNew() {
    return !this.frameTarget.dataset.participantId
  }

  choose({ params: { id, field } }) {
    const select = field === "auxiliarCompany" ? this.auxiliarCompanyTarget : this.companyTarget
    select.value = id
    select.dispatchEvent(new Event("change", { bubbles: true }))
  }
}
