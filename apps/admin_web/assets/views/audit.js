import { api, session } from '../api.js';
import {
  auditActions, auditMetadata, auditSentence, auditTarget, OUTCOMES,
} from '../audit-text.js';
import {
  exactTime, number, plural, roleName, shortId,
} from '../format.js';
import { loadAdmins, lookUpUsers, nameOf, remember } from '../names.js';
import {
  announce, askFirst, badge, busy, button, card, emptyState, errorText, facts, field, fill, h, icon, lastPage, pageHead, pager,
  saveFile, time, toast,
} from '../ui.js';

const LIMIT = 25;
const EXPORT_LIMIT = 5000;
const PERIODS = [['', 'Any time'], ['1', 'Last 24 hours'], ['7', 'Last 7 days'], ['30', 'Last 30 days'], ['90', 'Last 90 days']];

function actor(entry) {
  if (!entry.actorAdminId) {
    const tried = auditMetadata(entry).username;
    if (tried) return h('span', null, 'Someone using the name ', h('strong', null, tried));
    return h('strong', null, entry.action === 'admin.bootstrap.owner_created' ? 'The server' : 'Someone not signed in');
  }
  const name = entry.actorUsername ?? nameOf('admin', entry.actorAdminId);
  return h('strong', null, name ?? `An admin (${shortId(entry.actorAdminId)})`);
}

function targetNode(target) {
  const name = target.name ?? nameOf(target.kind, target.id);
  const label = name ?? {
    user: `a user (${shortId(target.id)})`, admin: `an admin (${shortId(target.id)})`, other: 'someone',
  }[target.kind];
  if (target.kind === 'user' && target.id && session.can('users.read')) return h('a', { href: `#/users/${encodeURIComponent(target.id)}` }, label);
  if (target.kind === 'admin' && target.id && session.can('admin.users.read')) return h('a', { href: `#/admins/${encodeURIComponent(target.id)}` }, label);
  return h('strong', null, label);
}

function row(entry) {
  const { before, target, after } = auditSentence(entry);
  const outcome = OUTCOMES[entry.outcome] ?? { label: entry.outcome ?? 'Unknown', tone: 'info' };
  const more = facts([
    ['Exact time', exactTime(entry.createdAt)],
    ['Role at the time', entry.actorRole ? roleName(entry.actorRole) : 'None'],
    ['Network address', entry.ip || 'Not recorded'],
    entry.targetId && ['About (ID)', h('code', null, entry.targetId)],
    ['Request ID', entry.requestId ? h('code', null, entry.requestId) : 'Not recorded'],
    ['Event name', h('code', null, entry.action)],
  ]);
  return h('li', null,
    h('div', { class: 'entry' },
      h('p', { class: 'entry-text' }, actor(entry), ' ', before, target && targetNode(target), after),
      entry.outcome !== 'success' && badge(outcome.label, outcome.tone),
      h('p', { class: 'muted small entry-time' }, time(entry.createdAt), ' · ', exactTime(entry.createdAt))),
    entry.reason && h('p', { class: 'entry-reason' }, h('span', { class: 'muted' }, 'Reason: '), entry.reason),
    h('details', null, h('summary', null, 'Details'), more));
}

