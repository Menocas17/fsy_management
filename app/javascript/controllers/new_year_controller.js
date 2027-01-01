import { Controller } from '@hotwired/stimulus';

const FIRST_LOOK_MS = 500;
const LOOK_AGAIN_MS = 400;
const OPEN_MS = 8000;
const PHONE = '(max-width: 47.99rem)';
const COLORS = ['--color-sun', '--color-cat-blue', '--color-cat-green', '--color-cat-rose', '--color-cat-indigo', '--color-surface'];
const BURSTS_MS = [250, 900, 1700, 2600];
const GRAVITY = 900;

export default class extends Controller {
  static targets = ['canvas'];
  static values = { owner: String, until: String };

  connect() {
    if (document.documentElement.hasAttribute('data-turbo-preview') || this.seen || this.over) return;

    this.timer = setTimeout(() => this.open(), FIRST_LOOK_MS);
  }

  disconnect() {
    this.stop();
  }

  get key() {
    return `fsy:new-year-2027:${this.ownerValue}`;
  }

  get seen() {
    try {
      return localStorage.getItem(this.key) !== null;
    } catch (e) {
      return true;
    }
  }

  // La copia sin conexión de una página puede abrirse días después.
  get over() {
    return Date.now() >= Date.parse(this.untilValue);
  }

  get busy() {
    return document.documentElement.dataset.installPrompt || document.querySelector('dialog[open], .tour') || this.tourComing;
  }

  get tourComing() {
    const tour = document.querySelector('[data-controller="tour"]');
    if (tour?.dataset.tourAutostartValue !== 'true' || !window.matchMedia(PHONE).matches) return false;
    try {
      return sessionStorage.getItem('fsy:tour:dismissed') !== '1';
    } catch (e) {
      return false;
    }
  }

  get calm() {
    return document.documentElement.classList.contains('reduce-motion') || window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  }

  open() {
    if (this.seen || this.over) return;
    if (this.busy || document.hidden) {
      this.timer = setTimeout(() => this.open(), LOOK_AGAIN_MS);
      return;
    }

    try {
      localStorage.setItem(this.key, '1');
    } catch (e) {
    }
    this.element.showModal();
    this.timer = setTimeout(() => this.close(), OPEN_MS);
    if (!this.calm) this.celebrate();
  }

  close() {
    this.element.close();
  }

  stop() {
    clearTimeout(this.timer);
    cancelAnimationFrame(this.frame);
  }

  celebrate() {
    const canvas = this.canvasTarget;
    const { width, height } = this.element.getBoundingClientRect();
    const scale = Math.min(window.devicePixelRatio || 1, 2);
    canvas.width = width * scale;
    canvas.height = height * scale;
    this.pen = canvas.getContext('2d');
    this.size = { width, height, scale };

    const styles = getComputedStyle(this.element);
    this.colors = COLORS.map((name) => styles.getPropertyValue(name).trim()).filter(Boolean);
    this.pieces = [];
    this.bursts = [...BURSTS_MS];
    this.startedAt = this.lastAt = performance.now();
    this.frame = requestAnimationFrame((now) => this.draw(now));
  }

  burst() {
    const { width, height } = this.size;
    const count = width < 768 ? 45 : 80;
    [0, 1].forEach((side) => {
      for (let i = 0; i < count; i += 1) {
        const angle = (50 + Math.random() * 35) * (Math.PI / 180);
        const speed = Math.sqrt(2 * GRAVITY * height) * (0.55 + Math.random() * 0.6);
        this.pieces.push({
          x: side * width,
          y: height,
          vx: Math.cos(angle) * speed * (side ? -1 : 1) * Math.min(1, width / height + 0.25),
          vy: -Math.sin(angle) * speed,
          size: 7 + Math.random() * 6,
          round: Math.random() < 0.3,
          turn: Math.random() * Math.PI,
          spin: (Math.random() - 0.5) * 9,
          color: this.colors[Math.floor(Math.random() * this.colors.length)],
        });
      }
    });
  }

  draw(now) {
    const step = Math.min((now - this.lastAt) / 1000, 0.05);
    this.lastAt = now;
    while (this.bursts.length && now - this.startedAt >= this.bursts[0]) {
      this.bursts.shift();
      this.burst();
    }

    const { pen, size } = this;
    pen.setTransform(size.scale, 0, 0, size.scale, 0, 0);
    pen.clearRect(0, 0, size.width, size.height);
    this.pieces = this.pieces.filter((piece) => piece.vy < 0 || piece.y < size.height + 20);
    this.pieces.forEach((piece) => this.drawPiece(piece, step));
    if (this.bursts.length || this.pieces.length) this.frame = requestAnimationFrame((next) => this.draw(next));
  }

  drawPiece(piece, step) {
    const { pen } = this;
    piece.vx *= 1 - 0.5 * step;
    piece.vy = Math.min(piece.vy + GRAVITY * step, 260);
    piece.x += piece.vx * step;
    piece.y += piece.vy * step;
    piece.turn += piece.spin * step;

    pen.save();
    pen.translate(piece.x, piece.y);
    pen.rotate(piece.turn);
    pen.scale(1, Math.cos(piece.turn * 1.7));
    pen.fillStyle = piece.color;
    pen.beginPath();
    if (piece.round) pen.arc(0, 0, piece.size / 2, 0, Math.PI * 2);
    else pen.rect(-piece.size / 2, -piece.size / 3, piece.size, piece.size * 0.66);
    pen.fill();
    pen.restore();
  }
}
