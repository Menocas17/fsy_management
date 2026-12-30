import { Controller } from '@hotwired/stimulus';

export default class extends Controller {
  static targets = ['fallback', 'select', 'trigger', 'name', 'note', 'parts', 'chip', 'part', 'row', 'dialog', 'panel', 'search', 'list', 'noMatches'];
  static values = { enabled: Boolean };

  connect() {
    if (!this.enabledValue) return;

    this.fallbackTarget.hidden = true;
    this.triggerTarget.hidden = false;
    this.labelTrigger();
    this.render();
  }

  labelTrigger() {
    const label = document.querySelector(`label[for="${CSS.escape(this.selectTarget.id)}"]`);
    if (!label) return;

    label.id ||= `${this.triggerTarget.id}-etiqueta`;
    label.htmlFor = this.triggerTarget.id;
    this.triggerTarget.setAttribute('aria-labelledby', `${label.id} ${this.nameTarget.parentElement.id} ${this.partsTarget.id}`);
  }

  render() {
    const option = this.selectTarget.selectedOptions[0];
    const chosen = !!option?.value;
    this.triggerTarget.toggleAttribute('data-chosen', chosen);
    this.nameTarget.textContent = chosen ? this.nameOf(option) : 'Elegir joven';
    const parts = this.partsOf(option);
    this.partsTarget.replaceChildren(...parts);
    this.noteTarget.textContent = chosen ? (parts.length ? '' : this.noteOf(option)) : 'Busca por su nombre en la lista';
  }

  open() {
    this.build();
    this.searchTarget.value = '';
    this.filter();
    this.panelTarget.style.minHeight = '';
    this.dialogTarget.showModal();
    this.panelTarget.style.minHeight = `${this.panelTarget.offsetHeight}px`;
    this.listTarget.querySelector('[aria-current=true]')?.scrollIntoView({ block: 'center' });
    if (window.matchMedia('(pointer: fine)').matches) this.searchTarget.focus();
  }

  build() {
    const groups = [...this.selectTarget.querySelectorAll('optgroup')];
    const sections = groups.length ? groups.map((group) => [group.label, group]) : [['', this.selectTarget]];
    this.listTarget.replaceChildren(...sections.map(([title, source]) => this.section(title, source)));
  }

  section(title, source) {
    const section = document.createElement('section');
    const options = [...source.querySelectorAll('option')].filter((option) => option.value);
    if (title) {
      const heading = document.createElement('h3');
      heading.className = 'mb-2 text-meta font-bold tracking-[.08em] uppercase text-ink-500';
      heading.dataset.title = title;
      section.append(heading);
    }
    const list = document.createElement('ul');
    list.className = 'flex flex-col gap-2';
    list.append(...options.map((option) => this.rowFor(option)));
    section.append(list);
    return section;
  }

  rowFor(option) {
    const row = this.rowTarget.content.firstElementChild.cloneNode(true);
    const button = row.querySelector('button');
    row.dataset.search = this.normalize(this.nameOf(option));
    button.value = option.value;
    button.setAttribute('aria-current', option.selected);
    row.querySelector('[data-name]').textContent = this.nameOf(option);
    const parts = this.partsOf(option);
    row.querySelector('[data-parts]').append(...parts);
    if (parts.length) return row;

    row.querySelector('[data-note]').textContent = option.dataset.note || '';
    const chip = this.chipTargets.find((template) => template.dataset.status === option.dataset.status);
    if (chip) row.querySelector('[data-chip]').append(chip.content.cloneNode(true));
    return row;
  }

  partsOf(option) {
    return JSON.parse(option?.dataset.parts || '[]').flatMap(({ label, state }) => {
      const template = this.partTargets.find((part) => part.dataset.state === state);
      if (!template) return [];

      const chip = document.createElement('span');
      chip.append(template.content.cloneNode(true));
      chip.querySelector('[data-part-label]').textContent = label;
      return [chip];
    });
  }

  pick(event) {
    this.choose(event.currentTarget.value);
    this.dialogTarget.close();
  }

  absent() {
    this.choose('');
    this.dialogTarget.close();
    this.dispatch('absent');
  }

  choose(value) {
    this.selectTarget.value = value;
    this.selectTarget.dispatchEvent(new Event('change', { bubbles: true }));
  }

  filter() {
    const words = this.normalize(this.searchTarget.value).split(/\s+/).filter(Boolean);
    let total = 0;
    this.listTarget.querySelectorAll('section').forEach((section) => {
      let shown = 0;
      section.querySelectorAll('li').forEach((row) => {
        row.hidden = !words.every((word) => row.dataset.search.includes(word));
        if (!row.hidden) shown += 1;
      });
      section.hidden = shown === 0;
      const heading = section.querySelector('h3');
      if (heading) heading.textContent = `${heading.dataset.title} (${shown})`;
      total += shown;
    });
    this.noMatchesTarget.hidden = total > 0;
  }

  ignore(event) {
    event.preventDefault();
  }

  nameOf(option) {
    return option.textContent.trim().split(' · ')[0];
  }

  noteOf(option) {
    const chip = this.chipTargets.find((template) => template.dataset.status === option.dataset.status);
    return [chip?.content.textContent.trim(), option.dataset.note].filter(Boolean).join(' · ');
  }

  normalize(text) {
    return text.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  }
}
