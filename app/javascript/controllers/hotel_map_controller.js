import { Controller } from '@hotwired/stimulus';

// El mapa del hotel (room_maps/show). Se mueve cambiando el viewBox del SVG: arrastrar con un dedo o el ratón,
// pellizcar o la rueda para acercar, doble toque para acercar ahí, y los botones + − y «ver todos». Tocar un
// cuarto lo marca y carga su detalle en el panel (un turbo-frame; en el teléfono, una hoja que sube); la
// búsqueda lleva al cuarto de una persona y le pone el punto verde. Lo que va encima de los cuartos (pasillos,
// referencias, el punto) se mantiene del mismo tamaño en la pantalla al acercar: se escala con 1/zoom.
const SLOP = 6; // px que se mueve el dedo antes de que un toque sea un arrastre
const DOUBLE_TAP_MS = 300;
const MIN_WIDTH = 90; // lo más cerca: 90 unidades del plano a lo ancho
const NEAR = 1.5; // desde esta escala (px por unidad) se leen los números de los cuartos
const FAR = 0.75; // por debajo solo se leen las referencias principales; las demás quedan como puntos
const FOCUS_SCALE = 2.2;
const PHONE_START = 0.5; // en un teléfono parado, la vista inicial toma este tanto del ancho de los cuartos
const HEADER_GAP = 80; // lo que deja arriba scroll-mt-20 al subir el mapa bajo la barra superior
const EASE = (t) => 1 - Math.pow(1 - t, 3);
const MODE_KEY = 'fsy:mapa-hotel:modo';

export default class extends Controller {
  static targets = ['viewport', 'svg', 'pin', 'panel', 'frame', 'place', 'placeBadge', 'placeName', 'placeKind',
    'search', 'searchBox', 'results', 'modeButton', 'legend', 'stage'];
  static values = { full: Array, rooms: Array, focus: String, persona: String, roomUrl: String, searchUrl: String };

  connect() {
    this.pointers = new Map();
    this.markers = [...this.svgTarget.querySelectorAll('[data-marker]')];
    this.view = this.startBox();
    this.onWheel = this.wheel.bind(this);
    this.onDown = this.down.bind(this);
    this.onMove = this.move.bind(this);
    this.onUp = this.up.bind(this);
    this.viewportTarget.addEventListener('wheel', this.onWheel, { passive: false });
    this.viewportTarget.addEventListener('pointerdown', this.onDown);
    this.viewportTarget.addEventListener('pointermove', this.onMove);
    this.viewportTarget.addEventListener('pointerup', this.onUp);
    this.viewportTarget.addEventListener('pointercancel', this.onUp);
    this.resizeObserver = new ResizeObserver(() => this.resize());
    this.resizeObserver.observe(this.viewportTarget);
    this.applyMode(this.storedMode());
    if (this.sheetCovers) this.enterFullscreen();

    const focus = this.focusValue && this.roomNode(this.focusValue);
    if (focus) {
      this.selected = focus;
      this.reveal('auto');
      this.view = this.boxAround(focus, false);
    }
    this.render();
  }

  disconnect() {
    this.exitFullscreen();
    cancelAnimationFrame(this.frameRequest);
    clearTimeout(this.searchTimer);
    this.resizeObserver?.disconnect();
    this.viewportTarget.removeEventListener('wheel', this.onWheel);
    this.viewportTarget.removeEventListener('pointerdown', this.onDown);
    this.viewportTarget.removeEventListener('pointermove', this.onMove);
    this.viewportTarget.removeEventListener('pointerup', this.onUp);
    this.viewportTarget.removeEventListener('pointercancel', this.onUp);
  }

  // ── El encuadre ──

  get width() {
    return this.viewportTarget.clientWidth || 1;
  }

  get height() {
    return this.viewportTarget.clientHeight || 1;
  }

  get scale() {
    return this.width / this.view.w;
  }

  // Una caja del plano estirada a la proporción del recuadro, con el mismo centro.
  fitBox([x, y, w, h]) {
    const ratio = this.width / this.height;
    const fitted = w / h < ratio ? { w: h * ratio, h } : { w, h: w / ratio };
    return { x: x + w / 2 - fitted.w / 2, y: y + h / 2 - fitted.h / 2, ...fitted };
  }

  // El plano es apaisado: en un teléfono parado, todos los cuartos a lo ancho quedan diminutos y con franjas
  // vacías arriba y abajo. Se arranca más cerca, en el centro de los cuartos; «ver todos» sigue mostrándolos enteros.
  startBox() {
    const [x, y, w, h] = this.roomsValue;
    if (this.width >= this.height) return this.fitBox(this.roomsValue);

    const width = w * PHONE_START;
    return this.fitBox([x + (w - width) / 2, y, width, h]);
  }

