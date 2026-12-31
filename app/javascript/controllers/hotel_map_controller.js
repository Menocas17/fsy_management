import { Controller } from '@hotwired/stimulus';

const SLOP = 6; // px que se mueve el dedo antes de que un toque sea un arrastre
const DOUBLE_TAP_MS = 300;
const MIN_WIDTH = 90; // lo más cerca: 90 unidades del plano a lo ancho
const NEAR = 1.5; // desde esta escala (px por unidad) se leen los números de los cuartos
const FAR = 0.75; // por debajo solo se leen las referencias principales; las demás quedan como puntos
const FOCUS_SCALE = 2.2;
const PLACE_SCALE = 0.9; // un lugar se busca por lo que tiene alrededor: se ve más plano que al ir a un cuarto
const PHONE_START = 0.5; // en un teléfono parado, la vista inicial toma este tanto del ancho de los cuartos
const HEADER_GAP = 80; // lo que deja arriba scroll-mt-20 al subir el mapa bajo la barra superior
const FILTER_MARGIN = { top: 124, bottom: 96, side: 36 }; // px que tapan el buscador y la leyenda al encuadrar un filtro
const PLAN_RESULTS = 8;
const plain = (text) => text.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase();
const EASE = (t) => 1 - Math.pow(1 - t, 3);

export default class extends Controller {
  static targets = ['viewport', 'svg', 'pin', 'panel', 'frame', 'place', 'placeBadge', 'placeName', 'placeKind',
    'search', 'searchBox', 'results', 'stage', 'filterButton', 'filterScrim',
    'filterCompany', 'filterRole', 'filterSubmit', 'filterChip', 'filterLabel', 'filterCount', 'legend', 'legendButton',
    'pinTip', 'spotX', 'spotY', 'spotCode', 'spotName', 'spotSave'];
  static values = { full: Array, rooms: Array, focus: String, persona: String, filter: String, place: String, spot: Boolean, preview: Boolean, roomUrl: String, searchUrl: String };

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
    if (this.sheetCovers && !this.previewValue && !this.spotValue) this.enterFullscreen();

