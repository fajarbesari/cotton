import { api, session } from '../api.js';
import { number, plural } from '../format.js';
import {
  announce, askFirst, badge, button, emptyState, fill, h, lastPage, pageHead, pager, table, time, toast,
} from '../ui.js';
import { searchForm } from './users.js';

const LIMIT = 25;
const STATUS = {
  waiting: ['Waiting', 'wait'],
  expired: ['Expired', 'warn'],
  locked: ['Locked', 'bad'],
};

export function registrations({ query, signal, go }) {
  let current = query;
  const box = h('div', { class: 'stack' });
  const search = searchForm({
    label: 'Find a registration', help: 'Part of the email address.', value: query.q, onsearch: (q) => go({ q }),
  });

  async function cancel(item) {
    const done = await askFirst({
      title: 'Cancel this registration?',
      target: item.email,
      effects: ['The code in their email stops working.', 'They can register again with the same address and get a new code.', 'No account or notes are deleted, because the account does not exist yet.'],
      confirm: 'Cancel registration',
      danger: true,
      run: (reason) => api(`/registrations/pending/${encodeURIComponent(item.id)}/cancel`, { method: 'POST', body: { reason } }),
    });
    if (!done) return;
    toast(`The registration of ${item.email} is cancelled.`);
    load();
  }

  function load() {
    const offset = Math.max(0, (Number(current.page) || 1) - 1) * LIMIT;
    const params = new URLSearchParams({ limit: LIMIT, offset });
    if (current.q) params.set('query', current.q);
    fill(box, {
      what: 'registrations',
      signal,
      load: () => api(`/registrations/pending?${params}`, { signal }),
      render: ({ items, total }) => {
        const last = lastPage({ total, limit: LIMIT, offset, count: items.length });
        if (last) {
          go({ ...current, page: last }, { replace: true });
          return null;
        }
        announce(`${plural(total ?? items.length, 'registration')} found`);
        if (!items.length) {
          return current.q
            ? emptyState('No registration matches', 'They may have verified already. Look for them under Users.', button('Clear search', { onclick: () => go({}) }))
            : emptyState('Nobody is waiting', 'Everyone who registered has verified their email.');
        }
        const allowed = session.can('users.disable_enable');
        return [
          h('div', { class: 'card flush' }, table('Pending registrations', ['Email', 'Status', 'Emails sent', 'Wrong codes', 'Last email', 'Code expires', ...(allowed ? [''] : [])], items.map((item) => ({
            cells: [
              h('span', { class: 'name' }, item.email),
              badge(...(STATUS[item.status] ?? [item.status, 'info'])),
              number(item.send_count), `${number(item.attempts)} of ${number(item.max_attempts)}`,
              time(item.last_sent_at), h('span', null, item.status === 'expired' && 'Expired ', time(item.expires_at, { empty: 'Unknown' })),
              ...(allowed ? [button('Cancel', { kind: 'small', 'aria-label': `Cancel the registration of ${item.email}`, onclick: () => cancel(item) })] : []),
            ],
          })))),
          pager({ total, limit: LIMIT, offset, count: items.length, noun: 'registrations', onpage: (next) => go({ ...current, page: next / LIMIT + 1 }) }),
        ];
      },
    });
  }
  load();

  const meaning = (key, text) => h('div', null, h('dt', null, badge(...STATUS[key])), h('dd', null, text));
  return {
    title: 'Registrations',
    view: [
      pageHead('Registrations', 'People who registered but have not entered the code from their email yet.', button('Refresh', { iconName: 'refresh', onclick: () => load() })),
      h('div', { class: 'filters' }, search),
      box,
      h('details', { class: 'card' }, h('summary', null, 'What the statuses mean, and how to help'),
        h('dl', { class: 'meanings' },
          meaning('waiting', 'The code still works. If the email did not arrive, ask them to look in spam and to press “Send a new code” in the app.'),
          meaning('expired', 'The code is too old. They can press “Send a new code” in the app, or register again.'),
          meaning('locked', 'Too many wrong codes were entered. They need a new code: “Send a new code” in the app, or cancel here and let them register again.'))),
    ],
    update(next) {
      current = next;
      search.input.value = next.q ?? '';
      load();
    },
  };
}
