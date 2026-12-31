const ROSTER = "fsy:meal-roster:"
const QUEUE = "fsy:meal-queue:"

const PATHS = { food: "/comidas", hotel: "/hotel/comidas" }

export const rosterKey = (station, meal, expires) => `${ROSTER}${station}:${meal}:${expires}`
export const queueKey = (station, meal) => `${QUEUE}${station}:${meal}`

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
    const [ station, meal ] = key.slice(QUEUE.length).split(":")
    const batch = scans.slice(0, 100)
    const response = await fetch(`${PATHS[station]}/${meal}/escaner`, {
      method: "POST",
      headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content },
      body: JSON.stringify({ checkins: batch })
    })
    if (response.redirected || !response.ok) continue

    const sent = new Set(batch.map((scan) => scan.client_token))
    localStorage.setItem(key, JSON.stringify((JSON.parse(localStorage.getItem(key)) || []).filter((scan) => !sent.has(scan.client_token))))
  }
}
