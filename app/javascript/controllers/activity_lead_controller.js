import { Controller } from '@hotwired/stimulus';
import { showToast } from 'lib/conteo_queue';

export default class extends Controller {
  static targets = ['radio', 'select'];
  static values = { url: String, activity: String };

  connect() {
    this.saved = this.initial;
    // Tocado antes de que cargara el JavaScript: sin esto se ve elegido y nunca se guarda.
    const chosen = this.hasSelectTarget ? this.selectTarget.value : this.radioTargets.find((radio) => radio.checked)?.value || '';
    if (chosen !== this.saved) this.save(chosen);
  }

  get initial() {
    if (this.hasSelectTarget) return [...this.selectTarget.options].find((option) => option.defaultSelected)?.value || '';
    return this.radioTargets.find((radio) => radio.defaultChecked)?.value || '';
  }

  pick() {
    this.save(this.selectTarget.value);
  }

  toggle({ target }) {
    this.save(target.value === this.saved ? '' : target.value);
  }

  async save(who) {
    const previous = this.saved;
    this.show(who);
    try {
      const response = await fetch(this.urlValue, {
        method: 'PUT', credentials: 'same-origin', redirect: 'error',
        headers: {
          Accept: 'application/json', 'Content-Type': 'application/json',
          'X-CSRF-Token': document.querySelector('meta[name=csrf-token]')?.content || '',
        },
        body: JSON.stringify({ who }),
      });
      if (!response.ok) throw new Error(response.status);
      const { mine } = await response.json();
      window.dispatchEvent(new CustomEvent('fsy:activity-lead', { detail: { activity: this.activityValue, mine } }));
    } catch {
      if (this.saved === who) this.show(previous);
      showToast(navigator.onLine ? 'No se pudo guardar. Recarga la página e inténtalo otra vez.' : 'Necesitas conexión para repartir las actividades.', 'alert');
    }
  }

  show(who) {
    this.saved = who;
    this.radioTargets.forEach((radio) => { radio.checked = radio.value === who; });
    if (this.hasSelectTarget) this.selectTarget.value = who;
  }
}
