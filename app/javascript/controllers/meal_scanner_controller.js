import CheckinScannerController from "controllers/checkin_scanner_controller"
import { rosterKey, queueKey } from "lib/meal_scans"

const PULSE_MS = 10000
const SETTLE_MS = 30000
const RESULTS = 8
const HALL_KEY = "fsy:meal-hall"

const plain = (text) => (text || "").normalize("NFD").replace(/\p{M}/gu, "").toLowerCase()
const clock = (time) => new Date(time).toLocaleTimeString("es", { hour: "numeric", minute: "2-digit" })

export default class extends CheckinScannerController {
  static targets = ["hall", "diets", "query", "results", "guestDialog", "repeatsOn"]
  static values = { station: String, meal: String, expires: Number, progressUrl: String, repeats: Boolean, halls: Object }

  connect() {
    super.connect()
    if (this.hasHallTarget) this.hallTarget.value = this.readStore(HALL_KEY) || ""
    this.paintRepeats()
    this.paintDiets()
    this.pulseTimer = setInterval(() => this.pull(), PULSE_MS)
  }

  disconnect() {
    clearInterval(this.pulseTimer)
    super.disconnect()
  }

  storageKey(kind) {
    return kind === "roster" ? rosterKey(this.stationValue, this.mealValue, this.expiresValue) : queueKey(this.stationValue, this.mealValue)
  }

  get hotel() {
    return this.stationValue === "hotel"
  }

  get hall() {
    return this.hasHallTarget ? this.hallTarget.value : ""
  }

  chooseHall() {
    this.writeStore(HALL_KEY, this.hallTarget.value)
    this.paintDiets()
  }

  handle(payload, { force = false } = {}) {
    const id = this.resolveId(payload.trim().split("/").pop().split("?")[0])
    if (this.sameCode(id, Date.now(), force)) return

    const person = this.roster[id]
    if (!person) return this.show({ tone: "unknown", title: "Código no reconocido", detail: "No aparece en la lista de esta comida." }, [ 200 ])

    this.serve(person, { source: force ? "manual" : "qr" })
  }

  serve(person, { source = "manual", toGo = false } = {}) {
    if (person.arrived && !this.repeatsValue) {
      return this.show({ tone: "already", label: this.hotel ? "Ya recibió su plato" : "Ya pasó", title: person.name, detail: `Pasó a las ${clock(person.arrived)}`,
                         photo: person.photo, extra: this.notes(person) }, [ 60, 50, 60 ])
    }

    const kind = person.arrived ? "repeat" : (toGo ? "to_go" : "plate")
    const now = new Date()
    const token = `${person.id}-${now.getTime()}`
    if (!person.arrived) {
      person.arrived = now.toISOString()
      person.markedAt = now.getTime()
      this.writeStore(this.rosterKey, this.roster)
    }
    this.enqueue({ client_token: token, participant_id: person.id, kind, source, recorded_at: now.toISOString() })
    this.setArrived(this.arrivedValue + 1)
    this.paintDiets()
    this.show({
      tone: "ok", label: { plate: this.hotel ? "Entregar plato" : "Pasa a la fila", to_go: "Para llevar", repeat: "Repite" }[kind], title: person.name, detail: person.company,
      photo: person.photo, extra: this.notes(person, source === "manual"), void: { token, participantId: person.id, name: person.name }
    }, person.diet ? [ 90, 60, 90, 60, 90 ] : [ 90 ])
  }

  notes(person, withoutBadge = false) {
    const chip = (tone, text, marker) => `<p class="mt-1 rounded-inner px-2 py-1 text-label font-bold leading-tight ${tone}" ${marker}>${this.escape(text)}</p>`
    const hall = this.hall
    return [
      this.hotel && !this.passed?.has(person.id) && chip("bg-cat-rose/15 text-cat-rose-ink", "Todavía no aparece el escaneo de Alimentación", "data-scan-unpassed"),
      !this.hotel && withoutBadge && person.code && chip("bg-primary-100 text-primary-700 dark:bg-primary-700/30 dark:text-primary-100", `Al final de la fila dice su código: ${person.code}`, "data-scan-code"),
      person.diet && chip("bg-cat-amber-solid text-white", `Dieta: ${person.diet}`, "data-scan-diet"),
      hall && person.hall && person.hall !== hall && chip("bg-cat-rose/15 text-cat-rose-ink", `Le toca ${this.hallsValue[person.hall]}`, "data-scan-hall")
    ].filter(Boolean).join("")
  }