export function audit({ query, signal, go }) {
  let current = query;
  // Fixed when the filter is set, so paging does not shift.
  let from = null;
  const box = h('div', { class: 'stack' });
  const pick = (name) => (event) => go({ ...current, page: '', [name]: event.target.value });

  const what = field('What', { options: [['', 'Everything'], ...auditActions().map(({ value, label }) => [value, label])], onchange: pick('action') });
  const who = field('Admin', { options: [['', 'Anyone']], onchange: pick('actor') });
  who.hidden = true;
  const result = field('Result', { options: [['', 'Any'], ['success', 'Done'], ['failure', 'Failed'], ['denied', 'Blocked']], onchange: pick('outcome') });
  const when = field('When', { options: PERIODS, onchange: pick('since') });
  const chips = h('div', { class: 'chips' });

  function syncFilters() {
    what.input.value = current.action ?? '';
    who.input.value = current.actor ?? '';
    result.input.value = current.outcome ?? '';
    when.input.value = PERIODS.some(([value]) => value === current.since) ? current.since : '';
    from = Number(current.since) > 0 ? new Date(Date.now() - Number(current.since) * 86400000).toISOString() : null;
    if (current.targetId && current.name) remember(current.targetType, current.targetId, current.name);
    const about = current.targetId && (current.name || nameOf(current.targetType, current.targetId) || shortId(current.targetId));
    const any = ['action', 'actor', 'outcome', 'since', 'targetId'].some((key) => current[key]);
    chips.replaceChildren(...[
      about && h('span', { class: 'chip' }, `Only about ${about}`,
        h('button', { type: 'button', class: 'icon-btn', 'aria-label': `Stop showing only ${about}`, onclick: () => go({ ...current, page: '', targetId: '', targetType: '', name: '' }) }, icon('cross'))),
      any && button('Clear filters', { kind: 'link', onclick: () => go({}) }),
    ].filter(Boolean));
  }

  function params(extra) {
    const values = {
      action: current.action, actorAdminId: current.actor, outcome: current.outcome, targetType: current.targetType, targetId: current.targetId, from, ...extra,
    };
    return new URLSearchParams(Object.entries(values).filter(([, value]) => value !== undefined && value !== null && value !== ''));
  }

  function load() {
    const offset = Math.max(0, (Number(current.page) || 1) - 1) * LIMIT;
    fill(box, {
      what: 'the audit log',
      signal,
      load: () => api(`/audit?${params({ limit: LIMIT, offset })}`, { signal }),
      render: ({ items, total }) => {
        const last = lastPage({ total, limit: LIMIT, offset, count: items.length });
        if (last) {
          go({ ...current, page: last }, { replace: true });
          return null;
        }
        announce(`${plural(total ?? items.length, 'entry', 'entries')} found`);
        if (!items.length) {
          return emptyState('Nothing recorded', 'No admin action matches these filters.', chips.childElementCount > 0 && button('Clear filters', { onclick: () => go({}) }));
        }
        const list = h('ol', { class: 'card log', 'aria-label': 'Audit log' }, items.map(row));
        const unnamed = items.map(auditTarget).filter((target) => target?.kind === 'user' && !target.name).map((target) => target.id);
        lookUpUsers(unnamed, { signal }).then(() => {
          if (signal.aborted || !list.isConnected || !unnamed.some((id) => nameOf('user', id))) return;
          // Only swap rows nobody is using at this moment.
          items.forEach((entry, i) => {
            const old = list.children[i];
            if (unnamed.includes(auditTarget(entry)?.id) && !old.contains(document.activeElement) && !old.querySelector('details[open]')) old.replaceWith(row(entry));
          });
        });
        return [list, pager({ total, limit: LIMIT, offset, count: items.length, noun: 'entries', onpage: (next) => go({ ...current, page: next / LIMIT + 1 }) })];
      },
    });
  }

  const download = button('Export', { iconName: 'log' });
  download.addEventListener('click', async () => {
    try {
      const text = await busy(download, 'Exporting…', () => api(`/audit/export?${params({ format: 'jsonl', limit: EXPORT_LIMIT })}`, { text: true, signal }));
      const count = text.split('\n').filter(Boolean).length;
      saveFile(`cotton-audit-${new Date().toISOString().slice(0, 10)}.jsonl`, text, 'application/x-ndjson');
      if (count >= EXPORT_LIMIT) toast(`Exported the latest ${number(count)} entries. Choose a shorter period to get the rest.`, 'warn');
      else toast(`Exported ${plural(count, 'entry', 'entries')} with the current filters.`);
    } catch (error) {
      if (error.name !== 'AbortError') toast(errorText(error), 'bad');
    }
  });

  async function start() {
    syncFilters();
    if (session.can('admin.users.read')) {
      try {
        const admins = await loadAdmins({ signal });
        who.input.append(...admins.map((admin) => h('option', { value: admin.id }, admin.username)));
        who.input.value = current.actor ?? '';
        who.hidden = false;
      } catch {
        // The log is still readable; admins are then shown by a short id.
      }
    }
    if (!signal.aborted) load();
  }
  start();

  const canExport = session.can('audit.export') || session.can('admin.users.manage');
  const cleanup = session.can('admin.users.manage') && h('div', null);
  if (cleanup) showCleanup(cleanup, signal, () => load());

  return {
    title: 'Audit log',
    view: [
      pageHead('Audit log', 'Who did what in this console. Entries cannot be edited.', canExport && download),
      h('div', { class: 'filters' }, what, who, result, when), chips, box, cleanup,
    ],
    update(next) {
      current = next;
      syncFilters();
      load();
    },
  };
}

/** Deleting entries past the retention period, for owners only. */
async function showCleanup(box, signal, ondone) {
  let days;
  try {
    days = (await api('/config', { signal })).adminAuditRetentionDays;
  } catch {
    return;
  }
  if (!(days > 0)) {
    box.replaceChildren(h('p', { class: 'muted small' }, 'Entries are kept forever. Set ADMIN_AUDIT_RETENTION_DAYS on the server to allow deleting old ones.'));
    return;
  }
  box.replaceChildren(card('Delete old entries', { intro: `This server keeps entries for ${plural(days, 'day')}. Older ones can be deleted.` },
    h('div', { class: 'actions' }, button('Delete old entries', {
      kind: 'danger',
      onclick: async () => {
        const result = await askFirst({
          title: 'Delete old audit entries?',
          target: `Everything older than ${plural(days, 'day')}`,
          effects: ['The entries are gone for good, whatever filters are set above.', 'Export them first if you may need them.', 'The deletion itself is recorded.'],
          confirm: 'Delete old entries',
          danger: true,
          run: (reason) => api('/audit/prune', { method: 'POST', body: { reason } }),
        });
        if (!result) return;
        toast(`Deleted ${plural(result.deletedCount ?? 0, 'entry', 'entries')}.`);
        ondone();
      },
    }))));
}
