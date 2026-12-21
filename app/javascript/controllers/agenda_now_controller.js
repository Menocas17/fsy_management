import { Controller } from "@hotwired/stimulus"

// La agenda durante el evento: la actividad en curso lleva «Ahora» (data-agenda-now) y las que ya terminaron se
// atenúan (data-agenda-past); se revisa cada minuto. Al abrir la página, si no se pidió una actividad, baja sola
// hasta la que está en curso (o la siguiente de hoy). Se hace aquí y no en el servidor porque las listas van en
// caché, iguales para todos, y así también funciona en la copia guardada sin señal.
const EVERY = 60 * 1000

export default class extends Controller {
  static targets = ["activity"]
  static values = { scroll: Boolean }

  connect() {
    this.mark()
    this.timer = setInterval(() => this.mark(), EVERY)
    if (this.scrollValue) requestAnimationFrame(() => this.jump())
  }

  disconnect() {
    clearInterval(this.timer)
  }

  mark() {
    const now = Date.now()
    this.activityTargets.forEach((element) => {
      const { start, end } = this.times(element)
      const current = start <= now && now < end
      const past = end <= now
      element.toggleAttribute("data-agenda-now", current)
      element.toggleAttribute("data-agenda-past", past && !current)
      element.querySelectorAll("[data-agenda-now-badge]").forEach((badge) => { badge.hidden = !current })
    })
  }

  // Solo la lista visible (la del teléfono o la cuadrícula de la semana), y solo si la actividad es de hoy.
  jump() {
    const now = Date.now()
    const today = new Date().toDateString()
    const visible = this.activityTargets.filter((element) => element.offsetParent !== null)
    const target = visible.find((element) => element.hasAttribute("data-agenda-now")) ||
      visible.find((element) => {
        const { start } = this.times(element)
        return start > now && new Date(start).toDateString() === today
      })
    if (!target) return

    target.scrollIntoView({ block: "center", behavior: "auto" })
  }

  times(element) {
    return { start: Date.parse(element.dataset.startsAt), end: Date.parse(element.dataset.endsAt) }
  }
}
