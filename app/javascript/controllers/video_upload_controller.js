import { Controller } from '@hotwired/stimulus';
import { DirectUpload } from '@rails/activestorage';

const TYPES = { mp4: 'video/mp4', m4v: 'video/mp4', mov: 'video/quicktime', webm: 'video/webm' };

// Más pesado que esto no viaja con el formulario si falla la subida directa: cientos de MB ahogarían al servidor.
const FORM_MAX_BYTES = 25 * 1048576;
const LOST_CONNECTION = 'Se cortó la conexión y el video no se subió. Revisa tu internet e inténtalo otra vez.';
const UNREADABLE = 'No se pudo leer el archivo. Si está dentro de un ZIP, extráelo primero y elígelo desde la carpeta.';

export default class extends Controller {
  static targets = ['input', 'picker', 'status', 'bar', 'fill', 'message', 'submit', 'preview', 'file', 'failure', 'reason', 'retry', 'hint'];
  static values = { directUploadUrl: String, maxBytes: Number, required: Boolean, param: { type: String, default: 'video' } };

  connect() {
    this.uploading = false;
    this.warnOnLeave = (event) => {
      if (!this.uploading) return;
      event.preventDefault();
      event.returnValue = '';
    };
    window.addEventListener('beforeunload', this.warnOnLeave);
    if (this.requiredValue) this.#lockSubmit(true);
    // Con internet lento el archivo se puede elegir antes de que cargue este código.
    if (this.inputTarget.files.length) this.pick();
  }

  disconnect() {
    window.removeEventListener('beforeunload', this.warnOnLeave);
  }

  pick() {
    const picked = this.inputTarget.files[0];
    if (!picked) return;

    this.#forget();
    const file = this.#withType(picked);
    if (!file) return this.#error(`«${picked.name}» no es un video MP4, MOV o WebM.`);
    if (!file.size) return this.#error(UNREADABLE);
    if (file.size > this.maxBytesValue) return this.#error(`El video pesa más de ${Math.round(this.maxBytesValue / 1073741824)} GB.`);

    this.file = file;
    this.#start();
  }

  retry() {
    if (this.file && !this.uploading) this.#start();
  }

  async #start() {
    const { file } = this;
    this.uploading = true;
    this.#lockSubmit(true);
    this.pickerTarget.classList.add('pointer-events-none', 'opacity-60');
    this.failureTarget.hidden = true;
    this.statusTarget.hidden = false;
    this.fileTarget.textContent = `${file.name} · ${this.#size(file.size)}`;
    this.#show('Leyendo el video…', null);

    const { duration, poster } = await this.#inspect(file);
    this.#show('Preparando la subida…', null);
    try {
      const signedId = await this.#upload(file, (percent) => this.#show(`Subiendo… ${percent} %`, percent));
      this.#hidden('file', signedId);
      if (duration) this.#hidden('duration_seconds', Math.round(duration));
      if (poster) {
        this.#show('Subiendo la portada…', 100);
        const posterId = await this.#upload(poster).catch(() => null);
        if (posterId) this.#hidden('poster', posterId);
      }
      this.inputTarget.removeAttribute('name');
      this.#ready('Listo. Revisa los datos y guarda.');
    } catch (error) {
      if (this.#storageRefused(error) && file.size <= FORM_MAX_BYTES && this.inputTarget.files.length) this.#sendWithForm(duration, poster);
      else this.#error(this.#reason(error), { retry: !String(error).startsWith('Error reading') });
    } finally {
      this.uploading = false;
      this.pickerTarget.classList.remove('pointer-events-none', 'opacity-60');
    }
  }

