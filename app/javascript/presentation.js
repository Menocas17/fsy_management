const IDLE_MS = 3_000
const SMALLEST_FIT = 0.6
const SWIPE_PX = 50

const deck = document.querySelector("[data-deck]")
if (deck) {
  const stage = deck.querySelector("[data-deck-stage]")
  const bar = deck.querySelector("[data-deck-bar]")
  const groupSelect = deck.querySelector("[data-deck-group]")
  const slides = [...deck.querySelectorAll("[data-deck-slide]")]
  const dayTabs = [...deck.querySelectorAll("[data-deck-day-tab]")]
  const belongs = (element, group) => element.dataset.deckGroups.split(" ").includes(group)

  let visible = slides
  let current = slides[0]

  const fit = () => {
    let scale = 1
    current.style.setProperty("--fit", scale)
    while (window.matchMedia("(pointer: fine)").matches && current.scrollHeight > current.clientHeight + 1 && scale > SMALLEST_FIT) {
      scale -= 0.05
      current.style.setProperty("--fit", scale)
    }
  }

  const remember = () => {
    const url = new URL(window.location)
    url.searchParams.set("para", groupSelect.value)
    url.hash = current.dataset.deckSlide
    history.replaceState(null, "", url)
  }

  const show = (slide) => {
    if (!slide) return
    current = slide
    slides.forEach((item) => { item.hidden = item !== slide })
    slide.scrollTop = 0
    dayTabs.forEach((tab) => {
      const active = tab.dataset.deckDayTab === slide.dataset.deckDay
      tab.toggleAttribute("aria-current", active)
      if (active) tab.scrollIntoView({ block: "nearest", inline: "center" })
    })
    fit()
    remember()
  }

  const find = (id) => visible.find((slide) => slide.dataset.deckSlide === id)
  const move = (step) => show(visible[visible.indexOf(current) + step])

  const moveDay = (step) => {
    const starts = visible.filter((slide) => slide === slides[0] || slide.dataset.deckSlide.startsWith("dia-"))
    const own = starts.findIndex((slide) => slide.dataset.deckDay === current.dataset.deckDay)
    const insideDay = step < 0 && current !== starts[own]
    show(starts[insideDay ? own : own + step])
  }

  const applyGroup = (group) => {
    deck.querySelectorAll("[data-deck-note]").forEach((note) => { note.hidden = note.dataset.deckNote !== group })
    deck.querySelectorAll("[data-deck-list]").forEach((list) => {
      const rows = [...list.children]
      rows.forEach((row) => { row.hidden = !belongs(row, group) })
      list.style.setProperty("--rows", Math.max(Math.ceil(rows.filter((row) => !row.hidden).length / 2), 1))
    })

    const activities = slides.filter((slide) => slide.dataset.deckGroups && belongs(slide, group))
    const days = new Set(activities.map((slide) => slide.dataset.deckDay))
    visible = slides.filter((slide) => activities.includes(slide) || (!slide.dataset.deckGroups && (!slide.dataset.deckDay || days.has(slide.dataset.deckDay))))
    dayTabs.forEach((tab) => { tab.hidden = !days.has(tab.dataset.deckDayTab) })

    days.forEach((day) => {
      const ofDay = activities.filter((slide) => slide.dataset.deckDay === day)
      ofDay.forEach((slide, index) => {
        slide.querySelector("[data-deck-position]").textContent = `${index + 1} de ${ofDay.length}`
        const following = slide.querySelector("[data-deck-following]")
        following.hidden = !ofDay[index + 1]
        following.querySelector("b").textContent = ofDay[index + 1]?.dataset.deckLabel || ""
      })
    })
  }

  const enterFullscreen = () => document.documentElement.requestFullscreen?.().catch(() => {})
  const toggleFullscreen = () => (document.fullscreenElement ? document.exitFullscreen() : enterFullscreen())

  let wakeLock = null
  const keepAwake = async () => {
    if (document.visibilityState !== "visible" || (wakeLock && !wakeLock.released)) return
    wakeLock = await navigator.wakeLock?.request("screen").catch(() => null)
  }

  let idle
  const wakeControls = () => {
    deck.removeAttribute("data-idle")
    clearTimeout(idle)
    idle = setTimeout(() => deck.setAttribute("data-idle", ""), IDLE_MS)
  }

  const KEYS = {
    ArrowRight: () => move(1), PageDown: () => move(1), " ": () => move(1), Enter: () => move(1),
    ArrowLeft: () => move(-1), PageUp: () => move(-1), Backspace: () => move(-1),
    ArrowDown: () => moveDay(1), ArrowUp: () => moveDay(-1),
    Home: () => show(visible[0]), End: () => show(visible.at(-1)),
    f: toggleFullscreen, F: toggleFullscreen
  }

  document.addEventListener("keydown", (event) => {
    if (event.ctrlKey || event.metaKey || event.altKey || !KEYS[event.key]) return
    if (event.target.closest("select")) return
    if ([" ", "Enter"].includes(event.key) && event.target.closest("button, a")) return

    event.preventDefault()
    KEYS[event.key]()
  })

  let swiped = false
  let touch = null
  stage.addEventListener("touchstart", ({ touches }) => {
    swiped = false
    touch = touches.length === 1 ? { x: touches[0].clientX, y: touches[0].clientY } : null
  }, { passive: true })
  stage.addEventListener("touchend", ({ changedTouches }) => {
    if (!touch) return
    const x = changedTouches[0].clientX - touch.x
    const y = changedTouches[0].clientY - touch.y
    if (Math.abs(x) < SWIPE_PX || Math.abs(x) < Math.abs(y) * 1.5) return
    swiped = true
    move(x < 0 ? 1 : -1)
  })

  deck.addEventListener("click", (event) => {
    if (swiped) return void (swiped = false)
    const button = event.target.closest("button")
    // El foco que deja el ratón haría que la barra espaciadora repitiera el botón en vez de avanzar.
    if (button && event.detail > 0) button.blur()

    if (button?.dataset.deckStart) {
      if (window.matchMedia("(pointer: fine)").matches) enterFullscreen()
      show(find(`dia-${button.dataset.deckStart}`) || visible[1])
    } else if (button?.dataset.deckGo) show(find(button.dataset.deckGo))
    else if (button?.hasAttribute("data-deck-previous")) move(-1)
    else if (button?.hasAttribute("data-deck-next")) move(1)
    else if (button?.hasAttribute("data-deck-fullscreen")) toggleFullscreen()
    else if (stage.contains(event.target) && current !== slides[0] && getSelection().isCollapsed) move(1)
  })

  groupSelect.addEventListener("change", () => {
    applyGroup(groupSelect.value)
    show(visible.includes(current) ? current : find(`dia-${current.dataset.deckDay}`) || visible[0])
    groupSelect.blur()
  })

  const fullscreenButton = deck.querySelector("[data-deck-fullscreen]")
  fullscreenButton.hidden = !document.fullscreenEnabled
  document.addEventListener("fullscreenchange", () => {
    fullscreenButton.setAttribute("aria-label", document.fullscreenElement ? "Salir de pantalla completa" : "Pantalla completa")
  })
  window.addEventListener("resize", fit)
  document.fonts?.ready.then(fit)
  document.addEventListener("visibilitychange", keepAwake)
  ;["pointermove", "pointerdown", "focusin"].forEach((name) => deck.addEventListener(name, wakeControls))

  const asked = new URLSearchParams(window.location.search).get("para")
  if ([...groupSelect.options].some((option) => option.value === asked)) groupSelect.value = asked
  applyGroup(groupSelect.value)
  show(find(window.location.hash.slice(1)) || slides[0])
  bar.hidden = visible.length < 2 && slides.length < 2
  wakeControls()
  keepAwake()
}
