import { Controller } from '@hotwired/stimulus';

export default class extends Controller {
  static values = { delay: { type: Number, default: 300 } };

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

  send(action) {
    this.element.dataset.turboAction = action;
    this.element.requestSubmit();
  }
}
