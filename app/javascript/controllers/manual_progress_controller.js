import { Controller } from '@hotwired/stimulus';

export default class extends Controller {
  static targets = ['chip', 'action'];
  static values = { key: String };

  connect() {
    let saved;
    try { saved = JSON.parse(localStorage.getItem(this.keyValue)); } catch { saved = null; }
    if (!saved?.page || saved.page <= 1) return;

    this.chipTarget.textContent = `Ibas en la página ${saved.page}`;
    this.chipTarget.hidden = false;
    this.actionTarget.textContent = 'Seguir leyendo';
  }
}
