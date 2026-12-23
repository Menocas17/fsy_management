let jsQR

self.onmessage = async ({ data }) => {
  if (data.jsqr) {
    try {
      jsQR = (await import(data.jsqr)).default
      self.postMessage({ ready: true })
    } catch (error) {
      self.postMessage({ ready: false })
    }
    return
  }

  const found = jsQR(new Uint8ClampedArray(data.buffer), data.size, data.size, { inversionAttempts: "dontInvert" })
  self.postMessage({ id: data.id, payload: found?.data || null })
}
