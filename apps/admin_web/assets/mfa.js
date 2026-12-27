// Setting up two-step sign-in and showing recovery codes. Used by the first
// sign-in and by My security. Secrets only ever live in these elements.

import { api, session } from './api.js';
import { qrPath } from './qr.js';
import {
  busy, button, codeField, copyRow, copyText, errorText, h, notice, saveFile, svg, validate,
} from './ui.js';

const USES_CODE = 'cotton_admin_uses_code';

/** Whether to show the code field at once when signing in on this device. */
export const usesCode = {
  get: () => localStorage.getItem(USES_CODE) === '1',
  set: (value) => (value ? localStorage.setItem(USES_CODE, '1') : localStorage.removeItem(USES_CODE)),
};

function qrCode(link) {
  const { path, size } = qrPath(link);
  return svg('svg', {
    class: 'qr', viewBox: `0 0 ${size} ${size}`, role: 'img', 'aria-label': 'QR code for your authenticator app', 'shape-rendering': 'crispEdges',
  }, svg('rect', { width: size, height: size, fill: '#fff' }), svg('path', { d: path, fill: '#031427' }));
}

/**
 * Asks for a new key and a first code. Calls `ondone(recoveryCodes)`. Replacing
 * an authenticator that is already on needs a code from it first.
 */
export function mfaSetup({ ondone }) {
  const box = h('div', { class: 'stack' });
  const problem = h('div', { 'aria-live': 'assertive' });
  const old = session.me?.mfaEnabled
    ? codeField('Code from your current app', 'Or one of your recovery codes, if you no longer have the old phone.') : null;
  const start = button('Show my setup key', { kind: 'primary' });
  start.addEventListener('click', async () => {
    problem.replaceChildren();
    if (old && !validate([[old, !old.input.value.trim() && 'Enter a code.']])) return;
    try {
      const data = await busy(start, 'Preparing…', () => api('/auth/mfa/enroll', {
        method: 'POST', body: old ? { code: old.input.value.trim() } : {},
      }));
      showKey(data);
    } catch (error) {
      const staleCode = error.code === 'invalid_credentials' || error.code === 'invalid_code' || error.code === 'mfa_code_replayed';
      if (old && staleCode) {
        old.input.value = '';
        old.input.focus();
      }
      problem.replaceChildren(notice('bad', 'Could not start the setup', staleCode
        ? 'That code did not work. Each code works only once. If you just used a code, wait for your authenticator app to show a new 6-digit code (they change about every 30 seconds), then try again.'
        : errorText(error)));
    }
  });
  box.append(
    h('p', { class: 'muted' }, 'You need an authenticator app on your phone, such as Google Authenticator, Microsoft Authenticator or 1Password. The key is shown once, so have the app ready.'),
    ...(old ? [old] : []),
    problem,
    h('div', { class: 'actions' }, start),
  );

  function showKey(data) {
    // The server writes spaces as "+", which some apps show literally.
    const link = String(data.otpauth_uri ?? '').replace(/\+/g, '%20');
    let picture;
    try {
      picture = qrCode(link);
    } catch {
      picture = notice('info', null, 'This key does not fit in a QR code. Type it in instead.');
    }
    const code = codeField('Code from the app', 'The 6 digits the app shows for this account.');
    code.input.setAttribute('inputmode', 'numeric');
    const failed = h('div', { 'aria-live': 'assertive' });
    const confirm = button('Turn on two-step sign-in', { kind: 'primary', type: 'submit' });
    const form = h('form', { novalidate: true, class: 'stack' }, code, failed, h('div', { class: 'actions' }, confirm));
    form.addEventListener('submit', async (event) => {
      event.preventDefault();
      failed.replaceChildren();
      const value = code.input.value.replace(/\s/g, '');
      if (!validate([[code, !/^\d{6}$/.test(value) && 'Enter the 6 digits from the app.']])) return;
      try {
        const result = await busy(confirm, 'Checking…', () => api('/auth/mfa/confirm', { method: 'POST', body: { code: value } }));
        usesCode.set(true);
        ondone(result.recovery_codes ?? []);
      } catch (error) {
        code.input.value = '';
        code.input.focus();
        failed.replaceChildren(notice('bad', null, errorText(error)));
      }
    });
    box.replaceChildren(
      h('ol', { class: 'steps' },
        h('li', null, h('strong', null, 'Add Cotton to your authenticator app'),
          h('p', { class: 'muted' }, 'Scan this code with the app.'),
          h('div', { class: 'qr-row' }, picture, h('div', { class: 'stack' },
            h('p', null, 'Cannot scan? Type this key into the app:'),
            copyRow(String(data.secret_base32 ?? '').replace(/(.{4})(?=.)/g, '$1 '), 'the key'),
            h('p', { class: 'muted small' }, 'Account name: ', data.account ?? session.me?.username ?? ''),
            h('p', null, 'App on this device? ', h('a', { href: link }, 'Open it in the app'))))),
        h('li', null, h('strong', null, 'Enter the code it shows'), form)),
    );
    code.input.focus({ preventScroll: true });
  }
  return box;
}

const warnBeforeLeaving = (event) => event.preventDefault();

/** Shows recovery codes once; `ondone` runs after "I saved them". */
export function recoveryCodes(codes, { ondone, action = 'Continue' }) {
  window.addEventListener('beforeunload', warnBeforeLeaving);
  const text = codes.join('\n');
  const saved = h('input', { type: 'checkbox', id: 'codes-saved' });
  const next = button(action, { kind: 'primary', disabled: true });
  saved.addEventListener('change', () => { next.disabled = !saved.checked; });
  next.addEventListener('click', () => {
    window.removeEventListener('beforeunload', warnBeforeLeaving);
    ondone();
  });
  return h('div', { class: 'stack' },
    notice('warn', 'Save these recovery codes now', 'They are not shown again. Each one works once, and is the only way in if you lose your phone. Keep them in a password manager or on paper.'),
    h('ul', { class: 'codes', 'aria-label': 'Recovery codes' }, codes.map((code) => h('li', null, h('code', null, code)))),
    h('div', { class: 'actions' },
      button('Copy codes', { iconName: 'copy', onclick: () => copyText(text, 'the recovery codes') }),
      button('Download as text', { onclick: () => saveFile('cotton-admin-recovery-codes.txt', `Cotton admin recovery codes for ${session.me?.username ?? ''}\nEach code works once.\n\n${text}\n`, 'text/plain') })),
    h('label', { class: 'check', for: 'codes-saved' }, saved, h('span', null, 'I saved these codes somewhere safe')),
    h('div', { class: 'actions' }, next));
}

/** Navigation away from unsaved codes also ends the warning. */
export function forgetRecoveryCodes() {
  window.removeEventListener('beforeunload', warnBeforeLeaving);
}
