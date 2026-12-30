import { Controller } from '@hotwired/stimulus';
import { canKeepCopies, downloadManual, findCopy, keepCopy, KEPT_EVENT } from 'lib/manual_copies';

export default class extends Controller {
  static targets = ['button', 'progress', 'message', 'bar', 'fill', 'done'];
  static values = { manual: Object };

  connect() {
    if (!canKeepCopies()) return;

    this.refresh = this.refresh.bind(this);
    window.addEventListener(KEPT_EVENT, this.refresh);
    this.refresh();
  }

  disconnect() {
    window.removeEventListener(KEPT_EVENT, this.refresh);
  }

  async refresh() {
    if (this.saving) return;
    const copy = await findCopy(this.manualValue).catch(() => undefined);
    this.element.hidden = false;
    this.doneTarget.hidden = !copy;
    this.buttonTarget.hidden = Boolean(copy);
    if (copy) this.progressTarget.hidden = true;
  }

  async save() {
    this.saving = true;
    this.buttonTarget.hidden = true;
    this.progressTarget.hidden = false;
    this.barTarget.hidden = false;
    this.show(0);
    try {
      const pdf = await downloadManual(this.manualValue, (share) => this.show(share));
      await keepCopy(this.manualValue, pdf);
      this.saving = false;
      await this.refresh();
    } catch (error) {
      console.warn('No se pudo guardar el manual', error);
      this.saving = false;
      this.barTarget.hidden = true;
      this.buttonTarget.hidden = false;
      this.messageTarget.textContent = error?.name === 'QuotaExceededError'
        ? 'No hay espacio en este dispositivo para guardarlo.'
        : 'No se pudo guardar. Revisa la señal e inténtalo de nuevo.';
    }
  }

  show(share) {
    const percent = Math.round(share * 100);
    this.messageTarget.textContent = `Guardando… ${percent} %`;
    this.fillTarget.style.width = `${percent}%`;
  }
}
