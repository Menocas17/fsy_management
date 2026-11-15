import { Controller } from '@hotwired/stimulus';

// «Pantalla grande» del avance de la capacitación (checkins/_staff_progress), para proyectarlo durante el registro.
// Marca el contenedor con data-expanded (las clases group-data-[expanded]/expand agrandan todo y application.css lo
// vuelve una capa fija) y, donde el navegador lo deja (computadora, Android), pide la pantalla completa de verdad;
// en iPhone, que solo se la da a <video>, queda la capa. El contenedor no se reemplaza con las actualizaciones en
// vivo, así que sigue abierta. Esc, el botón o salir de la pantalla completa la cierran.
export default class extends Controller {
  connect() {
    this.onFullscreenChange = () => {
      if (!document.fullscreenElement && this.expanded) this.close();
    };
    document.addEventListener('fullscreenchange', this.onFullscreenChange);
  }

  disconnect() {
    document.removeEventListener('fullscreenchange', this.onFullscreenChange);
    document.documentElement.classList.remove('overflow-hidden');
  }

  get expanded() {
    return this.element.hasAttribute('data-expanded');
  }

  toggle() {
    this.expanded ? this.close() : this.open();
  }

  open() {
    this.element.setAttribute('data-expanded', '');
    document.documentElement.classList.add('overflow-hidden');
    if (this.element.requestFullscreen && !document.fullscreenElement) {
      this.element.requestFullscreen().catch(() => {});
    }
  }

  close() {
    if (!this.expanded) return;

    this.element.removeAttribute('data-expanded');
    document.documentElement.classList.remove('overflow-hidden');
    if (document.fullscreenElement === this.element) document.exitFullscreen().catch(() => {});
  }
}
