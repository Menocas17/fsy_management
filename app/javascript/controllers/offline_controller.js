import { Controller } from "@hotwired/stimulus"
import { readQueue, flushQueue, showToast } from "lib/conteo_queue"

// El modo sin conexión, en todas las páginas de quien entró (layouts/application):
// - registra el service worker (app/views/pwa/service-worker.js.erb), que guarda la página «Sin conexión»;
// - de vez en cuando (WARM_EVERY) le pasa las páginas de esta persona (OfflineController#pages: la agenda,
//   «Mi QR», su lista del Conteo) para que las guarde aunque no las haya abierto;
// - muestra el aviso «Sin conexión» mientras no hay señal;
// - envía el Conteo que quedó guardado sin señal (lib/conteo_queue) en cuanto vuelve.
const WARM_EVERY = 20 * 60 * 1000
const RETRY_EVERY = 30 * 1000

export default class extends Controller {
  static targets = ["banner", "bannerText"]
  static values = { pagesUrl: String, owner: String }

  connect() {
    this.update = this.update.bind(this)
    this.wentOnline = this.wentOnline.bind(this)
    window.addEventListener("offline", this.update)
    window.addEventListener("online", this.wentOnline)
    window.addEventListener("fsy:conteo-queued", this.update)
    this.update()

    if (!("serviceWorker" in navigator)) return
    navigator.serviceWorker.register("/service-worker", { scope: "/" }).catch(() => {})
    if (navigator.onLine) {
      this.flush()
      this.timer = setTimeout(() => this.warm(), 2000)
    }
  }

  disconnect() {
    window.removeEventListener("offline", this.update)
    window.removeEventListener("online", this.wentOnline)
    window.removeEventListener("fsy:conteo-queued", this.update)
    clearTimeout(this.timer)
    clearInterval(this.retry)
  }

  wentOnline() {
    this.update()
    this.flush()
  }

  // El aviso de arriba: sin señal, y cuántos conteos esperan para salir.
  update() {
    const pending = readQueue().filter((entry) => entry.owner === this.ownerValue).length
    const offline = !navigator.onLine
    this.bannerTarget.hidden = !offline
    this.bannerTextTarget.textContent = pending
      ? `Sin conexión · ${pending === 1 ? "1 conteo" : `${pending} conteos`} por enviar`
      : "Sin conexión · lo guardado sigue a mano"

    clearInterval(this.retry)
    if (pending) this.retry = setInterval(() => this.flush(), RETRY_EVERY)
  }

  async flush() {
    if (!readQueue().some((entry) => entry.owner === this.ownerValue)) return

    const csrf = document.querySelector("meta[name=csrf-token]")?.content
    const results = await flushQueue({ owner: this.ownerValue, csrf })
    results.forEach(({ entry, status, message }) => {
      const type = status === "sent" ? "notice" : "alert"
      if (status === "kept" && !message) return

      // Si la lista enviada es la que está abierta, se recarga para mostrarla «Reporte enviado», y el aviso va
      // en la página nueva (en esta se perdería con la recarga).
      if (status !== "kept" && window.Turbo && new URL(entry.url, location.origin).pathname === location.pathname) {
        document.addEventListener("turbo:load", () => showToast(message, type), { once: true })
        window.Turbo.visit(location.href, { action: "replace" })
      } else {
        showToast(message, type)
      }
    })
    this.update()
  }

  // Las páginas de esta persona, para el service worker. Si en el teléfono entró otra cuenta, lo guardado de la
  // anterior se borra primero.
  async warm() {
    try {
      if (localStorage.getItem("fsy:offline-owner") !== this.ownerValue) {
        localStorage.removeItem("fsy:offline-warmed-at")
        localStorage.removeItem("fsy:offline-pages")
        localStorage.setItem("fsy:offline-owner", this.ownerValue)
        await this.post({ type: "clear" })
      }
      if (Date.now() - Number(localStorage.getItem("fsy:offline-warmed-at") || 0) < WARM_EVERY) return

      const response = await fetch(this.pagesUrlValue, { headers: { Accept: "application/json" }, credentials: "same-origin" })
      if (!response.ok) return
      const { pages } = await response.json()
      localStorage.setItem("fsy:offline-pages", JSON.stringify(pages))
      localStorage.setItem("fsy:offline-warmed-at", String(Date.now()))
      await this.post({ type: "warm", pages })
    } catch (error) {
      // Sin red o sin localStorage: se intenta en otra página.
    }
  }

  async post(message) {
    const registration = await navigator.serviceWorker.ready
    registration.active?.postMessage(message)
  }
}
