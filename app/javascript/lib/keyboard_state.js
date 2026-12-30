// Ni Chrome ni Safari avisan que se abrió el teclado: se deduce de cuánto se achica lo visible.
const KEYBOARD_MIN_HEIGHT = 120;
const SETTLE_DELAY = 700;
const CLOSE_DELAY = 300;
const TAP_DELAY = 50;
const UNCOVERED = 0.4;
const ROOM_ABOVE = 72;
const NOT_TYPED = ['button', 'checkbox', 'color', 'file', 'hidden', 'image', 'radio', 'range', 'reset', 'submit'];

const root = document.documentElement;
const viewport = window.visualViewport;
const touch = window.matchMedia('(pointer: coarse)');
let width = 0;
let fullHeight = 0;
let timer;

const typing = () => {
  const field = document.activeElement;
  if (!field) return false;
  if (field.isContentEditable || field.tagName === 'TEXTAREA') return !field.readOnly;
  return field.tagName === 'INPUT' && !field.readOnly && !NOT_TYPED.includes(field.type);
};

const covered = () => {
  const height = viewport.height * viewport.scale;
  if (window.screen.width !== width) {
    width = window.screen.width;
    fullHeight = 0;
  }
  fullHeight = Math.max(fullHeight, height);
  return fullHeight - height > KEYBOARD_MIN_HEIGHT;
};

// Al cerrar el teclado Safari puede dejar corrida la página aunque no tenga a dónde deslizarse.
const settle = () => {
  if (root.scrollHeight <= root.clientHeight) window.scrollTo(0, 0);
};

const update = () => {
  clearTimeout(timer);
  const wasOpen = root.hasAttribute('data-keyboard-open');
  const open = root.toggleAttribute('data-keyboard-open', covered() && typing());
  if (wasOpen && !open) settle();
  if (open && !wasOpen) uncover();
};

// Si el teclado tapara el campo, el navegador correría la app entera: se desliza antes solo el contenido.
const uncover = () => {
  const field = document.activeElement;
  const main = field?.closest('main');
  if (!main || !typing() || field.closest('dialog')) return;

  const { top, bottom } = field.getBoundingClientRect();
  if (bottom > fullHeight * UNCOVERED) main.scrollBy(0, top - main.getBoundingClientRect().top - ROOM_ABOVE);
};

const updateIn = (delay) => {
  clearTimeout(timer);
  timer = setTimeout(update, delay);
};

const expect = () => {
  if (!touch.matches || !typing()) return;

  if (navigator.userActivation?.isActive || root.hasAttribute('data-keyboard-open')) {
    root.setAttribute('data-keyboard-open', '');
    setTimeout(uncover, TAP_DELAY);
  }
  updateIn(SETTLE_DELAY);
};

export function watchKeyboard() {
  if (!viewport) return;

  covered();
  viewport.addEventListener('resize', update);
  document.addEventListener('turbo:load', () => updateIn(CLOSE_DELAY));
  document.addEventListener('focusin', expect);
  // Con el teclado cerrado con «atrás» el campo sigue enfocado, y tocarlo lo abre sin otro focusin.
  document.addEventListener('click', ({ target }) => {
    if (target === document.activeElement && !root.hasAttribute('data-keyboard-open')) expect();
  });
  // Con espera: si el espacio de abajo se fuera al instante, la página correría bajo el dedo y el toque caería en otro botón.
  document.addEventListener('focusout', () => updateIn(CLOSE_DELAY));
}