  // Ni más cerca de MIN_WIDTH ni más lejos que el hotel entero, y sin perder el plano de vista.
  clamp(view) {
    const [fx, fy, fw, fh] = this.fullValue;
    const ratio = this.width / this.height;
    const maxWidth = Math.max(fw, fh * ratio) * 1.1;
    const w = Math.min(maxWidth, Math.max(MIN_WIDTH, view.w));
    const h = w / ratio;
    const cx = Math.min(fx + fw, Math.max(fx, view.x + view.w / 2));
    const cy = Math.min(fy + fh, Math.max(fy, view.y + view.h / 2));
    return { x: cx - w / 2, y: cy - h / 2, w, h };
  }

  render() {
    this.view = this.clamp(this.view);
    const { x, y, w, h } = this.view;
    this.svgTarget.setAttribute('viewBox', `${x} ${y} ${w} ${h}`);
    const scale = this.scale;
    this.viewportTarget.dataset.zoom = scale >= NEAR ? 'near' : scale < FAR ? 'far' : 'mid';
    const inverse = 1 / scale;
    this.markers.forEach((marker) => {
      if (marker.hasAttribute('hidden')) return;
      marker.setAttribute('transform', `translate(${marker.dataset.x} ${marker.dataset.y}) scale(${inverse})`);
    });
  }

  resize() {
    if (!this.width || !this.height) return;

    const center = { x: this.view.x + this.view.w / 2, y: this.view.y + this.view.h / 2 };
    const ratio = this.width / this.height;
    const w = this.view.w;
    this.view = { x: center.x - w / 2, y: center.y - w / ratio / 2, w, h: w / ratio };
    this.render();
  }

  animateTo(target) {
    cancelAnimationFrame(this.frameRequest);
    const to = this.clamp(target);
    if (this.reducedMotion) {
      this.view = to;
      return this.render();
    }

    const from = { ...this.view };
    const start = performance.now();
    const step = (now) => {
      const t = EASE(Math.min(1, (now - start) / 380));
      this.view = { x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t, w: from.w + (to.w - from.w) * t, h: from.h + (to.h - from.h) * t };
      this.render();
      if (t < 1) this.frameRequest = requestAnimationFrame(step);
    };
    this.frameRequest = requestAnimationFrame(step);
  }

  // Acerca o aleja por factor (menos de 1 acerca) dejando quieto el punto (x, y) del plano.
  zoomAt(factor, x, y, animate = false) {
    const { w, h } = this.view;
    const next = { w: w * factor, h: h * factor };
    next.x = x - (x - this.view.x) * factor;
    next.y = y - (y - this.view.y) * factor;
    if (animate) return this.animateTo(next);

    cancelAnimationFrame(this.frameRequest);
    this.view = next;
    this.render();
  }

  // De un punto de la pantalla al plano.
  toMap(clientX, clientY) {
    const rect = this.viewportTarget.getBoundingClientRect();
    return { x: this.view.x + ((clientX - rect.left) / rect.width) * this.view.w, y: this.view.y + ((clientY - rect.top) / rect.height) * this.view.h };
  }

  boxAround(node, keepCloser = true) {
    const x = parseFloat(node.dataset.x);
    const y = parseFloat(node.dataset.y);
    let w = Math.max(this.width / FOCUS_SCALE, 220);
    if (keepCloser) w = Math.min(w, Math.max(this.view.w, MIN_WIDTH));
    const h = w / (this.width / this.height);
    // En el teléfono la hoja tapa la parte de abajo del mapa: el cuarto va al centro de lo que queda a la vista.
    const offset = (this.coveredHeight() / 2) * (h / this.height);
    return { x: x - w / 2, y: y - h / 2 + offset, w, h };
  }

  // Cuánto del mapa tapa la hoja abierta, contando con dónde va a quedar el mapa después de reveal.
  coveredHeight() {
    if (!this.sheetCovers || !this.panelTarget.hasAttribute('data-open')) return 0;

    const top = this.revealedTop ?? this.viewportTarget.getBoundingClientRect().top;
    const sheetTop = window.innerHeight - Math.min(this.panelTarget.offsetHeight, window.innerHeight * 0.46);
    return Math.min(this.height * 0.7, Math.max(0, top + this.height - sheetTop));
  }

