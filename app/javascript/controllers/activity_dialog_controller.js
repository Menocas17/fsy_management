import { Controller } from '@hotwired/stimulus';

const FRAME = 'activity-form-frame';

export default class extends Controller {
  static targets = ['dialog', 'title', 'body', 'placeholder'];

  connect() {
    this.beforeCache = () => this.hasDialogTarget && this.dialogTarget.close();
    document.addEventListener('turbo:before-cache', this.beforeCache);
  }

  disconnect() {
    document.removeEventListener('turbo:before-cache', this.beforeCache);
  }

  open(event) {
    if (event.metaKey || event.ctrlKey || event.shiftKey || !window.matchMedia('(min-width: 80rem)').matches) return;

    event.preventDefault();
    const link = event.currentTarget;
    const frame = document.createElement('turbo-frame');
    frame.id = FRAME;
    frame.append(this.placeholderTarget.content.cloneNode(true));
    frame.setAttribute('src', link.href);
    this.titleTarget.textContent = link.dataset.dialogTitle;
    this.bodyTarget.replaceChildren(frame);
    this.changed = false;
    this.dialogTarget.showModal();
  }

  edited({ type, target }) {
    if (type !== 'click' || target.closest('[data-picked] button')) this.changed = true;
  }

  async dismiss(event) {
    if (event.target.closest('dialog') !== this.dialogTarget) return;

    event.preventDefault();
    const leave = !this.changed || (await Turbo.config.forms.confirm('¿Salir sin guardar?', this.dialogTarget));
    if (leave) this.dialogTarget.close();
  }

  closed(event) {
    if (event.target === this.dialogTarget) this.bodyTarget.replaceChildren();
  }

  saved({ detail }) {
    const location = detail.success && detail.fetchResponse?.header('Location');
    if (!location) return;

    const url = new URL(location, window.location.href);
    const view = new URLSearchParams(window.location.search).get('view');
    if (view) url.searchParams.set('view', view);
    Turbo.visit(url, { action: 'replace' });
  }
}
