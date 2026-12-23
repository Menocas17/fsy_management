import { Controller } from '@hotwired/stimulus';

export default class extends Controller {
  static values = { since: String };

  connect() {
    this.tick();
    this.timer = setInterval(() => this.tick(), 30000);
  }

  disconnect() {
    clearInterval(this.timer);
  }

  tick() {
    const minutes = Math.max(0, Math.floor((Date.now() - new Date(this.sinceValue)) / 60000));
    this.element.textContent =
      minutes < 60 ? `${minutes} min` : `${Math.floor(minutes / 60)} h ${String(minutes % 60).padStart(2, '0')}`;
  }
}
