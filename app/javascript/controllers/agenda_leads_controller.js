import { Controller } from '@hotwired/stimulus';

export default class extends Controller {
  static targets = ['badge'];
  static values = { mine: Array };

  badgeTargetConnected(badge) {
    badge.hidden = !this.mineValue.includes(badge.dataset.activity);
  }

  mineValueChanged() {
    this.badgeTargets.forEach((badge) => this.badgeTargetConnected(badge));
  }

  changed({ detail: { activity, mine } }) {
    const others = this.mineValue.filter((id) => id !== activity);
    this.mineValue = mine ? [...others, activity] : others;
  }
}
