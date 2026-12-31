const KEY = 'fsy:task-checks';
export const CHECK_EVENT = 'fsy:task-check';

function readAll() {
  try {
    return JSON.parse(localStorage.getItem(KEY)) || {};
  } catch {
    return {};
  }
}

const writeAll = (checks) => localStorage.setItem(KEY, JSON.stringify(checks));
const keyFor = (owner, url) => `${owner} ${url}`;

export const readCheck = (owner, url) => readAll()[keyFor(owner, url)];

export function forgetSentChecks() {
  writeAll(Object.fromEntries(Object.entries(readAll()).filter(([, check]) => check.pending)));
}

export function markTask(owner, url, done) {
  try {
    writeAll({ ...readAll(), [keyFor(owner, url)]: { owner, url, done, version: '', pending: true } });
  } catch {
  }
  window.dispatchEvent(new CustomEvent(CHECK_EVENT, { detail: { url, done } }));
  return sendCheck(owner, url);
}

const sending = new Map();

function sendCheck(owner, url) {
  const key = keyFor(owner, url);
  if (!sending.has(key)) sending.set(key, deliver(owner, url).finally(() => sending.delete(key)));
  return sending.get(key);
}

async function deliver(owner, url) {
  for (let check = readCheck(owner, url); check?.pending; check = readCheck(owner, url)) {
    const saved = await put(url, check.done);
    if (!saved) return;

    const { [keyFor(owner, url)]: latest, ...rest } = readAll();
    if (saved.gone) writeAll(rest);
    else if (latest.done === check.done) writeAll({ ...rest, [keyFor(owner, url)]: { ...latest, version: saved.version, pending: false } });
  }
}

async function put(url, done) {
  try {
    const response = await fetch(url, {
      method: 'PUT', credentials: 'same-origin', keepalive: true, redirect: 'error',
      headers: {
        Accept: 'application/json', 'Content-Type': 'application/json',
        'X-CSRF-Token': document.querySelector('meta[name=csrf-token]')?.content || '',
      },
      body: JSON.stringify({ done }),
    });
    if (response.status === 404) return { gone: true };
    return response.ok ? await response.json() : null;
  } catch {
    return null;
  }
}

export async function flushChecks(owner) {
  for (const check of Object.values(readAll())) {
    if (check.owner === owner && check.pending) await sendCheck(owner, check.url);
  }
}
