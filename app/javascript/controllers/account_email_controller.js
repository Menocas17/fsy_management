import { Controller } from '@hotwired/stimulus';

export default class extends Controller {
  static targets = ['fields'];

  toggle(event) {
    const other = event.target.value === 'otro';
    this.fieldsTarget.classList.toggle('hidden', !other);
    this.fieldsTarget.querySelectorAll('input').forEach((input) => (input.disabled = !other));
    if (other) this.fieldsTarget.querySelector('input')?.focus();
  }
}
