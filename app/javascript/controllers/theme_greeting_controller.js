import { Controller } from '@hotwired/stimulus';

export default class extends Controller {
  connect() {
    try {
      if (!localStorage.getItem('fsy:personal-theme-light')) {
        localStorage.setItem('fsy:theme', 'light');
        localStorage.setItem('fsy:personal-theme-light', '1');
        document.documentElement.classList.remove('dark');
        document.querySelector('meta[name="color-scheme"]')?.setAttribute('content', 'light');
      }
    } catch (e) {
    }
    if (!this.element.open) this.element.showModal();
  }
}
