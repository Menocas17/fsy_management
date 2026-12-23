import { Controller } from '@hotwired/stimulus';

// Avisa que una lista que se desliza por dentro (la hoja «Más») sigue más abajo: un degradado sobre el borde
// inferior y una pastilla «Desliza para ver más». Sin ese aviso, los íconos cortados a la mitad parecían un
// menú roto. Se apaga al llegar al final o si todo cabe; tocar la pastilla baja la lista.
// ResizeObserver mide también cuando el <dialog> se abre (antes la lista mide cero).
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
