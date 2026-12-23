import { Controller } from '@hotwired/stimulus';

// ResizeObserver mide también cuando el <dialog> se abre: antes de abrirse la lista mide cero.
export default class extends Controller {
  static targets = ['scroller', 'hint'];

  connect() {
    this.onScroll = () => this.update();
    this.scrollerTarget.addEventListener('scroll', this.onScroll, { passive: true });
    this.observer = new ResizeObserver(() => this.update());
    this.observer.observe(this.scrollerTarget);
    this.update();
  }

  disconnect() {
    this.scrollerTarget.removeEventListener('scroll', this.onScroll);
    this.observer?.disconnect();
  }

  update() {
    const { scrollTop, scrollHeight, clientHeight } = this.scrollerTarget;
    const more = clientHeight > 0 && scrollHeight - scrollTop - clientHeight > 8;
    this.hintTargets.forEach((hint) => (hint.hidden = !more));
  }

  scrollDown() {
    const scroller = this.scrollerTarget;
    const reduce = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    scroller.scrollBy({ top: scroller.clientHeight * 0.7, behavior: reduce ? 'auto' : 'smooth' });
  }
}
