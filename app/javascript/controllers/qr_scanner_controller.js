import { Controller } from "@hotwired/stimulus"
import { QrReader, openCamera, closeCamera } from "lib/qr_frame"

let jsQR
let loadingJsQR
const loadJsQR = () =>
  (loadingJsQR ||= import("jsqr")
    .then((module) => (jsQR = module.default))
    .catch(() => (loadingJsQR = null)))

export default class extends Controller {
  static targets = ["video", "canvas", "status", "start"]
  static values = {
    url: String,
    aim: { type: String, default: "Apunta al código de la caja" },
    found: { type: String, default: "Artículo" }
  }

  connect() {
    loadJsQR()
    this.onVisibility = () => { if (document.hidden) this.pause() }
    this.onLeave = () => this.pause()
    document.addEventListener("visibilitychange", this.onVisibility)
    document.addEventListener("turbo:before-cache", this.onLeave)
    window.addEventListener("pagehide", this.onLeave)
  }

  disconnect() {
    this.stop()
    this.reader?.close()
    this.reader = null
    document.removeEventListener("visibilitychange", this.onVisibility)
    document.removeEventListener("turbo:before-cache", this.onLeave)
    window.removeEventListener("pagehide", this.onLeave)
  }

  async start() {
    loadJsQR()
    const run = (this.run = (this.run || 0) + 1)
    const stillWanted = () => run === this.run && this.element.isConnected
    this.startTarget.hidden = true
    this.status("Pidiendo permiso a la cámara…")

    try {
      const reader = this.reader || await QrReader.create(() => jsQR)
      if (!stillWanted()) {
        if (reader !== this.reader) reader.close()
        return
      }
      this.reader = reader
      this.stream = await openCamera(this.videoTarget, stillWanted)
      if (!this.stream) return
    } catch (error) {
      this.startTarget.hidden = false
      this.status("No se pudo abrir la cámara. Escribe el código a mano.", true)
      return
    }

    this.status(this.aimValue)
    this.scanning = true
    this.tick()
  }

  stop() {
    this.run = (this.run || 0) + 1
    this.scanning = false
    if (this.frame) cancelAnimationFrame(this.frame)
    this.stream = closeCamera(this.stream, this.videoTarget)
  }

  pause() {
    const on = this.scanning || this.startTarget.hidden
    this.stop()
    if (!on) return

    this.startTarget.hidden = false
    this.status("Toca para volver a encender la cámara")
  }

  tick() {
    if (!this.scanning) return

    if (this.reader?.ready(this.videoTarget)) {
      this.reader.read(this.videoTarget, this.canvasTarget).then((payload) => {
        if (payload && this.scanning) this.found(payload)
      })
    }

    this.frame = requestAnimationFrame(() => this.tick())
  }

  found(payload) {
    const code = payload.trim().split("/").pop().split("?")[0]
    this.stop()
    this.status(`${this.foundValue} ${code}`)
    navigator.vibrate?.(40)
    const url = this.urlValue.replace("CODE", encodeURIComponent(code))
    window.Turbo ? Turbo.visit(url) : (window.location.href = url)
  }

  status(message, isError = false) {
    this.statusTarget.textContent = message
    this.statusTarget.classList.toggle("text-cat-rose-ink", isError)
  }
}
