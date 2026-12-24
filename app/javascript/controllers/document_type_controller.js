import { Controller } from '@hotwired/stimulus';

export default class extends Controller {
  static targets = ['type', 'number', 'hint'];

  update() {
    const option = this.typeTarget.selectedOptions[0];
    const chosen = Boolean(this.typeTarget.value);
    this.numberTarget.placeholder = chosen ? option.dataset.placeholder : 'Elige primero el documento';
    this.hintTarget.textContent = chosen ? option.dataset.hint : '';
    if (chosen) this.numberTarget.focus();
  }
}
