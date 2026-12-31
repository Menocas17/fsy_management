import { Controller } from '@hotwired/stimulus';

// Turbo solo recuerda el scroll de la ventana, y aquí se desplaza <main>.
let restoreNext = false;
document.addEventListener('turbo:visit', (event) => {
  if (event.detail?.action === 'restore') restoreNext = true;
});
document.addEventListener('click', (event) => {
  if (event.target.closest?.('a[data-scroll-restore]')) restoreNext = true;
});
document.addEventListener('submit', (event) => {
  if (event.target.matches?.('form[data-scroll-restore]')) restoreNext = true;
});
document.addEventListener('turbo:load', () => {
  queueMicrotask(() => (restoreNext = false));
});

export default class extends Controller {
  connect() {
    this.key = `fsy:scroll:${location.pathname}${location.search}`;

    this.boundSave = this.save.bind(this);
    this.element.addEventListener('scroll', this.boundSave, { passive: true });

    if (restoreNext) {
      const saved = Number(this.read());
      if (saved) this.restore(saved);
    }
  }

  disconnect() {
    this.element.removeEventListener('scroll', this.boundSave);
    this.stopFollowing();
  }

  restore(target) {
    this.target = target;
    requestAnimationFrame(() => this.follow());

    this.boundFollow = () => this.follow();
    this.element.addEventListener('turbo:frame-load', this.boundFollow);
    this.followTimer = setTimeout(() => this.stopFollowing(), 5000);
    this.boundStop = () => this.stopFollowing();
    this.element.addEventListener('touchstart', this.boundStop, { passive: true, once: true });
    this.element.addEventListener('wheel', this.boundStop, { passive: true, once: true });
  }

  follow() {
    if (this.target == null) return;
    this.element.scrollTop = this.target;
    if (Math.abs(this.element.scrollTop - this.target) < 2) this.stopFollowing();
  }

  stopFollowing() {
    this.target = null;
    clearTimeout(this.followTimer);
    if (this.boundFollow) this.element.removeEventListener('turbo:frame-load', this.boundFollow);
    if (this.boundStop) {
      this.element.removeEventListener('touchstart', this.boundStop);
      this.element.removeEventListener('wheel', this.boundStop);
    }
  }

  save() {
    if (this.target != null || this.frame) return;
    this.frame = requestAnimationFrame(() => {
      this.frame = null;
      try {
        sessionStorage.setItem(this.key, String(this.element.scrollTop));
      } catch (e) {
      }
    });
  }

  read() {
    try {
      return sessionStorage.getItem(this.key);
    } catch (e) {
      return null;
    }
  }
}
