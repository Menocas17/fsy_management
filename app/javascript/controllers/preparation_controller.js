import { Controller } from '@hotwired/stimulus';
import { markTask, readCheck, CHECK_EVENT } from 'lib/task_checks';

export default class extends Controller {
  static targets = ['box', 'count'];
  static values = { owner: String };

  connect() {
    this.marked = ({ detail }) => {
      this.boxTargets.filter((box) => box.dataset.url === detail.url).forEach((box) => { box.checked = detail.done; });
      this.count();
    };
    window.addEventListener(CHECK_EVENT, this.marked);
  }

  disconnect() {
    window.removeEventListener(CHECK_EVENT, this.marked);
  }

  // La página guardada para leer sin conexión puede traer marcas anteriores a las del teléfono.
  boxTargetConnected(box) {
    const local = readCheck(this.ownerValue, box.dataset.url);
    if (local && (local.pending || local.version > box.dataset.version)) box.checked = local.done;
    // Tocada antes de que cargara el JavaScript: sin esto se ve marcada y nunca se envía.
    else if (box.checked !== box.defaultChecked) markTask(this.ownerValue, box.dataset.url, box.checked);
    this.count();
  }

  countTargetConnected() {
    this.count();
  }

  mark({ target }) {
    markTask(this.ownerValue, target.dataset.url, target.checked);
  }

  count() {
    if (!this.hasCountTarget) return;

    const total = this.boxTargets.length;
    const done = this.boxTargets.filter((box) => box.checked).length;
    this.countTarget.textContent = done === total ? 'Todo listo' : `${total - done === 1 ? 'Falta' : 'Faltan'} ${total - done} de ${total}`;
  }
}
