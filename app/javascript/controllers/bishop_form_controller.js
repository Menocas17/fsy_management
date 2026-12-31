import { Controller } from '@hotwired/stimulus';

const SAVED_ON_TAP = 'Se guarda al tocar y puedes cambiarlo.';

export default class extends Controller {
  static targets = ['joven', 'typed', 'typedName', 'document', 'permit', 'seenAt', 'replace', 'dialog', 'dialogText', 'conflict', 'submit', 'rest', 'hint',
    'attendance', 'answer', 'answerStatus', 'next', 'portrait', 'held', 'heldText'];
  static values = { linkDocument: Boolean, linkPortrait: Boolean, linkPermits: String, sendAgain: Boolean, statusUrl: String, attendanceUrl: String };

  connect() {
    this.sentAtLoad = this.sentNow();
    this.#showJoven();
  }

  update(event) {
    if (event?.target === this.jovenTarget) window.dispatchEvent(new CustomEvent('bishop-form:joven-changed'));
    this.answerStatusTarget.textContent = SAVED_ON_TAP;
    this.nextTarget.classList.add('hidden');
    if (event?.target === this.jovenTarget) this.sendAgainValue = false;
    this.#showJoven();
  }

  refresh() {
    const fresh = document.querySelector('template[data-joven-options]');
    if (fresh) {
      const chosen = this.jovenTarget.value;
      const [blank] = this.jovenTarget.options;
      this.jovenTarget.replaceChildren(blank, fresh.content.cloneNode(true));
      this.jovenTarget.value = chosen;
      if (this.jovenTarget.selectedIndex < 0) this.jovenTarget.value = '';
      this.jovenTarget.dispatchEvent(new CustomEvent('bishop-form:refreshed'));
    }
    this.#showJoven();
  }

  #showJoven() {
    const option = this.selectedOption;
    const { hint = '', attendance, nothing } = option?.value ? option.dataset : {};
    this.hintTarget.textContent = hint;
    this.hintTarget.classList.toggle('hidden', !hint);
    this.attendanceTarget.classList.toggle('hidden', !option?.value);
    this.answerTargets.forEach((button) => button.setAttribute('aria-pressed', button.value === attendance));
    if (this.hasRestTarget) this.#show(this.restTarget, nothing !== '1' && attendance !== 'no_asistira');

