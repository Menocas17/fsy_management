import { Controller } from '@hotwired/stimulus';

export default class extends Controller {
  static targets = ['branch', 'toggleAllButton', 'toggleAllLabel'];

  toggleBranch(event) {
    const branch = this.branchTargets.find((element) => element.id === event.currentTarget.dataset.branch);
    if (branch) this.setBranch(branch, branch.hidden);
    this.syncToggleAll();
  }

  toggleAll() {
    const expand = this.branchTargets.some((branch) => branch.hidden);
    this.branchTargets.forEach((branch) => this.setBranch(branch, expand));
    this.syncToggleAll();
  }

  setBranch(branch, expanded) {
    branch.hidden = !expanded;
    const button = this.element.querySelector(`[data-branch="${branch.id}"]`);
    if (!button) return;

    button.setAttribute('aria-expanded', String(expanded));
    button.querySelector('svg')?.classList.toggle('rotate-180', expanded);
  }

  syncToggleAll() {
    const allOpen = this.branchTargets.every((branch) => !branch.hidden);
    if (this.hasToggleAllLabelTarget) {
      this.toggleAllLabelTarget.textContent = allOpen ? 'Ocultar compañías' : 'Mostrar compañías';
    }
    if (this.hasToggleAllButtonTarget) this.toggleAllButtonTarget.setAttribute('aria-pressed', String(allOpen));
  }
}
