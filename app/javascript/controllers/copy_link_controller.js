import { Controller } from '@hotwired/stimulus';

// Copia un enlace (el de un obispo, en Enlaces de los obispos) y lo avisa en el mismo botón por un momento.
// Si el navegador no deja copiar, selecciona el campo para copiarlo a mano.
export default class extends Controller {
  static targets = ['field', 'label'];

  async copy() {
    try {
      await navigator.clipboard.writeText(this.fieldTarget.value);
      this.#flash('Copiado');
    } catch {
      this.fieldTarget.select();
    }
  }

  #flash(text) {
    if (!this.hasLabelTarget) return;
    const original = this.labelTarget.textContent;
    this.labelTarget.textContent = text;
    clearTimeout(this.timer);
    this.timer = setTimeout(() => (this.labelTarget.textContent = original), 1800);
  }
}
