import { Controller } from '@hotwired/stimulus';

const MAX_RESULTS = 8;
const normalize = (text) =>
  text
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase();

export default class extends Controller {
  static targets = ['query', 'option', 'results', 'field', 'picked', 'name', 'detail', 'status', 'search'];

  filter() {
    const term = normalize(this.queryTarget.value.trim());
    let shown = 0;
    this.optionTargets.forEach((option) => {
      const matches = term.length > 0 && normalize(option.dataset.search).includes(term) && shown < MAX_RESULTS;
      option.hidden = !matches;
      if (matches) shown += 1;
    });
    this.resultsTarget.hidden = shown === 0;
    this.statusTarget.textContent = term.length > 0 && shown === 0 ? 'Nadie coincide con esa búsqueda.' : '';
  }

  keydown(event) {
    if (event.key !== 'Enter') return;

    event.preventDefault();
    this.optionTargets.find((option) => !option.hidden)?.querySelector('button')?.click();
  }

  pick(event) {
    const { id, name, detail } = event.currentTarget.dataset;
    this.fieldTarget.value = id;
    this.nameTarget.textContent = name;
    this.detailTarget.textContent = detail;
    this.pickedTarget.hidden = false;
    this.searchTarget.hidden = true;
    this.queryTarget.value = '';
    this.filter();
  }

  clear() {
    this.fieldTarget.value = '';
    this.pickedTarget.hidden = true;
    this.searchTarget.hidden = false;
    this.queryTarget.focus();
  }
}
