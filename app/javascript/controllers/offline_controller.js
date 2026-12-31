import { Controller } from "@hotwired/stimulus"
import { readQueue, flushQueue, showToast } from "lib/conteo_queue"
import { flushNotes, forgetSentNotes } from "lib/activity_notes"
import { flushChecks, forgetSentChecks } from "lib/task_checks"
import { forgetMealRosters, sendPendingMealScans } from "lib/meal_scans"
import { downloadManual, dropCopiesExcept, findAnyCopy, findCopy, storeCopy, KEPT_EVENT } from "lib/manual_copies"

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
    this.warmNow = this.warmNow.bind(this)
    window.addEventListener(KEPT_EVENT, this.warmNow)
    this.update()
    forgetMealRosters()

    if (!("serviceWorker" in navigator)) return
    navigator.serviceWorker.register("/service-worker", { scope: "/" }).catch(() => {})
    if (this.pagesUrlValue) this.claimed = this.claimPhone().catch(() => {})
    if (navigator.onLine) {
      flushNotes(this.ownerValue)
      flushChecks(this.ownerValue)
      sendPendingMealScans().catch(() => {})
      this.flush()
      this.timer = setTimeout(() => this.warm(), 2000)
    }
  }

  disconnect() {
    window.removeEventListener("offline", this.update)
    window.removeEventListener("online", this.wentOnline)
    window.removeEventListener("fsy:conteo-queued", this.update)
    window.removeEventListener(KEPT_EVENT, this.warmNow)
    clearTimeout(this.timer)
    clearInterval(this.retry)
  }

  wentOnline() {
    this.update()
    this.flush()
    flushNotes(this.ownerValue)
    flushChecks(this.ownerValue)
    sendPendingMealScans().catch(() => {})
  }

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

      if (status !== "kept" && window.Turbo && new URL(entry.url, location.origin).pathname === location.pathname) {
        document.addEventListener("turbo:load", () => showToast(message, type), { once: true })
        window.Turbo.visit(location.href, { action: "replace" })
      } else {
        showToast(message, type)
      }
    })
    this.update()
  }

  warmNow() {
    localStorage.removeItem("fsy:offline-warmed-at")
    this.warm()
  }

  async warm() {
    if (!this.pagesUrlValue) return
    try {
      await this.claimed
      const recent = Date.now() - Number(localStorage.getItem("fsy:offline-warmed-at") || 0) < WARM_EVERY
      if (recent && await this.stillSaved()) return

      const response = await fetch(this.pagesUrlValue, { headers: { Accept: "application/json" }, credentials: "same-origin" })
      if (!response.ok) return
      const { pages } = await response.json()
      localStorage.setItem("fsy:offline-pages", JSON.stringify(pages))
      localStorage.setItem("fsy:offline-warmed-at", String(Date.now()))
      await this.post({ type: "warm", pages })
      await this.refreshManuals(pages.flatMap((page) => page.manual || []))
    } catch (error) {
    }
  }

  async claimPhone() {
    if (localStorage.getItem("fsy:offline-owner") === this.ownerValue) return

    localStorage.removeItem("fsy:offline-warmed-at")
    localStorage.removeItem("fsy:offline-pages")
    forgetSentNotes()
    forgetSentChecks()
    forgetMealRosters({ all: true })
    localStorage.setItem("fsy:offline-owner", this.ownerValue)
    await Promise.all([caches.delete("fsy-pages"), dropCopiesExcept([])])
  }

  async stillSaved() {
    const [first] = JSON.parse(localStorage.getItem("fsy:offline-pages")) || []
    return Boolean(first && await caches.match(first.url, { ignoreVary: true }))
  }

  async refreshManuals(manuals) {
    await dropCopiesExcept(manuals.map((manual) => manual.kind))
    if (navigator.connection?.saveData) return

    for (const manual of manuals) {
      if (await findCopy(manual) || !(await findAnyCopy(manual.kind))) continue
      await storeCopy(manual, await downloadManual(manual))
    }
  }

  async post(message) {
    const registration = await navigator.serviceWorker.ready
    registration.active?.postMessage(message)
  }
}
