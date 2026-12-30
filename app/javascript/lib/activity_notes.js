const KEY = 'fsy:activity-notes';
export const SAVED_EVENT = 'fsy:activity-note-saved';

function readAll() {
  try {
    return JSON.parse(localStorage.getItem(KEY)) || {};
  } catch {
    return {};
  }
}

function writeAll(notes) {
  localStorage.setItem(KEY, JSON.stringify(notes));
}

const keyFor = (owner, url) => `${owner} ${url}`;

export function readNote(owner, url) {
  return readAll()[keyFor(owner, url)];
}

export function writeNote(owner, url, note) {
  writeAll({ ...readAll(), [keyFor(owner, url)]: { owner, url, ...note } });
}

function dropNote(owner, url) {
  const { [keyFor(owner, url)]: _, ...rest } = readAll();
  writeAll(rest);
}

export function forgetSentNotes() {
  writeAll(Object.fromEntries(Object.entries(readAll()).filter(([, note]) => note.pending)));
}

const sending = new Map();

export function sendNote(owner, url) {
  const key = keyFor(owner, url);
  if (!sending.has(key)) sending.set(key, deliver(owner, url).finally(() => sending.delete(key)));
  return sending.get(key);
}

async function deliver(owner, url) {
  for (let note = readNote(owner, url); note?.pending; note = readNote(owner, url)) {
    const saved = await put(url, note);
    if (!saved) return false;
    if (saved.gone) {
      dropNote(owner, url);
      return true;
    }

    const latest = readNote(owner, url);
    if (latest.text === note.text) writeNote(owner, url, { text: saved.text, version: saved.version, pending: false });
    else writeNote(owner, url, { ...latest, version: saved.text === note.text ? saved.version : latest.version });
  }
  window.dispatchEvent(new CustomEvent(SAVED_EVENT, { detail: { url } }));
  return true;
}

async function put(url, { text, version }) {
  try {
    const response = await fetch(url, {
      method: 'PUT', credentials: 'same-origin', keepalive: true, redirect: 'error',
      headers: {
        Accept: 'application/json', 'Content-Type': 'application/json',
        'X-CSRF-Token': document.querySelector('meta[name=csrf-token]')?.content || '',
      },
      body: JSON.stringify({ note_text: text, base: version }),
    });
    if (response.status === 404) return { gone: true };
    return response.ok ? await response.json() : null;
  } catch {
    return null;
  }
}

export async function flushNotes(owner) {
  for (const note of Object.values(readAll())) {
    if (note.owner === owner && note.pending) await sendNote(owner, note.url);
  }
}
