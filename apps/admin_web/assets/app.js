// The frame around the views: navigation, addresses and the state of the session.
// Views live in views/, shared parts in ui.js, everything about the API in api.js.

import {
  ApiError, api, loadMe, onGate, session,
} from './api.js';
import { roleName } from './format.js';
import { forgetRecoveryCodes } from './mfa.js';
import { forgetNames } from './names.js';
import {
  announce, button, closeDialogs, errorText, h, icon, noAccess, toast,
} from './ui.js';
import { adminDetail, admins } from './views/admins.js';
import { audit } from './views/audit.js';
import { overview } from './views/overview.js';
import { registrations } from './views/registrations.js';
import { security } from './views/security.js';
import { setup } from './views/setup.js';
import { signIn } from './views/signin.js';
import { userDetail, users } from './views/users.js';

// `needs` is the permission without which the page has nothing to show. The
// server decides; hiding a page only avoids dead ends.
const PAGES = [
  { path: 'overview', label: 'Overview', icon: 'overview', needs: 'metrics.read', view: overview },
  { path: 'users', label: 'Users', icon: 'users', needs: 'users.read', view: users, detail: userDetail },
  { path: 'registrations', label: 'Registrations', icon: 'mail', needs: 'users.read', view: registrations },
  { path: 'audit', label: 'Audit log', icon: 'log', needs: 'audit.read', view: audit },
  { path: 'admins', label: 'Admins', icon: 'admins', needs: 'admin.users.read', view: admins, detail: adminDetail },
  { path: 'security', label: 'My security', icon: 'key', view: security },
];

const root = document.getElementById('app');
const allowed = (page) => !page.needs || session.can(page.needs);

let shell = null;
let shown = null; // { key, controller, update }
let expiryTimers = [];
let settingUp = false; // The first sign-in is open; it must not be interrupted.
let opened = false; // Something was shown before, so focus may move.

