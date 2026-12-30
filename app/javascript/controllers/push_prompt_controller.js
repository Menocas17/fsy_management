import { Controller } from '@hotwired/stimulus';
import { runningInstalled } from 'lib/installed_app';

const SNOOZE_KEY = 'fsy:push-prompt-snooze';
const SNOOZE_MS = 3 * 24 * 60 * 60 * 1000;
const CLOSE_MS = 1600;

export default class extends Controller {
  static targets = ['ask', 'result'];

  connect() {
    if (document.documentElement.hasAttribute('data-turbo-preview') || !this.wanted) return;

    this.onTourEnd = () => this.open();
    document.addEventListener('tour:finished', this.onTourEnd);
    this.timer = setTimeout(() => this.open(), 900);
  }

  disconnect() {
    clearTimeout(this.timer);
    document.removeEventListener('tour:finished', this.onTourEnd);
  }

  get wanted() {
    if (!runningInstalled() || !('PushManager' in window) || !('Notification' in window)) return false;

    return Notification.permission === 'default' && Date.now() > this.snoozedUntil;
  }

  get snoozedUntil() {
    try {
      return Number(localStorage.getItem(SNOOZE_KEY) || 0);
    } catch (e) {
      return 0;
    }
  }

  get busy() {
    return this.touring || document.querySelector('dialog[open]');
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

  open() {
    if (!this.wanted || this.busy || this.element.open) return;

    // El controlador push reenvía la suscripción al conectar: solo se conecta al mostrarlo, no en cada página.
    this.element.dataset.controller = 'push push-prompt';
    this.element.showModal();
  }

  changed({ detail: { state } }) {
    if (!this.element.open || ['inactivo', 'pidiendo'].includes(state)) return;

    this.askTarget.hidden = true;
    this.resultTarget.hidden = false;
    this.resultTarget.dataset.result = state;
    if (state !== 'activo') return;

    this.timer = setTimeout(() => {
      this.element.close();
      if (document.querySelector('[data-step="push"][data-done="false"]')) window.Turbo.visit(location.href, { action: 'replace' });
    }, CLOSE_MS);
  }

  later() {
    try {
      localStorage.setItem(SNOOZE_KEY, String(Date.now() + SNOOZE_MS));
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
