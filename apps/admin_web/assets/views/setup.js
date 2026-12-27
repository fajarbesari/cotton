import { loadMe, session } from '../api.js';
import { mfaSetup, recoveryCodes } from '../mfa.js';
import { passwordForm } from '../password.js';
import { announce, h, icon, notice } from '../ui.js';

/** First sign-in: the steps the server insists on before anything else works. */
export function setup({ ondone }) {
  const { me } = session;
  const steps = [];
  if (me.passwordChangeRequired) steps.push('password');
  if (me.mfaEnrollmentRequired) steps.push('mfa', 'codes');
  const names = { password: 'Choose your own password', mfa: 'Turn on two-step sign-in', codes: 'Save your recovery codes' };
  const list = h('ol', { class: 'progress', 'aria-label': 'Steps' });
  const body = h('div', { class: 'stack' });

  async function next(done) {
    const following = steps[steps.indexOf(done) + 1];
    if (following) {
      show(following);
      return;
    }
    await loadMe();
    // The server decides: it may still ask for something this page did not expect.
    ondone();
  }

  function show(step, codes) {
    const position = steps.indexOf(step);
    list.replaceChildren(...steps.map((name, i) => h('li', {
      class: i < position ? 'done' : null, 'aria-current': i === position ? 'step' : null,
    }, h('span', { class: 'dot' }, i < position ? icon('check') : String(i + 1)), names[name],
    i < position && h('span', { class: 'sr-only' }, ' (done)'))));

    const heading = h('h2', { tabindex: '-1' }, `Step ${position + 1} of ${steps.length}: ${names[step]}`);
    const content = {
      password: () => [
        h('p', { class: 'muted' }, 'Someone else set your current password. Choose one that only you know.'),
        passwordForm({ currentHelp: 'The one you just signed in with.', ondone: () => next('password') }),
      ],
      mfa: () => [
        h('p', { class: 'muted' }, 'Admins of this server sign in with a password and a code from their phone, so a stolen password is not enough.'),
        mfaSetup({ ondone: (value) => show('codes', value) }),
      ],
      codes: () => [recoveryCodes(codes, { ondone: () => next('codes'), action: 'Open the console' })],
    };
    body.replaceChildren(heading, ...content[step]());
    heading.focus();
    announce(`Step ${position + 1} of ${steps.length}: ${names[step]}`);
  }

  const view = h('div', { class: 'auth wide' },
    h('h1', { tabindex: '-1' }, 'Finish setting up your account'),
    h('p', { class: 'muted lead' }, `Welcome, ${me.username}. This is only needed once.`),
    list, h('section', { class: 'card' }, body));
  if (steps.length) show(steps[0]);
  else body.append(notice('info', 'Nothing left to do', h('a', { href: '#/' }, 'Open the console')));
  return { view, title: 'Set up your account', focus: () => body.querySelector('h2')?.focus() };
}
