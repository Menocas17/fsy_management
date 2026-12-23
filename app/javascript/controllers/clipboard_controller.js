import { Controller } from '@hotwired/stimulus';

export default class extends Controller {
  static targets = ['label'];
  static values = { text: String };

  async copy() {
    try {
      await navigator.clipboard.writeText(this.textValue);
      this.flash('¡Copiado!');
    } catch {
      this.element.querySelector('input')?.select();
      this.flash('Selecciónalo y cópialo');
    }
  }

  select(event) {
    event.target.select();
  }

  flash(text) {
    if (!this.hasLabelTarget) return;
    const original = this.labelTarget.dataset.original ||= this.labelTarget.textContent;
    this.labelTarget.textContent = text;
    clearTimeout(this.timer);
    this.timer = setTimeout(() => { this.labelTarget.textContent = original; }, 2000);
  }
}
