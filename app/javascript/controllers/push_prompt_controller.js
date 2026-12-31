import { Controller } from '@hotwired/stimulus';
import { runningInstalled } from 'lib/installed_app';

const SNOOZE_KEY = 'fsy:push-prompt-snooze';
const PHONE = '(max-width: 47.99rem)';
const DAY = 24 * 60 * 60 * 1000;
const SNOOZE_DAYS = { ask: 1, blocked: 3 };
const CLOSE_MS = 1600;

export default class extends Controller {
  static targets = ['ask', 'permissionHint', 'blocked', 'result'];

  connect() {
    if (document.documentElement.hasAttribute('data-turbo-preview') || !this.possible) return;

    this.onTourEnd = () => this.open();
    this.onInstallSettled = ({ detail }) => (detail?.shown ? clearTimeout(this.timer) : this.open());
    this.onReturn = () => this.recheck();
    document.addEventListener('tour:finished', this.onTourEnd);
    document.addEventListener('install:settled', this.onInstallSettled);
    document.addEventListener('visibilitychange', this.onReturn);
    this.timer = setTimeout(() => this.open(), 900);
  }

  disconnect() {
    clearTimeout(this.timer);
    document.removeEventListener('tour:finished', this.onTourEnd);
    document.removeEventListener('install:settled', this.onInstallSettled);
    document.removeEventListener('visibilitychange', this.onReturn);
  }

  get possible() {
    if (!/iPhone|Android/.test(navigator.userAgent) || !window.matchMedia(PHONE).matches) return false;
    if (document.querySelector('main [data-controller~="push"]')) return false;

    return 'serviceWorker' in navigator && 'PushManager' in window && 'Notification' in window;
  }

  async missing() {
    if (Notification.permission === 'denied') return 'blocked';
    if (Notification.permission === 'default') return 'ask';

    try {
      const registration = await navigator.serviceWorker.getRegistration('/');
      return (await registration?.pushManager.getSubscription()) ? null : 'ask';
    } catch (e) {
      return null;
    }
  }

  get snoozedUntil() {
    try {
      return Number(localStorage.getItem(SNOOZE_KEY) || 0);
    } catch (e) {
      return 0;
    }
  }

  get busy() {
    return this.touring || document.documentElement.dataset.installPrompt || document.querySelector('dialog[open]');
  }

  get touring() {
    const tour = document.querySelector('[data-controller="tour"]');
    if (document.querySelector('.tour')) return true;
    if (tour?.dataset.tourAutostartValue !== 'true') return false;
    try {
      return sessionStorage.getItem('fsy:tour:dismissed') !== '1';
    } catch (e) {
      return false;
    }
  }

  async open() {
    if (Date.now() < this.snoozedUntil || this.busy) return;

    const missing = await this.missing();
    if (!missing || !this.element.isConnected || this.busy) return;

    this.show(missing);
    // El controlador push reenvía la suscripción al conectar: solo se conecta al mostrarlo, no en cada página.
    this.element.dataset.controller = 'push push-prompt';
    this.element.showModal();
  }

  show(panel) {
    this.panel = panel;
    this.askTarget.hidden = panel !== 'ask';
    this.blockedTarget.hidden = panel !== 'blocked';
    this.resultTarget.hidden = panel !== 'result';
    this.permissionHintTarget.hidden = Notification.permission !== 'default';
    this.blockedTarget.querySelectorAll('[data-only]').forEach((steps) => (steps.hidden = steps.dataset.only !== this.phone));
  }

  get phone() {
    if (/iPhone/.test(navigator.userAgent)) return 'ios';

    return runningInstalled() ? 'android-app' : 'android-browser';
  }

  async recheck() {
    if (document.hidden || !this.element.open || this.panel !== 'blocked') return;

    const missing = await this.missing();
    if (missing === 'ask') this.show('ask');
    if (!missing) this.element.close();
  }

  changed({ detail: { state } }) {
    if (!this.element.open || ['inactivo', 'pidiendo'].includes(state)) return;
    if (state === 'bloqueado') return this.show('blocked');

    this.show('result');
    this.resultTarget.dataset.result = state;
    if (state !== 'activo') return;

    this.timer = setTimeout(() => {
      this.element.close();
      if (document.querySelector('[data-step="push"][data-done="false"]')) window.Turbo.visit(location.href, { action: 'replace' });
    }, CLOSE_MS);
  }

  later() {
    const days = SNOOZE_DAYS[this.panel] || SNOOZE_DAYS.ask;
    try {
      localStorage.setItem(SNOOZE_KEY, String(Date.now() + days * DAY));
    } catch (e) {
    }
    this.element.close();
  }

  cancel(event) {
    event.preventDefault();
    this.later();
  }

  clickOutside(event) {
    if (event.target === event.currentTarget) this.later();
  }
}
