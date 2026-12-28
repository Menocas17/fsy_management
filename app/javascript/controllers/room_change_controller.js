import { Controller } from '@hotwired/stimulus';

export default class extends Controller {
  static targets = ['frame', 'search', 'placeholder'];

  connect() {
    // Un toque antes de que cargue este controlador ya llenó el marco: falta abrir.
    if (this.frameTarget.hasAttribute('src')) this.open();
  }

  disconnect() {
    clearTimeout(this.timer);
  }

  open() {
    if (this.element.open) return;

    this.element.showModal();
    this.justOpened = true;
  }

  loaded() {
    if (!this.justOpened || !this.hasSearchTarget) return;

    this.justOpened = false;
    if (window.matchMedia('(min-width: 48rem) and (hover: hover)').matches) this.searchTarget.focus();
  }

  typed(event) {
    clearTimeout(this.timer);
    const form = event.currentTarget.form;
    this.timer = setTimeout(() => form.requestSubmit(), 250);
  }

  submitted(event) {
    if (event.target.method === 'post' && event.detail.success) this.element.close();
  }

  clickOutside(event) {
    if (event.target === this.element) this.element.close();
  }

  close() {
    this.element.close();
  }

  beforeCache() {
    if (this.element.open) this.element.close();
    this.reset();
  }

  // El mapa también escucha Esc en la ventana y cerraría la tarjeta del cuarto de atrás.
  holdEscape(event) {
    event.stopPropagation();
  }

  reset() {
    clearTimeout(this.timer);
    this.frameTarget.removeAttribute('src');
    this.frameTarget.replaceChildren(this.placeholderTarget.content.cloneNode(true));
  }
}
