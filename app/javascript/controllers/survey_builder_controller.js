import { Controller } from '@hotwired/stimulus';

// El constructor de encuestas (surveys/_form): agrega, ordena, duplica y quita preguntas, y al guardar las junta
// en survey[fields] como JSON. El servidor (Survey#fields=) limpia lo que llegue: aquí solo se arma.
const CHOICE_TYPES = ['single_choice', 'multiple_choice'];

export default class extends Controller {
  static targets = ['list', 'field', 'template', 'json', 'empty'];

  connect() {
    this.renumber();
  }

  add({ params: { type } }) {
    const field = this.templateTarget.content.firstElementChild.cloneNode(true);
    this.listTarget.append(field);
    this.role(field, 'type').value = type;
    this.toggleOptions(field);
    this.renumber();
    field.scrollIntoView({ behavior: 'smooth', block: 'center' });
    this.role(field, 'label').focus({ preventScroll: true });
  }

  remove(event) {
    const field = this.fieldOf(event);
    const label = this.role(field, 'label').value.trim();
    if (label && !window.confirm(`¿Quitar la pregunta «${label}»?`)) return;

    field.remove();
    this.renumber();
  }

  duplicate(event) {
    const field = this.fieldOf(event);
    const copy = field.cloneNode(true);
    // La copia es una pregunta nueva: sin id (el servidor le da uno) y con el tipo libre.
    copy.dataset.fieldId = '';
    this.role(copy, 'type').disabled = false;
    this.role(copy, 'type').value = this.role(field, 'type').value;
    copy.querySelector('[data-locked-note]')?.remove();
    field.after(copy);
    this.renumber();
    this.role(copy, 'label').focus();
  }

  moveUp(event) {
    const field = this.fieldOf(event);
    field.previousElementSibling?.before(field);
    this.renumber();
    this.role(field, 'moveUp').focus();
  }

  moveDown(event) {
    const field = this.fieldOf(event);
    field.nextElementSibling?.after(field);
    this.renumber();
    this.role(field, 'moveDown').focus();
  }

  typeChanged(event) {
    this.toggleOptions(this.fieldOf(event));
  }

  serialize() {
    const fields = this.fieldTargets.map((field) => {
      const type = this.role(field, 'type').value;
      const data = {
        id: field.dataset.fieldId || '',
        type,
        label: this.role(field, 'label').value,
        help: this.role(field, 'help').value,
        required: this.role(field, 'required').checked,
      };
      if (CHOICE_TYPES.includes(type)) data.options = this.role(field, 'options').value.split('\n');
      return data;
    });
    this.jsonTarget.value = JSON.stringify(fields);
  }

  // private

  toggleOptions(field) {
    const choice = CHOICE_TYPES.includes(this.role(field, 'type').value);
    this.role(field, 'options-box').classList.toggle('hidden', !choice);
  }

  renumber() {
    const fields = this.fieldTargets;
    fields.forEach((field, index) => {
      this.role(field, 'number').textContent = `Pregunta ${index + 1}`;
      this.role(field, 'moveUp').disabled = index === 0;
      this.role(field, 'moveDown').disabled = index === fields.length - 1;
    });
    this.emptyTarget.classList.toggle('hidden', fields.length > 0);
  }

  fieldOf(event) {
    return event.target.closest('[data-survey-builder-target="field"]');
  }

  role(field, name) {
    return field.querySelector(`[data-role="${name}"]`);
  }
}
