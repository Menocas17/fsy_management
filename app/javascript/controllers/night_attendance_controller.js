import { Controller } from "@hotwired/stimulus"
import { queueList, queuedFor } from "lib/conteo_queue"

const REASONS = { enfermeria: "Enfermería" }

// Pasar lista: un toque en la fila marca presente (otro lo quita); «Falta» abre la hoja del motivo. Lo marcado
// va en los campos ocultos de cada fila; aquí se lleva la cuenta y se habilita «Confirmar» al completar.
// Un reporte ya enviado llega cerrado: «Modificar» pide el motivo en su hoja y recién entonces abre la lista.
// Sin señal, confirmar la deja guardada en el teléfono (lib/conteo_queue) y offline_controller.js la envía al
// volver; al abrir la lista otra vez, lo guardado vuelve a aparecer marcado.
export default class extends Controller {
  static targets = ["list", "row", "count", "fill", "hint", "confirm", "sheet", "sheetName", "detail", "save",
    "lock", "falta", "modify", "cancel", "note", "noteText", "reasonSheet", "reason", "reasonSave", "reasonCount",
    "queued", "stale", "staleNight"]
  static values = { night: String, nightLabel: String, owner: String, label: String }

  connect() {
    // Solo sin señal se abre una copia guardada; con señal la lista es la del servidor, aunque el reloj del teléfono esté mal.
    if (!navigator.onLine && this.nightValue && this.nightValue !== currentNight()) return this.markStale()

    const queued = this.ownerValue && queuedFor(this.queueUrl)
    if (queued) this.restore(queued)
  }

  // Confirmar sin señal: ni se intenta, se guarda en el teléfono.
  submit(event) {
    if (navigator.onLine || !this.ownerValue) return

    event.preventDefault()
    this.enqueue()
  }

  // La señal se cayó mientras se enviaba (Turbo no muestra nada en ese caso): también se guarda.
  submitEnd(event) {
    const { success, fetchResponse } = event.detail
    if (success || fetchResponse || !this.ownerValue) return

    this.enqueue()
  }

  enqueue() {
    queueList({ url: this.queueUrl, owner: this.ownerValue, label: this.labelValue, entries: [ ...new FormData(this.element) ] })
    this.queuedTarget.hidden = false
    this.hintTarget.textContent = "Guardada · se envía al volver la señal"
    this.queuedTarget.scrollIntoView({ block: "nearest", behavior: "smooth" })
    window.dispatchEvent(new CustomEvent("fsy:conteo-queued"))
  }

  // Lo guardado sin señal vuelve a la lista: las marcas y, si era una corrección, el motivo.
  restore(queued) {
    const values = Object.fromEntries(queued.entries)
    const reason = values.modification_reason
    if (reason && this.hasReasonTarget) {
      this.reasonTarget.value = reason
      this.unlock()
    }
    this.rowTargets.forEach((row) => {
      const field = `marks[${row.dataset.nightJoven}]`
      const status = values[`${field}[status]`]
      if (status !== undefined) this.set(row, { status, reason: values[`${field}[absence_reason]`], detail: values[`${field}[absence_detail]`] })
    })
    this.queuedTarget.hidden = false
    this.hintTarget.textContent = "Guardada · se envía al volver la señal"
  }

  // Copia de otra noche: se ve, pero sin marcar ni confirmar.
  markStale() {
    this.staleNightTarget.textContent = this.nightLabelValue
    this.staleTarget.hidden = false
    this.lockTarget.disabled = true
    this.confirmTarget.disabled = true
    this.faltaTargets.forEach((button) => { button.hidden = true })
    if (this.hasModifyTarget) this.modifyTarget.hidden = true
  }

  get queueUrl() {
    return new URL(this.element.action, location.origin).href
  }

  toggle(event) {
    const row = event.currentTarget.closest("[data-night-attendance-target~=row]")
    this.set(row, row.dataset.state === "presente" ? {} : { status: "presente" })
  }

  openSheet(event) {
    this.current = event.currentTarget.closest("[data-night-attendance-target~=row]")
    this.reason = this.field(this.current, "reason").value || null
    this.detailTarget.value = this.field(this.current, "detail").value
    this.sheetNameTarget.textContent = this.current.dataset.name
    this.syncSheet()
    this.sheetTarget.showModal()
  }

  chooseReason(event) {
    this.reason = event.currentTarget.dataset.reason
    this.syncSheet()
    if (this.reason === "otro") this.detailTarget.focus()
  }

