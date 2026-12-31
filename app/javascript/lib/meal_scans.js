const ROSTER = "fsy:meal-roster:"
const QUEUE = "fsy:meal-queue:"

export const rosterKey = (meal, expires) => `${ROSTER}${meal}:${expires}`
export const queueKey = (meal) => `${QUEUE}${meal}`

const keys = (prefix) => Object.keys(localStorage).filter((key) => key.startsWith(prefix))

// El padrón lleva dietas de menores: no se queda en el teléfono después de la comida.
export function forgetMealRosters({ all = false } = {}) {
  for (const key of keys(ROSTER)) {
    if (all || Number(key.split(":").pop()) < Date.now()) localStorage.removeItem(key)
  }
}

export async function sendPendingMealScans() {
  if (!navigator.onLine || document.querySelector("[data-controller~=meal-scanner]")) return

  for (const key of keys(QUEUE)) {
    const scans = JSON.parse(localStorage.getItem(key)) || []
    if (scans.length === 0) {
      localStorage.removeItem(key)
      continue
    }
    const batch = scans.slice(0, 100)
    const response = await fetch(`/comidas/${key.slice(QUEUE.length)}/escaner`, {
      method: "POST",
      headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content },
      body: JSON.stringify({ checkins: batch })
    })
    if (response.redirected || !response.ok) return

    const sent = new Set(batch.map((scan) => scan.client_token))
    localStorage.setItem(key, JSON.stringify((JSON.parse(localStorage.getItem(key)) || []).filter((scan) => !sent.has(scan.client_token))))
  }
}