  // En el teléfono, al abrir la hoja se sube el mapa hasta la barra superior, para que quede a la vista lo más
  // posible entre ella y la hoja.
  reveal(behavior = 'smooth') {
    this.revealedTop = null;
    if (!this.sheetCovers || this.fullscreen) return;

    const top = this.viewportTarget.getBoundingClientRect().top;
    if (Math.abs(top - HEADER_GAP) < 24) return;

    this.revealedTop = HEADER_GAP;
    this.viewportTarget.scrollIntoView({ behavior: this.reducedMotion ? 'auto' : behavior, block: 'start' });
  }

  // ── Pantalla completa (teléfono), como la cámara de Registro ──
  // Una capa fija sobre todo (.hotel-map-stage[data-fullscreen]). «Atrás» en Android cierra primero la hoja del
  // cuarto y después la pantalla completa, con un CloseWatcher: una entrada propia en el historial no sirve,
  // porque al volver de ella Turbo recargaba la página.
  expand() {
    this.enterFullscreen();
  }

  collapse() {
    this.exitFullscreen();
    this.viewportTarget.scrollIntoView({ behavior: 'auto', block: 'center' });
  }

  enterFullscreen() {
    if (this.fullscreen || !this.hasStageTarget) return;
    this.fullscreen = true;
    this.stageTarget.dataset.fullscreen = '';
    this.watchClose();
  }

  exitFullscreen() {
    if (!this.fullscreen) return;
    this.fullscreen = false;
    delete this.stageTarget.dataset.fullscreen;
    this.closeWatcher?.destroy();
    this.closeWatcher = null;
  }

  watchClose() {
    if (!window.CloseWatcher) return;
    this.closeWatcher?.destroy();
    this.closeWatcher = new CloseWatcher();
    this.closeWatcher.addEventListener('close', () => {
      this.closeWatcher = null;
      if (this.panelTarget.hasAttribute('data-open')) {
        this.closePanel();
        if (this.fullscreen) this.watchClose();
      } else {
        this.collapse();
      }
    });
  }

  get sheetCovers() {
    return window.matchMedia('(max-width: 63.99rem)').matches;
  }

  zoomIn() {
    this.zoomAt(0.6, this.view.x + this.view.w / 2, this.view.y + this.view.h / 2, true);
  }

  zoomOut() {
    this.zoomAt(1 / 0.6, this.view.x + this.view.w / 2, this.view.y + this.view.h / 2, true);
  }

  fit() {
    this.animateTo(this.fitBox(this.roomsValue));
  }

  zoomHallway(event) {
    const name = event.currentTarget.dataset.hallwayLabel;
    const rooms = [...this.svgTarget.querySelectorAll(`[data-room][data-hallway="${CSS.escape(name)}"]`)];
    if (!rooms.length) return;

    const boxes = rooms.map((room) => room.getBBox());
    const x1 = Math.min(...boxes.map((box) => box.x));
    const y1 = Math.min(...boxes.map((box) => box.y));
    const x2 = Math.max(...boxes.map((box) => box.x + box.width));
    const y2 = Math.max(...boxes.map((box) => box.y + box.height));
    const pad = 30;
    this.animateTo(this.fitBox([x1 - pad, y1 - pad, x2 - x1 + pad * 2, y2 - y1 + pad * 2]));
  }

  // ── Dedos, ratón y rueda ──

  down(event) {
    if (event.pointerType === 'mouse' && event.button !== 0) return;
    if (event.target.closest('[data-hotel-map-controls]')) return;

    cancelAnimationFrame(this.frameRequest);
    this.pointers.set(event.pointerId, { x: event.clientX, y: event.clientY });
    if (this.pointers.size === 1) {
      this.gesture = { startX: event.clientX, startY: event.clientY, dragging: false };
    } else if (this.pointers.size === 2) {
      this.startPinch();
    }
  }

  move(event) {
    const previous = this.pointers.get(event.pointerId);
    if (!previous) return;

    this.pointers.set(event.pointerId, { x: event.clientX, y: event.clientY });
    if (this.pointers.size >= 2) return this.pinch();

    const gesture = this.gesture;
    if (!gesture) return;
    if (!gesture.dragging) {
      if (Math.hypot(event.clientX - gesture.startX, event.clientY - gesture.startY) < SLOP) return;
      gesture.dragging = true;
      this.viewportTarget.setPointerCapture(event.pointerId);
      this.viewportTarget.dataset.dragging = '';
    }
    const unit = this.view.w / this.width;
    this.view = { ...this.view, x: this.view.x - (event.clientX - previous.x) * unit, y: this.view.y - (event.clientY - previous.y) * unit };
    this.render();
  }