  askVoid(event) {
    const { token, recordId, participantId, name } = event.currentTarget.dataset
    const undone = this.queue.find((scan) => scan.client_token === token) || this.lastSent?.get(token)
    this.enqueue({ kind: "void", client_token: `void-${token || recordId}`, target_token: token, record_id: recordId, participant_id: participantId })

    const person = this.roster[participantId]
    if (person && undone?.kind !== "repeat") {
      person.arrived = null
      person.markedAt = Date.now()
      this.writeStore(this.rosterKey, this.roster)
    }
    this.setArrived(Math.max(0, this.arrivedValue - (undone?.quantity || 1)))
    this.lastCode = null
    this.paintDiets()
    this.hideCard()
    this.paintVoided(name, "Ese plato ya no cuenta")
  }

  enqueue(scan) {
    this.lastSent ||= new Map()
    this.lastSent.set(scan.client_token, scan)
    super.enqueue(scan)
  }

  buildRoster(body) {
    const before = this.roster
    const roster = {}
    for (const person of body.people) roster[person.id] = { ...person, arrived: before[person.id]?.arrived, markedAt: before[person.id]?.markedAt }
    this.settle(roster, body)
    return roster
  }

  synced(body) {
    this.settle(this.roster, body)
    this.writeStore(this.rosterKey, this.roster)
  }

  settle(roster, body) {
    if (!body.served) return
    if (body.passed) this.passed = new Set(body.passed)

    const waiting = new Set(this.queue.map((scan) => scan.participant_id))
    for (const person of Object.values(roster)) {
      // La respuesta pudo salir del servidor antes que este plato: lo recién marcado aquí manda un momento.
      if (waiting.has(person.id) || Date.now() - (person.markedAt || 0) < SETTLE_MS) continue
      person.arrived = body.served[person.id] || null
    }
    const pending = this.queue.reduce((sum, scan) => sum + (scan.kind === "void" ? -1 : scan.quantity || 1), 0)
    this.setArrived(body.arrived + pending)
    this.repeatsValue = body.repeats
    this.paintRepeats()
    this.roster = roster
    this.paintDiets()
  }

  async pull() {
    if (!navigator.onLine || this.sending || this.queue.length > 0 || document.hidden) return
    try {
      const response = await fetch(this.progressUrlValue, { headers: { Accept: "application/json" } })
      if (response.ok && !response.redirected && this.element.isConnected) this.synced(await response.json())
    } catch (error) {
    }
  }

  reportRejected(sending, results) {
    super.reportRejected(sending, results)
    const byToken = new Map(sending.map((scan) => [ scan.client_token, scan ]))
    const twice = results.filter((result) => result.status === "duplicate").map((result) => this.roster[byToken.get(result.client_token)?.participant_id]?.name).filter(Boolean)
    if (twice.length > 0) this.say(`Posible repetido: ${twice.join(", ")} ya había pasado en otro teléfono.`, true)
  }

  paintRepeats() {
    this.repeatsOnTargets.forEach((target) => { target.hidden = !this.repeatsValue })
  }

  paintDiets() {
    const hall = this.hall
    const missing = Object.values(this.roster).filter((person) => person.diet && !person.arrived && (!hall || !person.hall || person.hall === hall)).length
    this.dietsTargets.forEach((target) => {
      target.hidden = missing === 0
      target.textContent = missing === 1 ? "Falta 1 plato de dieta" : `Faltan ${missing} platos de dieta`
    })
  }