  #storageRefused(error) {
    return navigator.onLine && String(error).startsWith('Error storing');
  }

  #sendWithForm(duration, poster) {
    if (duration) this.#hidden('duration_seconds', Math.round(duration));
    this.inputTarget.name = `${this.paramValue}[file]`;
    if (poster) {
      const transfer = new DataTransfer();
      transfer.items.add(poster);
      const input = Object.assign(document.createElement('input'), { type: 'file', name: `${this.paramValue}[poster]`, hidden: true });
      input.dataset.videoUploadPoster = '';
      input.files = transfer.files;
      this.element.appendChild(input);
    }
    this.#ready('Video listo: se sube al guardar. Revisa los datos.');
  }

  #reason(error) {
    const text = String(error);
    const status = Number(text.match(/Status: (\d+)/)?.[1]);
    if (text.startsWith('Error reading')) return UNREADABLE;
    if (!navigator.onLine) return LOST_CONNECTION;
    if (text.startsWith('Error creating')) {
      if (!status) return LOST_CONNECTION;
      return `La app no aceptó el video (error ${status}). Recarga la página, entra otra vez si te lo pide e inténtalo de nuevo.`;
    }
    return `El almacenamiento no recibió el video${status ? ` (error ${status})` : ''}. Revisa tu internet e inténtalo otra vez; si se repite, avisa al administrador.`;
  }

  #forget() {
    this.file = null;
    this.inputTarget.name = `${this.paramValue}[file]`;
    ['file', 'poster', 'duration_seconds'].forEach((field) => {
      this.element.querySelector(`input[type=hidden][name="${this.paramValue}[${field}]"]`)?.remove();
    });
    this.element.querySelector('[data-video-upload-poster]')?.remove();
    this.previewTarget.hidden = true;
  }

  #size(bytes) {
    const mb = bytes / 1048576;
    return mb >= 1024 ? `${(mb / 1024).toFixed(1)} GB` : `${mb.toFixed(1)} MB`;
  }

  #withType(file) {
    const type = Object.values(TYPES).includes(file.type) ? file.type : TYPES[file.name.split('.').pop()?.toLowerCase()];
    if (!type) return null;
    return type === file.type ? file : new File([file], file.name, { type, lastModified: file.lastModified });
  }

  #inspect(file) {
    return new Promise((resolve) => {
      const url = URL.createObjectURL(file);
      const video = Object.assign(document.createElement('video'), { muted: true, playsInline: true, preload: 'metadata', src: url });
      let duration = null;
      const finish = (poster = null) => {
        clearTimeout(timer);
        URL.revokeObjectURL(url);
        video.removeAttribute('src');
        resolve({ duration, poster });
      };
      const timer = setTimeout(() => finish(), 10000);

      video.addEventListener('loadedmetadata', () => {
        duration = Number.isFinite(video.duration) ? video.duration : null;
        video.currentTime = Math.min(1, (duration || 2) / 3);
      }, { once: true });
      video.addEventListener('seeked', () => {
        if (!video.videoWidth) return finish();
        const scale = Math.min(1, 960 / video.videoWidth);
        const canvas = Object.assign(document.createElement('canvas'), {
          width: Math.round(video.videoWidth * scale),
          height: Math.round(video.videoHeight * scale),
        });
        canvas.getContext('2d').drawImage(video, 0, 0, canvas.width, canvas.height);
        canvas.toBlob((blob) => {
          if (this.hasPreviewTarget && blob) this.#preview(blob);
          finish(blob ? new File([blob], 'portada.jpg', { type: 'image/jpeg' }) : null);
        }, 'image/jpeg', 0.8);
      }, { once: true });
      video.addEventListener('error', () => finish(), { once: true });
    });
  }

  #preview(blob) {
    if (this.previewUrl) URL.revokeObjectURL(this.previewUrl);
    this.previewUrl = URL.createObjectURL(blob);
    this.previewTarget.src = this.previewUrl;
    this.previewTarget.hidden = false;
  }

  #upload(file, onProgress) {
    const delegate = {
      directUploadWillStoreFileWithXHR: (xhr) => {
        if (!onProgress) return;
        xhr.upload.addEventListener('progress', ({ loaded, total }) => {
          if (total) onProgress(Math.round((loaded / total) * 100));
        });
      },
    };
    return new Promise((resolve, reject) => {
      new DirectUpload(file, this.directUploadUrlValue, delegate).create((error, blob) => {
        error ? reject(error) : resolve(blob.signed_id);
      });
    });
  }

  #hidden(field, value) {
    const name = `${this.paramValue}[${field}]`;
    let input = this.element.querySelector(`input[type=hidden][name="${name}"]`);
    if (!input) {
      input = Object.assign(document.createElement('input'), { type: 'hidden', name });
      this.element.appendChild(input);
    }
    input.value = value;
  }

  #lockSubmit(locked) {
    if (!this.hasSubmitTarget) return;
    this.submitTarget.disabled = locked;
  }

  #show(text, percent) {
    this.messageTarget.textContent = text;
    this.barTarget.dataset.indeterminate = percent === null ? 'true' : 'false';
    this.fillTarget.style.width = percent === null ? '40%' : `${percent}%`;
    this.hintTarget.textContent = text;
  }

  #ready(text) {
    this.#show(text, 100);
    this.hintTarget.textContent = '';
    this.#lockSubmit(false);
  }

  #error(text, { retry = false } = {}) {
    if (!retry) this.inputTarget.value = '';
    this.statusTarget.hidden = true;
    this.failureTarget.hidden = false;
    this.reasonTarget.textContent = text;
    this.retryTarget.hidden = !retry;
    this.hintTarget.textContent = this.requiredValue ? 'El video no se subió: mira el aviso de arriba.' : 'El video nuevo no se subió: si guardas, queda el actual.';
    if (retry) this.inputTarget.removeAttribute('name');
    this.#lockSubmit(this.requiredValue);
    this.failureTarget.scrollIntoView({ block: 'center' });
  }
}
