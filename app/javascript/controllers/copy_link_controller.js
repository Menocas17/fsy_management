import { Controller } from '@hotwired/stimulus';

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