    const focus = this.focusValue && this.roomNode(this.focusValue);
    if (focus) {
      this.selected = focus;
      this.reveal('auto');
      this.view = this.boxAround(focus, false);
    }
    if (this.spotValue) {
      this.highlightPlace(this.placeValue);
      if (this.pinned) this.view = this.boxAround(this.pinTarget, false, PLACE_SCALE);
    }
    const matches = this.paintFilter();
    this.keepFilterInLinks();
    if (matches.length && !focus) this.view = this.boxAroundAll(matches);
    this.render();
  }

  disconnect() {
    this.exitFullscreen();
    cancelAnimationFrame(this.frameRequest);
    clearTimeout(this.searchTimer);
    clearTimeout(this.filterTimer);
    this.resizeObserver?.disconnect();
    this.viewportTarget.removeEventListener('wheel', this.onWheel);
    this.viewportTarget.removeEventListener('pointerdown', this.onDown);
    this.viewportTarget.removeEventListener('pointermove', this.onMove);
    this.viewportTarget.removeEventListener('pointerup', this.onUp);
    this.viewportTarget.removeEventListener('pointercancel', this.onUp);
  }

  get width() {
    return this.viewportTarget.clientWidth || 1;
  }

  get height() {
    return this.viewportTarget.clientHeight || 1;
  }

  get scale() {
    return this.width / this.view.w;
  }

  fitBox([x, y, w, h]) {
    const ratio = this.width / this.height;
    const fitted = w / h < ratio ? { w: h * ratio, h } : { w, h: w / ratio };
    return { x: x + w / 2 - fitted.w / 2, y: y + h / 2 - fitted.h / 2, ...fitted };
  }

  startBox() {
    const [x, y, w, h] = this.roomsValue;
    if (this.width >= this.height) return this.fitBox(this.roomsValue);

    const width = w * PHONE_START;
    return this.fitBox([x + (w - width) / 2, y, width, h]);
  }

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

  toMap(clientX, clientY) {
    const rect = this.viewportTarget.getBoundingClientRect();
    return { x: this.view.x + ((clientX - rect.left) / rect.width) * this.view.w, y: this.view.y + ((clientY - rect.top) / rect.height) * this.view.h };
  }

  get pinned() {
    return !this.pinTarget.hasAttribute('hidden');
  }

  highlightPlace(code) {
    this.clearSelection();
    const node = code && this.svgTarget.querySelector(`.hotel-map-place[data-place="${CSS.escape(code)}"]`);
    if (!node) return;

    node.classList.add('is-selected');
    node.parentNode.append(node); // en SVG va encima lo último: así no lo tapan los letreros vecinos
  }

  backToPin() {
    if (this.pinned) this.animateTo(this.boxAround(this.pinTarget, false, PLACE_SCALE));
  }

  dropPin(event) {
    if (this.swallowClick) return;

    const place = event.target.closest('.hotel-map-place');
    const point = this.toMap(event.clientX, event.clientY);
    const [x, y, w, h] = this.fullValue;
    if (!place && (point.x < x || point.x > x + w || point.y < y || point.y > y + h)) return;

    const spot = place ? place.dataset : { x: point.x.toFixed(1), y: point.y.toFixed(1) };
    this.showPin({ dataset: spot });
    this.pinTipTarget.setAttribute('transform', `translate(0 ${place ? -13 : 0})`);
    this.highlightPlace(place?.dataset.place);
    this.spotXTarget.value = spot.x;
    this.spotYTarget.value = spot.y;
    this.spotCodeTarget.value = place?.dataset.place || '';
    this.spotNameTarget.textContent = place ? place.dataset.name : 'Punto marcado';
    this.spotSaveTarget.disabled = false;
  }

  boxAround(node, keepCloser = true, scale = FOCUS_SCALE) {
    const x = parseFloat(node.dataset.x);
    const y = parseFloat(node.dataset.y);
    let w = Math.max(this.width / scale, 220);
    if (keepCloser) w = Math.min(w, Math.max(this.view.w, MIN_WIDTH));
    const h = w / (this.width / this.height);
    const offset = (this.coveredHeight() / 2) * (h / this.height);
    const side = (this.coveredWidth() / 2) * (w / this.width);
    return { x: x - w / 2 - side, y: y - h / 2 + offset, w, h };
  }

  coveredWidth() {
    if (this.sheetCovers || !this.hasPanelTarget) return 0;

    const left = this.viewportTarget.getBoundingClientRect().left;
    const right = this.panelTarget.getBoundingClientRect().right;
    return Math.min(this.width * 0.5, Math.max(0, right - left + 12));
  }

  coveredHeight() {
    if (!this.sheetCovers || !this.hasPanelTarget || !this.panelTarget.hasAttribute('data-open')) return 0;

    const top = this.revealedTop ?? this.viewportTarget.getBoundingClientRect().top;
    const sheetTop = window.innerHeight - Math.min(this.panelTarget.offsetHeight, window.innerHeight * 0.46);
    return Math.min(this.height * 0.7, Math.max(0, top + this.height - sheetTop));
  }

  reveal(behavior = 'smooth') {
    this.revealedTop = null;
    if (!this.sheetCovers || this.fullscreen) return;

    const top = this.viewportTarget.getBoundingClientRect().top;
    if (Math.abs(top - HEADER_GAP) < 24) return;

    this.revealedTop = HEADER_GAP;
    this.viewportTarget.scrollIntoView({ behavior: this.reducedMotion ? 'auto' : behavior, block: 'start' });
  }

  // «Atrás» va por CloseWatcher: con una entrada propia en el historial, Turbo recargaba la página al volver.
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
      if (this.hasFilterScrimTarget && this.filterScrimTarget.hasAttribute('data-open')) {
        this.filterScrimTarget.click();
        if (this.fullscreen) this.watchClose();
      } else if (this.panelTarget.hasAttribute('data-open')) {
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
      // El click que sigue a soltar un arrastre no es un toque sobre un cuarto.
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
    this.view = { ...this.view, x: this.view.x - (mid.x - this.pinchState.mid.x) * unit, y: this.view.y - (mid.y - this.pinchState.mid.y) * unit };
    const point = this.toMap(mid.x, mid.y);
    this.zoomAt(this.pinchState.distance / distance, point.x, point.y);
    this.pinchState = { distance, mid };
  }

  wheel(event) {
    event.preventDefault();
    // Pellizcar en el trackpad llega como rueda con ctrlKey.
    const speed = event.ctrlKey ? 0.01 : 0.0015;
    const delta = event.deltaMode === 1 ? event.deltaY * 16 : event.deltaY;
    const point = this.toMap(event.clientX, event.clientY);
    this.zoomAt(Math.exp(delta * speed), point.x, point.y);
  }

  openFilter() {
    this.hideResults();
    this.closePanel();
  }

  typeCompany() {
    const number = parseInt(this.filterCompanyTarget.value.replace(/\D/g, ''), 10);
    this.setFilter(number ? `compania-${number}` : '');
    clearTimeout(this.filterTimer);
    if (!this.sheetCovers) this.filterTimer = setTimeout(() => this.showFiltered(), 350);
  }

  pickRole() {
    this.setFilter(this.filterRoleTarget.value);
    if (!this.sheetCovers) this.showFiltered();
  }

  setFilter(key) {
    this.filterValue = key;
    this.paintFilter();
    this.rememberFilter();
  }

  showFiltered() {
    clearTimeout(this.filterTimer);
    if (!this.matches.length) return;

    this.closePanel();
    this.animateTo(this.boxAroundAll(this.matches));
  }

  clearFilter() {
    clearTimeout(this.filterTimer);
    if (this.hasFilterCompanyTarget) this.filterCompanyTarget.value = '';
    this.setFilter('');
  }

  get matches() {
    return [...this.svgTarget.querySelectorAll('.hotel-map-room.is-match')];
  }

  paintFilter() {
    if (!this.hasFilterRoleTarget) return [];

    const key = this.filterValue;
    const company = key.startsWith('compania-') ? key.replace('compania-', '') : '';
    this.viewportTarget.toggleAttribute('data-filtered', Boolean(key));
    this.svgTarget.querySelectorAll('[data-filters]').forEach((node) => {
      node.classList.toggle('is-match', Boolean(key) && node.dataset.filters.split(' ').includes(key));
    });
    const matches = this.matches;
    const count = matches.length === 1 ? '1 cuarto' : `${matches.length || 'Sin'} cuartos`;
    this.filterRoleTarget.value = company ? '' : key;
    if (this.hasFilterCompanyTarget && document.activeElement !== this.filterCompanyTarget) this.filterCompanyTarget.value = company;
    this.filterButtonTarget.toggleAttribute('data-active', Boolean(key));
    this.filterChipTarget.hidden = !key;
    this.filterLabelTarget.textContent = company ? `Compañía ${company}` : this.filterRoleTarget.selectedOptions[0]?.text;
    this.filterCountTarget.textContent = count;
    this.filterSubmitTarget.disabled = Boolean(key) && !matches.length;
    this.filterSubmitTarget.textContent = !key ? 'Ver en el mapa' : matches.length ? `Ver ${count}` : 'Sin cuartos en el mapa';
    return matches;
  }

  boxAroundAll(rooms) {
    const { top, bottom, side } = FILTER_MARGIN;
    const boxes = rooms.map((room) => room.getBBox());
    const x1 = Math.min(...boxes.map((box) => box.x));
    const y1 = Math.min(...boxes.map((box) => box.y));
    const x2 = Math.max(...boxes.map((box) => box.x + box.width));
    const y2 = Math.max(...boxes.map((box) => box.y + box.height));
    const scale = Math.min((this.width - side * 2) / (x2 - x1), (this.height - top - bottom) / (y2 - y1), FOCUS_SCALE);
    const w = this.width / scale;
    const h = this.height / scale;
    return { x: (x1 + x2) / 2 - w / 2, y: (y1 + y2) / 2 - h / 2 - (top - bottom) / 2 / scale, w, h };
  }

  rememberFilter() {
    window.history.replaceState(window.history.state, '', this.withFilter(window.location.href));
    this.keepFilterInLinks();
  }

  withFilter(href) {
    const url = new URL(href);
    url.searchParams.delete('filtro');
    if (this.filterValue) url.searchParams.set('filtro', this.filterValue);
    return url;
  }

  keepFilterInLinks() {
    document.querySelectorAll('a[data-keeps-map-filter]').forEach((link) => (link.href = this.withFilter(link.href)));
  }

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
    if (this.previewValue) {
      this.frameTarget.replaceChildren(this.plannedRoom(number).content.cloneNode(true));
      return this.openPanel();
    }

    let url = this.roomUrlValue.replace('__ID__', encodeURIComponent(number));
    if (persona) url += `?persona=${encodeURIComponent(persona)}`;
    if (this.frameTarget.getAttribute('src') !== url) this.frameTarget.src = url;
    this.openPanel();
  }

  plannedRoom(number) {
    return document.querySelector(`template[data-plan-room="${CSS.escape(number)}"]`) || document.querySelector('template[data-plan-room=""]');
  }

  selectPlace(event) {
    if (this.swallowClick || !this.hasPanelTarget) return;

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

  revealOpened({ currentTarget }) {
    if (currentTarget.open) currentTarget.scrollIntoView({ block: 'nearest' });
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
    if (this.previewValue) return;

    const url = new URL(window.location.href);
    url.searchParams.delete('cuarto');
    url.searchParams.delete('persona');
    if (number) url.searchParams.set('cuarto', number);
    if (persona) url.searchParams.set('persona', persona);
    window.history.replaceState(window.history.state, '', url);
  }

  search() {
    clearTimeout(this.searchTimer);
    const query = this.searchTarget.value.trim();
    if (!query) return this.hideResults();

    if (this.previewValue) return this.searchPlan(query);

    this.searchTimer = setTimeout(() => {
      this.resultsTarget.src = `${this.searchUrlValue}?q=${encodeURIComponent(query)}`;
      this.resultsTarget.hidden = false;
    }, 220);
  }

  get planEntries() {
    this.entries ||= [...document.querySelectorAll('template[data-plan-room]:not([data-plan-room=""])')].flatMap((template) => {
      const room = template.dataset.planRoom;
      const people = [...template.content.querySelectorAll('[data-plan-person]')].map(({ dataset }) => (
        { room, name: dataset.name, detail: dataset.detail, label: `Cuarto ${room}`, words: plain(dataset.name) }
      ));
      return [...people, { room, name: `Cuarto ${room}`, detail: `Pasillo ${template.dataset.hallway}`, label: '', words: room }];
    });
    return this.entries;
  }

  searchPlan(query) {
    const words = plain(query).split(/\s+/);
    const found = this.planEntries.filter((entry) => words.every((word) => entry.words.includes(word))).slice(0, PLAN_RESULTS);
    const list = document.createElement('ul');
    list.className = 'py-1';
    list.append(...found.map((entry) => this.planResult(entry)));
    if (!found.length) {
      list.className = 'px-4 py-3 text-body text-ink-500';
      list.textContent = 'Nadie con cuarto en esta propuesta ni cuarto que coincida.';
    }
    this.resultsTarget.replaceChildren(list);
    this.resultsTarget.hidden = false;
  }

  planResult({ room, name, detail, label }) {
    const item = document.querySelector('template[data-plan-result]').content.cloneNode(true);
    item.querySelector('button').dataset.room = room;
    item.querySelector('[data-result-name]').textContent = name;
    item.querySelector('[data-result-detail]').textContent = detail;
    item.querySelector('[data-result-room]').textContent = label;
    return item;
  }

  showResults() {
    if (this.searchTarget.value.trim() && (this.previewValue || this.resultsTarget.getAttribute('src'))) this.resultsTarget.hidden = false;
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

  toggleLegend() {
    this.showLegend(!this.legendTarget.hasAttribute('data-open'));
  }

  showLegend(open) {
    this.legendTarget.toggleAttribute('data-open', open);
    this.legendButtonTarget.setAttribute('aria-expanded', open);
  }

  escape() {
    if (this.legendTarget.hasAttribute('data-open')) return this.showLegend(false);
    if (!this.resultsTarget.hidden) return this.hideResults();
    if (this.panelTarget.hasAttribute('data-open')) this.closePanel();
  }

  clickOutside(event) {
    if (!this.searchBoxTarget.contains(event.target)) this.hideResults();
    if (!this.legendTarget.contains(event.target)) this.showLegend(false);
  }

  get reducedMotion() {
    return document.documentElement.classList.contains('reduce-motion') ||
      window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  }
}
