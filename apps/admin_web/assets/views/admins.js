import { api, session } from '../api.js';
import { ROLES, plural, roleName } from '../format.js';
import { loadAdmins } from '../names.js';
import {
  askFirst, backLink, badge, button, card, emptyState, facts, field, fill, h, notice, pageHead, table, time, toast,
} from '../ui.js';
import { sessionList, sessionName } from './users.js';

const status = (admin) => (admin.disabledAt ? badge('Disabled', 'bad') : badge('Active', 'good'));
const mfa = (admin) => (admin.mfa_enabled ? badge('On', 'good') : badge('Off', 'warn'));

function roleField(value) {
  const help = h('span', null, ROLES[value]?.help ?? '');
  return field('Role', {
    options: Object.entries(ROLES).map(([key, role]) => [key, role.name]),
    value,
    help,
    onchange: (event) => { help.textContent = ROLES[event.target.value].help; },
  });
}

const newPassword = (label) => field(label, {
  type: 'password', autocomplete: 'new-password', help: 'At least 12 characters. Tell it to them in person or in a secure message. They must choose their own at the next sign-in.',
});
const tooShort = (target) => [target, target.input.value.length < 12 && 'Use at least 12 characters.'];

async function addAdmin(ondone) {
  const username = field('Username', { autocomplete: 'off', autocapitalize: 'off', spellcheck: 'false', maxlength: '64', help: '3 to 64 characters: letters, numbers and . _ @ -' });
  const role = roleField('ops');
  const password = newPassword('First password');
  const result = await askFirst({
    title: 'Add an admin',
    effects: ['They can sign in to this console right away, with the role you choose.'],
    fields: [username, role, password],
    check: () => [
      [username, !/^[a-z0-9._@-]{3,64}$/i.test(username.input.value.trim()) && 'Use 3 to 64 letters, numbers or . _ @ -'],
      tooShort(password),
    ],
    confirm: 'Add admin',
    run: (reason) => api('/admin-users', {
      method: 'POST',
      body: {
        username: username.input.value.trim(), password: password.input.value, role: role.input.value, reason,
      },
    }),
  });
  if (!result) return;
  toast(`${result.admin?.username ?? 'The admin'} can now sign in.`);
  ondone();
}

export function admins({ signal }) {
  const box = h('div', { class: 'stack' });
  const manage = session.can('admin.users.manage');
  const load = () => fill(box, {
    what: 'admins',
    signal,
    load: () => loadAdmins({ signal }),
    render: (items) => (items.length ? h('div', { class: 'card flush' }, table('Admins', ['Admin', 'Role', 'Status', 'Two-step sign-in', 'Last sign-in'], items.map((admin) => ({
      href: `#/admins/${encodeURIComponent(admin.id)}`,
      cells: [
        h('span', null, h('a', { class: 'name', href: `#/admins/${encodeURIComponent(admin.id)}` }, admin.username), admin.id === session.me.id && h('span', { class: 'muted' }, ' (you)')),
        roleName(admin.role), status(admin), mfa(admin), time(admin.lastLoginAt),
      ],
    })))) : emptyState('No admins', 'This should not happen while you are signed in. Refresh the page.')),
  });
  load();
  return {
    title: 'Admins',
    view: [
      pageHead('Admins', 'People who can use this console.', manage && button('Add admin', { kind: 'primary', iconName: 'plus', onclick: () => addAdmin(load) })),
      box,
      h('details', { class: 'card' }, h('summary', null, 'What each role can do'),
        h('dl', { class: 'meanings' }, Object.values(ROLES).map((role) => h('div', null, h('dt', null, role.name), h('dd', null, role.help))))),
    ],
  };
}

