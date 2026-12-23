export const CAMERA = { facingMode: "environment", width: { ideal: 1920 }, height: { ideal: 1080 } }

const READ_SIDE = 1080
const MIN_GAP_MS = 120

export async function openCamera(video, stillWanted) {
  const stream = await navigator.mediaDevices.getUserMedia({ video: CAMERA, audio: false })
  if (!stillWanted()) return closeCamera(stream)

  video.srcObject = stream
  video.setAttribute("playsinline", true)
  try {
    await video.play()
  } catch (error) {
    closeCamera(stream, video)
    throw error
  }
  return stillWanted() ? stream : closeCamera(stream, video)
}

export function closeCamera(stream, video) {
  stream?.getTracks().forEach((track) => track.stop())
  if (video) video.srcObject = null
  return null
}

export class QrReader {
  static async create(getJsQR, { engine } = {}) {
    const reader = new QrReader(getJsQR)
    const wanted = engine || (await QrReader.nativeAvailable() ? "nativo" : "worker")
    if (wanted === "nativo") reader.useNative()
    else if (wanted === "worker" && await reader.useWorker()) reader.engine = "worker"
    else reader.engine = "hilo"
    return reader
  }

  static async nativeAvailable() {
    try {
      return "BarcodeDetector" in window && (await BarcodeDetector.getSupportedFormats()).includes("qr_code")
    } catch (error) {
      return false
    }
  }

  constructor(getJsQR) {
    this.getJsQR = getJsQR
    this.busy = false
    this.nextAt = 0
  }

  ready(video) {
    return !this.busy && video.readyState === video.HAVE_ENOUGH_DATA && performance.now() >= this.nextAt
  }

  async read(video, canvas) {
    this.busy = true
    try {
      if (this.engine === "nativo") return (await this.detector.detect(video))[0]?.rawValue || null
      if (this.engine === "worker") return await this.readInWorker(video, canvas)
      return this.readHere(video, canvas)
    } catch (error) {
      return null
    } finally {
      this.busy = false
    }
  }

  close() {
    this.worker?.terminate()
    this.worker = null
  }

  useNative() {
    this.detector = new BarcodeDetector({ formats: [ "qr_code" ] })
    this.engine = "nativo"
  }

  async useWorker() {
    const jsqr = resolveModule("jsqr")
    const script = resolveModule("lib/qr_worker")
    if (!window.Worker || !jsqr || !script) return false

    try {
      this.worker = new Worker(script, { type: "module" })
      const ready = await new Promise((resolve) => {
        this.worker.onmessage = ({ data }) => resolve(data.ready)
        this.worker.onerror = () => resolve(false)
        this.worker.postMessage({ jsqr })
        setTimeout(() => resolve(false), 5000)
      })
      if (!ready) this.close()
      return ready
    } catch (error) {
      this.close()
      return false
    }
  }

  readInWorker(video, canvas) {
    const image = crop(video, canvas)
    const id = (this.lastId = (this.lastId || 0) + 1)
    return new Promise((resolve) => {
      this.worker.onmessage = ({ data }) => data.id === id && resolve(data.payload)
      this.worker.postMessage({ id, size: image.width, buffer: image.data.buffer }, [ image.data.buffer ])
    })
  }

  readHere(video, canvas) {
    const jsQR = this.getJsQR()
    if (!jsQR) return null

    const started = performance.now()
    const image = crop(video, canvas)
    const found = jsQR(image.data, image.width, image.height, { inversionAttempts: "dontInvert" })
    this.nextAt = performance.now() + Math.max(MIN_GAP_MS, (performance.now() - started) * 2)
    return found?.data || null
  }
}

function crop(video, canvas) {
  const side = Math.min(video.videoWidth, video.videoHeight)
  const size = Math.min(side, READ_SIDE)
  canvas.width = canvas.height = size
  const context = canvas.getContext("2d", { willReadFrequently: true })
  context.drawImage(video, (video.videoWidth - side) / 2, (video.videoHeight - side) / 2, side, side, 0, 0, size, size)
  return context.getImageData(0, 0, size, size)
}

function resolveModule(name) {
  try {
    if (import.meta.resolve) return import.meta.resolve(name)
  } catch (error) {
  }
  const map = document.querySelector("script[type=importmap]")
  const url = map && JSON.parse(map.textContent).imports?.[name]
  return url && new URL(url, document.baseURI).href
}
