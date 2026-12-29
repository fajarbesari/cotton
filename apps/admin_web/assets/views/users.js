import { api, session } from '../api.js';
import { exactTime, number, plural } from '../format.js';
import {
  askFirst, announce, backLink, badge, button, card, copyRow, emptyState, facts, field, fill, h, icon, lastPage, linkButton, notice,
  pageHead, pager, table, time, toast,
} from '../ui.js';

const LIMIT = 25;

const status = (user) => (user.disabledAt ? badge('Disabled', 'bad') : badge('Active', 'good'));

/** The search box, with a button on phones where "Enter" is not obvious. */
export function searchForm({ label, help, value, onsearch }) {
  const search = field(label, { type: 'search', iconName: 'search', help, value: value ?? '', maxlength: '128', autocapitalize: 'off', spellcheck: 'false', enterkeyhint: 'search' });
  const form = h('form', { class: 'search', role: 'search' }, search, button('Search', { type: 'submit' }));
  form.addEventListener('submit', (event) => {
    event.preventDefault();
    onsearch(search.input.value.trim());
  });
  // The "x" that browsers put in a search field.
  search.input.addEventListener('search', () => { if (!search.input.value) onsearch(''); });
  form.input = search.input;
  return form;
}

export function users({ query, signal, go }) {
  let current = query;
  const box = h('div', { class: 'stack' });
  const search = searchForm({
    label: 'Find a user', help: 'The start of an email or username, or a full user ID.', value: query.q, onsearch: (q) => go({ q, status: current.status }),
  });
  const filter = field('Status', {
    options: [['all', 'All'], ['active', 'Active'], ['disabled', 'Disabled']],
    value: query.status || 'all',
    onchange: (event) => go({ q: search.input.value.trim(), status: event.target.value === 'all' ? '' : event.target.value }),
  });

  function load() {
    const offset = Math.max(0, (Number(current.page) || 1) - 1) * LIMIT;
    const params = new URLSearchParams({ status: current.status || 'all', limit: LIMIT, offset });
    if (current.q) params.set('query', current.q);
    fill(box, {
      what: 'users',
      signal,
      load: () => api(`/users?${params}`, { signal }),
      render: ({ items, total }) => {
        const last = lastPage({ total, limit: LIMIT, offset, count: items.length });
        if (last) {
          go({ ...current, page: last }, { replace: true });
          return null;
        }
        announce(`${plural(total ?? items.length, 'user')} found`);
        if (!items.length) {
          return current.q || current.status
            ? emptyState('No user matches', 'Check the spelling, or search with fewer letters. Someone who has not verified their email yet is under Registrations.',
              h('div', { class: 'actions center' }, button('Clear search', { onclick: () => go({}) }), linkButton('Look in registrations', `#/registrations${current.q ? `?q=${encodeURIComponent(current.q)}` : ''}`)))
            : emptyState('No users yet', 'People appear here after they register and verify their email.');
        }
        return [
          h('div', { class: 'card flush' }, table('Users', ['User', 'Status', 'Active devices', 'Notes', 'Last seen', 'Joined'], items.map((user) => ({
            href: `#/users/${encodeURIComponent(user.id)}`,
            cells: [
              h('a', { href: `#/users/${encodeURIComponent(user.id)}`, class: 'name' }, user.username),
              status(user), number(user.activeSessionCount), number(user.encryptboxCount - user.deletedEncryptboxCount),
              time(user.lastSeenAt), time(user.createdAt, { empty: 'Unknown' }),
            ],
          })))),
          pager({ total, limit: LIMIT, offset, count: items.length, noun: 'users', onpage: (next) => go({ ...current, page: next / LIMIT + 1 }) }),
        ];
      },
    });
  }
  load();
  return {
    title: 'Users',
    view: [pageHead('Users', 'People with a Cotton account. You see account details, never notes.'), h('div', { class: 'filters' }, search, filter), box],
    update(next) {
      current = next;
      search.input.value = next.q ?? '';
      filter.input.value = next.status || 'all';
      load();
    },
  };
}

function sessionBadge(item, { current, staysSignedIn }) {
  if (item.isCurrent && current) return badge('This session', 'info');
  if (item.isActive) return badge(staysSignedIn ? 'Active now' : 'Signed in', 'good');
  if (item.revokedAt) return badge('Signed out', 'wait');
  return staysSignedIn ? badge('Idle', 'wait') : badge('Expired', 'wait');
}

function sessionRows(items, options) {
  const { name, action } = options;
  return items.map((item) => ({
    cells: [
      h('span', { class: 'name' }, name(item)),
      sessionBadge(item, options),
      time(item.lastSeenAt, { empty: 'Not reported' }),
      time(item.createdAt, { empty: 'Not reported' }),
      action?.(item),
    ],
  }));
}

/** Console sessions have no device name; the time tells them apart. */
export const sessionName = (item) => `Since ${exactTime(item.createdAt) || 'an unknown time'}`;

/**
 * Sessions of a user or an admin, with the ended ones folded away. The app of a
 * user renews its access on its own (`staysSignedIn`), so there "not active" only
 * means idle: the device can come back until somebody signs it out.
 */
