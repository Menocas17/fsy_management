import { Controller } from '@hotwired/stimulus';

const STATE = 'agendaActivity';
const FULLSCREEN = 'fsy:agenda-fullscreen';
const MARGIN = 12;
const GAP = 16;
const TAIL = 16;
const CORNER = 22;
const GROW = { duration: 320, easing: 'cubic-bezier(0.45, 0, 0.15, 1)' };

export default class extends Controller {
  static targets = ['activity', 'dialog', 'title', 'body', 'placeholder', 'panel', 'tail', 'scroller'];

  connect() {
    this.calendar = window.matchMedia('(min-width: 80rem)');
    this.growing = [];
    // Avisa antes de pintar; turbo:frame-load llega cuando el detalle ya se vio crecer de golpe.
    this.resizes = new ResizeObserver(() => this.settle());
    this.syncFullscreen = () => this.element.toggleAttribute('data-fullscreen', this.calendar.matches && this.wantsFullscreen);
    this.syncFullscreen();
    if (document.documentElement.hasAttribute('data-turbo-preview')) return;

    this.layoutChanged = () => {
      this.close();
      this.syncFullscreen();
    };
    this.beforeCache = () => {
      this.leaving = true;
      this.close();
      this.select(null);
      this.bodyTarget.replaceChildren();
    };
    this.keepFullscreen = (event) => {
      if (event.target === this.element && event.detail.attributeName === 'data-fullscreen') event.preventDefault();
    };
    // Al guardar desde el calendario la página se refresca con morph y el controlador no se reconecta.
    this.refreshed = () => this.dialogTarget.open || this.reopen();
    document.addEventListener('turbo:load', this.refreshed);
    this.calendar.addEventListener('change', this.layoutChanged);
    document.addEventListener('turbo:before-cache', this.beforeCache);
    this.element.addEventListener('turbo:before-morph-attribute', this.keepFullscreen);
    this.reopen();
  }

  disconnect() {
    this.resizes.disconnect();
    this.calendar.removeEventListener('change', this.layoutChanged);
    document.removeEventListener('turbo:load', this.refreshed);
    document.removeEventListener('turbo:before-cache', this.beforeCache);
    this.element.removeEventListener('turbo:before-morph-attribute', this.keepFullscreen);
  }

  open(event) {
    if (event.metaKey || event.ctrlKey || event.shiftKey) return;

    event.preventDefault();
    this.show(event.currentTarget);
  }

  show(row) {
    const { title, frame: id, src, activityId } = row.dataset;
    if (this.dialogTarget.open && this.row === row) return;

    this.leaving = false;
    const frame = document.createElement('turbo-frame');
    frame.id = id;
    frame.className = 'block';
    // Sin _top, Editar buscaría este marco en la otra página y mostraría «Content missing».
    frame.setAttribute('target', '_top');
    frame.append(this.placeholderTarget.content.cloneNode(true));
    frame.setAttribute('src', src);
    const height = this.dialogTarget.open && this.panelTarget.offsetHeight;
    this.stopGrowing();
    this.panelTarget.style.height = height ? `${height}px` : '';
    this.titleTarget.textContent = title;
    this.bodyTarget.replaceChildren(frame);
    this.resizes.disconnect();
    this.resizes.observe(frame);
    this.bodyTarget.scrollTop = 0;
    this.select(row);
    if (!this.calendar.matches) this.dialogTarget.showModal();
    else if (!this.dialogTarget.open) this.dialogTarget.show();
    this.place();
    this.shown = this.measure();
    this.remember(activityId);
  }

  settle() {
    const frame = this.bodyTarget.firstElementChild;
    if (this.growing.length || !this.dialogTarget.open || !frame || frame.querySelector('[data-skeleton]')) return;

    const from = this.shown;
    this.panelTarget.style.height = '';
    this.place();
    const to = this.shown = this.measure();
    if (this.reducedMotion || Math.abs(from.height - to.height) < 1) return;

    const grow = (element, property, start, end) => element.animate([{ [property]: `${start}px` }, { [property]: `${end}px` }], GROW);
    this.growing = [
      grow(this.panelTarget, 'height', from.height, to.height),
      this.bodyTarget.animate([{ overflowY: 'hidden' }, { overflowY: 'hidden' }], GROW),
    ];
    if (this.calendar.matches) this.growing.push(grow(this.dialogTarget, 'top', from.top, to.top), grow(this.tailTarget, 'top', from.tail, to.tail));
    if (!frame.dataset.shown) this.growing.push(frame.animate([{ opacity: 0 }, { opacity: 1 }], GROW));
    frame.dataset.shown = '';
    this.growing[0].onfinish = () => {
      this.growing = [];
      this.settle();
    };
  }