  askCode() {
    super.askCode()
    if (!this.hotel) this.search()
  }

  photoTile(result) {
    return this.hotel ? "" : super.photoTile(result)
  }

  search() {
    if (this.hotel) return

    const query = plain(this.queryTarget.value.trim())
    const words = query.split(/\s+/).filter(Boolean)
    const people = Object.values(this.roster)
    const found = words.length === 0
      ? people.filter((person) => person.infirmary)
      : people.filter((person) => words.every((word) => plain(person.name).includes(word)) || person.id === this.resolveId(this.queryTarget.value.trim()))
    const heading = words.length === 0 && found.length > 0 ? `<p class="pb-1 text-label font-bold text-ink-500">En Enfermería ahora</p>` : ""
    this.resultsTarget.innerHTML = found.length === 0
      ? `<p class="py-3 text-body text-ink-500">${words.length === 0 ? "Escribe el nombre o el código del gafete." : "Nadie con ese nombre en esta comida."}</p>`
      : heading + found.slice(0, RESULTS).map((person) => this.result(person)).join("")
    this.resultsTarget.querySelectorAll("[data-scan-photo]").forEach((image) => image.addEventListener("error", () => image.remove()))
  }

  result(person) {
    const button = (label, toGo, look) => `<button type="button" data-action="meal-scanner#pick" data-id="${this.escape(person.id)}" ${toGo ? "data-to-go" : ""}
      class="flex-1 h-11 px-3 rounded-control text-label font-bold cursor-pointer active:scale-[0.97] transition ${look}">${label}</button>`
    const primary = "bg-primary-700 text-white"
    const actions = !person.arrived
      ? button("Pasar a la fila", false, primary) + button("Para llevar", true, "border border-line bg-surface text-ink-700")
      : (this.repeatsValue ? button("Repetir", false, primary) : "")
    return `<div class="py-3 border-t border-line-soft first:border-t-0" data-meal-result>
      <div class="flex items-center gap-3">${this.photoTile({ title: person.name, photo: person.photo })}
        <div class="min-w-0 flex-1">
          <p class="text-body font-bold text-ink-900">${this.escape(person.name)}</p>
          <p class="text-label font-semibold text-ink-500">${this.escape(person.company || "")}</p>
          ${person.arrived ? `<p class="text-label font-bold text-cat-amber-ink">Ya pasó · ${clock(person.arrived)}</p>` : ""}
          ${this.notes(person)}
        </div>
      </div>
      ${actions && `<div class="mt-2.5 flex gap-2">${actions}</div>`}
    </div>`
  }

  pick(event) {
    const person = this.roster[event.currentTarget.dataset.id]
    if (!person) return
    this.unlockAudio()
    this.closeCode()
    this.serve(person, { toGo: "toGo" in event.currentTarget.dataset })
  }

  typed(event) {
    event.preventDefault()
    const code = this.queryTarget.value.trim()
    if (!/\d/.test(code)) return
    super.typed(event)
  }

  askGuest() {
    this.guestDialogTarget.querySelector("form").reset()
    this.guestDialogTarget.showModal()
  }

  closeGuest() {
    this.guestDialogTarget.close()
  }

  closeGuestOutside(event) {
    if (event.target === this.guestDialogTarget) this.closeGuest()
  }

  addGuest(event) {
    event.preventDefault()
    const form = new FormData(event.target)
    const quantity = parseInt(form.get("quantity"), 10)
    const note = form.get("note").trim()
    if (!(quantity >= 1 && quantity <= 100) || !note) return

    const token = `guest-${crypto.randomUUID()}`
    this.enqueue({ client_token: token, kind: "guest", quantity, note, recorded_at: new Date().toISOString() })
    this.setArrived(this.arrivedValue + quantity)
    this.closeGuest()
    this.show({ tone: "ok", label: "Sin ficha", title: quantity === 1 ? "1 plato" : `${quantity} platos`, detail: note, void: { token, participantId: "", name: note } }, [ 90 ])
  }
}
