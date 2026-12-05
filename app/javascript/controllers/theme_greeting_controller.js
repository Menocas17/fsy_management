import { Controller } from '@hotwired/stimulus';

// El mensaje del tema personal (shared/_theme_greeting): se abre solo y, si la página está en oscuro, la pasa a
// claro antes, que es como luce el tema. Lo mismo hace el script de la cabeza del layout en cada carga completa;
// esto cubre cuando el mensaje llega por una visita de Turbo, con la página ya pintada.
export default class extends Controller {
  connect() {
    try {
      if (!localStorage.getItem('fsy:personal-theme-light')) {
        localStorage.setItem('fsy:theme', 'light');
        localStorage.setItem('fsy:personal-theme-light', '1');
        document.documentElement.classList.remove('dark');
        document.querySelector('meta[name="color-scheme"]')?.setAttribute('content', 'light');
      }
    } catch (e) {
      // sin localStorage, la página queda como estaba
    }
    if (!this.element.open) this.element.showModal();
  }
}
