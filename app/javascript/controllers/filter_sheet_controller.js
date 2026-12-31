import { Controller } from '@hotwired/stimulus';

// Cerrarla en turbo:before-cache la cerraría a cada toque: se quita antes de pintar la copia.
document.addEventListener('turbo:before-render', (event) => {
  event.detail.newBody.querySelectorAll('[data-filter-sheet-target][data-open]').forEach((element) => element.removeAttribute('data-open'));
  event.detail.newBody.querySelectorAll('[data-filter-sheet-target="trigger"]').forEach((trigger) => trigger.setAttribute('aria-expanded', 'false'));
});

export default class extends Controller {
  static targets = ['sheet', 'scrim', 'trigger', 'count'];

  open() {
    this.toggle(true);
  }

  close() {
    this.toggle(false);
  }

  toggle(open) {
    [this.sheetTarget, this.scrimTarget].forEach((element) => element.toggleAttribute('data-open', open));
    this.triggerTarget.setAttribute('aria-expanded', String(open));
  }

  recount() {
    const active = [...this.sheetTarget.querySelectorAll('select, input')].filter((field) => field.value.trim() !== '' && !field.closest('[data-filter-uncounted]')).length;
    this.countTarget.textContent = active;
    this.countTarget.hidden = active === 0;
  }
}
