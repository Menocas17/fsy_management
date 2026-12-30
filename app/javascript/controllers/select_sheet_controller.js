import { Controller } from '@hotwired/stimulus';

const SELECT = 'select:not([multiple], [size], :disabled)';
const TAP_SLOP = 10;
const SEARCH_FROM = 9;
const SHORT_LABEL = 4;
const GAP = 6;
const MARGIN = 8;
const MAX_HEIGHT = 352;
const PLACEHOLDER = /^(elige|elegir|selecciona)\b/i;

export default class extends Controller {
  static targets = ['row', 'panel', 'title', 'searchBox', 'search', 'list', 'noMatches'];

  connect() {
    this.listening = new AbortController();
    const { signal } = this.listening;
    const listen = (target, type, handler, options = {}) => target.addEventListener(type, handler.bind(this), { signal, ...options });
    listen(document, 'touchstart', this.touchStart, { capture: true, passive: true });
    // Frenar touchend es lo único que evita la rueda nativa del iPhone: allí se abre con el foco, no con mousedown.
    listen(document, 'touchend', this.touchEnd, { capture: true, passive: false });
    listen(document, 'mousedown', this.press, { capture: true });
    listen(document, 'keydown', this.key, { capture: true });
    listen(document, 'click', this.tapLabel);
    listen(window, 'resize', this.place);
    listen(window, 'scroll', this.place, { passive: true });
  }

  disconnect() {
    this.listening.abort();
    this.closed();
  }

  touchStart(event) {
    const touch = event.touches.length === 1 && event.touches[0];
    this.tap = touch ? { x: touch.clientX, y: touch.clientY } : null;
  }

  touchEnd(event) {
    const select = this.selectFor(event);
    const touch = event.changedTouches[0];
    if (!select || !this.tap || !event.cancelable) return;
    if (Math.hypot(touch.clientX - this.tap.x, touch.clientY - this.tap.y) > TAP_SLOP) return;

    event.preventDefault();
    this.open(select);
  }

  press(event) {
    const select = event.button === 0 && this.selectFor(event);
    if (!select) return;

    event.preventDefault();
    select.focus({ preventScroll: true });
    this.open(select);
  }

  key(event) {
    const select = this.selectFor(event);
    if (!select || event.ctrlKey || event.metaKey || ![' ', 'ArrowDown', 'ArrowUp', 'F4'].includes(event.key)) return;

    event.preventDefault();
    this.open(select);
  }

  tapLabel(event) {
    const select = event.isTrusted && event.target.closest?.('label')?.control;
    if (!select?.matches(SELECT) || event.target === select || !window.matchMedia('(pointer: coarse)').matches) return;

    event.preventDefault();
    this.open(select);
  }

  selectFor(event) {
    return event.isTrusted ? event.target.closest?.(SELECT) : null;
  }

  open(select) {
    if (this.element.open) return;

    this.select = select;
    this.titleTarget.textContent = this.titleOf(select);
    this.build();
    this.searchTarget.value = '';
    this.filter();
    this.panelTarget.style.minHeight = '';
    this.element.removeAttribute('style');
    this.element.toggleAttribute('data-sheet', !this.searchBoxTarget.hidden && window.matchMedia('(max-width: 47.99rem)').matches);
    const nested = !this.anchored && !!select.closest('dialog, [data-controller~="sheet-drag"]');
    this.element.toggleAttribute('data-nested', nested);
    this.panelTarget.dataset.sheetDragMediaValue = this.anchored || nested ? 'not all' : 'all';
    select.toggleAttribute('data-sheet-open', true);
    this.element.showModal();
    if (this.anchored) this.anchor();
    else this.panelTarget.style.minHeight = `${this.panelTarget.offsetHeight}px`;

    const current = this.listTarget.querySelector('[aria-current=true]');
    current?.scrollIntoView({ block: 'center' });
    if (!window.matchMedia('(pointer: fine)').matches) return;
    (this.searchBoxTarget.hidden ? current || this.rows[0] : this.searchTarget)?.focus({ preventScroll: true });
  }

  anchor() {
    const box = this.select.getBoundingClientRect();
    const style = this.element.style;
    style.width = 'max-content';
    style.minWidth = `${Math.max(box.width, this.listTarget.querySelector('[data-short]') ? 224 : 176)}px`;
    style.maxWidth = `min(24rem, ${window.innerWidth - 2 * MARGIN}px)`;
    style.width = `${this.element.offsetWidth + 1}px`;
    const below = window.innerHeight - box.bottom;
    this.above = below < Math.min(this.panelTarget.offsetHeight, MAX_HEIGHT) + GAP + MARGIN && box.top > below;
    this.place();
  }

  place() {
    if (!this.element.open || !this.anchored || !this.select?.isConnected) return;

    const box = this.select.getBoundingClientRect();
    const room = this.above ? box.top : window.innerHeight - box.bottom;
    Object.assign(this.element.style, {
      margin: '0',
      right: 'auto',
      left: `${Math.max(MARGIN, Math.min(box.left, window.innerWidth - this.element.offsetWidth - MARGIN))}px`,
      top: this.above ? 'auto' : `${box.bottom + GAP}px`,
      bottom: this.above ? `${window.innerHeight - box.top + GAP}px` : 'auto',
    });
    this.panelTarget.style.maxHeight = `${Math.max(120, Math.min(MAX_HEIGHT, room - GAP - MARGIN))}px`;
  }

