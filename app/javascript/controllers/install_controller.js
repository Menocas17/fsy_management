import { Controller } from '@hotwired/stimulus';
import { runningInstalled } from 'lib/installed_app';

const SNOOZE_KEY = 'fsy:install-snooze';
const SHOWN_KEY = 'fsy:install-shown';
const PHONE = '(max-width: 47.99rem)';
const DAY = 24 * 60 * 60 * 1000;
const ANDROID_WAIT = 2500;

let sheetHtml = null;

const storage = (store, action, key, value) => {
  try {
    return action === 'get' ? store.getItem(key) : store.setItem(key, value);
  } catch (e) {
    return null;
  }
};

export default class extends Controller {
  static targets = ['sheet', 'track', 'dot', 'next', 'secondary', 'external', 'copyLabel', 'video'];
  static values = { url: String, demo: Boolean, owner: String };

  connect() {
    this.onOpenRequest = (event) => {
      if (!event.target.closest('[data-install-open]')) return;
      event.preventDefault();
      this.open(this.platform || (this.demoValue ? 'ios' : 'android'));
    };
    this.onInstallable = () => this.waiting && this.open('android');
    document.addEventListener('click', this.onOpenRequest);
    document.addEventListener('fsy:installable', this.onInstallable);

    this.platform = this.detect();
    if (this.demoValue && !this.platform) this.setPlatform('ios');
    if (this.shouldAutoOpen) this.autoOpen();
    document.dispatchEvent(new CustomEvent('install:ready'));
  }

  disconnect() {
    document.removeEventListener('click', this.onOpenRequest);
    document.removeEventListener('fsy:installable', this.onInstallable);
    clearTimeout(this.timer);
    clearTimeout(this.glideTimer);
    delete document.documentElement.dataset.installPrompt;
  }

  get standalone() {
    return runningInstalled();
  }

  get shownKey() {
    return this.demoValue ? `${SHOWN_KEY}:demo:${this.ownerValue}` : SHOWN_KEY;
  }

  get shouldAutoOpen() {
    if (this.demoValue) return window.matchMedia(PHONE).matches && !storage(sessionStorage, 'get', this.shownKey);
    if (!this.platform || this.standalone) return false;
    if (storage(sessionStorage, 'get', SHOWN_KEY)) return false;

    const snoozedUntil = Number(storage(localStorage, 'get', SNOOZE_KEY) || 0);
    return Date.now() > snoozedUntil;
  }

  autoOpen() {
    document.documentElement.dataset.installPrompt = 'pending';
    if (this.platform !== 'android' || this.demoValue) return this.open(this.platform);

    if (window.fsyInstallPrompt) return this.open('android');
    if (/Firefox/i.test(navigator.userAgent)) return this.open('android-manual');

    this.registerWorker();
    this.waiting = true;
    this.timer = setTimeout(() => {
      this.waiting = false;
      this.settle();
    }, ANDROID_WAIT);
  }

  detect() {
    const ua = navigator.userAgent;
    const ios = /iPhone|iPad|iPod/.test(ua) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
    const android = /Android/.test(ua);
    if (!ios && !android) return null;

    this.os = ios ? 'ios' : 'android';
    if (/FBAN|FBAV|FB_IAB|FBIOS|Instagram|Messenger|Line\/|MicroMessenger|TikTok|musical_ly|Snapchat|LinkedInApp/.test(ua)) return 'inapp';
    if (!ios) return 'android';

    const safari = !/CriOS|FxiOS|EdgiOS|OPiOS/.test(ua);
    const version = Number((ua.match(/Version\/(\d+)/) || [])[1] || 0);
    this.variant = !safari ? 'other' : version >= 26 ? 'safari26' : 'safari';
    return 'ios';
  }

  setPlatform(platform) {
    this.platform = platform;
    this.os = platform;
    this.variant = platform === 'ios' ? 'safari26' : undefined;
  }

  preview({ params: { platform } }) {
    this.setPlatform(platform);
    this.open(platform);
  }

  registerWorker() {
    navigator.serviceWorker?.register('/service-worker', { scope: '/' }).catch(() => {});
  }

  async open(platform) {
    clearTimeout(this.timer);
    this.waiting = false;
    if (!(await this.loadSheet())) return this.settle();

    let panel = platform;
    if (panel === 'android' && !window.fsyInstallPrompt && !this.demoValue) panel = 'android-manual';

    storage(sessionStorage, 'set', this.shownKey, '1');
    const switcher = this.sheetTarget.querySelector('[data-install-demo]');
    switcher.hidden = !this.demoValue || panel === 'installed';
    switcher.querySelectorAll('button').forEach((button) => {
      button.setAttribute('aria-pressed', String(button.dataset.installPlatformParam === this.os));
    });
    this.showPanel(panel);
    this.sheetTarget.querySelectorAll('[data-only]').forEach((element) => {
      const only = element.dataset.only.split(' ');
      element.hidden = !only.includes(this.variant) && !only.includes(this.os);
    });
    if (panel === 'ios') this.goTo(0, { instant: true });
    if (panel === 'inapp') this.externalTarget.href = this.externalUrl;

    document.documentElement.dataset.installPrompt = 'open';
    if (!this.sheetTarget.open) this.sheetTarget.showModal();
  }

