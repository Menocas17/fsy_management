import { Controller } from '@hotwired/stimulus';

// La zona para subir un archivo (carga masiva): el input invisible la cubre entera, así tocarla abre el
// selector y soltar un archivo encima lo entrega al input sin código. Aquí solo se pinta el estado: resaltada
// mientras se arrastra y, ya elegido, el nombre y el tamaño del archivo en lugar de «Arrastra el archivo…».
export default class extends Controller {
  static targets = ['zone', 'input', 'name', 'hint', 'submit'];

  enter() {
    this.zoneTarget.dataset.dragging = '';
  }

  leave() {
    delete this.zoneTarget.dataset.dragging;
  }

  chosen() {
    const file = this.inputTarget.files[0];
    this.leave();
    if (!file) {
      delete this.zoneTarget.dataset.chosen;
      return;
    }

    this.zoneTarget.dataset.chosen = '';
    this.nameTarget.textContent = file.name;
    this.hintTarget.textContent = `${this.size(file.size)} · elige otro para cambiarlo`;
    this.submitTarget.focus({ preventScroll: true });
  }

  size(bytes) {
    return bytes < 1024 * 1024 ? `${Math.max(1, Math.round(bytes / 1024))} KB` : `${(bytes / 1024 / 1024).toFixed(1)} MB`;
  }
}
