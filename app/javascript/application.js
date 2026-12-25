import '@hotwired/turbo-rails';
import 'controllers';

document.addEventListener('turbo:before-render', (event) => {
  if (event.detail.renderMethod === 'morph') return;

  event.detail.newBody.querySelectorAll('dialog[open]').forEach((dialog) => dialog.removeAttribute('open'));
});

// Chrome dispara beforeinstallprompt una sola vez, a veces antes de que conecte install_controller: se guarda aquí.
window.addEventListener('beforeinstallprompt', (event) => {
  event.preventDefault();
  window.fsyInstallPrompt = event;
  document.dispatchEvent(new CustomEvent('fsy:installable'));
});
window.addEventListener('appinstalled', () => {
  window.fsyInstallPrompt = null;
});

const PAGE_LOADING_DELAY = 400;
let pageLoadingTimer;

const stopPageLoading = () => {
  clearTimeout(pageLoadingTimer);
  delete document.documentElement.dataset.pageLoading;
};

document.addEventListener('turbo:visit', (event) => {
  stopPageLoading();
  if (event.detail.action === 'restore') return;

  pageLoadingTimer = setTimeout(() => (document.documentElement.dataset.pageLoading = ''), PAGE_LOADING_DELAY);
});
document.addEventListener('turbo:before-render', stopPageLoading);
document.addEventListener('turbo:load', stopPageLoading);
document.addEventListener('turbo:fetch-request-error', stopPageLoading);

let prefetchedVisit = false;
document.addEventListener('turbo:before-fetch-request', (event) => {
  if (event.detail.fetchOptions.headers['Turbo-Frame']) return;
  prefetchedVisit = Boolean(event.detail.fetchRequest);
});
document.addEventListener('turbo:load', () => {
  if (!prefetchedVisit) return;
  prefetchedVisit = false;
  const url = document.querySelector('meta[name="page-visit-url"]')?.content;
  if (!url) return;

  const token = document.querySelector('meta[name="csrf-token"]')?.content;
  const headers = token ? { 'X-CSRF-Token': token, Accept: 'application/json' } : { Accept: 'application/json' };
  const body = new URLSearchParams({ path: location.pathname + location.search, title: document.title });
  fetch(url, { method: 'POST', body, keepalive: true, headers }).catch(() => {});
});

let pressedNavLink = null;

const tourInProgress = () => {
  try {
    return sessionStorage.getItem('fsy:tour') !== null;
  } catch (e) {
    return false;
  }
};

document.addEventListener('pointerdown', (event) => {
  pressedNavLink = null;
  if (event.pointerType !== 'touch' || !event.isPrimary) return;

  const link = event.target.closest?.('a[data-bottom-nav-item][href]');
  if (!link || link.getAttribute('aria-current') === 'page' || tourInProgress()) return;

  pressedNavLink = link;
  window.Turbo.visit(link.href);
});

document.addEventListener(
  'click',
  (event) => {
    const link = pressedNavLink;
    pressedNavLink = null;
    if (link && event.target.closest?.('a') === link) event.preventDefault();
  },
  true
);

const syncPushSubscription = async () => {
  const url = document.querySelector('meta[name="push-subscription-url"]')?.content;
  if (!url || !('serviceWorker' in navigator) || !('Notification' in window)) return;
  if (Notification.permission !== 'granted') return;
  try {
    if (sessionStorage.getItem('fsy:push-synced')) return;
    const registration = await navigator.serviceWorker.getRegistration('/');
    const subscription = await registration?.pushManager.getSubscription();
    if (!subscription) return;

    const response = await fetch(url, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-CSRF-Token': document.querySelector('meta[name=csrf-token]')?.content,
      },
      body: JSON.stringify({ subscription: subscription.toJSON() }),
    });
    if (response.ok) sessionStorage.setItem('fsy:push-synced', '1');
  } catch (e) {
  }
};
document.addEventListener('turbo:load', () => setTimeout(syncPushSubscription, 3000), { once: true });