  measure() {
    const top = (element) => parseFloat(getComputedStyle(element).top) || 0;
    return { height: this.panelTarget.offsetHeight, top: top(this.dialogTarget), tail: top(this.tailTarget) };
  }

  stopGrowing() {
    this.growing.forEach((animation) => animation.cancel());
    this.growing = [];
  }

  get reducedMotion() {
    return document.documentElement.classList.contains('reduce-motion') ||
      window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  }

  // En el calendario la tarjeta va a un lado de la actividad, sin taparla, y su punta la señala.
  place() {
    if (!this.calendar.matches || !this.dialogTarget.open || !this.row) {
      this.dialogTarget.style.left = this.dialogTarget.style.top = '';
      this.tailTarget.hidden = true;
      return;
    }
    const stage = this.element.getBoundingClientRect();
    const row = this.row.getBoundingClientRect();
    const { offsetWidth: width, offsetHeight: height } = this.dialogTarget;
    const right = row.right - stage.left + GAP;
    const left = row.left - stage.left - width - GAP;
    const onTheLeft = right + width > stage.width && left >= 0;
    const x = onTheLeft ? left : Math.min(right, stage.width - width - MARGIN);
    const y = Math.max(MARGIN, Math.min(row.top - stage.top, stage.height - height - MARGIN));
    Object.assign(this.dialogTarget.style, { left: `${x}px`, top: `${y}px` });

    const visible = this.visibleStretch(row);
    this.tailTarget.hidden = !visible;
    if (!visible) return;

    const middle = (visible.top + visible.bottom) / 2 - stage.top - y;
    this.tailTarget.dataset.side = onTheLeft ? 'right' : 'left';
    this.tailTarget.style.top = `${Math.max(CORNER, Math.min(middle, height - CORNER)) - TAIL / 2}px`;
  }

  visibleStretch(row) {
    const scroller = this.scrollerTarget.getBoundingClientRect();
    const top = Math.max(row.top, scroller.top + this.scrollerTarget.querySelector('[data-agenda-days]').offsetHeight);
    const bottom = Math.min(row.bottom, scroller.bottom);
    return bottom > top && { top, bottom };
  }

  // Al volver del manual o de un aviso: la actividad que estaba abierta, o la del enlace.
  reopen() {
    const id = history.state?.[STATE] ?? new URLSearchParams(location.search).get('activity_id');
    const row = id && this.activityTargets.find((each) => each.dataset.activityId === id && each.offsetParent !== null);
    if (!row) return;

    row.scrollIntoView({ block: 'center' });
    this.show(row);
  }

  close() {
    this.dialogTarget.close();
  }

  closed() {
    this.stopGrowing();
    this.select(null);
    if (!this.leaving) this.remember('');
  }

  clickOutside(event) {
    if (event.target === this.dialogTarget) this.close();
  }

  clickAway({ target }) {
    if (!this.calendar.matches || !this.dialogTarget.open || target.closest('dialog:modal')) return;
    if (!this.dialogTarget.contains(target) && !target.closest('[data-agenda-sheet-target="activity"]')) this.close();
  }

  escape() {
    if (!this.calendar.matches || document.querySelector('dialog:modal')) return;

    if (this.dialogTarget.open) this.close();
    else if (this.wantsFullscreen) this.toggleFullscreen();
  }

  toggleFullscreen() {
    const on = !this.wantsFullscreen;
    try {
      on ? sessionStorage.setItem(FULLSCREEN, '1') : sessionStorage.removeItem(FULLSCREEN);
    } catch {
    }
    this.close();
    this.element.toggleAttribute('data-fullscreen', on);
  }

  get wantsFullscreen() {
    try {
      return sessionStorage.getItem(FULLSCREEN) === '1';
    } catch {
      return this.element.hasAttribute('data-fullscreen');
    }
  }

  // El refresco con morph cerraría la tarjeta abierta.
  keep(event) {
    if (event.target === this.dialogTarget) event.preventDefault();
  }

  select(row) {
    this.row?.removeAttribute('data-selected');
    this.row = row;
    row?.setAttribute('data-selected', '');
  }

  // En el estado y no en la dirección: sin conexión, la copia de la agenda se busca por su dirección exacta.
  remember(id) {
    history.replaceState({ ...history.state, [STATE]: id }, '');
  }
}
