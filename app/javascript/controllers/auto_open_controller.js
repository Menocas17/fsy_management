import { Controller } from '@hotwired/stimulus';

// Un <dialog> que se abre solo al aparecer en la página (shared/_theme_greeting).
export default class extends Controller {
  connect() {
    if (!this.element.open) this.element.showModal();
  }
}
