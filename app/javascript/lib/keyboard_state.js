// Ni Chrome ni Safari avisan que se abrió el teclado: se deduce de cuánto se achica lo visible.
const KEYBOARD_MIN_HEIGHT = 120;
const SETTLE_DELAY = 700;
const CLOSE_DELAY = 300;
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
};

const updateIn = (delay) => {
  clearTimeout(timer);
  timer = setTimeout(update, delay);
};

export function watchKeyboard() {
  if (!viewport) return;

  covered();
  viewport.addEventListener('resize', update);
  document.addEventListener('turbo:load', () => updateIn(CLOSE_DELAY));
  document.addEventListener('focusin', () => {
    if (!touch.matches || !typing()) return;

    if (navigator.userActivation?.isActive) root.setAttribute('data-keyboard-open', '');
    updateIn(SETTLE_DELAY);
  });
  // Con espera: si la barra volviera al instante, correría la página bajo el dedo y el toque caería en otro botón.
  document.addEventListener('focusout', () => updateIn(CLOSE_DELAY));
}
