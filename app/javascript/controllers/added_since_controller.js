import { Controller } from '@hotwired/stimulus';

export default class extends Controller {
  static targets = ['choice', 'date'];

  choose() {
    const byDate = this.choiceTarget.value === 'fecha';
    const field = this.dateTarget.querySelector('input[name="desde"]');
    this.dateTarget.hidden = !byDate;
    field.disabled = !byDate;
    if (byDate && !field.value) return field.focus();

    this.choiceTarget.form.requestSubmit();
  }
}
