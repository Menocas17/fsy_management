const CACHE = 'fsy-manuals';
export const KEPT_EVENT = 'fsy:manual-kept';

export const canKeepCopies = () => 'caches' in window && 'serviceWorker' in navigator;

const pathFor = (kind) => `/manuales/${kind}/copia`;
const keyFor = ({ kind, version }) => `${pathFor(kind)}?v=${encodeURIComponent(version)}`;

export async function findCopy(manual) {
  if (!canKeepCopies()) return undefined;
  return (await caches.open(CACHE)).match(keyFor(manual));
}

export async function findAnyCopy(kind) {
  if (!canKeepCopies()) return undefined;
  return (await caches.open(CACHE)).match(pathFor(kind), { ignoreSearch: true });
}

export async function storeCopy(manual, body) {
  const cache = await caches.open(CACHE);
  await cache.put(keyFor(manual), new Response(body, { headers: { 'Content-Type': 'application/pdf' } }));
  const kept = new URL(keyFor(manual), location.origin).href;
  for (const request of await cache.keys(pathFor(manual.kind), { ignoreSearch: true })) {
    if (request.url !== kept) await cache.delete(request);
  }
}

export async function keepCopy(manual, body) {
  await storeCopy(manual, body);
  navigator.storage?.persist?.().catch(() => {});
  window.dispatchEvent(new CustomEvent(KEPT_EVENT));
}

export async function dropCopiesExcept(kinds) {
  const cache = await caches.open(CACHE);
  for (const request of await cache.keys()) {
    if (!kinds.some((kind) => new URL(request.url).pathname === pathFor(kind))) await cache.delete(request);
  }
}

export async function downloadManual({ pdf, size }, onProgress = () => {}) {
  const response = await fetch(pdf);
  if (!response.ok) throw new Error(`El PDF respondió ${response.status}`);

  const reader = response.body.getReader();
  const chunks = [];
  let received = 0;
  for (let part = await reader.read(); !part.done; part = await reader.read()) {
    chunks.push(part.value);
    received += part.value.length;
    onProgress(Math.min(received / size, 1));
  }
  if (received !== size) throw new Error('El PDF llegó incompleto');
  return new Blob(chunks);
}
