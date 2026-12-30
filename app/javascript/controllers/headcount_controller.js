import { Controller } from '@hotwired/stimulus';
import { queueList, queuedFor } from 'lib/conteo_queue';

export default class extends Controller {
  static targets = ['joven', 'send', 'queued', 'absent'];
  static values = { owner: String, label: String };

  connect() {
    this.blocked = this.sendTarget.disabled;
    const queued = this.ownerValue && queuedFor(this.url);
    if (queued) {
      const missing = queued.entries.filter(([name]) => name === 'missing[]').map(([, id]) => id);
      this.jovenTargets.forEach((box) => { box.checked = missing.includes(box.value); });
      this.queuedTarget.hidden = false;
    }
    this.count();
  }

  count() {
    const missing = this.jovenTargets.filter((box) => box.checked).length;
    this.sendTarget.disabled = this.blocked || missing === 0;
    this.sendTarget.textContent = missing === 0 ? 'Avisar quién falta' : `Avisar que ${missing === 1 ? 'falta 1' : `faltan ${missing}`}`;
  }

  submit(event) {
    this.entries = [...new FormData(this.element, event.submitter)];
    if (navigator.onLine || !this.ownerValue) return;

    event.preventDefault();
    this.enqueue();
  }

  submitEnd({ detail: { success, fetchResponse } }) {
    if (!success && !fetchResponse && this.ownerValue) this.enqueue();
  }

  enqueue() {
    queueList({ url: this.url, owner: this.ownerValue, label: this.labelValue, entries: this.entries });
    this.queuedTarget.hidden = false;
    this.absentTarget.open = false;
    window.dispatchEvent(new CustomEvent('fsy:conteo-queued'));
  }

  get url() {
    return new URL(this.element.action, location.origin).href;
  }
}
