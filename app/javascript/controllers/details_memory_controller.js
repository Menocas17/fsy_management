import { Controller } from '@hotwired/stimulus';

// Los <details> que se reemplazan por Turbo Streams (el avance de la capacitación en Registro) se volverían a
// cerrar con cada escaneo: este controlador recuerda en la pestaña cuáles dejó abiertos la persona.
export default class extends Controller {
  static values = { key: String };

  connect() {
    const open = this.read();
    this.element.querySelectorAll('details[data-memory]').forEach((details) => {
      details.open = open.includes(details.dataset.memory);
      details.addEventListener('toggle', () => this.save());
    });
  }

  read() {
    try {
      return JSON.parse(sessionStorage.getItem(this.keyValue) || '[]');
    } catch {
      return [];
    }
  }

  save() {
    const open = [...this.element.querySelectorAll('details[data-memory]')].filter((d) => d.open).map((d) => d.dataset.memory);
    try {
      sessionStorage.setItem(this.keyValue, JSON.stringify(open));
    } catch {
      // Sin almacenamiento (modo privado): simplemente se cierran al actualizarse.
    }
  }
}
