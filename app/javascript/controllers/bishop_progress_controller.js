import { Controller } from '@hotwired/stimulus';

// El avance del barrio en el formulario del obispo, al día aunque lo usen varias personas a la vez: cada 20 s (y al
// volver a la pestaña) pide /formulario/:token/avance con la versión que tiene. Si nada cambió, el servidor responde
// 204 sin más; si cambió, manda la sección nueva y se reemplaza, con «Ver la lista» abierto o cerrado como estaba.
// Sin red, o con la pestaña oculta, no pide nada. Avisa con bishop-progress:updated para que el formulario revise
// si el joven elegido lo acaba de mandar otra persona.
const EVERY_MS = 20000;

export default class extends Controller {
  static targets = ['section'];
  static values = { url: String };

  connect() {
    this.timer = setInterval(() => this.refresh(), EVERY_MS);
    this.onVisible = () => { if (document.visibilityState === 'visible') this.refresh(); };
    document.addEventListener('visibilitychange', this.onVisible);
  }

  disconnect() {
    clearInterval(this.timer);
    document.removeEventListener('visibilitychange', this.onVisible);
  }

  async refresh() {
    if (document.visibilityState !== 'visible' || !navigator.onLine || this.loading || !this.hasSectionTarget) return;

    this.loading = true;
    try {
      const url = new URL(this.urlValue, window.location.href);
      url.searchParams.set('v', this.sectionTarget.dataset.version || '');
      const response = await fetch(url, { headers: { Accept: 'text/html' } });
      if (response.status !== 200) return;

      const html = await response.text();
      const template = document.createElement('template');
      template.innerHTML = html.trim();
      const fresh = template.content.querySelector('[data-bishop-progress]');
      if (!fresh) return;

      const wasOpen = this.sectionTarget.querySelector('[data-progress-details]')?.open;
      fresh.querySelector('[data-progress-details]')?.toggleAttribute('open', !!wasOpen);
      this.sectionTarget.replaceWith(fresh);
      window.dispatchEvent(new CustomEvent('bishop-progress:updated'));
    } catch {
      // Sin red: queda lo que había y se intenta en la próxima vuelta.
    } finally {
      this.loading = false;
    }
  }
}
