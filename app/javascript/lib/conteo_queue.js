// La cola del Conteo sin señal: una lista confirmada sin conexión queda en este teléfono (localStorage) y se
// envía sola cuando vuelve la señal, como las llegadas del escáner. Una entrada por lista (su dirección): si se
// vuelve a confirmar, la nueva reemplaza a la guardada. La llena night_attendance_controller.js y la vacía
// offline_controller.js, que está en todas las páginas.
const KEY = "fsy:conteo-queue"

export function readQueue() {
  try {
    return JSON.parse(localStorage.getItem(KEY)) || []
  } catch (error) {
    return []
  }
}

function writeQueue(queue) {
  try {
    if (queue.length) localStorage.setItem(KEY, JSON.stringify(queue))
    else localStorage.removeItem(KEY)
  } catch (error) {
    // Sin localStorage (navegación privada): no hay dónde guardarla.
  }
}

// entries: los campos del formulario (sin el token, que se pide fresco al enviar). owner: quién la pasó, para
// no enviarla con la sesión de otra persona si en el teléfono entra alguien más.
export function queueList({ url, owner, label, entries }) {
  const queue = readQueue().filter((entry) => entry.url !== url)
  queue.push({ url, owner, label, entries: entries.filter(([ name ]) => name !== "authenticity_token"), savedAt: Date.now() })
  writeQueue(queue)
}

export function queuedFor(url) {
  return readQueue().find((entry) => entry.url === url)
}

export function removeFromQueue(url) {
  writeQueue(readQueue().filter((entry) => entry.url !== url))
}

let flushing = false

// Envía las listas guardadas de owner. Devuelve una por lista: { entry, status, message }, con status "sent",
// "failed" (el servidor no la tomó: se quita y se avisa) o "kept" (sin red o sin sesión: se intenta después).
export async function flushQueue({ owner, csrf }) {
  if (flushing || !navigator.onLine) return []

  flushing = true
  const results = []
  try {
    for (const entry of readQueue().filter((item) => item.owner === owner)) {
      const result = await send(entry, csrf)
      if (result.status !== "kept") removeFromQueue(entry.url)
      results.push({ entry, ...result })
      if (result.status === "kept") break
    }
  } finally {
    flushing = false
  }
  return results
}

async function send(entry, csrf) {
  const body = new FormData()
  entry.entries.forEach(([ name, value ]) => body.append(name, value))
  if (csrf) body.append("authenticity_token", csrf)

  let response
  try {
    response = await fetch(entry.url, {
      method: "POST", body, credentials: "same-origin",
      headers: { Accept: "text/html", "X-CSRF-Token": csrf || "" }
    })
  } catch (error) {
    return { status: "kept" }
  }

  // Se venció la sesión: queda guardada hasta que vuelva a entrar.
  if (new URL(response.url).pathname.startsWith("/session")) return { status: "kept", message: "Inicia sesión para enviar el conteo guardado." }
  if (response.status === 422) return { status: "failed", message: `El conteo guardado de ${entry.label} no se pudo enviar: la lista cambió. Ábrela y revísala.` }
  if (!response.ok) return { status: "kept" }

  // El controlador responde con un aviso (notice o alert), como si se hubiera enviado desde la página.
  const html = await response.text()
  const toast = new DOMParser().parseFromString(html, "text/html").querySelector("#flash-messages [role]")
  const text = toast?.textContent.trim().replace(/\s+/g, " ")
  if (toast?.getAttribute("role") === "alert") return { status: "failed", message: `${entry.label}: ${text}` }

  return { status: "sent", message: `Se envió el conteo de ${entry.label} que quedó guardado sin señal.` }
}

// Un aviso como los del servidor (shared/_toast), para lo que pasa en segundo plano.
export function showToast(message, type = "notice") {
  const container = document.getElementById("flash-messages")
  if (!container || !message) return

  const toast = document.createElement("div")
  toast.dataset.controller = "toast"
  toast.dataset.turboTemporary = ""
  if (type === "alert") toast.dataset.toastTimeoutValue = "0"
  toast.setAttribute("role", type === "alert" ? "alert" : "status")
  toast.className = "toast flex items-start gap-3 pl-4 pr-1.5 py-1.5 rounded-control border border-line border-l-[3px] bg-surface text-ink-900 shadow-lg dark:border-line-soft " +
    (type === "alert" ? "border-l-cat-rose dark:border-l-cat-rose" : "border-l-cat-green dark:border-l-cat-green")

  const text = document.createElement("span")
  text.className = "flex-1 min-w-0 py-1.5 text-body font-semibold break-words"
  text.textContent = message
  const close = document.createElement("button")
  close.type = "button"
  close.dataset.action = "toast#close"
  close.setAttribute("aria-label", "Cerrar aviso")
  close.className = "shrink-0 size-9 inline-flex items-center justify-center rounded-inner text-ink-500 hover:bg-canvas hover:text-ink-900 dark:hover:bg-muted transition-colors cursor-pointer"
  close.textContent = "×"
  toast.append(text, close)
  container.append(toast)
}
