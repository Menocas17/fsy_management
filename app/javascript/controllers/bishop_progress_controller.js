import { Controller } from '@hotwired/stimulus';

// Polling y no Action Cable: su conexión solo acepta usuarios con sesión y el obispo no la tiene.
const ACTIVE_MS = 10000;
const IDLE_MS = 45000;
const ACTIVE_FOR_MS = 60000;
const ACTIVITY = ['pointerdown', 'keydown', 'input', 'change', 'scroll'];

export default class extends Controller {
  static targets = ['section', 'error'];
  static values = { url: String };

  connect() {
    this.lastActivity = Date.now();
    this.answers = 0;
    this.onActivity = () => {
      const wasIdle = !this.active;
      this.lastActivity = Date.now();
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
    const { answers } = this;
    try {
      const url = new URL(this.urlValue, window.location.href);
      url.searchParams.set('v', this.sectionTarget.dataset.version || '');
      const response = await fetch(url, { headers: { Accept: 'text/html' } });
      if (response.status !== 200) return;

      const html = await response.text();
      if (answers === this.answers) this.replace(html);
    } catch {
    } finally {
      this.loading = false;
    }
  }

  async answer(event) {
    event.preventDefault();
    if (this.answering) return;

    const form = event.target;
    const button = event.submitter;
    this.answering = true;
    this.answers += 1;
    this.errorTarget.classList.add('hidden');
    button.setAttribute('aria-busy', 'true');
    try {
      const response = await fetch(form.action, {
        method: 'POST',
        body: new FormData(form, button),
        headers: { Accept: 'text/html', 'X-Requested-With': 'XMLHttpRequest' },
      });
      if (!response.ok) throw new Error(response.status);

      this.replace(await response.text());
      this.sectionTarget.querySelector(`[data-joven-id="${CSS.escape(form.elements.joven.value)}"] button[value="${button.value}"]`)
        ?.focus({ preventScroll: true });
    } catch {
      button.removeAttribute('aria-busy');
      this.errorTarget.classList.remove('hidden');
      this.errorTarget.scrollIntoView({ block: 'nearest' });
    } finally {
      this.answering = false;
    }
  }

  replace(html) {
    const template = document.createElement('template');
    template.innerHTML = html.trim();
    const fresh = template.content.querySelector('[data-bishop-progress]');
    if (!fresh) return;

    const wasOpen = this.sectionTarget.querySelector('[data-progress-details]')?.open;
    fresh.querySelector('[data-progress-details]')?.toggleAttribute('open', !!wasOpen);
    this.sectionTarget.replaceWith(fresh);
    window.dispatchEvent(new CustomEvent('bishop-progress:updated'));
  }
}
