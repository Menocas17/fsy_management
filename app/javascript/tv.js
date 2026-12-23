// La pantalla para TV (tv_screens/show): el reloj corre en el navegador y el tablero se trae cada 30 s. Sin red deja
// lo último que tenía y lo avisa.
const REFRESH_MS = 30_000

const screen = document.querySelector("[data-tv-screen]")
if (screen) {
  const board = screen.querySelector("[data-tv-board]")
  const offline = screen.querySelector("[data-tv-offline]")
  const day = screen.querySelector("[data-tv-day]")
  const clock = screen.querySelector("[data-tv-clock]")
  const meridiem = screen.querySelector("[data-tv-meridiem]")
  const format = new Intl.DateTimeFormat("en-US", { hour: "numeric", minute: "2-digit", hour12: true, timeZone: screen.dataset.timeZone })

  const tick = () => {
    const parts = Object.fromEntries(format.formatToParts(new Date()).map(({ type, value }) => [type, value]))
    clock.textContent = `${parts.hour}:${parts.minute}`
    meridiem.textContent = parts.dayPeriod.toLowerCase()
  }

  const refresh = async () => {
    try {
      const response = await fetch(screen.dataset.refreshUrl, { cache: "no-store", headers: { Accept: "text/html" } })
      if (response.status === 404) return window.location.reload()
      if (!response.ok) throw new Error(response.status)
      board.innerHTML = await response.text()
      const label = board.querySelector("[data-tv-day-label]")?.dataset.tvDayLabel
      if (label) day.textContent = label
      offline.hidden = true
    } catch {
      offline.hidden = false
    }
  }

  tick()
  setInterval(tick, 1000)
  setInterval(refresh, REFRESH_MS)
}