export function sessionList(items, {
  name, action, current = false, caption, staysSignedIn = false,
}) {
  const columns = [staysSignedIn ? 'Device' : 'Session', 'Status', 'Last seen', 'Signed in', ''];
  const isOpen = (item) => item.isActive || (staysSignedIn && !item.revokedAt);
  const active = items.filter(isOpen);
  const ended = items.filter((item) => !isOpen(item));
  return [
    active.length ? table(caption, columns, sessionRows(active, { name, action, current, staysSignedIn }))
      : h('p', { class: 'muted' }, 'Not signed in anywhere right now.'),
    ended.length > 0 && h('details', null, h('summary', null, `${plural(ended.length, 'ended session')}`),
      table(`${caption}, ended`, columns.slice(0, 4), sessionRows(ended.slice(0, 50), { name }).map((row) => ({ cells: row.cells.slice(0, 4) }))),
      ended.length > 50 && h('p', { class: 'muted small' }, 'Only the latest 50 are listed.')),
  ];
}

export function userDetail({ id, signal }) {
  const box = h('div', { class: 'stack-lg' });
  const path = `/users/${encodeURIComponent(id)}`;
  const heading = pageHead('User');
  const load = () => fill(box, { what: 'this user', signal, load: () => api(path, { signal }), render });

  const act = (options, done) => askFirst(options).then((result) => {
    if (!result) return;
    toast(done);
    load();
  });
  const post = (action, body = {}) => (reason) => api(`${path}/${action}`, { method: 'POST', body: { reason, ...body } });

  function render({ user, sessions }) {
    heading.querySelector('h1').textContent = user.username;
    document.title = `${user.username} · Cotton admin`;
    const target = user.username;
    const canSwitch = session.can('users.disable_enable');
    const canRevoke = session.can('users.revoke_sessions');
    const keepsLocal = 'Notes already on their devices stay there. This does not touch or reveal them.';

    const actions = [];
    if (canRevoke) {
      actions.push(button('Sign out everywhere', {
        iconName: 'out',
        onclick: () => act({
          title: 'Sign this user out everywhere?',
          target,
          effects: ['Every device is signed out and stops syncing until they sign in again.', 'They can sign in again with their password. If the password is known to someone else, disable the user instead.', keepsLocal],
          confirm: 'Sign out everywhere',
          danger: true,
          run: post('revoke-sessions'),
        }, `${target} is signed out on every device.`),
      }));
    }
    if (canSwitch && user.disabledAt) {
      actions.push(button('Enable user', {
        kind: 'primary',
        iconName: 'check',
        onclick: () => act({
          title: 'Enable this user?', target, effects: ['They can sign in and sync again.', 'They have to sign in again on each device.'], confirm: 'Enable user', run: post('enable'),
        }, `${target} can sign in again.`),
      }));
    } else if (canSwitch) {
      actions.push(button('Disable user', {
        kind: 'danger',
        iconName: 'lock',
        onclick: () => act({
          title: 'Disable this user?',
          target,
          effects: ['They are signed out on every device and cannot sign in or sync.', 'Nothing is deleted. You can enable them again at any time.', keepsLocal],
          confirm: 'Disable user',
          danger: true,
          run: post('disable'),
        }, `${target} is disabled.`),
      }));
    }

    return [
      user.disabledAt && notice('warn', 'This user is disabled', 'Since ', time(user.disabledAt, { both: true }), user.disabledReason && h('span', null, '. Reason: ', user.disabledReason)),
      card('Account', { actions: actions.length > 0 && h('div', { class: 'actions' }, ...actions) },
        facts([
          ['Status', status(user)],
          ['Joined', time(user.createdAt, { both: true, empty: 'Unknown' })],
          ['Last seen', time(user.lastSeenAt, { both: true })],
          ['Last note received', time(user.lastSyncReceivedAt, { both: true })],
          ['Encrypted notes', number(user.encryptboxCount - user.deletedEncryptboxCount), user.deletedEncryptboxCount > 0 && `${number(user.deletedEncryptboxCount)} more deleted`],
          ['Encryption set up', user.hasKeyBundle ? 'Yes' : 'Not yet', !user.hasKeyBundle && 'They cannot sync notes until the app does this.'],
        ]),
        h('details', null, h('summary', null, 'User ID, for support and logs'), copyRow(user.id, 'the user ID')),
        session.can('audit.read') && h('p', null, h('a', { href: `#/audit?targetType=user&targetId=${encodeURIComponent(user.id)}&name=${encodeURIComponent(user.username)}` }, 'What admins did to this user'))),
      card('Devices', { intro: 'Where this user signed in. An idle device may still be signed in and can sync again until you sign it out.' },
        session.can('users.sessions.read') ? sessionList(sessions ?? [], {
          caption: `Devices of ${user.username}`,
          staysSignedIn: true,
          name: (item) => item.deviceName || 'Unnamed device',
          action: (item) => canRevoke && button('Sign out', {
            kind: 'small',
            'aria-label': `Sign out ${item.deviceName || 'unnamed device'}`,
            onclick: () => act({
              title: 'Sign out this device?',
              target: `${item.deviceName || 'Unnamed device'}, used by ${user.username}`,
              effects: ['Only this device is signed out. The others keep working.', keepsLocal],
              confirm: 'Sign out device',
              danger: true,
              run: post('sessions/revoke', { sessionId: item.id }),
            }, 'The device is signed out.'),
          }),
        }) : h('p', { class: 'muted' }, 'Your role does not include seeing devices.')),
      h('p', { class: 'muted small trust' }, icon('lock'), 'Notes and keys are encrypted on the user’s devices and cannot be shown here.'),
    ];
  }
  load();
  return { title: 'User', view: [backLink('Users', '#/users'), heading, box] };
}
