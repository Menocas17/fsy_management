import { Controller } from '@hotwired/stimulus';

// En una cookie y no en localStorage: así el servidor ya dibuja el menú como se dejó.
const COOKIE = 'fsy_nav_closed';

export default class extends Controller {
  toggle(event) {
    const group = event.currentTarget.closest('[data-nav-group]');
    const open = group.dataset.open !== 'true';
    group.dataset.open = String(open);
    event.currentTarget.setAttribute('aria-expanded', String(open));
    group.querySelector('.nav-group-panel').inert = !open;

    const closed = new Set(this.closed());
    open ? closed.delete(group.dataset.navGroup) : closed.add(group.dataset.navGroup);
    document.cookie = `${COOKIE}=${[ ...closed ].join('.')}; path=/; max-age=31536000; samesite=lax`;
  }

  closed() {
    const match = document.cookie.match(new RegExp(`(?:^|; )${COOKIE}=([^;]*)`));
    return match && match[1] ? match[1].split('.') : [];
  }
}
