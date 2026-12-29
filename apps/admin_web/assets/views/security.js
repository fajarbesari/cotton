import { api, loadMe, session } from '../api.js';
import { plural, roleName } from '../format.js';
import { forgetRecoveryCodes, mfaSetup, recoveryCodes, usesCode } from '../mfa.js';
import { passwordForm } from '../password.js';
import {
  askFirst, badge, button, card, codeField, errorText, field, fill, h, notice, pageHead, table, time, toast,
} from '../ui.js';
import { createPasskey, passkeyError, passkeysSupported } from '../webauthn.js';
import { sessionList, sessionName } from './users.js';

// The API wants a reason for every change. On one's own account the change
// explains itself, so nobody is asked to type one.
const OWN = 'Own account, from the admin console';

export function security({ signal }) {
  const { me } = session;
  const twoStep = h('div', { class: 'stack', tabindex: '-1' });
  const passkeys = h('div', { class: 'stack' });
  const sessions = h('div', { class: 'stack' });

  // ---- Two-step sign-in
  function showCodes(codes, done) {
    twoStep.replaceChildren(recoveryCodes(codes, {
      action: 'Done',
      ondone: async () => {
        await loadMe().catch(() => {});
        toast(done);
        showTwoStep();
        loadSessions();
      },
    }));
    twoStep.scrollIntoView({ block: 'nearest' });
    twoStep.focus({ preventScroll: true });
  }

  function setUp(done) {
    twoStep.replaceChildren(
      mfaSetup({ ondone: (codes) => showCodes(codes, done) }),
      h('div', null, button('Cancel', { kind: 'link', onclick: showTwoStep })),
    );
    twoStep.querySelector('input, button').focus();
  }

  function showTwoStep() {
    forgetRecoveryCodes();
    if (!session.me.mfaEnabled) {
      twoStep.replaceChildren(
        h('p', null, badge('Off', 'warn')),
        h('p', { class: 'muted' }, 'A stolen password is enough to get into your account. With this on, signing in also needs a code from your phone.'),
        h('div', { class: 'actions' }, button('Turn on two-step sign-in', { kind: 'primary', onclick: () => setUp('Two-step sign-in is on.') })),
      );
      // The button that led here is gone.
      if (document.activeElement === document.body) twoStep.querySelector('button').focus();
      return;
    }
    fill(twoStep, {
      what: 'two-step sign-in',
      signal,
      rows: 2,
      load: () => api('/auth/mfa/recovery-codes', { signal }),
      render: ({ remaining, required }) => [
        h('p', null, badge('On', 'good')),
        remaining <= 2
          ? notice('warn', remaining ? `Only ${plural(remaining, 'recovery code')} left` : 'No recovery codes left', 'Make new ones now, so you can still get in if you lose your phone.')
          : h('p', { class: 'muted' }, `You have ${plural(remaining, 'unused recovery code')}.`),
        h('div', { class: 'actions' },
          button('Make new recovery codes', { onclick: newCodes }),
          button('Use a new phone or app', { onclick: () => setUp('Your new authenticator app is set up.') }),
          !required && button('Turn off', { kind: 'danger', onclick: turnOff })),
        required && h('p', { class: 'muted small' }, 'This server requires two-step sign-in, so it cannot be turned off.'),
      ],
    });
  }

  const withCode = (options, path, extra = {}) => {
    const code = codeField();
    return askFirst({
      ...options,
      fields: [code],
      reason: false,
      check: () => [[code, !code.input.value.trim() && 'Enter a code.']],
      run: async () => {
        try {
          return await api(path, { method: 'POST', body: { code: code.input.value.trim(), reason: OWN, ...extra } });
        } catch (error) {
          // A code is single-use. If it was just used (common after setup) or
          // was wrong, clear it so the admin waits for a fresh 30-second code.
          if (error?.code === 'invalid_code' || error?.code === 'mfa_code_replayed') {
            code.input.value = '';
            code.input.focus();
          }
          throw error;
        }
      },
    });
  };

  async function newCodes() {
    const result = await withCode({
      title: 'Make new recovery codes?',
      effects: ['Your old recovery codes stop working.', 'Your other sessions end. You stay signed in here.'],
      confirm: 'Make new codes',
    }, '/auth/mfa/recovery-codes/regenerate');
    if (result) showCodes(result.recovery_codes ?? [], 'Your new recovery codes are ready.');
  }

  async function turnOff() {
    const result = await withCode({
      title: 'Turn off two-step sign-in?',
      target: me.username,
      effects: ['Your password alone will be enough to sign in.', 'Your recovery codes stop working and your other sessions end.'],
      confirm: 'Turn off',
      danger: true,
    }, '/auth/mfa/disable');
    if (!result) return;
    usesCode.set(false);
    await loadMe().catch(() => {});
    toast('Two-step sign-in is off.', 'warn');
    showTwoStep();
    loadSessions();
  }

  // ---- Passkeys
  function loadPasskeys() {
    return fill(passkeys, {
      what: 'passkeys',
      signal,
      rows: 1,
      load: () => api('/auth/passkey/credentials', { signal }).catch((error) => {
        if (error.code === 'passkeys_disabled') return { off: true };
        throw error;
      }),
      render: ({ off, items = [] }) => {
        if (off) return h('p', { class: 'muted' }, 'Passkeys are not turned on for this server.');
        const active = items.filter((item) => !item.revokedAt);
        return [
          active.length ? table('Your passkeys', ['Passkey', 'Added', 'Last used', ''], active.map((item) => ({
            cells: [
              h('span', { class: 'name' }, item.name || 'Unnamed passkey'), time(item.createdAt), time(item.lastUsedAt),
              button('Remove', { kind: 'small', 'aria-label': `Remove ${item.name || 'unnamed passkey'}`, onclick: () => removePasskey(item) }),
            ],
          }))) : h('p', { class: 'muted' }, 'You have no passkeys yet. A passkey uses your fingerprint, face or device PIN instead of a code.'),
          passkeysSupported
            ? h('div', { class: 'actions' }, button('Add a passkey', { iconName: 'plus', onclick: addPasskey }))
            : notice('info', null, 'This browser does not support passkeys.'),
        ];
      },
    });
  }

  async function addPasskey() {
    const name = field('Name', { maxlength: '64', help: 'So you recognize it later, for example “Work laptop”.' });
    const result = await askFirst({
      title: 'Add a passkey',
      effects: ['Your browser asks you to confirm with your device or security key.'],
      fields: [name],
      reason: false,
      check: () => [[name, !name.input.value.trim() && 'Give it a name.']],
      confirm: 'Continue',
      run: async () => {
        const start = await api('/auth/passkey/register/options', { method: 'POST', body: {} });
        let credential;
        try {
          credential = await createPasskey(start.options);
        } catch (error) {
          return { problem: passkeyError(error) ?? errorText(error) };
        }
        return api('/auth/passkey/register/verify', { method: 'POST', body: { challengeId: start.challengeId, name: name.input.value.trim(), credential } });
      },
    });
    if (!result) return;
    if (result.problem) toast(result.problem, 'warn');
    else toast('The passkey is added.');
    loadPasskeys();
  }

  async function removePasskey(item) {
    const result = await askFirst({
      title: 'Remove this passkey?',
      target: item.name || 'Unnamed passkey',
      effects: ['It can no longer be used to sign in. Your password and other passkeys still work.', 'Your other sessions end. You stay signed in here.'],
      reason: false,
      confirm: 'Remove passkey',
      danger: true,
      run: () => api(`/auth/passkey/credentials/${encodeURIComponent(item.id)}`, { method: 'DELETE', body: { reason: OWN } }),
    });
    if (!result) return;
    toast('The passkey is removed.');
    loadPasskeys();
    loadSessions();
  }

  // ---- Sessions
  function loadSessions() {
    const revoke = async (options, body, done) => {
      const result = await askFirst({
        ...options, reason: false, danger: true, run: () => api('/me/sessions/revoke', { method: 'POST', body: { reason: OWN, ...body } }),
      });
      if (!result) return;
      toast(done);
      loadSessions();
    };
    return fill(sessions, {
      what: 'your sessions',
      signal,
      rows: 2,
      load: () => api('/me/sessions', { signal }),
      render: ({ items }) => {
        const others = items.filter((item) => item.isActive && !item.isCurrent).length;
        return [
          sessionList(items, {
            caption: 'Your sessions',
            current: true,
            name: sessionName,
            action: (item) => !item.isCurrent && button('End', {
              kind: 'small',
              'aria-label': `End the session ${sessionName(item).toLowerCase()}`,
              onclick: () => revoke({ title: 'End this session?', effects: ['That browser is signed out. You stay signed in here.'], confirm: 'End session' }, { sessionId: item.id }, 'The session has ended.'),
            }),
          }),
          others > 0 && h('div', { class: 'actions' }, button('End all other sessions', {
            onclick: () => revoke({ title: 'End all other sessions?', effects: [`${plural(others, 'session')} will end. You stay signed in here.`, 'If you do not recognize one, also change your password.'], confirm: 'End other sessions' }, { all_except_current: true }, 'Your other sessions have ended.'),
          })),
        ];
      },
    });
  }

  // ---- Password
  const password = h('div', null);
  function showPassword(open) {
    if (!open) {
      const wasOpen = password.childElementCount > 0;
      password.replaceChildren(h('div', { class: 'actions' }, button('Change password', { onclick: () => showPassword(true) })));
      if (wasOpen) password.querySelector('button').focus();
      return;
    }
    const form = passwordForm({
      ondone: (result) => {
        const ended = result.revoked_sessions ?? 0;
        toast(ended ? `Your password is changed. ${plural(ended, 'other session')} ended.` : 'Your password is changed.');
        showPassword(false);
        loadSessions();
      },
    });
    password.replaceChildren(form, button('Cancel', { kind: 'link', onclick: () => showPassword(false) }));
    form.querySelector('input[type=password]').focus();
  }

  showPassword(false);
  showTwoStep();
  loadPasskeys();
  loadSessions();
  signal.addEventListener('abort', forgetRecoveryCodes);

  return {
    title: 'My security',
    view: [
      pageHead('My security', `You are signed in as ${me.username}, with the role ${roleName(me.role)}.`),
      h('div', { class: 'stack-lg' },
        card('Password', { intro: 'Changing it ends your other sessions.' }, password),
        card('Two-step sign-in', {}, twoStep),
        card('Passkeys', {}, passkeys),
        card('Your sessions', { intro: 'Where you are signed in to this console. End any you do not recognize.' }, sessions)),
    ],
  };
}