function parseHash() {
  const [path, search = ''] = window.location.hash.replace(/^#\/?/, '').split('?');
  const [name, id = ''] = path.split('/');
  let decoded = id;
  try {
    decoded = decodeURIComponent(id);
  } catch {
    // A damaged link: the server will say that it does not exist.
  }
  return { name, id: decoded, query: Object.fromEntries(new URLSearchParams(search)) };
}

function toHash(name, query) {
  const params = new URLSearchParams(Object.entries(query).filter(([, value]) => value !== '' && value !== undefined && value !== null));
  if (params.get('page') === '1') params.delete('page');
  const text = params.toString();
  return `#/${name}${text ? `?${text}` : ''}`;
}

function leave() {
  shown?.controller.abort();
  shown = null;
}

// ---- Frame -----------------------------------------------------------------

function brand() {
  return h('div', { class: 'brand' },
    h('img', { src: new URL('./logo.png', import.meta.url).href, alt: '', width: '36', height: '36' }),
    h('span', null, 'Cotton ', h('span', { class: 'muted' }, 'admin')));
}

function buildShell() {
  const links = PAGES.filter(allowed).map((page) => h('li', null,
    h('a', { href: `#/${page.path}`, 'data-page': page.path }, icon(page.icon), page.label)));
  const nav = h('nav', { id: 'nav', 'aria-label': 'Main' }, h('ul', null, links),
    h('div', { class: 'account' },
      h('p', null, h('strong', null, session.me.username), h('span', { class: 'muted small' }, roleName(session.me.role))),
      button('Sign out', { iconName: 'out', onclick: signOut })));
  const menu = h('button', { type: 'button', class: 'btn menu', 'aria-expanded': 'false', 'aria-controls': 'nav' }, icon('menu'), h('span', null, 'Menu'));
  const side = h('div', { class: 'side' }, h('div', { class: 'topbar' }, brand(), menu), nav);
  const main = h('main', { id: 'main', tabindex: '-1' });

  const setMenu = (open) => {
    side.classList.toggle('open', open);
    menu.setAttribute('aria-expanded', String(open));
    menu.replaceChildren(icon(open ? 'cross' : 'menu'), h('span', null, open ? 'Close' : 'Menu'));
  };
  menu.addEventListener('click', () => setMenu(!side.classList.contains('open')));
  side.addEventListener('keydown', (event) => {
    if (event.key === 'Escape' && side.classList.contains('open')) {
      setMenu(false);
      menu.focus();
    }
  });
  nav.addEventListener('click', (event) => { if (event.target.closest('a')) setMenu(false); });

  root.replaceChildren(h('a', {
    class: 'skip', href: '#main', onclick: (event) => { event.preventDefault(); main.focus(); },
  }, 'Skip to content'), side, main);
  root.className = 'shell';
  shell = { main, nav };
}

/** A page without navigation: signing in and the first sign-in. */
function showAlone(screen) {
  leave();
  shell = null;
  root.className = 'alone';
  root.replaceChildren(h('header', { class: 'topbar' }, brand(), session.token && button('Sign out', { iconName: 'out', onclick: signOut })),
    h('main', { id: 'main' }, screen.view));
  document.title = `${screen.title} · Cotton admin`;
  window.scrollTo(0, 0);
  screen.focus();
  opened = true;
}

// ---- Navigation ------------------------------------------------------------

function route() {
  if (!session.me) return;
  if (session.me.passwordChangeRequired || session.me.mfaEnrollmentRequired) {
    showSetup();
    return;
  }
  const { name, id, query } = parseHash();
  const page = PAGES.find((item) => item.path === name);
  if (!page || (id && !page.detail)) {
    // `replace` keeps the back button working.
    window.location.replace(`#/${PAGES.find(allowed).path}`);
    return;
  }
  if (!shell) buildShell();

  const key = `${name}/${id}`;
  if (shown?.key === key && shown.update) {
    shown.update(query);
    return;
  }
  leave();
  const controller = new AbortController();
  shell.nav.querySelectorAll('a').forEach((link) => {
    if (link.dataset.page === name) link.setAttribute('aria-current', 'page');
    else link.removeAttribute('aria-current');
  });

  let screen;
  if (!allowed(page)) {
    screen = { title: page.label, view: [h('h1', { tabindex: '-1' }, page.label), noAccess(page.label === 'Overview' ? 'the overview' : `“${page.label}”`)] };
  } else {
    screen = (id ? page.detail : page.view)({
      id, query, signal: controller.signal, go: (next, { replace = false } = {}) => {
        const hash = toHash(name, next);
        // Searching for the same thing again means "check again".
        if (hash === window.location.hash) route();
        else if (replace) window.location.replace(hash);
        else window.location.hash = hash;
      },
    });
  }
  shown = { key, controller, update: screen.update };
  shell.main.replaceChildren(...[screen.view].flat().filter(Boolean));
  if (!id) document.title = `${screen.title} · Cotton admin`;
  window.scrollTo(0, 0);
  // Tells a screen reader that the page changed; not on the very first load.
  if (opened) shell.main.querySelector('h1')?.focus({ preventScroll: true });
  opened = true;
}

// ---- Session ---------------------------------------------------------------

function showSignIn(message) {
  // The address stays, so signing in again continues at the same place.
  settingUp = false;
  expiryTimers.forEach(clearTimeout);
  closeDialogs();
  session.clear();
  forgetNames();
  forgetRecoveryCodes();
  document.getElementById('toast').replaceChildren();
  showAlone(signIn({ message, onsignedin: enter }));
  if (message) announce(`${message.title}. ${message.text}`);
}

function showExpired() {
  if (!session.token) return;
  showSignIn({ tone: 'warn', title: 'Your session has ended', text: 'Sign in again to continue where you were.' });
}

function showSetup() {
  settingUp = true;
  closeDialogs();
  showAlone(setup({
    ondone: () => {
      settingUp = false;
      route();
    },
  }));
}

async function signOut() {
  // Signed out here at once; the server is told in the background.
  const done = api('/auth/logout', { method: 'POST' }).then(() => true, () => false);
  showSignIn({ tone: 'good', title: 'You are signed out', text: 'Close this tab if others use this computer.' });
  window.history.replaceState(null, '', window.location.pathname);
  if (!(await done)) toast('The server could not be told that you signed out. Your session there ends by itself soon.', 'warn');
}

function watchExpiry() {
  expiryTimers.forEach(clearTimeout);
  const left = session.expiresAt && session.expiresAt - Date.now();
  if (!left) return;
  expiryTimers = [setTimeout(showExpired, Math.max(0, left))];
  if (left > 150000) expiryTimers.push(setTimeout(() => toast('You will be signed out in 2 minutes. Finish what you are doing.', 'warn'), left - 120000));
}

/** Loads who is signed in and opens the page in the address. */
async function enter() {
  await loadMe();
  watchExpiry();
  route();
}

onGate((what) => {
  if (what === 'expired') showExpired();
  else if (session.me && !settingUp) {
    // The account changed on the server, for example its password was reset.
    loadMe().then(route, () => {});
  }
});

window.addEventListener('hashchange', () => {
  if (!settingUp) route();
});

async function start() {
  if (!session.token) {
    showSignIn();
    return;
  }
  try {
    await enter();
  } catch (error) {
    if (!session.token) return; // Already back at the sign-in page.
    if (!(error instanceof ApiError)) console.error(error);
    root.className = 'alone';
    root.replaceChildren(h('main', { class: 'state' }, icon('alert'), h('h1', { class: 'state-title' }, 'Could not open the console'),
      h('p', { class: 'muted' }, errorText(error)),
      h('div', { class: 'actions center' }, button('Try again', { kind: 'primary', onclick: start }), button('Sign out', { onclick: signOut }))));
  }
}

start();
