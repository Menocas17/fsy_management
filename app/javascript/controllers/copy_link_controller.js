import { Controller } from '@hotwired/stimulus';

export default class extends Controller {
  static targets = ['field', 'label'];

  connect() {
    this.original = this.hasLabelTarget ? this.labelTarget.textContent : '';
  }

  disconnect() {
    clearTimeout(this.timer);
  }

  async copy() {
    const copied = (await this.#clipboard()) || this.#legacyCopy();
    this.#flash(copied ? 'Copiado' : 'Cópialo con Ctrl+C');
  }

  async #clipboard() {
    if (!navigator.clipboard?.writeText) return false;
    try {
      await navigator.clipboard.writeText(this.fieldTarget.value);
      return true;
    } catch {
      return false;
    }
  }

  // navigator.clipboard no existe fuera de HTTPS/localhost (p. ej. probando por la IP de la red).
  #legacyCopy() {
    const field = this.fieldTarget;
    field.focus();
    field.select();
    field.setSelectionRange(0, field.value.length);
    try {
      return document.execCommand('copy');
    } catch {
      return false;
    }
  }

  #flash(text) {
    if (!this.hasLabelTarget) return;
    this.labelTarget.textContent = text;
    clearTimeout(this.timer);
    this.timer = setTimeout(() => (this.labelTarget.textContent = this.original), 1800);
  }
}
