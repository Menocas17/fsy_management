import { Controller } from '@hotwired/stimulus';

// El body no se desplaza nunca (solo <main>), así que el gesto del navegador no funciona y se hace a mano.
const THRESHOLD = 72;
const MAX = 110;
const START_SLOP = 8;

export default class extends Controller {
  static targets = ['scroller', 'indicator', 'icon'];

  connect() {
    this.onStart = this.start.bind(this);
    this.onMove = this.move.bind(this);
    this.onEnd = this.end.bind(this);
    this.scrollerTarget.addEventListener('touchstart', this.onStart, { passive: true });
    // No pasivo: mientras se jala hay que impedir el rebote nativo de <main>.
    this.scrollerTarget.addEventListener('touchmove', this.onMove, { passive: false });
    this.scrollerTarget.addEventListener('touchend', this.onEnd);
    this.scrollerTarget.addEventListener('touchcancel', this.onEnd);
  }

  disconnect() {
    this.scrollerTarget.removeEventListener('touchstart', this.onStart);
    this.scrollerTarget.removeEventListener('touchmove', this.onMove);
    this.scrollerTarget.removeEventListener('touchend', this.onEnd);
    this.scrollerTarget.removeEventListener('touchcancel', this.onEnd);
  }

  start(event) {
    this.tracking = false;
    if (this.refreshing || event.touches.length !== 1) return;
    if (this.scrollerTarget.scrollTop > 0) return;
    if (document.querySelector('dialog[open]') || event.target.closest('[data-no-pull-refresh]')) return;

    this.tracking = true;
    this.pulling = false;
    this.startX = event.touches[0].clientX;
    this.startY = event.touches[0].clientY;
  }

  move(event) {
    if (!this.tracking) return;
    const dx = event.touches[0].clientX - this.startX;
    const dy = event.touches[0].clientY - this.startY;

    if (!this.pulling) {
      if (Math.abs(dy) < START_SLOP && Math.abs(dx) < START_SLOP) return;
      if (dy <= 0 || Math.abs(dx) > dy || this.scrollerTarget.scrollTop > 0) {
        this.tracking = false;
        return;
      }
      this.pulling = true;
      this.indicatorTarget.style.transition = 'none';
    }

    event.preventDefault();
    const distance = Math.min(MAX, (dy - START_SLOP) * 0.5);
    const armed = distance >= THRESHOLD;
    if (armed && !this.armed) navigator.vibrate?.(8);
    this.armed = armed;
    this.render(distance);
  }

  end() {
    if (!this.pulling) return;
    this.tracking = this.pulling = false;
    this.indicatorTarget.style.transition = '';

    if (this.armed) {
      this.refreshing = true;
      this.indicatorTarget.dataset.state = 'refreshing';
      this.render(THRESHOLD * 0.8);
      window.Turbo.visit(window.location.href, { action: 'replace' });
    } else {
      this.reset();
    }
    this.armed = false;
  }

  render(distance) {
    const progress = Math.min(1, distance / THRESHOLD);
    if (!this.refreshing) this.indicatorTarget.dataset.state = progress >= 1 ? 'armed' : 'pulling';
    this.indicatorTarget.style.opacity = String(Math.min(1, progress * 1.4));
    this.indicatorTarget.style.transform = `translate(-50%, ${distance - 48}px)`;
    if (!this.refreshing) this.iconTarget.style.transform = `rotate(${progress * 270}deg)`;
  }

  reset() {
    this.indicatorTarget.dataset.state = 'idle';
    this.indicatorTarget.style.opacity = '0';
    this.indicatorTarget.style.transform = 'translate(-50%, -48px)';
  }
}
