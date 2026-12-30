import { Controller } from '@hotwired/stimulus';
import { DirectUpload } from '@rails/activestorage';

export default class extends Controller {
  static targets = ['input', 'image', 'placeholder', 'status', 'empty', 'chosen'];
  static values = { maxSize: { type: Number, default: 1600 }, directUploadUrl: String, camera: { type: String, default: 'environment' } };

  connect() {
    this.form = this.inputTarget.form;
    this.fieldName = this.inputTarget.name;
    this.accept = this.inputTarget.accept;
    this.holdSubmit = this.#holdSubmit.bind(this);
    this.form?.addEventListener('submit', this.holdSubmit);
  }

  disconnect() {
    this.form?.removeEventListener('submit', this.holdSubmit);
    this.#revoke();
  }

  takePhoto() {
    this.fromCamera = true;
    this.inputTarget.click();
  }

  // Chrome en Android 14+ no ofrece la cámara sin «capture», y solo lo respeta si el campo acepta nada más imágenes.
  prepareSource() {
    if (this.fromCamera) this.inputTarget.setAttribute('capture', this.cameraValue);
    else this.inputTarget.removeAttribute('capture');
    this.inputTarget.accept = this.fromCamera ? 'image/*' : this.accept;
    this.fromCamera = false;
  }

  preview() {
    const [file] = this.inputTarget.files;
    if (!file) return;
    if (!file.type.startsWith('image/')) return this.#chooseOther(file);

    this.#revoke();
    this.objectUrl = URL.createObjectURL(file);
    this.imageTarget.src = this.objectUrl;
    this.imageTarget.classList.remove('hidden');
    if (this.hasPlaceholderTarget) this.placeholderTarget.classList.add('hidden');
    this.#toggleChosen(true);

    const attempt = (this.attempt = {});
    this.#useFileInput();

    const pending = this.#prepare(file, attempt).finally(() => {
      if (this.pending === pending) this.pending = null;
    });
    this.pending = pending;
  }

  clear() {
    this.attempt = {};
    this.pending = null;
    this.#revoke();
    this.#useFileInput();
    this.inputTarget.value = '';
    this.imageTarget.removeAttribute('src');
    this.imageTarget.classList.add('hidden');
    if (this.hasPlaceholderTarget) this.placeholderTarget.classList.remove('hidden');
    this.#status('');
    this.#toggleChosen(false);
  }

  #chooseOther(file) {
    this.attempt = {};
    this.pending = null;
    this.#revoke();
    this.#useFileInput();
    this.imageTarget.removeAttribute('src');
    this.imageTarget.classList.add('hidden');
    if (this.hasPlaceholderTarget) this.placeholderTarget.classList.remove('hidden');
    this.#toggleChosen(true);
    this.#status(file.name);
  }

  #toggleChosen(chosen) {
    this.emptyTargets.forEach((element) => element.classList.toggle('hidden', chosen));
    this.chosenTargets.forEach((element) => element.classList.toggle('hidden', !chosen));
  }

  async #prepare(file, attempt) {
    const smaller = await this.#downscale(file);
    if (attempt !== this.attempt) return;
    const chosen = smaller || file;

    if (this.directUploadUrlValue) {
      try {
        const signedId = await this.#upload(chosen, attempt);
        if (attempt !== this.attempt) return;
        this.#useSignedId(signedId);
        this.#status('Foto lista');
        return;
      } catch {
        if (attempt !== this.attempt) return;
        this.#status('');
      }
    }

    if (smaller && this.inputTarget.files[0] === file) this.#replace(smaller);
  }

  #upload(file, attempt) {
    this.#status('Subiendo foto…');
    const delegate = {
      directUploadWillStoreFileWithXHR: (xhr) => {
        xhr.upload.addEventListener('progress', ({ loaded, total }) => {
          if (attempt === this.attempt && total) this.#status(`Subiendo foto… ${Math.round((loaded / total) * 100)} %`);
        });
      }
    };

    return new Promise((resolve, reject) => {
      new DirectUpload(file, this.directUploadUrlValue, delegate).create((error, blob) => {
        error ? reject(error) : resolve(blob.signed_id);
      });
    });
  }

  #useSignedId(signedId) {
    this.hidden ||= Object.assign(document.createElement('input'), { type: 'hidden' });
    this.hidden.name = this.fieldName;
    this.hidden.value = signedId;
    this.inputTarget.after(this.hidden);
    this.inputTarget.removeAttribute('name');
  }

  #useFileInput() {
    this.hidden?.remove();
    this.inputTarget.name = this.fieldName;
  }

  async #holdSubmit(event) {
    if (!this.pending) return;

    event.preventDefault();
    event.stopImmediatePropagation();
    const submitter = event.submitter;
    this.dispatch('hold');
    await this.pending;
    this.form.requestSubmit(submitter);
  }

  async #downscale(file) {
    try {
      const bitmap = await createImageBitmap(file, { imageOrientation: 'from-image' });
      const scale = Math.min(1, this.maxSizeValue / Math.max(bitmap.width, bitmap.height));
      const width = Math.round(bitmap.width * scale);
      const height = Math.round(bitmap.height * scale);

      const canvas = document.createElement('canvas');
      canvas.width = width;
      canvas.height = height;
      const context = canvas.getContext('2d');
      context.fillStyle = '#fff'; // un PNG transparente pasado a JPEG quedaría con fondo negro
      context.fillRect(0, 0, width, height);
      context.drawImage(bitmap, 0, 0, width, height);
      bitmap.close();

      const blob = await new Promise((resolve) => canvas.toBlob(resolve, 'image/jpeg', 0.85));
      if (!blob || (scale === 1 && blob.size >= file.size)) return null;

      const name = file.name.replace(/\.[^.]+$/, '') + '.jpg';
      return new File([blob], name, { type: 'image/jpeg', lastModified: Date.now() });
    } catch {
      return null;
    }
  }

  #replace(file) {
    const transfer = new DataTransfer();
    transfer.items.add(file);
    this.inputTarget.files = transfer.files;
  }

  #status(text) {
    if (!this.hasStatusTarget) return;
    this.statusTarget.textContent = text;
    this.statusTarget.classList.toggle('hidden', !text);
  }

  #revoke() {
    if (this.objectUrl) URL.revokeObjectURL(this.objectUrl);
    this.objectUrl = null;
  }
}