  syncSheet() {
    this.sheetTarget.querySelectorAll("[data-reason]").forEach((button) => {
      button.setAttribute("aria-pressed", button.dataset.reason === this.reason)
    })
    this.detailTarget.hidden = this.reason !== "otro"
    this.saveTarget.disabled = !(this.reason === "enfermeria" || (this.reason === "otro" && this.detailTarget.value.trim()))
  }

  markAbsent() {
    const detail = this.reason === "otro" ? this.detailTarget.value.trim() : ""
    this.set(this.current, { status: "ausente", reason: this.reason, detail })
    this.closeSheet()
  }

  closeSheet() {
    this.sheetTarget.close()
  }

  clickOutside(event) {
    if (event.target === this.sheetTarget) this.closeSheet()
  }

  openReason() {
    this.syncReason()
    this.reasonSheetTarget.showModal()
    this.reasonTarget.focus()
  }

  syncReason() {
    this.reasonSaveTarget.disabled = !this.reasonTarget.value.trim()
    this.reasonCountTarget.textContent = `${this.reasonTarget.value.length} / ${this.reasonTarget.maxLength}`
  }

  closeReason() {
    this.reasonSheetTarget.close()
  }

  clickOutsideReason(event) {
    if (event.target === this.reasonSheetTarget) this.closeReason()
  }

  // Con el motivo escrito, la lista se abre para corregirla y el botón pasa a «Enviar corrección».
  unlock() {
    const reason = this.reasonTarget.value.trim()
    if (!reason) return

    this.closeReason()
    this.lockTarget.disabled = false
    this.faltaTargets.forEach((button) => { button.hidden = false })
    this.modifyTarget.hidden = true
    this.cancelTarget.hidden = false
    this.confirmTarget.hidden = false
    this.noteTextTarget.textContent = reason
    this.noteTarget.hidden = false
    delete this.element.dataset.nightLocked
    this.refresh()
  }

  set(row, { status = "", reason = "", detail = "" }) {
    this.field(row, "status").value = status
    this.field(row, "reason").value = reason || ""
    this.field(row, "detail").value = detail
    if (status) row.dataset.state = status
    else delete row.dataset.state

    const label = row.querySelector("[data-night-label]")
    label.textContent = status === "presente" ? "Presente"
      : status === "ausente" ? `Ausente · ${REASONS[reason] || detail}` : "Toca para marcar presente"
    this.refresh()
    this.reorder()
  }

  // Los ausentes arriba y el resto en su orden de siempre (data-order). Las filas que cambian de lugar se
  // deslizan desde donde estaban (FLIP): se mide, se reordena y cada una parte de su posición vieja.
  reorder() {
    const rows = this.rowTargets
    const sorted = [...rows].sort((a, b) =>
      (a.dataset.state === "ausente" ? 0 : 1) - (b.dataset.state === "ausente" ? 0 : 1) || a.dataset.order - b.dataset.order)
    if (sorted.every((row, index) => row === rows[index])) return

    const before = new Map(rows.map((row) => [row, row.getBoundingClientRect().top]))
    sorted.forEach((row) => this.listTarget.appendChild(row))
    if (this.reducedMotion) return

    sorted.forEach((row) => {
      const delta = before.get(row) - row.getBoundingClientRect().top
      if (!delta) return

      row.animate([ { transform: `translateY(${delta}px)` }, { transform: "translateY(0)" } ],
                  { duration: 320, easing: "cubic-bezier(0.32, 0.72, 0, 1)" })
    })
  }

  get reducedMotion() {
    return document.documentElement.classList.contains("reduce-motion") ||
      window.matchMedia("(prefers-reduced-motion: reduce)").matches
  }

  refresh() {
    const total = this.rowTargets.length
    const marked = this.rowTargets.filter((row) => row.dataset.state).length
    this.countTarget.textContent = `${marked} de ${total}`
    this.fillTarget.style.width = `${total ? (marked * 100) / total : 0}%`
    this.confirmTarget.disabled = marked < total
    this.hintTarget.textContent = marked < total ? `Faltan ${total - marked} por marcar` : "Lista completa"
  }

  field(row, name) {
    return row.querySelector(`[data-field=${name}]`)
  }
}

// La noche de ahora, como NightAttendance.current_night: de 6 pm a 6 am es una sola (antes de las 6 am, la de ayer).
function currentNight() {
  const date = new Date(Date.now() - 6 * 60 * 60 * 1000)
  return [ date.getFullYear(), String(date.getMonth() + 1).padStart(2, "0"), String(date.getDate()).padStart(2, "0") ].join("-")
}
