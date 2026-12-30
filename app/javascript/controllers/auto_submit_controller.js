import { Controller } from '@hotwired/stimulus';

export default class extends Controller {
  static values = { delay: { type: Number, default: 300 }, catchUp: Boolean };

  // Lo tocado antes de cargar el JavaScript quedó marcado sin enviarse.
  connect() {
    if (this.catchUpValue && this.touched) this.typed();
  }

  disconnect() {
    clearTimeout(this.timer);
  }

  typed() {
    clearTimeout(this.timer);
    this.timer = setTimeout(() => this.send('replace'), this.delayValue);
  }

  changed() {
    clearTimeout(this.timer);
    this.send('advance');
  }

  get touched() {
    return [...this.element.elements].some((field) =>
      field.options ? [...field.options].some((option) => option.selected !== option.defaultSelected) : field.checked !== field.defaultChecked
    );
  }

  send(action) {
    this.element.dataset.turboAction = action;
    this.element.requestSubmit();
  }
}
