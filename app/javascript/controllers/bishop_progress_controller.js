import { Controller } from '@hotwired/stimulus';

// El avance del barrio en el formulario del obispo, al día aunque lo usen varias personas a la vez. Pide
// /formulario/:token/avance con la versión que tiene: si nada cambió, el servidor responde 204 sin más; si cambió,
// manda la sección nueva y se reemplaza, con «Ver la lista» abierto o cerrado como estaba.
//
// Pregunta más seguido cuando importa (adaptativo, para no cargar al servidor con pantallas olvidadas):
// - al elegir un joven (bishop-form:joven-changed) y al volver a la pestaña: al momento;
// - mientras alguien usa la página (tocó, escribió o eligió algo en el último minuto): cada 10 s;
// - si nadie la toca: cada 45 s. Con la pestaña oculta o sin red, nada.
// Avisa con bishop-progress:updated para que el formulario revise si el elegido lo acaba de mandar otra persona.
const ACTIVE_MS = 10000;
const IDLE_MS = 45000;
const ACTIVE_FOR_MS = 60000;
const ACTIVITY = ['pointerdown', 'keydown', 'input', 'change', 'scroll'];

export default class extends Controller {
  static targets = ['section'];
  static values = { url: String };

  connect() {
    this.lastActivity = Date.now();
    this.onActivity = () => {
      const wasIdle = !this.active;
      this.lastActivity = Date.now();
      // Volvió a usarla tras un rato quieta: la próxima vuelta sería en hasta 45 s; se adelanta.
      if (wasIdle) this.schedule();
    };
    this.onVisible = () => { if (document.visibilityState === 'visible') this.refresh(); };
    this.onJovenChanged = () => this.refresh();

    ACTIVITY.forEach((type) => document.addEventListener(type, this.onActivity, { passive: true, capture: true }));
    document.addEventListener('visibilitychange', this.onVisible);
    window.addEventListener('bishop-form:joven-changed', this.onJovenChanged);
    this.schedule();
  }

  disconnect() {
    clearTimeout(this.timer);
    ACTIVITY.forEach((type) => document.removeEventListener(type, this.onActivity, { capture: true }));
    document.removeEventListener('visibilitychange', this.onVisible);
    window.removeEventListener('bishop-form:joven-changed', this.onJovenChanged);
  }

  get active() {
    return Date.now() - this.lastActivity < ACTIVE_FOR_MS;
  }

  schedule() {
    clearTimeout(this.timer);
    this.timer = setTimeout(() => this.refresh(), this.active ? ACTIVE_MS : IDLE_MS);
  }

  async refresh() {
    this.schedule();
    if (document.visibilityState !== 'visible' || !navigator.onLine || this.loading || !this.hasSectionTarget) return;

    this.loading = true;
    try {
      const url = new URL(this.urlValue, window.location.href);
      url.searchParams.set('v', this.sectionTarget.dataset.version || '');
      const response = await fetch(url, { headers: { Accept: 'text/html' } });
      if (response.status !== 200) return;

      const template = document.createElement('template');
      template.innerHTML = (await response.text()).trim();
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
