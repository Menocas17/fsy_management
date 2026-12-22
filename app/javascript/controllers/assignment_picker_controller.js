import { Controller } from '@hotwired/stimulus';

// Nueva asignación: «De la agenda» u «Otra tarea» (solo se envía la parte elegida, la otra va deshabilitada) y
// la agenda en un modal en lugar del select de todas las actividades. El select sigue siendo el campo del
// formulario: aquí solo se le pone el valor. Sin JavaScript se ve el select y las dos partes, como antes.
export default class extends Controller {
  static targets = ['toggle', 'modeButton', 'agendaPart', 'otherPart', 'otherHint', 'fallback', 'picker', 'select',
    'choose', 'chosen', 'summary', 'error', 'search', 'tabs', 'day', 'option', 'noMatches', 'heading'];
  static values = { mode: String, active: String, idle: String };

  connect() {
    this.toggleTarget.hidden = false;
    this.fallbackTarget.hidden = true;
    this.pickerTarget.hidden = false;
    this.otherHintTarget.hidden = true;
    // El selector ya dice qué parte es: los encabezados de cada una sobran.
    this.headingTargets.forEach((heading) => { heading.hidden = true; });
    this.otherPartTarget.classList.remove('mt-7', 'pt-6', 'border-t');
    this.markPast();
    this.apply();
  }

  switch(event) {
    this.modeValue = event.currentTarget.dataset.mode;
    this.apply();
  }

  apply() {
    const agenda = this.modeValue !== 'otra';
    this.agendaPartTarget.hidden = !agenda;
    this.otherPartTarget.hidden = agenda;
    this.disable(this.agendaPartTarget, !agenda);
    this.disable(this.otherPartTarget, agenda);
    this.modeButtonTargets.forEach((button) => {
      const active = button.dataset.mode === this.modeValue;
      button.setAttribute('aria-pressed', active);
      button.className = active ? this.activeValue : this.idleValue;
    });
    this.errorTarget.hidden = true;
  }

  disable(part, disabled) {
    part.querySelectorAll('input, select, textarea').forEach((field) => { field.disabled = disabled; });
  }

  pick(event) {
    const option = event.currentTarget.closest('li');
    this.selectTarget.value = event.currentTarget.dataset.activityId;
    this.summaryTarget.replaceChildren(option.querySelector('template').content.cloneNode(true));
    this.chooseTarget.classList.add('hidden');
    this.chosenTarget.classList.remove('hidden');
    this.errorTarget.hidden = true;
    event.currentTarget.closest('dialog').close();
  }

  clear() {
    this.selectTarget.value = '';
    this.summaryTarget.replaceChildren();
    this.chosenTarget.classList.add('hidden');
    this.chooseTarget.classList.remove('hidden');
  }

  submit(event) {
    if (this.modeValue === 'otra' || this.selectTarget.value) return;

    event.preventDefault();
    this.errorTarget.hidden = false;
  }

  showDay(event) {
    this.searchTarget.value = '';
    this.select(event.currentTarget.dataset.day);
  }

  select(day) {
    this.tabsTarget.querySelectorAll('[role=tab]').forEach((tab) => tab.setAttribute('aria-selected', tab.dataset.day === day));
    this.dayTargets.forEach((section) => { section.hidden = section.dataset.day !== day; });
    this.optionTargets.forEach((option) => { option.hidden = false; });
    this.noMatchesTarget.hidden = true;
    delete this.tabsTarget.dataset.searching;
  }

  // Al buscar se ven las coincidencias de todos los días, cada una bajo su día; vacío, vuelve al día elegido.
  filter() {
    const query = this.normalize(this.searchTarget.value.trim());
    if (!query) return this.select(this.tabsTarget.querySelector('[aria-selected=true]').dataset.day);

    this.tabsTarget.dataset.searching = '';
    let total = 0;
    this.dayTargets.forEach((section) => {
      let shown = 0;
      section.querySelectorAll('[data-assignment-picker-target=option]').forEach((option) => {
        option.hidden = !option.dataset.search.includes(query);
        if (!option.hidden) shown += 1;
      });
      section.hidden = shown === 0;
      total += shown;
    });
    this.noMatchesTarget.hidden = total > 0;
  }

  // Enter en el buscador no envía el formulario de la asignación.
  ignore(event) {
    event.preventDefault();
  }

  normalize(text) {
    return text.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  }

  markPast() {
    const now = Date.now();
    this.optionTargets.forEach((option) => {
      if (Date.parse(option.dataset.endsAt) < now) {
        option.classList.add('opacity-60');
        option.querySelector('[data-activity-title]')?.insertAdjacentHTML('beforeend',
          ' <span class="ml-1 align-[2px] text-meta font-bold uppercase tracking-[.06em] text-ink-500">Ya pasó</span>');
      }
    });
  }
}