export function adminDetail({ id, signal }) {
  const box = h('div', { class: 'stack-lg' });
  const heading = pageHead('Admin');
  const path = `/admin-users/${encodeURIComponent(id)}`;
  const manage = session.can('admin.users.manage');
  const load = () => fill(box, {
    what: 'this admin',
    signal,
    load: async () => {
      const [items, sessions] = await Promise.all([
        loadAdmins({ signal }),
        manage ? api(`${path}/sessions`, { signal }).catch((error) => { if (error.status === 404) return { items: [] }; throw error; }) : null,
      ]);
      return { admin: items.find((item) => item.id === id), sessions };
    },
    render,
  });
  const act = (options, done) => askFirst(options).then((result) => {
    if (!result) return;
    toast(done);
    load();
  });
  const post = (action, body = () => ({})) => (reason) => api(`${path}/${action}`, { method: 'POST', body: { reason, ...body() } });

  function actions(admin) {
    const target = admin.username;
    const list = [];
    const add = (label, help, node) => list.push(h('div', { class: 'action-row' }, h('div', null, h('strong', null, label), h('p', { class: 'muted small' }, help)), node));

    add('Role', `Now ${roleName(admin.role)}. ${ROLES[admin.role]?.help ?? ''}`, button('Change role', {
      onclick: () => {
        const role = roleField(admin.role);
        act({
          title: 'Change this admin’s role?',
          target,
          effects: ['It applies at once. They are signed out and have to sign in again.'],
          fields: [role],
          check: () => [[role, role.input.value === admin.role && 'Choose a different role.']],
          confirm: 'Change role',
          danger: true,
          run: post('role', () => ({ role: role.input.value })),
        }, `The role of ${target} is changed.`);
      },
    }));
    add('Password', 'For an admin who forgot it, or whose password may be known to someone else.', button('Reset password', {
      onclick: () => {
        const password = newPassword('New password');
        act({
          title: 'Reset this admin’s password?',
          target,
          effects: ['The old password stops working and they are signed out everywhere.', 'They have to choose their own password when they sign in.'],
          fields: [password],
          check: () => [tooShort(password)],
          confirm: 'Reset password',
          danger: true,
          run: post('reset-password', () => ({ password: password.input.value })),
        }, `The password of ${target} is reset.`);
      },
    }));
    if (admin.mfa_enabled) {
      add('Two-step sign-in', 'For an admin who lost their phone and their recovery codes. Make sure it is really them who asks.', button('Reset two-step sign-in', {
        onclick: () => act({
          title: 'Reset two-step sign-in?',
          target,
          effects: ['Their authenticator app, recovery codes and passkeys stop working, and they are signed out everywhere.', 'Until they set it up again, their password alone is enough to sign in.'],
          confirm: 'Reset two-step sign-in',
          danger: true,
          run: post('reset-mfa'),
        }, `${target} can set up two-step sign-in again.`),
      }));
    }
    if (admin.disabledAt) {
      add('Access', 'They cannot sign in to this console.', button('Enable admin', {
        kind: 'primary',
        onclick: () => act({ title: 'Enable this admin?', target, effects: [`They can sign in again as ${roleName(admin.role)}.`], confirm: 'Enable admin', run: post('enable') }, `${target} can sign in again.`),
      }));
    } else {
      add('Access', 'For someone who should no longer use this console.', button('Disable admin', {
        kind: 'danger',
        onclick: () => act({ title: 'Disable this admin?', target, effects: ['They are signed out and cannot sign in to this console.', 'Their entries in the audit log stay. You can enable them again.'], confirm: 'Disable admin', danger: true, run: post('disable') }, `${target} is disabled.`),
      }));
    }
    return list;
  }

  function render({ admin, sessions }) {
    if (!admin) return emptyState('This admin does not exist', 'The link may be old.', h('a', { class: 'btn', href: '#/admins' }, 'See all admins'));
    const self = admin.id === session.me.id;
    heading.querySelector('h1').textContent = admin.username;
    document.title = `${admin.username} · Cotton admin`;
    const active = sessions?.items.filter((item) => item.isActive).length ?? 0;
    return [
      self && notice('info', 'This is you', 'Change your password, two-step sign-in and sessions under ', h('a', { href: '#/security' }, 'My security'), '.'),
      card('Account', {}, facts([
        ['Role', roleName(admin.role), ROLES[admin.role]?.help],
        ['Status', status(admin), admin.disabledAt && time(admin.disabledAt, { both: true })],
        ['Two-step sign-in', mfa(admin)],
        ['Last sign-in', time(admin.lastLoginAt, { both: true })],
        ['Added', time(admin.createdAt, { both: true, empty: 'Unknown' })],
      ]), session.can('audit.read') && h('p', null, h('a', { href: `#/audit?actor=${encodeURIComponent(admin.id)}` }, 'What this admin did'))),
      manage && !self && card('Manage', { intro: 'Each change asks for a reason first.' }, ...actions(admin)),
      sessions && !self && card('Sessions', {
        intro: 'Where this admin is signed in to the console.',
        actions: active > 0 && button('End all sessions', {
          onclick: () => act({ title: 'End all sessions of this admin?', target: admin.username, effects: [`${plural(active, 'session')} will end. They can sign in again.`], confirm: 'End all sessions', danger: true, run: post('revoke-sessions') }, `${admin.username} is signed out everywhere.`),
        }),
      }, sessionList(sessions.items, {
        caption: `Sessions of ${admin.username}`,
        name: sessionName,
        action: (item) => button('End', {
          kind: 'small',
          'aria-label': `End the session ${sessionName(item).toLowerCase()}`,
          onclick: () => act({ title: 'End this session?', target: admin.username, effects: ['Only this session ends. They can sign in again.'], confirm: 'End session', danger: true, run: post('revoke-sessions', () => ({ sessionId: item.id })) }, 'The session has ended.'),
        }),
      })),
    ];
  }
  load();
  return { title: 'Admin', view: [backLink('Admins', '#/admins'), heading, box] };
}
