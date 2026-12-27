// The "change my password" form, used by the first sign-in and My security.

import { api, session } from './api.js';
import {
  busy, button, codeField, errorText, field, h, notice, validate,
} from './ui.js';

export function passwordForm({ ondone, currentHelp }) {
  const current = field('Current password', {
    type: 'password', iconName: 'lock', autocomplete: 'current-password', help: currentHelp,
  });
  const next = field('New password', {
    type: 'password', iconName: 'lock', autocomplete: 'new-password', help: 'At least 12 characters. A few unrelated words work well.',
  });
  const repeat = field('Repeat the new password', { type: 'password', iconName: 'lock', autocomplete: 'new-password' });
  const code = session.me?.mfaEnabled
    ? codeField(undefined, 'Each code works only once. If you just signed in with one, wait for the next, or use a recovery code.') : null;
  const problem = h('div', { 'aria-live': 'assertive' });
  const submit = button('Change password', { kind: 'primary', type: 'submit' });
  const form = h('form', { novalidate: true, class: 'stack narrow' },
    // Tells password managers which account this is.
    h('input', { type: 'text', autocomplete: 'username', value: session.me?.username ?? '', readonly: true, class: 'sr-only', tabindex: '-1', 'aria-hidden': 'true' }),
    current, next, repeat, code, problem, h('div', { class: 'actions' }, submit));

  form.addEventListener('submit', async (event) => {
    event.preventDefault();
    problem.replaceChildren();
    const [old, fresh] = [current.input.value, next.input.value];
    const valid = validate([
      [current, !old && 'Enter your current password.'],
      [next, fresh.length < 12 && 'Use at least 12 characters.'],
      [next, fresh === old && 'The new password must be different from the current one.'],
      [repeat, repeat.input.value !== fresh && 'The two passwords are not the same.'],
      ...(code ? [[code, !code.input.value.trim() && 'Enter a code.']] : []),
    ]);
    if (!valid) return;
    try {
      const result = await busy(submit, 'Changing…', () => api('/me/password', {
        method: 'POST',
        body: {
          current_password: old,
          new_password: fresh,
          ...(code ? { otp: code.input.value.trim() } : {}),
        },
      }));
      form.reset();
      ondone(result);
    } catch (error) {
      const text = error.code === 'invalid_credentials'
        ? code
          ? 'The current password or the code is not right. Each code works only once, so use a new one.'
          : 'The current password is not right. Check it and try again.'
        : errorText(error);
      if (code) code.input.value = '';
      problem.replaceChildren(notice('bad', 'Your password was not changed', text));
    }
  });
  return form;
}
