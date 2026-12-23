import { Controller } from '@hotwired/stimulus';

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

  clickOutside(event) {
    if (event.target === event.currentTarget) event.currentTarget.close();
  }
}
