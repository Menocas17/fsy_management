import { Controller } from '@hotwired/stimulus';
import { runningInstalled } from 'lib/installed_app';

export default class extends Controller {
  static values = { url: String, pending: Boolean };

  async connect() {
    if (!this.pendingValue || !runningInstalled()) return;

    this.pendingValue = false;
    const token = document.querySelector('meta[name="csrf-token"]')?.content;
    const response = await fetch(`${this.urlValue}?installed=1`, { method: 'PATCH', headers: { 'X-CSRF-Token': token, Accept: 'application/json' } });
    if (response.ok && this.element.isConnected) window.Turbo.visit(location.href, { action: 'replace' });
  }
}
