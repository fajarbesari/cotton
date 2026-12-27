import {
  api, apiBase, isLocal, session, setApiBase,
} from '../api.js';
import { usesCode } from '../mfa.js';
import {
  announce, busy, button, codeField, errorText, field, h, icon, notice, validate,
} from '../ui.js';
import { passkeyError, passkeysSupported, usePasskey } from '../webauthn.js';

let passkeysOn = null;

/**
 * Whether the server takes passkeys. There is no endpoint that says so, but an
 * empty request is refused in a different way when they are off. It names no
 * account, so it reveals nothing about one.
 */
async function serverTakesPasskeys() {
  if (!passkeysSupported) return false;
  if (passkeysOn === null) {
    try {
      await api('/auth/passkey/login/options', { method: 'POST', body: {} });
      passkeysOn = false;
    } catch (error) {
      if (error.status !== 400 && error.status !== 404 && error.status !== 503) return false;
      passkeysOn = error.status === 400;
    }
  }
  return passkeysOn;
}

/**
 * Sign-in. The server asks for a code only after the right password. It gives
 * the same answer for a wrong password, an unknown account and a wrong code, so
 * this never says which one it was.
 */
export function signIn({ message, onsignedin }) {
  const username = field('Username', {
    iconName: 'user', autocomplete: 'username', autocapitalize: 'off', spellcheck: 'false',
  });
  const password = field('Password', { type: 'password', iconName: 'lock', autocomplete: 'current-password' });
  const code = codeField('Authenticator or recovery code', 'Leave this empty if your account does not use two-step sign-in.');
  const passkey = button('Use a passkey instead', { iconName: 'key', hidden: true });
  const second = h('div', { class: 'stack', hidden: true }, code);
  const reveal = button('I also have a code or passkey', { kind: 'link', 'aria-expanded': 'false' });
  const problem = h('div', { 'aria-live': 'assertive' });
  const submit = button('Sign in', { kind: 'primary wide', type: 'submit', iconName: 'out' });
  const server = isLocal && field('API address', { value: apiBase(), type: 'url', help: 'Only offered on this computer, for development.' });

  function showSecondStep() {
    second.hidden = false;
    reveal.hidden = true;
    serverTakesPasskeys().then((on) => { passkey.hidden = !on; });
  }
  reveal.addEventListener('click', () => {
    showSecondStep();
    code.input.focus();
  });

  function filled() {
    if (server) setApiBase(server.input.value);
    problem.replaceChildren();
    return validate([
      [username, !username.input.value.trim() && 'Enter your username.'],
      [password, !password.input.value && 'Enter your password.'],
    ]);
  }

  function refused(error) {
    code.input.value = '';
    const hadSecondStep = !second.hidden;
    showSecondStep();
    if (error.code === 'mfa_code_required') {
      problem.replaceChildren(notice('info', 'Enter your code',
        'Use the current code from your authenticator app, or a recovery code.'));
      code.input.focus();
    } else if (error.code === 'invalid_credentials') {
      problem.replaceChildren(notice('bad', 'Could not sign you in', hadSecondStep
        ? 'Check your username, password and code. Each code works only once, so if you just used one, wait for the next.'
        : 'Check your username and password. If your account uses two-step sign-in, also enter a code below.'));
      (hadSecondStep ? password : code).input.focus();
    } else {
      // The API is only there when the console is turned on.
      const off = error.status === 404 && !error.code;
      problem.replaceChildren(notice('bad', off ? 'The admin console is turned off' : 'Could not sign you in',
        off ? 'Set ADMIN_CONSOLE_ENABLED=true on the server to use it.' : errorText(error)));
    }
  }

  async function finish(data, withCode) {
    password.input.value = '';
    code.input.value = '';
    if (withCode) usesCode.set(true);
    session.start(data.accessToken, data.expiresInSeconds);
    announce('Signed in');
    await onsignedin();
  }

  const form = h('form', { novalidate: true, class: 'stack' },
    problem, username, password, second, reveal, submit, passkey,
    server && h('details', null, h('summary', null, 'Developer settings'), server));

  form.addEventListener('submit', async (event) => {
    event.preventDefault();
    if (submit.disabled || !filled()) return;
    const otp = code.input.value.trim();
    try {
      await busy(submit, 'Signing in…', async () => {
        const data = await api('/auth/login', {
          method: 'POST',
          body: { username: username.input.value.trim(), password: password.input.value, ...(otp ? { otp } : {}) },
        });
        await finish(data, Boolean(otp) && data.mfa_required === true);
      });
    } catch (error) {
      refused(error);
    }
  });

  passkey.addEventListener('click', async () => {
    if (!filled()) return;
    try {
      await busy(passkey, 'Waiting for your passkey…', async () => {
        const start = await api('/auth/passkey/login/options', {
          method: 'POST',
          body: { username: username.input.value.trim(), password: password.input.value },
        });
        const credential = await usePasskey(start.options);
        const data = await api('/auth/passkey/login/verify', {
          method: 'POST',
          body: { pendingLoginId: start.pendingLoginId, challengeId: start.challengeId, credential },
        });
        await finish(data, true);
      });
    } catch (error) {
      const text = passkeyError(error);
      if (text) problem.replaceChildren(notice('warn', null, text));
      else refused(error);
    }
  });

  if (usesCode.get()) showSecondStep();

  const view = h('div', { class: 'auth' },
    h('div', { class: 'auth-icon' }, icon('admins')),
    h('h1', { tabindex: '-1' }, 'Admin sign-in'),
    h('p', { class: 'muted lead' }, 'For people who run this Cotton server. This is not your notes account.'),
    message && notice(message.tone, message.title, message.text),
    form,
    h('p', { class: 'muted small center' }, 'Notes are end-to-end encrypted. This console cannot read them.'));
  return { view, title: 'Sign in', focus: () => username.input.focus() };
}
