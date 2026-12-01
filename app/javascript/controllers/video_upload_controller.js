import { Controller } from '@hotwired/stimulus';
import { DirectUpload } from '@rails/activestorage';

const TYPES = { mp4: 'video/mp4', m4v: 'video/mp4', mov: 'video/quicktime', webm: 'video/webm' };

// Subir un video (videos/_form): al elegirlo lee su duración, saca una portada del propio video y lo sube directo
// a R2 (DirectUploadsController) con su barra; el formulario manda solo las referencias firmadas. A diferencia de
// los manuales, si la subida directa falla no se manda con el formulario: cientos de MB ahogarían al servidor.
export default class extends Controller {
  static targets = ['input', 'picker', 'status', 'bar', 'fill', 'message', 'submit', 'preview'];
  static values = { directUploadUrl: String, maxBytes: Number, required: Boolean };

  connect() {
    this.uploading = false;
    this.warnOnLeave = (event) => {
      if (!this.uploading) return;
      event.preventDefault();
      event.returnValue = '';
    };
    window.addEventListener('beforeunload', this.warnOnLeave);
    if (this.requiredValue) this.#lockSubmit(true);
  }

  disconnect() {
    window.removeEventListener('beforeunload', this.warnOnLeave);
  }

  async pick() {
    const picked = this.inputTarget.files[0];
    if (!picked) return;

    const file = this.#withType(picked);
    if (!file) return this.#error('Ese archivo no es un video MP4, MOV o WebM.');
    if (file.size > this.maxBytesValue) return this.#error(`El video pesa más de ${Math.round(this.maxBytesValue / 1073741824)} GB.`);

    this.uploading = true;
    this.#lockSubmit(true);
    this.pickerTarget.classList.add('pointer-events-none', 'opacity-60');
    this.statusTarget.hidden = false;
    this.barTarget.hidden = false;
    this.messageTarget.classList.remove('text-cat-rose-ink');
    this.#show('Leyendo el video…', null);

    const { duration, poster } = await this.#inspect(file);
    // Antes de subir, DirectUpload calcula la huella (MD5) del archivo entero: con unos GB tarda un rato sin porcentaje.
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
      this.#show('Listo. Revisa los datos y guarda.', 100);
      this.#lockSubmit(false);
    } catch {
      this.#error('No se pudo subir el video. Revisa la conexión e inténtalo otra vez.');
    } finally {
      this.uploading = false;
      this.pickerTarget.classList.remove('pointer-events-none', 'opacity-60');
    }
  }

  // Algunos navegadores no dicen el tipo de un .mov o .m4v: se deduce de la extensión.
  #withType(file) {
    const type = Object.values(TYPES).includes(file.type) ? file.type : TYPES[file.name.split('.').pop()?.toLowerCase()];
    if (!type) return null;
    return type === file.type ? file : new File([file], file.name, { type, lastModified: file.lastModified });
  }

  // La duración y una portada (un cuadro cerca del primer segundo). Si el navegador no sabe decodificar el video
  // (un HEVC en Chrome), no hay portada y la lista muestra un ícono.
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
    const name = `video[${field}]`;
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

  // percent null: sin porcentaje, la barra se queda en movimiento.
  #show(text, percent) {
    this.messageTarget.textContent = text;
    this.barTarget.dataset.indeterminate = percent === null ? 'true' : 'false';
    this.fillTarget.style.width = percent === null ? '40%' : `${percent}%`;
  }

  #error(text) {
    this.inputTarget.value = '';
    this.inputTarget.name = 'video[file]';
    this.statusTarget.hidden = false;
    this.barTarget.hidden = true;
    this.messageTarget.textContent = text;
    this.messageTarget.classList.add('text-cat-rose-ink');
    this.#lockSubmit(this.requiredValue && !this.element.querySelector('input[type=hidden][name="video[file]"]'));
  }
}
