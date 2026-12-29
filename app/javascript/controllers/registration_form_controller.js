import { Controller } from '@hotwired/stimulus';

const FAILED = 'No pudimos recibir tus datos. Toca «Enviar» otra vez; si sigue igual, avísale a quien te dio el enlace.';
const OFFLINE = 'Revisa tu conexión y toca «Enviar» otra vez.';
const TIMEOUT = 90000;

export default class extends Controller {
  static targets = ['form', 'submit', 'idle', 'busy', 'summary', 'title', 'list', 'note', 'serverErrors'];

  connect() {
    this.formTarget.noValidate = true;
  }

  async send(event) {
    event.preventDefault();
    if (this.sending) return;

    const invalid = this.invalidFields;
    if (invalid.length) {
      this.setBusy(false);
      this.showMissing(invalid);
      return;
    }

    this.sending = true;
    this.setBusy(true);
    this.summaryTarget.hidden = true;
    if (this.hasServerErrorsTarget) this.serverErrorsTarget.remove();

    try {
      const answer = await this.post();
      if (answer.done) {
        window.location.assign(answer.done);
        return;
      }
      this.showProblem(answer.messages);
    } catch {
      this.showProblem([OFFLINE], 'No pudimos confirmar el envío');
    }
    this.sending = false;
    this.setBusy(false);
  }

  hold() {
    this.setBusy(true);
  }

  // Al volver con «atrás» Safari muestra la página guardada, con el botón todavía en «Enviando…».
  restore(event) {
    if (!event.persisted) return;
    this.sending = false;
    this.setBusy(false);
  }

  recheck(event) {
    const field = event.target;
    if (!field.hasAttribute('aria-invalid') || !field.validity.valid) return;

    this.unmark(field);
    const item = this.listTarget.querySelector(`[data-field="${field.id}"]`);
    if (!item) return;

    item.remove();
    const pending = [...this.listTarget.children].map(({ dataset }) => document.getElementById(dataset.field));
    this.summaryTarget.hidden = !pending.length;
    if (pending.length) this.countMissing(pending);
  }

  async post(retried = false) {
    const response = await fetch(this.formTarget.action, {
      method: 'POST',
      body: new FormData(this.formTarget),
      headers: { Accept: 'text/html' },
      signal: AbortSignal.timeout(TIMEOUT),
    });
    const page = new DOMParser().parseFromString(await response.text(), 'text/html');
    if (response.ok && page.querySelector('[data-registration-done]')) return { done: response.url };

    const messages = [...page.querySelectorAll('[data-registration-errors] li, #alert, [data-link-unavailable]')]
      .map((element) => element.textContent.trim());
    if (messages.length) return { messages };
    if (response.status === 422 && !retried && (await this.renewToken())) return this.post(true);
    return { messages: [FAILED] };
  }

  // Con la página abierta de un día para otro el token vence: se pide otro sin perder lo escrito.
  async renewToken() {
    const response = await fetch(this.formTarget.action, { headers: { Accept: 'text/html' }, signal: AbortSignal.timeout(TIMEOUT) });
    const page = new DOMParser().parseFromString(await response.text(), 'text/html');
    const fresh = page.querySelector('#formulario input[name=authenticity_token]')?.value;
    const current = this.formTarget.querySelector('input[name=authenticity_token]');
    if (!fresh || !current) return false;

    current.value = fresh;
    return true;
  }

  showMissing(fields) {
    this.clearMarks();
    fields.forEach((field) => this.mark(field));
    this.countMissing(fields);
    this.showList(fields.map((field) => {
      const button = document.createElement('button');
      button.type = 'button';
      button.className = 'py-1 align-top text-left font-bold underline underline-offset-2 cursor-pointer';
      button.textContent = this.nameOf(field);
      button.addEventListener('click', () => this.goTo(field));
      return this.item(button, field.id);
    }));
  }

  countMissing(fields) {
    const one = fields.length === 1;
    const missing = fields.every((field) => field.validity.valueMissing);
    const verb = missing ? (one ? 'falta' : 'faltan') : 'revisa';
    this.titleTarget.textContent = `No se envió: ${verb} ${fields.length} ${one ? 'dato' : 'datos'}`;
    this.noteTarget.textContent = one ? 'Tócalo para ir a completarlo.' : 'Toca cada uno para ir a completarlo.';
  }

  showProblem(messages, title = 'No se envió') {
    this.titleTarget.textContent = title;
    this.noteTarget.textContent = 'Lo que escribiste y tu foto siguen aquí.';
    this.showList([...new Set(messages)].map((message) => this.item(message)));
  }

  showList(items) {
    this.listTarget.replaceChildren(...items);
    this.summaryTarget.hidden = false;
    this.summaryTarget.scrollIntoView({ block: 'center' });
    this.summaryTarget.focus({ preventScroll: true });
  }

  item(content, fieldId) {
    const item = document.createElement('li');
    item.append(content);
    if (fieldId) item.dataset.field = fieldId;
    return item;
  }

  goTo(field) {
    this.boxOf(field).scrollIntoView({ block: 'center' });
    field.focus({ preventScroll: true });
  }

  mark(field) {
    const message = document.createElement('p');
    message.id = `${field.id}_error`;
    message.className = 'mt-1.5 text-label font-semibold text-cat-rose-ink';
    message.dataset.fieldError = '';
    message.textContent = this.problemWith(field);
    this.boxOf(field).append(message);
    field.setAttribute('aria-invalid', 'true');
    field.setAttribute('aria-describedby', message.id);
  }

  unmark(field) {
    field.removeAttribute('aria-invalid');
    field.removeAttribute('aria-describedby');
    document.getElementById(`${field.id}_error`)?.remove();
  }

  clearMarks() {
    this.formTarget.querySelectorAll('[aria-invalid]').forEach((field) => this.unmark(field));
  }

  problemWith(field) {
    if (field.validity.valueMissing) return field.type === 'file' ? 'Falta tu foto: sin ella no se puede enviar.' : 'Falta este dato.';
    if (field.validity.customError) return field.validationMessage;
    if (field.type === 'email') return 'Escribe un correo completo, como nombre@correo.com.';
    return field.title || field.validationMessage;
  }

  nameOf(field) {
    const label = field.dataset.errorName || (field.closest('[data-photo-field]')?.querySelector('p') || field.labels[0])?.textContent;
    return (label || field.name).replace('(opcional)', '').replace('*', '').trim();
  }

  boxOf(field) {
    return field.closest('[data-photo-field]') || (field.closest('[data-controller="date-input"]') || field).parentElement;
  }

  setBusy(busy) {
    this.submitTarget.setAttribute('aria-disabled', busy);
    this.submitTarget.classList.toggle('opacity-70', busy);
    this.idleTarget.hidden = busy;
    this.busyTarget.hidden = !busy;
  }

  get invalidFields() {
    return [...this.formTarget.elements].filter((field) => field.required && field.willValidate && !field.validity.valid);
  }
}
