import { Controller } from '@hotwired/stimulus';

const STATE = 'agendaActivity';

export default class extends Controller {
  static targets = ['activity', 'dialog', 'title', 'body', 'placeholder'];

  connect() {
    if (document.documentElement.hasAttribute('data-turbo-preview')) return;

    this.beforeCache = () => {
      this.leaving = true;
      this.dialogTarget.close();
      this.bodyTarget.replaceChildren();
    };
    document.addEventListener('turbo:before-cache', this.beforeCache);
    this.reopen();
  }

  disconnect() {
    document.removeEventListener('turbo:before-cache', this.beforeCache);
  }

  open({ currentTarget }) {
    this.show(currentTarget);
  }

  show(row) {
    if (this.dialogTarget.open) return;

    const { title, frame: id, src, activityId } = row.dataset;
    const frame = document.createElement('turbo-frame');
    frame.id = id;
    // Sin _top, Editar buscaría este marco en la otra página y mostraría «Content missing».
    frame.setAttribute('target', '_top');
    frame.append(this.placeholderTarget.content.cloneNode(true));
    frame.setAttribute('src', src);
    this.titleTarget.textContent = title;
    this.bodyTarget.replaceChildren(frame);
    this.bodyTarget.scrollTop = 0;
    this.dialogTarget.showModal();
    this.remember(activityId);
  }

  // Al volver del manual o de un aviso: la actividad que estaba abierta, o la del enlace.
  reopen() {
    const saved = history.state?.[STATE];
    const id = saved ?? new URLSearchParams(location.search).get('activity_id');
    const row = id && this.activityTargets.find((each) => each.dataset.activityId === id);
    if (!row || row.offsetParent === null) return;

    row.scrollIntoView({ block: 'center' });
    this.show(row);
  }

  close() {
    this.dialogTarget.close();
  }

  closed() {
    if (!this.leaving) this.remember('');
  }

  clickOutside(event) {
    if (event.target === this.dialogTarget) this.close();
  }

  // En el estado y no en la dirección: sin conexión, la copia de la agenda se busca por su dirección exacta.
  remember(id) {
    history.replaceState({ ...history.state, [STATE]: id }, '');
  }
}
