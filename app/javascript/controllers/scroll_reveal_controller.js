import { Controller } from '@hotwired/stimulus';

const HIDE_AFTER_MS = 900;

const positions = {};

export default class extends Controller {
  static values = { key: String };

  connect() {
    this.onScroll = this.scrolled.bind(this);
    this.element.addEventListener('scroll', this.onScroll, { passive: true });
    if (this.hasKeyValue) this.restore();
  }

  disconnect() {
    this.element.removeEventListener('scroll', this.onScroll);
    clearTimeout(this.timer);
  }

  scrolled() {
    if (this.hasKeyValue) positions[this.keyValue] = this.element.scrollTop;
    if (this.silent) {
      this.silent = false;
      return;
    }
    this.element.dataset.scrolling = '';
    clearTimeout(this.timer);
    this.timer = setTimeout(() => delete this.element.dataset.scrolling, HIDE_AFTER_MS);
  }

  restore() {
    const saved = positions[this.keyValue];
    if (saved != null) return this.jumpTo(saved);

    const active = this.element.querySelector('[aria-current="page"]');
    if (!active || this.element.checkVisibility?.() === false) return;
    const box = this.element.getBoundingClientRect();
    const item = active.getBoundingClientRect();
    if (item.top < box.top || item.bottom > box.bottom) {
      this.jumpTo(this.element.scrollTop + item.top - box.top - (box.height - item.height) / 2);
    }
  }

  jumpTo(top) {
    const before = this.element.scrollTop;
    this.element.scrollTop = top;
    this.silent = this.element.scrollTop !== before;
  }
}
