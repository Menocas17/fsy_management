import { Controller } from '@hotwired/stimulus';

// El formulario del obispo pide a cada joven solo lo que falta: cada opción del select dice si se le pide el
// documento (data-document). Sin él, la parte del documento se oculta y se deshabilita (no viaja ni bloquea el envío)
// y la foto del joven pasa a ser obligatoria. Escribir un nombre a mano usa lo que pide el enlace. El servidor decide
// igual por su cuenta: esto solo arregla la pantalla.
export default class extends Controller {
  static targets = ['joven', 'typedName', 'document'];
  static values = { linkDocument: Boolean, linkPortrait: Boolean };

  update() {
    const option = this.hasJovenTarget ? this.jovenTarget.selectedOptions[0] : null;
    const needsDocument = option?.value ? option.dataset.document === '1' : this.linkDocumentValue;

    this.documentTarget.hidden = !needsDocument;
    this.documentTarget.classList.toggle('hidden', !needsDocument);
    this.documentTarget.disabled = !needsDocument;

    const portrait = this.element.querySelector('input[type=file][name="submission[portrait]"]');
    if (!portrait) return;
    const required = this.linkPortraitValue && !needsDocument;
    portrait.required = required;
    this.element.querySelector('[data-optional-hint="portrait"]')?.classList.toggle('hidden', required);
  }
}
