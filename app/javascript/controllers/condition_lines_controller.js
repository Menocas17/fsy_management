import { Controller } from '@hotwired/stimulus';

export default class extends Controller {
  static targets = ['list', 'template', 'add'];
  static values = { max: Number };

  connect() {
    this.lines().forEach((line) => this.sync(line));
    this.toggleAdd();
  }

  add() {
    const html = this.templateTarget.innerHTML.replaceAll('__INDEX__', `${Date.now()}`);
    this.listTarget.insertAdjacentHTML('beforeend', html);
    const line = this.lines().at(-1);
    this.sync(line);
    this.toggleAdd();
    line.querySelector('[data-role=field]')?.focus();
  }

  remove(event) {
    event.currentTarget.closest('[data-condition-line]').remove();
    this.toggleAdd();
  }

  refresh(event) {
    this.sync(event.currentTarget.closest('[data-condition-line]'));
  }

  sync(line) {
    const field = line.querySelector('[data-role=field]');
    const op = line.querySelector('[data-role=op]');
    const chosen = field.selectedOptions[0];
    const type = chosen.dataset.type;
    const labels = JSON.parse(chosen.dataset.opLabels || '{}');

    [...op.options].forEach((option) => {
      const own = option.dataset.type === type;
      option.hidden = !own;
      option.disabled = !own;
      option.textContent = (own && labels[option.value]) || option.dataset.label;
    });
    if (op.selectedOptions[0]?.disabled) op.value = [...op.options].find((option) => !option.disabled).value;

    line.querySelectorAll('[data-widget]').forEach((widget) => {
      const active = widget.dataset.widget === type && (type !== 'choice' || widget.dataset.for === field.value);
      widget.hidden = !active;
      if (widget.tagName === 'FIELDSET') widget.disabled = !active;
      else widget.querySelectorAll('input:not([data-between])').forEach((input) => (input.disabled = !active));
    });

    const between = type === 'number' && op.value === 'entre';
    line.querySelectorAll('[data-between]').forEach((element) => {
      element.hidden = !between;
      if (element.tagName === 'INPUT') element.disabled = !between;
    });
  }

  lines() {
    return [...this.listTarget.querySelectorAll('[data-condition-line]')];
  }

  toggleAdd() {
    if (this.hasAddTarget) this.addTarget.hidden = this.lines().length >= this.maxValue;
  }
}
