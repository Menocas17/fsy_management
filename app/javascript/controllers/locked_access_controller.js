import { Controller } from '@hotwired/stimulus';

// Una opción del menú que dirección todavía no abre (NavigationHelper#nav_lock_for): en vez de llevar a una
// página que la mandaría de vuelta al inicio, abre el aviso compartido (shared/_locked_access_dialog) con su
// título y su texto. Si se toca dentro de otra hoja (el «Más» del teléfono), la cierra primero.
export default class extends Controller {
  static values = { title: String, text: String };

  open(event) {
    event.preventDefault();
    const dialog = document.getElementById('locked-access-dialog');
    if (!dialog) return;

    const sheet = this.element.closest('dialog');
    if (sheet && sheet !== dialog) sheet.close();
    dialog.querySelector('[data-locked-title]').textContent = this.titleValue;
    dialog.querySelector('[data-locked-text]').textContent = this.textValue;
    dialog.showModal();
  }

  // En el propio diálogo: tocar fuera de la tarjeta lo cierra.
  clickOutside(event) {
    if (event.target === event.currentTarget) event.currentTarget.close();
  }
}
