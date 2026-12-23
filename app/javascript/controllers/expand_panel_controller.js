import { Controller } from '@hotwired/stimulus';

export default class extends Controller {
  connect() {
    this.onFullscreenChange = () => {
      if (!document.fullscreenElement && this.expanded) this.close();
    };
    document.addEventListener('fullscreenchange', this.onFullscreenChange);
  }

  disconnect() {
    document.removeEventListener('fullscreenchange', this.onFullscreenChange);
    document.documentElement.classList.remove('overflow-hidden');
  }

  get expanded() {
    return this.element.hasAttribute('data-expanded');
  }

  toggle() {
    this.expanded ? this.close() : this.open();
  }

  open() {
    this.element.setAttribute('data-expanded', '');
    document.documentElement.classList.add('overflow-hidden');
    if (this.element.requestFullscreen && !document.fullscreenElement) {
      this.element.requestFullscreen().catch(() => {});
    }
  }

  close() {
    if (!this.expanded) return;

    this.element.removeAttribute('data-expanded');
    document.documentElement.classList.remove('overflow-hidden');
    if (document.fullscreenElement === this.element) document.exitFullscreen().catch(() => {});
  }
}