  async loadSheet() {
    if (this.hasSheetTarget) return true;

    try {
      sheetHtml ||= fetch(this.urlValue, { headers: { Accept: 'text/html' } }).then((response) => {
        if (!response.ok) throw new Error(`HTTP ${response.status}`);
        return response.text();
      });
      const html = await sheetHtml;
      if (!this.hasSheetTarget) this.element.insertAdjacentHTML('beforeend', html);
    } catch (e) {
      sheetHtml = null;
      return false;
    }
    return this.hasSheetTarget;
  }

  async install() {
    const prompt = window.fsyInstallPrompt;
    if (this.demoValue) return this.open('installed');
    if (!prompt) return this.open('android-manual');

    window.fsyInstallPrompt = null;
    prompt.prompt();
    const { outcome } = await prompt.userChoice;
    if (outcome !== 'accepted') return this.later();

    this.skipTutorialHere();
    this.open('installed');
  }

  watch({ params: { platform } }) {
    this.videoFrom = this.sheetTarget.querySelector('[data-install-panel]:not([hidden])').dataset.installPanel;
    this.showPanel('video');
    this.videoTargets.forEach((video) => (video.hidden = video.dataset.platform !== platform));
    this.videoTargets.find((video) => !video.hidden)?.play().catch(() => {});
  }

  leaveVideo() {
    this.pauseVideos();
    this.showPanel(this.videoFrom);
  }

  pauseVideos() {
    this.videoTargets.forEach((video) => video.pause());
  }

  showPanel(panel) {
    this.sheetTarget.querySelectorAll('[data-install-panel]').forEach((section) => {
      section.hidden = section.dataset.installPanel !== panel;
    });
  }

  later() {
    if (this.demoValue) return this.close();
    storage(localStorage, 'set', SNOOZE_KEY, String(Date.now() + DAY));
    this.close();
  }

  installed() {
    if (this.demoValue) return this.close();
    storage(localStorage, 'set', SNOOZE_KEY, String(Date.now() + 30 * DAY));
    this.skipTutorialHere();
    this.close();
  }

  done() {
    this.installed();
  }

  close() {
    this.pauseVideos();
    if (this.sheetTarget.open) this.sheetTarget.close();
    this.settle();
  }

  cancel(event) {
    event.preventDefault();
    this.later();
  }

  clickOutside(event) {
    if (event.target === event.currentTarget) this.later();
  }

  settle() {
    const state = document.documentElement.dataset.installPrompt;
    if (!state) return;

    delete document.documentElement.dataset.installPrompt;
    document.dispatchEvent(new CustomEvent('install:settled', { detail: { shown: state === 'open' } }));
  }

  skipTutorialHere() {
    storage(sessionStorage, 'set', 'fsy:tour:dismissed', '1');
  }

  next() {
    if (this.index >= this.slides.length - 1) return this.installed();
    this.goTo(this.index + 1);
  }

  goTo(index, { instant = false } = {}) {
    this.index = index;
    this.gliding = !instant;
    clearTimeout(this.glideTimer);
    this.glideTimer = setTimeout(() => (this.gliding = false), 600);
    this.trackTarget.scrollTo({ left: index * this.trackTarget.clientWidth, behavior: instant ? 'instant' : 'smooth' });
    this.paint();
  }

  track() {
    if (this.gliding) return;

    const index = Math.round(this.trackTarget.scrollLeft / Math.max(1, this.trackTarget.clientWidth));
    if (index === this.index) return;
    this.index = index;
    this.paint();
  }

  paint() {
    const last = this.slides.length - 1;
    this.dotTargets.forEach((dot, i) => dot.toggleAttribute('data-active', i === this.index));
    this.nextTarget.textContent = this.index === 0 ? 'Ver cómo' : this.index === last ? 'Listo, ya la agregué' : 'Siguiente';
    this.secondaryTarget.hidden = this.index !== 0;
  }

  get slides() {
    return this.trackTarget.querySelectorAll('[data-install-slide]');
  }

  get externalUrl() {
    const here = location.href;
    if (this.os === 'ios') return here.replace(/^https?:\/\//, 'x-safari-https://');

    const url = new URL(here);
    return `intent://${url.host}${url.pathname}${url.search}#Intent;scheme=https;package=com.android.chrome;S.browser_fallback_url=${encodeURIComponent(here)};end`;
  }

  async copy() {
    try {
      await navigator.clipboard.writeText(location.href);
      this.copyLabelTarget.textContent = 'Enlace copiado';
    } catch (e) {
      this.copyLabelTarget.textContent = location.href;
    }
  }
}
