import { Controller } from '@hotwired/stimulus';

// El lector de manuales (manuals/read): dibuja el PDF con PDF.js, que solo se baja al abrir un manual. Las
// páginas van una tras otra; solo se dibujan las que están cerca de la vista y se sueltan las que se alejan,
// para no llenar la memoria del teléfono con un manual largo. Recuerda en el dispositivo la página donde iba la
// persona (la lee la lista de manuales, manual_progress_controller.js). Busca palabras como Ctrl+F: lee el texto
// de todas las páginas la primera vez que se busca, y pinta las coincidencias encima de las páginas dibujadas.
let loadingPdfjs;
const loadPdfjs = () => (loadingPdfjs ||= import('pdfjs-dist'));

const ZOOMS = [0.5, 0.75, 1, 1.25, 1.5, 2, 3];
const THUMB_WIDTH = 120;
const MAX_MATCHES = 5000;
const HIT_CLASS = 'absolute rounded-sm bg-cat-amber/40 mix-blend-multiply';
const CURRENT_CLASS = 'absolute rounded-sm bg-cat-amber-solid/45 mix-blend-multiply ring-2 ring-cat-amber-solid';

// Sin acentos ni mayúsculas, como el resto de búsquedas de la app (NFKD también abre ligaduras como «ﬁ»).
const fold = (text) => text.normalize('NFKD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
const foldQuery = (text) => fold(text).replace(/\s+/g, ' ').trim();

// El texto de una página, ya plegado y con los espacios juntados, y de dónde salió cada letra (pieza de texto del
// PDF y posición dentro de ella), para poder pintar una coincidencia encima de la página.
function indexPage(items) {
  let text = '';
  const map = [];
  const add = (char, item, offset) => {
    if (/\s/.test(char)) {
      if (text === '' || text.endsWith(' ')) return;
      char = ' ';
    }
    text += char;
    map.push([item, offset]);
  };
  items.forEach((item, index) => {
    if (typeof item.str !== 'string') return;
    for (let offset = 0; offset < item.str.length; offset++) {
      for (const char of fold(item.str[offset])) add(char, index, offset);
    }
    if (item.hasEOL) add(' ', index, item.str.length);
  });
  return { items, text, map };
}

// Qué parte de una pieza de texto ocupa una coincidencia: el PDF da el ancho de la pieza entera, y la proporción
// se mide con una letra parecida (lo mismo que hace la capa de texto de PDF.js).
let measurer;
const measure = (text) => {
  measurer ||= document.createElement('canvas').getContext('2d');
  measurer.font = '40px sans-serif';
  return measurer.measureText(text).width;
};

export default class extends Controller {
  static targets = [
    'viewport', 'pages', 'thumbs', 'current', 'total', 'input', 'zoom', 'progress', 'status', 'error',
    'prev', 'next', 'outline', 'outlineButton', 'outlinePanel', 'outlineList',
    'searchBar', 'searchInput', 'searchCount', 'searchStep',
  ];
  static values = { url: String, worker: String, storageKey: String };

  async connect() {
    this.zoomIndex = ZOOMS.indexOf(1);
    this.currentPage = 1;
    this.shells = [];
    this.renders = new Map();
    this.matches = [];
    this.matchesByPage = new Map();
    this.matchIndex = -1;
    try {
      const pdfjs = await loadPdfjs();
      this.Util = pdfjs.Util;
      pdfjs.GlobalWorkerOptions.workerSrc = this.workerValue;
      // Sin eval: el CSP de la app solo deja correr sus propios scripts.
      this.task = pdfjs.getDocument({ url: this.urlValue, isEvalSupported: false });
      this.pdf = await this.task.promise;
      if (!this.element.isConnected) return;
      const first = await this.pdf.getPage(1);
      this.baseSize = first.getViewport({ scale: 1 });
    } catch (error) {
      if (this.element.isConnected) this.fail(error);
      return;
    }
    this.statusTarget.hidden = true;
    this.totalTarget.textContent = this.pdf.numPages;
    this.buildPages();
    this.buildThumbs();
    this.loadOutline();
    this.onScroll = () => this.scheduleTrack();
    this.viewportTarget.addEventListener('scroll', this.onScroll, { passive: true });
    // Al terminar un salto (o si la persona lo interrumpe), la página vuelve a seguir al scroll.
    this.onScrollEnd = () => { this.jumpingTo = null; this.trackCurrent(); };
    this.viewportTarget.addEventListener('scrollend', this.onScrollEnd);
    this.onResize = () => { clearTimeout(this.resizeTimer); this.resizeTimer = setTimeout(() => this.relayout(), 200); };
    window.addEventListener('resize', this.onResize);
    this.closeOutline = (event) => {
      if (!this.outlineTarget.contains(event.target)) this.hideOutline();
    };
    document.addEventListener('click', this.closeOutline);
    this.goTo(this.savedPage(), 'instant');
    this.updateIndicators();
  }

  disconnect() {
    this.observer?.disconnect();
    this.thumbObserver?.disconnect();
    this.viewportTarget.removeEventListener('scroll', this.onScroll);
    this.viewportTarget.removeEventListener('scrollend', this.onScrollEnd);
    window.removeEventListener('resize', this.onResize);
    document.removeEventListener('click', this.closeOutline);
    clearTimeout(this.resizeTimer);
    clearTimeout(this.searchTimer);
    this.renders.forEach((task) => task.cancel());
    this.task?.destroy();
  }

  // Ajusta la página al ancho del visor (sin pasar de su tamaño real), y el zoom multiplica eso.
  get scale() {
    const available = this.viewportTarget.clientWidth - (window.innerWidth < 768 ? 24 : 48);
    const fit = Math.min(available / this.baseSize.width, 1.5);
    return fit * ZOOMS[this.zoomIndex];
  }

  buildPages() {
    this.pagesTarget.replaceChildren();
    this.shells = [];
    for (let number = 1; number <= this.pdf.numPages; number++) {
      const shell = document.createElement('div');
      shell.className = 'relative shrink-0 bg-white rounded-inner shadow-md overflow-hidden';
      shell.dataset.page = number;
      shell.setAttribute('aria-label', `Página ${number}`);
      this.pagesTarget.appendChild(shell);
      this.shells.push(shell);
    }
    this.sizeShells();
    this.observer = new IntersectionObserver((entries) => {
      entries.forEach((entry) => {
        const number = Number(entry.target.dataset.page);
        if (entry.isIntersecting) this.renderPage(number);
        else this.releasePage(number);
      });
    }, { root: this.viewportTarget, rootMargin: '150% 0px' });
    this.shells.forEach((shell) => this.observer.observe(shell));
  }

  sizeShells() {
    const width = this.baseSize.width * this.scale;
    const height = this.baseSize.height * this.scale;
    this.shells.forEach((shell) => {
      shell.style.width = `${Math.floor(width)}px`;
      shell.style.height = `${Math.floor(height)}px`;
    });
  }

  async renderPage(number) {
    const shell = this.shells[number - 1];
    const scale = this.scale;
    if (!shell || shell.dataset.scale === String(scale)) return;
    this.renders.get(number)?.cancel();
    try {
      const page = await this.pdf.getPage(number);
      const viewport = page.getViewport({ scale });
      const ratio = Math.min(window.devicePixelRatio || 1, 2);
      const canvas = document.createElement('canvas');
      canvas.width = Math.floor(viewport.width * ratio);
      canvas.height = Math.floor(viewport.height * ratio);
      canvas.className = 'block';
      canvas.style.width = `${Math.floor(viewport.width)}px`;
      canvas.style.height = `${Math.floor(viewport.height)}px`;
      const task = page.render({
        canvasContext: canvas.getContext('2d'), viewport,
        transform: ratio === 1 ? null : [ratio, 0, 0, ratio, 0, 0],
      });
      this.renders.set(number, task);
      await task.promise;
      this.renders.delete(number);
      // Una página puede medir distinto que la primera: el marco toma su tamaño real.
      shell.style.width = canvas.style.width;
      shell.style.height = canvas.style.height;
      shell.replaceChildren(canvas);
      shell.dataset.scale = String(scale);
      this.paintHighlights(number);
    } catch (error) {
      if (error?.name !== 'RenderingCancelledException') console.warn('No se pudo dibujar la página', number, error);
    }
  }

  releasePage(number) {
    const shell = this.shells[number - 1];
    if (!shell?.dataset.scale) return;
    this.renders.get(number)?.cancel();
    shell.replaceChildren();
    delete shell.dataset.scale;
  }

  // Las miniaturas (solo en la computadora, donde se ve la columna): se dibujan al asomarse.
  buildThumbs() {
    if (!this.hasThumbsTarget || this.thumbsTarget.offsetParent === null) return;
    const height = Math.round(THUMB_WIDTH * (this.baseSize.height / this.baseSize.width));
    for (let number = 1; number <= this.pdf.numPages; number++) {
      const button = document.createElement('button');
      button.type = 'button';
      button.className = 'flex flex-col items-center gap-1.5 cursor-pointer group';
      button.dataset.thumb = number;
      button.setAttribute('aria-label', `Ir a la página ${number}`);
      button.addEventListener('click', () => this.goTo(number));
      const frame = document.createElement('span');
      frame.className = 'block bg-white rounded-avatar-sm shadow-sm ring-2 ring-transparent group-data-[current]:ring-sun overflow-hidden';
      frame.style.width = `${THUMB_WIDTH}px`;
      frame.style.height = `${height}px`;
      const label = document.createElement('span');
      label.className = 'text-meta font-semibold text-ink-500 tabular-nums group-data-[current]:text-ink-900 group-data-[current]:font-bold';
      label.textContent = number;
      button.append(frame, label);
      this.thumbsTarget.appendChild(button);
    }
    this.thumbObserver = new IntersectionObserver((entries) => {
      entries.forEach((entry) => {
        if (!entry.isIntersecting) return;
        this.thumbObserver.unobserve(entry.target);
        this.renderThumb(entry.target);
      });
    }, { root: this.thumbsTarget.parentElement, rootMargin: '100% 0px' });
    this.thumbsTarget.querySelectorAll('[data-thumb]').forEach((button) => this.thumbObserver.observe(button));
  }

  async renderThumb(button) {
    try {
      const page = await this.pdf.getPage(Number(button.dataset.thumb));
      const viewport = page.getViewport({ scale: (THUMB_WIDTH * 2) / page.getViewport({ scale: 1 }).width });
      const canvas = document.createElement('canvas');
      canvas.width = Math.floor(viewport.width);
      canvas.height = Math.floor(viewport.height);
      canvas.className = 'block w-full h-full';
      await page.render({ canvasContext: canvas.getContext('2d'), viewport }).promise;
      button.firstChild.replaceChildren(canvas);
    } catch (error) {
      console.warn('No se pudo dibujar la miniatura', error);
    }
  }

  // El índice que trae el PDF (sus marcadores), si trae: el primer nivel y el segundo.
  async loadOutline() {
    let outline;
    try { outline = await this.pdf.getOutline(); } catch { return; }
    if (!outline?.length || !this.element.isConnected) return;
    const add = (item, depth) => {
      const li = document.createElement('li');
      const button = document.createElement('button');
      button.type = 'button';
      button.className = `w-full text-left px-2.5 py-2 rounded-inner hover:bg-muted text-body cursor-pointer ${depth ? 'pl-6 text-ink-700' : 'font-semibold text-ink-900'}`;
      button.textContent = item.title;
      button.addEventListener('click', () => this.openDestination(item.dest));
      li.appendChild(button);
      this.outlineListTarget.appendChild(li);
      if (depth === 0) (item.items || []).forEach((child) => add(child, 1));
    };
    outline.forEach((item) => add(item, 0));
    this.outlineTarget.hidden = false;
  }

  async openDestination(dest) {
    try {
      const explicit = typeof dest === 'string' ? await this.pdf.getDestination(dest) : dest;
      if (!explicit) return;
      const index = typeof explicit[0] === 'number' ? explicit[0] : await this.pdf.getPageIndex(explicit[0]);
      this.hideOutline();
      this.goTo(index + 1);
    } catch (error) {
      console.warn('No se pudo abrir esa parte del índice', error);
    }
  }

  toggleOutline(event) {
    event.stopPropagation();
    const open = this.outlinePanelTarget.hidden;
    this.outlinePanelTarget.hidden = !open;
    this.outlineButtonTarget.setAttribute('aria-expanded', String(open));
  }

  hideOutline() {
    if (!this.hasOutlinePanelTarget) return;
    this.outlinePanelTarget.hidden = true;
    this.outlineButtonTarget.setAttribute('aria-expanded', 'false');
  }

  previous() { this.goTo(this.currentPage - 1); }
  next() { this.goTo(this.currentPage + 1); }

  jump(event) {
    const number = parseInt(event.target.value, 10);
    if (Number.isFinite(number)) this.goTo(number);
    else event.target.value = this.currentPage;
  }

  // Al tocar el número de página queda todo seleccionado, para escribir el nuevo encima.
  selectPage(event) { event.target.select(); }

  // Enter en el número: suelta el campo, y el «change» de ahí hace el salto (el teclado del teléfono se cierra).
  confirmPage(event) {
    event.preventDefault();
    event.target.blur();
  }

  // --- Buscar en el manual --------------------------------------------------------------------------------

  // Ctrl+F (o ⌘F) abre el buscador del lector: el del navegador no ve el texto, que está dibujado.
  shortcut(event) {
    if ((event.ctrlKey || event.metaKey) && !event.altKey && event.key.toLowerCase() === 'f') {
      event.preventDefault();
      this.openSearch();
    } else if (event.key === 'F3' && this.searchOpen) {
      event.preventDefault();
      event.shiftKey ? this.previousMatch() : this.nextMatch();
    }
  }

  get searchOpen() { return this.hasSearchBarTarget && !this.searchBarTarget.hidden; }

  toggleSearch() {
    if (this.searchOpen) this.closeSearch();
    else this.openSearch();
  }

  openSearch() {
    if (!this.pdf) return;
    this.searchBarTarget.hidden = false;
    this.searchInputTarget.focus();
    this.searchInputTarget.select();
    this.buildIndex();
  }

  closeSearch() {
    this.searchBarTarget.hidden = true;
    this.searchInputTarget.value = '';
    clearTimeout(this.searchTimer);
    this.setMatches('', []);
    this.viewportTarget.focus({ preventScroll: true });
  }

  searchKeydown(event) {
    if (event.key === 'Enter') {
      event.preventDefault();
      event.shiftKey ? this.previousMatch() : this.nextMatch();
    } else if (event.key === 'Escape') {
      event.preventDefault();
      this.closeSearch();
    }
  }

  searchTyped() {
    clearTimeout(this.searchTimer);
    this.searchTimer = setTimeout(() => this.runSearch(), 180);
  }

  // Lee el texto de todas las páginas una sola vez (un manual de 200 páginas tarda uno o dos segundos).
  buildIndex() {
    this.indexing ||= (async () => {
      const pages = [];
      const total = this.pdf.numPages;
      for (let number = 1; number <= total; number++) {
        if (!this.element.isConnected) return null;
        try {
          const page = await this.pdf.getPage(number);
          pages.push(indexPage((await page.getTextContent()).items));
        } catch (error) {
          console.warn('No se pudo leer el texto de la página', number, error);
          pages.push(indexPage([]));
        }
        if (this.query) this.searchCountTarget.textContent = `Leyendo… ${Math.round((number / total) * 100)} %`;
      }
      this.pageTexts = pages;
      this.hasText = pages.some((page) => page.text.trim() !== '');
      return pages;
    })();
    return this.indexing;
  }

  async runSearch() {
    const query = foldQuery(this.searchInputTarget.value);
    this.query = query;
    if (!query) return this.setMatches('', []);
    if (!this.pageTexts) this.searchCountTarget.textContent = 'Leyendo…';
    const pages = await this.buildIndex();
    if (!pages || query !== this.query) return;
    const matches = [];
    pages.forEach((page, index) => {
      for (let start = page.text.indexOf(query); start !== -1 && matches.length < MAX_MATCHES; start = page.text.indexOf(query, start + query.length)) {
        matches.push({ page: index + 1, start, end: start + query.length });
      }
    });
    this.setMatches(query, matches);
    if (!matches.length) return;
    // Como Ctrl+F: la primera coincidencia desde la página donde se está leyendo.
    const from = matches.findIndex((match) => match.page >= this.currentPage);
    this.selectMatch(from === -1 ? 0 : from);
  }

  setMatches(query, matches) {
    this.query = query;
    this.matches = matches;
    this.matchIndex = -1;
    this.matchesByPage = new Map();
    matches.forEach((match) => {
      if (!this.matchesByPage.has(match.page)) this.matchesByPage.set(match.page, []);
      this.matchesByPage.get(match.page).push(match);
    });
    this.shells.forEach((shell, index) => this.paintHighlights(index + 1));
    this.updateSearchCount();
  }

  nextMatch() {
    if (!this.matches.length) return;
    this.selectMatch((this.matchIndex + 1) % this.matches.length);
  }

  previousMatch() {
    if (!this.matches.length) return;
    this.selectMatch((this.matchIndex - 1 + this.matches.length) % this.matches.length);
  }

  selectMatch(index) {
    const before = this.matches[this.matchIndex];
    this.matchIndex = index;
    const match = this.matches[index];
    if (before && before.page !== match.page) this.paintHighlights(before.page);
    this.paintHighlights(match.page);
    this.updateSearchCount();
    this.scrollToMatch(match);
  }

  // Lleva la coincidencia al primer tercio del visor (y al centro a lo ancho, si el zoom hace scroll de lado).
  async scrollToMatch(match) {
    const page = await this.pdf.getPage(match.page);
    if (match !== this.matches[this.matchIndex]) return;
    const rect = this.matchRects(match, page.getViewport({ scale: this.scale }))[0];
    const shell = this.shells[match.page - 1];
    const viewport = this.viewportTarget;
    this.jumpingTo = null;
    viewport.scrollTo({
      top: shell.offsetTop + (rect ? rect.top : 0) - viewport.clientHeight / 3,
      left: rect && viewport.scrollWidth > viewport.clientWidth ? shell.offsetLeft + rect.left - viewport.clientWidth / 2 : viewport.scrollLeft,
      behavior: 'instant',
    });
    this.currentPage = match.page;
    this.updateIndicators();
  }

  updateSearchCount() {
    if (!this.hasSearchCountTarget) return;
    let label = '';
    if (this.query && this.pageTexts) {
      if (!this.hasText) label = 'Este PDF no trae texto';
      else if (!this.matches.length) label = 'Sin resultados';
      else label = `${this.matchIndex + 1}/${this.matches.length}${this.matches.length >= MAX_MATCHES ? '+' : ''}`;
    }
    this.searchCountTarget.textContent = label;
    this.searchStepTargets.forEach((button) => { button.disabled = this.matches.length === 0; });
  }

  // Las coincidencias de una página dibujada, pintadas encima del dibujo; la actual, más fuerte.
  async paintHighlights(number) {
    const shell = this.shells[number - 1];
    if (!shell) return;
    shell.querySelector('[data-highlights]')?.remove();
    const matches = this.matchesByPage.get(number);
    if (!matches?.length || !shell.dataset.scale) return;
    const scale = shell.dataset.scale;
    const page = await this.pdf.getPage(number);
    if (shell.dataset.scale !== scale || this.matchesByPage.get(number) !== matches) return;
    shell.querySelector('[data-highlights]')?.remove();
    const viewport = page.getViewport({ scale: Number(scale) });
    const current = this.matches[this.matchIndex];
    const layer = document.createElement('div');
    layer.dataset.highlights = '';
    layer.className = 'absolute inset-0 pointer-events-none';
    matches.forEach((match) => {
      this.matchRects(match, viewport).forEach((rect) => {
        const mark = document.createElement('div');
        mark.className = match === current ? CURRENT_CLASS : HIT_CLASS;
        if (match === current) mark.dataset.currentMatch = '';
        Object.assign(mark.style, {
          left: `${rect.left}px`, top: `${rect.top}px`, width: `${rect.width}px`, height: `${rect.height}px`,
        });
        layer.appendChild(mark);
      });
    });
    shell.appendChild(layer);
  }

  // Los rectángulos de una coincidencia en la página (uno por pieza de texto que toca), en píxeles del visor.
  matchRects(match, viewport) {
    const page = this.pageTexts?.[match.page - 1];
    if (!page) return [];
    const spans = new Map();
    for (let index = match.start; index < match.end; index++) {
      const [item, offset] = page.map[index];
      if (offset >= page.items[item].str.length) continue;
      const span = spans.get(item);
      if (span) span[1] = offset + 1;
      else spans.set(item, [offset, offset + 1]);
    }
    const rects = [];
    spans.forEach(([from, to], index) => {
      const item = page.items[index];
      const transform = this.Util.transform(viewport.transform, item.transform);
      const fontHeight = Math.hypot(transform[2], transform[3]);
      const width = item.width * viewport.scale;
      if (!fontHeight || !width) return;
      const total = measure(item.str);
      const share = (end) => (total ? measure(item.str.slice(0, end)) / total : end / item.str.length);
      const left = transform[4] + width * share(from);
      rects.push({
        left, width: Math.max(width * share(to) + transform[4] - left, 2),
        top: transform[5] - fontHeight * 0.85, height: fontHeight * 1.1,
      });
    });
    return rects;
  }

  zoomIn() { this.setZoom(this.zoomIndex + 1); }
  zoomOut() { this.setZoom(this.zoomIndex - 1); }

  setZoom(index) {
    if (!this.pdf || index < 0 || index >= ZOOMS.length) return;
    this.zoomIndex = index;
    this.relayout();
  }

  // Cambió el zoom o el ancho: nuevos tamaños, se redibuja lo que se ve y se vuelve a la misma página.
  relayout() {
    if (!this.pdf) return;
    const page = this.currentPage;
    this.shells.forEach((shell, index) => this.releasePage(index + 1));
    this.sizeShells();
    this.goTo(page, 'instant');
    this.shells.forEach((shell, index) => {
      const top = shell.offsetTop - this.viewportTarget.scrollTop;
      if (top < this.viewportTarget.clientHeight * 2.5 && top + shell.offsetHeight > -this.viewportTarget.clientHeight * 1.5) this.renderPage(index + 1);
    });
    this.updateIndicators();
  }

  goTo(number, behavior = 'smooth') {
    if (!this.pdf) return;
    const page = Math.min(Math.max(number, 1), this.pdf.numPages);
    const shell = this.shells[page - 1];
    // El scroll suave pasa por las páginas de en medio: sin esto, trackCurrent marcaba (y guardaba) la de
    // origen hasta llegar, y quien salía del lector en ese momento volvía a la página equivocada.
    this.jumpingTo = behavior === 'smooth' ? page : null;
    this.viewportTarget.scrollTo({ top: shell.offsetTop - 12, behavior });
    this.currentPage = page;
    this.updateIndicators();
  }

  scheduleTrack() {
    if (this.tracking) return;
    this.tracking = true;
    requestAnimationFrame(() => {
      this.tracking = false;
      this.trackCurrent();
    });
  }

  // La página actual es la que cruza el primer tercio del visor.
  trackCurrent() {
    const line = this.viewportTarget.scrollTop + this.viewportTarget.clientHeight / 3;
    const shell = this.shells.find((candidate) => candidate.offsetTop + candidate.offsetHeight > line) || this.shells.at(-1);
    const page = Number(shell.dataset.page);
    if (this.jumpingTo) {
      if (page !== this.jumpingTo) return;
      this.jumpingTo = null;
    }
    if (page === this.currentPage) return;
    this.currentPage = page;
    this.updateIndicators();
  }

  updateIndicators() {
    if (!this.pdf) return;
    const total = this.pdf.numPages;
    this.currentTarget.textContent = this.currentPage;
    this.inputTargets.forEach((input) => { if (document.activeElement !== input) input.value = this.currentPage; });
    this.zoomTargets.forEach((label) => { label.textContent = `${Math.round(ZOOMS[this.zoomIndex] * 100)} %`; });
    this.progressTarget.style.width = `${(this.currentPage / total) * 100}%`;
    this.prevTargets.forEach((button) => { button.disabled = this.currentPage <= 1; });
    this.nextTargets.forEach((button) => { button.disabled = this.currentPage >= total; });
    if (this.hasThumbsTarget) {
      this.thumbsTarget.querySelectorAll('[data-current]').forEach((thumb) => delete thumb.dataset.current);
      const thumb = this.thumbsTarget.querySelector(`[data-thumb="${this.currentPage}"]`);
      if (thumb) {
        thumb.dataset.current = '';
        thumb.scrollIntoView({ block: 'nearest' });
      }
    }
    this.savePage(total);
  }

  savedPage() {
    try {
      return JSON.parse(localStorage.getItem(this.storageKeyValue))?.page || 1;
    } catch {
      return 1;
    }
  }

  savePage(total) {
    try {
      localStorage.setItem(this.storageKeyValue, JSON.stringify({ page: this.currentPage, total }));
    } catch {
      // Sin almacenamiento (modo privado): el lector funciona igual, solo no recuerda la página.
    }
  }

  fail(error) {
    console.warn('No se pudo abrir el manual', error);
    this.statusTarget.hidden = true;
    this.errorTarget.hidden = false;
  }
}