  closed() {
    this.panelTarget.style.maxHeight = '';
    this.select?.removeAttribute('data-sheet-open');
    this.select = null;
  }

  hold(event) {
    if (this.element.open) event.preventDefault();
  }

  build() {
    const options = [...this.select.options].filter((option) => !option.hidden && !option.disabled && (option.value || !this.select.required));
    const filled = options.filter((option) => option.value);
    const short = filled.length > 3 && filled.every((option) => option.text.length <= SHORT_LABEL);
    const sections = [];
    options.forEach((option) => {
      const group = option.closest('optgroup');
      if (!sections.length || sections.at(-1).group !== group) sections.push({ group, options: [] });
      sections.at(-1).options.push(option);
    });
    this.searchBoxTarget.hidden = short || filled.length < SEARCH_FROM;
    this.listTarget.replaceChildren(...sections.map((section) => this.section(section, short)));
  }

  section({ group, options }, short) {
    const section = document.createElement('section');
    if (group) {
      const heading = document.createElement('h3');
      heading.className = 'mb-1 px-2.5 pt-1 group-data-[sheet]/select:mb-2 group-data-[sheet]/select:px-0 group-data-[sheet]/select:pt-0 text-meta font-bold tracking-[.08em] uppercase text-ink-500';
      heading.dataset.title = group.label;
      section.append(heading);
    }
    const count = options.filter((option) => option.value).length;
    const list = document.createElement('ul');
    list.toggleAttribute('data-short', short);
    list.className = `group/list ${short ? `grid ${count === 5 ? 'grid-cols-5' : 'grid-cols-4'} gap-1` : 'flex flex-col gap-0.5 group-data-[sheet]/select:gap-2'}`;
    list.append(...options.map((option) => this.rowFor(option)));
    section.append(list);
    return section;
  }

  rowFor(option) {
    const row = this.rowTarget.content.firstElementChild.cloneNode(true);
    const [name, ...note] = (option.value ? option.text : this.blankLabel(option)).split(' · ');
    row.dataset.search = this.normalize(option.text);
    row.toggleAttribute('data-blank', !option.value);
    row.querySelector('button').value = option.index;
    row.querySelector('button').setAttribute('aria-current', option.selected);
    row.querySelector('[data-name]').textContent = name;
    row.querySelector('[data-note]').textContent = note.join(' · ');
    return row;
  }

  blankLabel(option) {
    if (this.select.dataset.blank) return this.select.dataset.blank;
    return option.text && !PLACEHOLDER.test(option.text) ? option.text : 'Sin elegir';
  }

  // Se cierra antes de avisar el cambio: quien lo escucha puede mover el foco, y con la hoja abierta no podría.
  pick(event) {
    const { select } = this;
    const index = Number(event.currentTarget.value);
    this.element.close();
    if (!select?.isConnected || select.selectedIndex === index) return;

    select.selectedIndex = index;
    ['input', 'change'].forEach((type) => select.dispatchEvent(new Event(type, { bubbles: true })));
  }

  filter() {
    const words = this.normalize(this.searchTarget.value).split(/\s+/).filter(Boolean);
    this.listTarget.querySelectorAll('section').forEach((section) => {
      const rows = [...section.querySelectorAll('li')];
      rows.forEach((row) => {
        row.hidden = words.length > 0 && (row.hasAttribute('data-blank') || !words.every((word) => row.dataset.search.includes(word)));
      });
      const shown = rows.filter((row) => !row.hidden).length;
      section.hidden = shown === 0;
      const heading = section.querySelector('h3');
      if (heading) heading.textContent = `${heading.dataset.title} (${shown})`;
    });
    this.noMatchesTarget.hidden = this.rows.length > 0;
  }

  navigate(event) {
    // Sin esto, Esc cierra también la hoja de filtros o el tutorial que esté debajo.
    if (event.key === 'Escape') return event.stopPropagation();

    const searching = event.target === this.searchTarget;
    if (event.key === 'Enter' && searching) {
      event.preventDefault();
      if (this.searchTarget.value.trim()) this.rows[0]?.click();
      return;
    }
    if (event.key === 'Tab' && this.anchored && !searching) {
      event.preventDefault();
      return this.element.close();
    }
    const { rows } = this;
    const index = rows.indexOf(document.activeElement);
    const next = { ArrowDown: index + 1, ArrowUp: index - 1, Home: 0, End: rows.length - 1 }[event.key];
    if (next === undefined || (searching && ['Home', 'End'].includes(event.key))) return;

    event.preventDefault();
    if (next < 0 && !this.searchBoxTarget.hidden) this.searchTarget.focus();
    else rows[Math.max(0, Math.min(next, rows.length - 1))]?.focus();
  }

  get rows() {
    return [...this.listTarget.querySelectorAll('li:not([hidden]) button')];
  }

  get anchored() {
    return !this.element.hasAttribute('data-sheet');
  }

  titleOf(select) {
    const label = [...select.labels].find((candidate) => candidate.htmlFor === select.id && candidate.textContent.trim());
    return (label?.textContent || select.ariaLabel || 'Elegir').replace(/\*|\(opcional\)/g, '').trim();
  }

  normalize(text) {
    return text.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  }
}
