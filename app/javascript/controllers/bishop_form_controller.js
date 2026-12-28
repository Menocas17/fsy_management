import { Controller } from '@hotwired/stimulus';

const SENT = ['revision', 'listo'];

export default class extends Controller {
  static targets = ['joven', 'typed', 'typedName', 'document', 'permit', 'seenAt', 'replace', 'dialog', 'dialogText', 'conflict', 'submit'];
  static values = { linkDocument: Boolean, linkPortrait: Boolean, linkPermits: String, statusUrl: String };

  connect() {
    this.statusAtLoad = this.statusesNow();
  }

  update(event) {
    if (event?.target === this.jovenTarget) window.dispatchEvent(new CustomEvent('bishop-form:joven-changed'));
    const option = this.selectedOption;
    const permits = (option?.value ? option.dataset.permits : this.linkPermitsValue) || '';
    this.permitTargets.forEach((fieldset) => this.#show(fieldset, permits.split(',').includes(fieldset.dataset.kind)));
    this.#applyRequired();
    this.progressChanged();
  }

  filesChanged(event) {
    if (event.target.type === 'file') this.#applyRequired();
  }

  // Si manda solo permisos, lo de identidad deja de ser obligatorio: el servidor lo trata igual.
  #applyRequired() {
    const option = this.selectedOption;
    const needsDocument = option?.value ? option.dataset.document === '1' : this.linkDocumentValue;
    const permitChosen = this.permitTargets.some((fieldset) => !fieldset.disabled && fieldset.querySelector('input[type=file]')?.files.length);

    if (this.hasDocumentTarget) {
      this.#show(this.documentTarget, needsDocument);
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
    if (!this.hasConflictTarget) return;

    const id = this.selectedOption?.value;
    const now = id && this.statusesNow()[id];
    const sentMeanwhile = now && SENT.includes(now) && !SENT.includes(this.statusAtLoad?.[id]);
    this.conflictTarget.textContent = sentMeanwhile
      ? `Otra persona acaba de mandar a ${this.jovenName}. Si lo mandas igual, te preguntamos si reemplazar su envío.`
      : '';
    this.conflictTarget.classList.toggle('hidden', !sentMeanwhile);
  }

  statusesNow() {
    const statuses = {};
    document.querySelectorAll('[data-joven-status][data-joven-id]').forEach((row) => {
      statuses[row.dataset.jovenId] = row.dataset.jovenStatus;
    });
    return statuses;
  }

  get selectedOption() {
    return this.hasJovenTarget ? this.jovenTarget.selectedOptions[0] : null;
  }

  get jovenName() {
    return (this.selectedOption?.textContent || '').split(' · ')[0];
  }
}