  up(event) {
    if (!this.pointers.has(event.pointerId)) return;

    this.pointers.delete(event.pointerId);
    const gesture = this.gesture;
    if (this.pointers.size === 1) {
      // Queda un dedo después de pellizcar: sigue arrastrando desde donde está, sin saltar.
      const [rest] = this.pointers.values();
      this.gesture = { startX: rest.x, startY: rest.y, dragging: true };
      this.pinchState = null;
      return;
    }
    if (this.pointers.size > 0) return;

    delete this.viewportTarget.dataset.dragging;
    this.pinchState = null;
    this.gesture = null;
    if (gesture?.dragging || gesture?.pinched) {
      // El click que sigue a soltar no es un toque sobre un cuarto.
      this.swallowClick = true;
      setTimeout(() => (this.swallowClick = false), 0);
      return;
    }
    this.maybeDoubleTap(event);
  }

  maybeDoubleTap(event) {
    const now = event.timeStamp;
    const last = this.lastTap;
    this.lastTap = { time: now, x: event.clientX, y: event.clientY };
    if (!last || now - last.time > DOUBLE_TAP_MS || Math.hypot(event.clientX - last.x, event.clientY - last.y) > 24) return;

    this.lastTap = null;
    const point = this.toMap(event.clientX, event.clientY);
    this.zoomAt(0.5, point.x, point.y, true);
  }

  startPinch() {
    const [a, b] = [...this.pointers.values()];
    this.pinchState = { distance: Math.hypot(a.x - b.x, a.y - b.y) || 1, mid: { x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 } };
    if (this.gesture) this.gesture.pinched = true;
    this.viewportTarget.dataset.dragging = '';
  }

  pinch() {
    if (!this.pinchState) return this.startPinch();

    const [a, b] = [...this.pointers.values()];
    const distance = Math.hypot(a.x - b.x, a.y - b.y) || 1;
    const mid = { x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 };
    const unit = this.view.w / this.width;
    // Primero se mueve con los dedos y después se acerca alrededor de su punto medio.
    this.view = { ...this.view, x: this.view.x - (mid.x - this.pinchState.mid.x) * unit, y: this.view.y - (mid.y - this.pinchState.mid.y) * unit };
    const point = this.toMap(mid.x, mid.y);
    this.zoomAt(this.pinchState.distance / distance, point.x, point.y);
    this.pinchState = { distance, mid };
  }

  wheel(event) {
    event.preventDefault();
    // Pellizcar en el trackpad llega como rueda con ctrl y pasos chicos.
    const speed = event.ctrlKey ? 0.01 : 0.0015;
    const delta = event.deltaMode === 1 ? event.deltaY * 16 : event.deltaY;
    const point = this.toMap(event.clientX, event.clientY);
    this.zoomAt(Math.exp(delta * speed), point.x, point.y);
  }

  // ── Cuartos, referencias y el panel ──

  roomNode(number) {
    return this.svgTarget.querySelector(`[data-room="${CSS.escape(number)}"]`);
  }

  selectRoom(event) {
    if (this.swallowClick) return;

    this.focusRoom(event.currentTarget.dataset.room, { pin: false });
  }

  roomKey(event) {
    if (event.key !== 'Enter' && event.key !== ' ') return;

    event.preventDefault();
    this.focusRoom(event.currentTarget.dataset.room, { pin: false });
  }

  // Marca el cuarto, lo trae al centro, carga su detalle y deja la dirección en la barra (?cuarto=) para
  // recargar o compartir. Con persona, el punto verde y su nombre resaltado en el panel.
  focusRoom(number, { pin = false, persona = '' } = {}) {
    const node = this.roomNode(number);
    if (!node) return false;

    this.clearSelection();
    this.selected = node;
    node.classList.add('is-selected');
    this.showPin(pin ? node : null);
    this.loadDetail(number, persona);
    this.reveal();
    this.animateTo(this.boxAround(node));
    this.remember(number, persona);
    return true;
  }

  clearSelection() {
    this.svgTarget.querySelectorAll('.is-selected').forEach((node) => node.classList.remove('is-selected'));
    this.selected = null;
  }

  showPin(node) {
    // Es SVG: no tiene la propiedad hidden de HTML, se cambia el atributo.
    const pin = this.pinTarget;
    pin.toggleAttribute('hidden', !node);
    if (!node) return;

    pin.dataset.x = node.dataset.x;
    pin.dataset.y = node.dataset.y;
    this.render();
  }

