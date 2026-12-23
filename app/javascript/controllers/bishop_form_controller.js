import { Controller } from '@hotwired/stimulus';

// El formulario del obispo.
//
// 1. Pide a cada joven solo lo que falta: cada opción del select dice si se le pide el documento (data-document). Sin
//    él, la parte del documento se oculta y se deshabilita (no viaja ni bloquea el envío) y la foto del joven pasa a
//    ser obligatoria. Escribir un nombre a mano usa lo que pide el enlace. El servidor decide igual por su cuenta.
//
// 2. Con varias personas en el mismo enlace: antes de enviar pregunta a /estado si alguien más mandó a ese joven
//    desde que se abrió la página. Si sí, un diálogo deja elegir otro o «Mandar y reemplazar» (reemplazar=1). Si la
//    pregunta falla (sin red), se envía igual: el servidor no reemplaza lo que otra persona mandó y el revisor ve los
//    dos. Cuando el avance se actualiza solo (bishop_progress_controller.js) y muestra al elegido como ya enviado,
//    lo avisa debajo del select sin esperar al envío.
const SENT = ['revision', 'listo'];

export default class extends Controller {
  static targets = ['joven', 'typedName', 'document', 'seenAt', 'replace', 'dialog', 'dialogText', 'conflict', 'submit'];
  static values = { linkDocument: Boolean, linkPortrait: Boolean, statusUrl: String };

  connect() {
    this.statusAtLoad = this.statusesNow();
  }

  // Elegir a otro joven también pide el avance al momento (bishop_progress_controller.js): es cuando importa saber
  // si alguien más ya lo mandó.
  update(event) {
    if (event?.target === this.jovenTarget) window.dispatchEvent(new CustomEvent('bishop-form:joven-changed'));
    const option = this.selectedOption;
    const needsDocument = option?.value ? option.dataset.document === '1' : this.linkDocumentValue;

    this.documentTarget.hidden = !needsDocument;
    this.documentTarget.classList.toggle('hidden', !needsDocument);
    this.documentTarget.disabled = !needsDocument;

    const portrait = this.element.querySelector('input[type=file][name="submission[portrait]"]');
    if (portrait) {
      const required = this.linkPortraitValue && !needsDocument;
      portrait.required = required;
      this.element.querySelector('[data-optional-hint="portrait"]')?.classList.toggle('hidden', required);
    }
    this.progressChanged();
  }

  // Envío -------------------------------------------------------------------------------------------------------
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
      // Sin respuesta: se envía igual y el servidor guarda los dos.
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
    this.jovenTarget.focus();
  }

  send() {
    this.confirmed = true;
    this.element.requestSubmit(this.submitTarget);
  }

  // Avance en vivo --------------------------------------------------------------------------------------------------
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
