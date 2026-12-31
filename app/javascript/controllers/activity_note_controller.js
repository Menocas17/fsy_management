import { Controller } from '@hotwired/stimulus';
import { readNote, sendNote, writeNote, SAVED_EVENT } from 'lib/activity_notes';

const PAUSE = 800;

export default class extends Controller {
  static targets = ['text', 'status'];
  static values = { url: String, owner: String, version: String, readers: String };

  connect() {
    this.saved = ({ detail }) => detail.url === this.urlValue && this.showSaved();
    window.addEventListener(SAVED_EVENT, this.saved);

    const local = readNote(this.ownerValue, this.urlValue);
    // La página guardada para leer sin conexión puede traer una versión anterior a la del teléfono.
    if (local && (local.pending || local.version > this.versionValue)) this.textTarget.value = local.text;
    if (local?.pending) this.send();
  }

  disconnect() {
    window.removeEventListener(SAVED_EVENT, this.saved);
    clearTimeout(this.timer);
    this.send();
  }

  typed() {
    const local = readNote(this.ownerValue, this.urlValue);
    const version = local && (local.pending || local.version > this.versionValue) ? local.version : this.versionValue;
    try {
      writeNote(this.ownerValue, this.urlValue, { text: this.textTarget.value, version, pending: true });
    } catch {
      this.statusTarget.textContent = 'No se pudo guardar en este teléfono';
      return;
    }
    this.statusTarget.textContent = 'Guardando…';
    clearTimeout(this.timer);
    this.timer = setTimeout(() => this.send(), PAUSE);
  }

  async send() {
    clearTimeout(this.timer);
    if (!readNote(this.ownerValue, this.urlValue)?.pending) return;

    const sent = await sendNote(this.ownerValue, this.urlValue);
    if (!sent) this.statusTarget.textContent = 'Guardado en este teléfono';
  }

  showSaved() {
    const note = readNote(this.ownerValue, this.urlValue);
    if (!note || note.pending) return;

    if (this.textTarget.value !== note.text) this.textTarget.value = note.text;
    this.statusTarget.textContent = `Guardado · ${this.readersValue}`;
  }
}