    const permits = (option?.value ? option.dataset.permits : this.linkPermitsValue) || '';
    this.permitTargets.forEach((fieldset) => {
      this.#show(fieldset, permits.split(',').includes(fieldset.dataset.kind) && !this.#held(fieldset.dataset.kind));
    });
    this.#showHeld();
    this.#applyRequired();
    this.progressChanged();
  }

  #held(part) {
    return !this.sendAgainValue && (this.selectedOption?.dataset.held || '').split(',').includes(part);
  }

  #showHeld() {
    if (!this.hasHeldTarget) return;

    const held = !this.sendAgainValue && this.selectedOption?.dataset.held;
    this.heldTarget.hidden = !held;
    if (!held) return;

    const labels = JSON.parse(this.selectedOption.dataset.parts).filter(({ state }) => state === 'revision').map(({ label }) => label);
    this.heldTextTarget.textContent = `Ya enviado y en revisión: ${labels.join(', ')}. Aquí abajo solo se pide lo que falta.`;
  }

  sendAgain() {
    this.sendAgainValue = true;
    this.#showJoven();
  }

  async answer({ currentTarget: button }) {
    const id = this.selectedOption?.value;
    if (!id) return;

    const name = this.jovenName;
    const body = new FormData();
    body.set('joven', id);
    body.set('asistencia', button.value);
    this.answerTargets.forEach((answer) => { answer.disabled = true; });
    this.answerStatusTarget.textContent = 'Guardando…';
    this.nextTarget.classList.add('hidden');
    try {
      const response = await fetch(this.attendanceUrlValue, {
        method: 'PATCH',
        body,
        headers: { Accept: 'text/html', 'X-CSRF-Token': document.querySelector('meta[name=csrf-token]')?.content ?? '' },
      });
      if (response.status === 409) {
        this.answerStatusTarget.textContent = `${name} ya llegó al FSY: no se puede marcar que no asistirá.`;
        return;
      }
      if (!response.ok) throw new Error(response.status);

      window.dispatchEvent(new CustomEvent('bishop-form:answered', { detail: await response.text() }));
      this.answerStatusTarget.textContent = `Guardado: ${name} ${button.value === 'confirmada' ? 'asistirá' : 'no asistirá'}.`;
      this.#offerNext();
    } catch {
      this.answerStatusTarget.textContent = `No se pudo guardar la asistencia de ${name}. Revisa tu conexión y toca otra vez.`;
    } finally {
      this.answerTargets.forEach((answer) => { answer.disabled = false; });
      if (document.activeElement === document.body) button.focus({ preventScroll: true });
    }
  }

  #offerNext() {
    const next = this.nextUnanswered;
    this.nextTarget.classList.toggle('hidden', !next);
    if (next) this.nextTarget.textContent = `Seguir con la asistencia de ${this.#nameOf(next)}`;
  }

  next() {
    const next = this.nextUnanswered;
    if (!next) return;

    this.jovenTarget.value = next.value;
    this.jovenTarget.dispatchEvent(new Event('change', { bubbles: true }));
    this.answerTargets[0].focus({ preventScroll: true });
  }

  get nextUnanswered() {
    return [...this.jovenTarget.options].find((option) => option.value && !option.selected && !option.dataset.attendance);
  }

  filesChanged(event) {
    if (event.target.type === 'file') this.#applyRequired();
  }

  // Si manda solo permisos, lo de identidad deja de ser obligatorio: el servidor lo trata igual.
  #applyRequired() {
    const option = this.selectedOption;
    const needsDocument = option?.value ? option.dataset.document === '1' : this.linkDocumentValue;
    const permitChosen = this.permitTargets.some((fieldset) => !fieldset.disabled && fieldset.querySelector('input[type=file]')?.files.length);

    const identityHeld = this.#held('identity');
    if (this.hasPortraitTarget) this.#show(this.portraitTarget, !identityHeld);
    // Con la identificación ya enviada, el envío lleva al menos un permiso: vacío, el servidor lo rechaza.
    this.permitTargets.forEach((fieldset) => {
      fieldset.querySelector('input[type=file]').required = identityHeld && !permitChosen;
    });

    if (this.hasDocumentTarget) {
      this.#show(this.documentTarget, needsDocument && !identityHeld);
      this.documentTarget.querySelectorAll('input[name="submission[document_number]"], input[type=file]').forEach((input) => {
        input.required = !permitChosen;
      });
    }

    const portrait = this.element.querySelector('input[type=file][name="submission[portrait]"]');
    if (portrait) {
      const required = this.linkPortraitValue && !needsDocument && !permitChosen;
      portrait.required = required;
      this.element.querySelector('[data-optional-hint="portrait"]')?.classList.toggle('hidden', required);
    }
  }

  #show(fieldset, shown) {
    fieldset.hidden = !shown;
    fieldset.classList.toggle('hidden', !shown);
    fieldset.disabled = !shown;
  }

  async check(event) {
    if (this.confirmed || !this.selectedOption?.value) return;

    event.preventDefault();
    if (!this.element.reportValidity()) return;

    this.submitTarget.disabled = true;
    try {
      const url = new URL(this.statusUrlValue, window.location.href);
      url.searchParams.set('joven', this.selectedOption.value);
      url.searchParams.set('visto_en', this.seenAtTarget.value);
      const response = await fetch(url, { headers: { Accept: 'application/json' } });
      const body = response.ok ? await response.json() : {};
      if (body.otro) {
        this.dialogTextTarget.textContent = `Otra persona mandó a ${this.jovenName} a las ${body.hora}. ` +
          'Si lo mandas igual, tu envío reemplaza al suyo y el equipo revisa solo el tuyo.';
        this.dialogTarget.showModal();
        return;
      }
    } catch {
    } finally {
      this.submitTarget.disabled = false;
    }
    this.send();
  }

  confirmReplace() {
    this.replaceTarget.value = '1';
    this.dialogTarget.close();
    this.send();
  }

  keep() {
    this.dialogTarget.close();
    this.jovenTarget.dispatchEvent(new CustomEvent('joven-picker:request', { bubbles: true }));
  }

  typeName() {
    this.typedTarget.open = true;
    this.typedNameTarget.focus();
  }

  send() {
    this.confirmed = true;
    this.element.requestSubmit(this.submitTarget);
  }

  progressChanged() {
    if (!this.hasConflictTarget || !this.hasRestTarget) return;

    const id = this.selectedOption?.value;
    const before = this.sentAtLoad?.[id] || [];
    const sentMeanwhile = id && (this.sentNow()[id] || []).some((label) => !before.includes(label));
    this.conflictTarget.textContent = sentMeanwhile
      ? `Otra persona acaba de mandar a ${this.jovenName}. Si lo mandas igual, te preguntamos si reemplazar su envío.`
      : '';
    this.conflictTarget.classList.toggle('hidden', !sentMeanwhile);
  }

  sentNow() {
    return Object.fromEntries([...this.jovenTarget.options].map((option) => [
      option.value,
      JSON.parse(option.dataset.parts || '[]').filter(({ label, state }) => label !== 'Asistencia' && ['revision', 'listo'].includes(state)).map(({ label }) => label),
    ]));
  }

  get selectedOption() {
    return this.hasJovenTarget ? this.jovenTarget.selectedOptions[0] : null;
  }

  get jovenName() {
    return this.#nameOf(this.selectedOption);
  }

  #nameOf(option) {
    return (option?.textContent || '').trim().split(' · ')[0];
  }
}