  loadDetail(number, persona) {
    this.placeTarget.hidden = true;
    this.frameTarget.hidden = false;
    let url = this.roomUrlValue.replace('__ID__', encodeURIComponent(number));
    if (persona) url += `?persona=${encodeURIComponent(persona)}`;
    if (this.frameTarget.getAttribute('src') !== url) this.frameTarget.src = url;
    this.openPanel();
  }

  selectPlace(event) {
    if (this.swallowClick) return;

    const code = event.currentTarget.dataset.place;
    const node = this.svgTarget.querySelector(`.hotel-map-place[data-place="${CSS.escape(code)}"]`);
    if (!node) return;

    this.clearSelection();
    this.showPin(null);
    node.classList.add('is-selected');
    this.placeBadgeTarget.dataset.kind = node.dataset.kind;
    this.placeNameTarget.textContent = node.dataset.name;
    this.placeKindTarget.textContent = node.dataset.kindLabel;
    this.placeTarget.hidden = false;
    this.frameTarget.hidden = true;
    this.frameTarget.removeAttribute('src');
    this.openPanel();
    if (event.currentTarget.closest('[data-hotel-places]') && !this.sheetCovers) {
      this.viewportTarget.scrollIntoView({ behavior: this.reducedMotion ? 'auto' : 'smooth', block: 'center' });
    }
    this.reveal();
    this.animateTo(this.boxAround(node));
  }

  openPanel() {
    this.panelTarget.toggleAttribute('data-open', true);
  }

  closePanel() {
    this.panelTarget.removeAttribute('data-open');
    this.clearSelection();
    this.showPin(null);
    this.remember('', '');
  }

  remember(number, persona) {
    const url = new URL(window.location.href);
    url.searchParams.delete('cuarto');
    url.searchParams.delete('persona');
    if (number) url.searchParams.set('cuarto', number);
    if (persona) url.searchParams.set('persona', persona);
    window.history.replaceState(window.history.state, '', url);
  }

  // ── Colorear por género o por compañía ──

  setMode(event) {
    const mode = event.currentTarget.dataset.mode;
    this.applyMode(mode);
    try {
      localStorage.setItem(MODE_KEY, mode);
    } catch {
      // Sin almacenamiento (modo privado): el modo vale solo para esta visita.
    }
  }

  storedMode() {
    try {
      return localStorage.getItem(MODE_KEY) || 'genero';
    } catch {
      return 'genero';
    }
  }

  applyMode(mode) {
    if (!this.modeButtonTargets.some((button) => button.dataset.mode === mode)) mode = 'genero';
    // Sobre la foto del plano los cuartos no se pintan: no hay colores que explicar.
    if (this.viewportTarget.dataset.plano === 'foto') mode = 'genero';
    this.viewportTarget.dataset.mode = mode;
    this.modeButtonTargets.forEach((button) => button.setAttribute('aria-pressed', String(button.dataset.mode === mode)));
    this.legendTargets.forEach((legend) => legend.classList.toggle('hidden', legend.dataset.hotelMapLegend !== mode));
  }

  // ── Buscar ──

  search() {
    clearTimeout(this.searchTimer);
    const query = this.searchTarget.value.trim();
    if (!query) return this.hideResults();

    this.searchTimer = setTimeout(() => {
      this.resultsTarget.src = `${this.searchUrlValue}?q=${encodeURIComponent(query)}`;
      this.resultsTarget.hidden = false;
    }, 220);
  }

  showResults() {
    if (this.searchTarget.value.trim() && this.resultsTarget.getAttribute('src')) this.resultsTarget.hidden = false;
  }

  hideResults() {
    this.resultsTarget.hidden = true;
  }

  pick(event) {
    const { room, persona, href } = event.currentTarget.dataset;
    this.hideResults();
    this.searchTarget.blur();
    if (!this.focusRoom(room, { pin: true, persona: persona || '' }) && href) window.Turbo.visit(href);
  }

  pickFirst(event) {
    event.preventDefault();
    this.resultsTarget.querySelector('[data-action~="hotel-map#pick"]')?.click();
  }

  escape() {
    if (!this.resultsTarget.hidden) return this.hideResults();
    if (this.panelTarget.hasAttribute('data-open')) this.closePanel();
  }

  clickOutside(event) {
    if (!this.searchBoxTarget.contains(event.target)) this.hideResults();
  }

  get reducedMotion() {
    return document.documentElement.classList.contains('reduce-motion') ||
      window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  }
}
