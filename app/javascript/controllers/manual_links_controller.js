import { Controller } from '@hotwired/stimulus';
import { loadPdfjs } from 'lib/pdf_text';
import { suggestPages } from 'lib/manual_sections';

export default class extends Controller {
  static targets = ['page', 'open', 'suggest', 'status'];
  static values = { manuals: Array, worker: String };

  connect() {
    this.openTargets.forEach((link) => this.#refresh(link));
    if (this.hasSuggestTarget) this.suggestTarget.disabled = false;
  }

  edited({ target }) {
    delete target.dataset.suggested;
    this.#refresh(this.#linkFor(target));
  }

  async suggest() {
    this.suggestTarget.disabled = true;
    try {
      const results = [];
      for (const manual of this.manualsValue) results.push(await this.#suggestFor(manual));
      if (!this.element.isConnected) return;
      const filled = results.reduce((sum, result) => sum + result.filled, 0);
      const missing = results.reduce((sum, result) => sum + result.missing, 0);
      this.statusTarget.textContent = this.#summary(filled, missing);
    } catch (error) {
      console.warn('No se pudieron sugerir las páginas', error);
      this.statusTarget.textContent = 'No se pudo leer el manual. Revisa tu conexión o escribe las páginas a mano.';
    } finally {
      this.suggestTarget.disabled = false;
    }
  }

  async #suggestFor({ kind, title, url }) {
    const inputs = this.pageTargets.filter((input) => input.dataset.kind === kind);
    const empty = inputs.filter((input) => !input.value);
    if (!empty.length) return { filled: 0, missing: 0 };

    const suggested = suggestPages(inputs.map((input) => input.dataset.title), await this.#read(title, url));
    let filled = 0;
    inputs.forEach((input, index) => {
      if (input.value || !suggested[index]) return;
      input.value = suggested[index];
      input.dataset.suggested = '';
      this.#refresh(this.#linkFor(input));
      filled += 1;
    });
    return { filled, missing: empty.length - filled };
  }

  async #read(title, url) {
    const pdfjs = await loadPdfjs();
    pdfjs.GlobalWorkerOptions.workerSrc = this.workerValue;
    const task = pdfjs.getDocument({ url, isEvalSupported: false });
    try {
      const pdf = await task.promise;
      const pages = [];
      for (let number = 1; number <= pdf.numPages && this.element.isConnected; number++) {
        this.statusTarget.textContent = `Leyendo el ${title}… página ${number} de ${pdf.numPages}`;
        pages.push((await (await pdf.getPage(number)).getTextContent()).items);
      }
      return pages;
    } finally {
      task.destroy();
    }
  }

  #summary(filled, missing) {
    if (!filled && !missing) return 'Todas las actividades ya tienen página.';
    if (!filled) return 'No encontré más secciones con el nombre de las actividades. Escribe esas páginas a mano.';
    const rest = missing ? ` Quedan ${missing} sin encontrar.` : '';
    return `Páginas sugeridas: ${filled}, en amarillo.${rest} Revísalas y guarda.`;
  }

  #linkFor(input) {
    return input.parentElement.querySelector('[data-manual-links-target="open"]');
  }

  #refresh(link) {
    const page = link.parentElement.querySelector('input').value;
    link.classList.toggle('invisible', !page);
    const url = new URL(link.href);
    url.searchParams.set('pagina', page);
    link.href = url;
  }
}
