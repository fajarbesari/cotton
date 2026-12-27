import { api, session } from '../api.js';
import {
  bytes, duration, number, parseDate, plural, shortDay,
} from '../format.js';
import {
  badge, button, card, emptyState, facts, fill, h, icon, pageHead, time,
} from '../ui.js';

/** What an operator should look at, worst first, each with the way to fix it. */
function warnings(data) {
  const list = [];
  const add = (tone, title, text, action) => list.push({ tone, title, text, action });
  const { service, email, security } = data;

  if (service.db !== 'ok') {
    add('bad', 'The database is not answering', 'People cannot sign in or sync. Check the disk and the backend log on the server, then restart the backend.');
  } else if (service.status !== 'ok') {
    add('bad', 'The service reports a problem', 'Check the backend log on the server.');
  }

  const failedAt = parseDate(email.last_failed_at);
  const acceptedAt = parseDate(email.last_accepted_at);
  if (!email.configured) {
    add('warn', 'Verification email is not set up', 'New accounts are not asked to prove that the email address is theirs. Set RESEND_API_KEY and EMAIL_FROM on the server and restart the backend.');
  } else if (failedAt && (!acceptedAt || failedAt > acceptedAt)) {
    add('bad', 'The latest verification email failed', 'New people may be stuck. Check the mail settings on the server and who is waiting.',
      session.can('users.read') && ['See who is waiting', '#/registrations']);
  } else if (email.failed > 0) {
    add('warn', `${plural(email.failed, 'verification email')} failed`, 'Later ones went through, so this may have been temporary.',
      session.can('users.read') && ['See who is waiting', '#/registrations']);
  }

  if (security.admins_without_mfa > 0) {
    add('warn', `${plural(security.admins_without_mfa, 'admin')} without two-step sign-in`, 'A stolen password is enough to get into these accounts.',
      !session.me.mfaEnabled ? ['Turn it on for your account', '#/security']
        : session.can('admin.users.read') && ['See which admins', '#/admins']);
  }
  if (!security.mfa_required) {
    add('warn', 'Two-step sign-in is optional for admins', 'Set ADMIN_MFA_REQUIRED=true on the server to require it for everyone.');
  }
  if (security.admin_login_failures_24h >= 5) {
    add('warn', `${number(security.admin_login_failures_24h)} failed admin sign-ins in 24 hours`, 'If these were not typing mistakes, someone may be guessing passwords.',
      session.can('audit.read') && ['See the attempts', '#/audit?action=admin.login.failure&since=1']);
  }
  return list.sort((a, b) => (a.tone === b.tone ? 0 : a.tone === 'bad' ? -1 : 1));
}

function statusBanner(data, list) {
  const broken = data.service.db !== 'ok' || data.service.status !== 'ok';
  const tone = broken ? 'bad' : list.length ? 'warn' : 'good';
  const title = broken ? 'Cotton is not working properly'
    : list.length ? `Cotton is running, with ${plural(list.length, 'thing')} to look at`
      : 'Everything is working';
  const marks = { good: 'check', warn: 'alert', bad: 'cross' };
  return h('section', { class: `status ${tone}`, 'aria-labelledby': 'status-title' },
    h('div', { class: 'status-mark' }, icon(marks[tone])),
    h('div', { class: 'status-text' },
      h('h2', { id: 'status-title' }, title),
      h('p', { class: 'muted' }, `Running for ${duration(data.service.uptime_seconds)}. Checked `, time(data.generated_at), '.')),
    list.length > 0 && h('ul', { class: 'warnings' }, list.map((item) => h('li', null,
      badge(item.tone === 'bad' ? 'Problem' : 'Check', item.tone),
      h('div', null, h('strong', null, item.title), h('p', { class: 'muted' }, item.text)),
      item.action && h('a', { class: 'btn small', href: item.action[1] }, item.action[0])))));
}

function stat(label, value, note, href) {
  return h(href ? 'a' : 'div', { class: 'stat', href: href || null },
    h('div', { class: 'stat-label' }, label), h('div', { class: 'stat-value' }, number(value)),
    h('div', { class: 'muted small' }, note));
}

/** Sign-ups per day. A list of bars, so it reads as text without the picture. */
function signups(days) {
  const most = Math.max(...days.map((day) => day.count), 0);
  const total = days.reduce((sum, day) => sum + day.count, 0);
  if (!total) return h('p', { class: 'muted chart-empty' }, 'Nobody signed up in the last 14 days.');
  const peak = days.findLastIndex((day) => day.count === most);
  const readout = h('p', { class: 'muted small readout', 'aria-hidden': 'true' });
  const say = (day) => {
    readout.textContent = day
      ? `${shortDay(day.date)}: ${plural(day.count, 'sign-up')}`
      : `${plural(total, 'sign-up')} in 14 days. Point at or tap a bar for one day.`;
  };
  say(null);
  const bars = days.map((day, i) => {
    const bar = h('span', { class: `bar${day.count ? '' : ' zero'}`, 'aria-hidden': 'true' });
    bar.style.height = `${day.count ? Math.max(4, (day.count / most) * 100) : 0}%`;
    return h('li', {
      onpointerenter: () => say(day), onpointerleave: () => say(null), onclick: () => say(day),
    },
    h('span', { class: 'sr-only' }, `${shortDay(day.date)}: ${plural(day.count, 'sign-up')}`),
    h('span', { class: 'plot', 'aria-hidden': 'true' }, i === peak && h('span', { class: 'bar-value' }, number(day.count)), bar),
    h('span', { class: 'tick', 'aria-hidden': 'true' }, i % 6 === 1 || i === days.length - 1 ? shortDay(day.date) : ''));
  });
  return [h('ol', { class: 'chart', 'aria-label': `Sign-ups per day, ${plural(total, 'sign-up')} in 14 days` }, bars), readout];
}

function details(data, traffic, config) {
  const { service, email, sync, storage, sessions, security } = data;
  return [
    h('div', { class: 'columns' },
      card('Verification email', {},
        facts([
          ['State', email.configured ? badge('Set up', 'good') : badge('Not set up', 'warn')],
          ['Accepted by the mail server', number(email.accepted), email.last_accepted_at && h('span', null, 'Last one ', time(email.last_accepted_at))],
          ['Failed', number(email.failed), email.last_failed_at && h('span', null, 'Last one ', time(email.last_failed_at))],
        ]),
        h('p', { class: 'muted small' }, 'Counted since the backend last started. “Accepted” does not prove that the email arrived.')),
      card('Admin security', {},
        facts([
          ['Admins', number(security.admins_total)],
          ['Without two-step sign-in', number(security.admins_without_mfa)],
          ['Two-step sign-in', security.mfa_required ? 'Required for everyone' : 'Optional'],
          ['Failed sign-ins, 24 hours', number(security.admin_login_failures_24h)],
          config && ['Admin session length', duration(config.adminAccessTokenTtlSeconds)],
          config && ['Passkeys', config.adminPasskeysEnabled ? 'On' : 'Off'],
          config && ['Audit log kept for', config.adminAuditRetentionDays > 0 ? plural(config.adminAuditRetentionDays, 'day') : 'Always'],
        ]))),
    card('Service', {},
      facts([
        ['Version', service.version ? h('code', null, service.version) : 'Not reported'],
        ['Started', time(service.started_at, { both: true, empty: 'Not reported' })],
        ['Database', service.db === 'ok' ? badge('Answering', 'good') : badge('Not answering', 'bad')],
        ['Database size', bytes(storage.db_bytes)],
        ['Encrypted notes stored', number(sync.notes_total)],
        ['Last note received', time(sync.last_received_at, { empty: 'None yet' })],
        ['Devices active just now', number(sessions.active), 'In touch within about 15 minutes. Others may be signed in too.'],
        traffic && ['Requests since start', number(traffic.requests_total)],
        traffic && ['Server errors since start', number(traffic.responses_5xx)],
        traffic && ['Refused as too many', number(traffic.responses_429)],
      ])),
  ];
}

export function overview({ signal }) {
  const box = h('div', { class: 'stack-lg' });
  const load = () => fill(box, {
    what: 'the overview',
    signal,
    rows: 6,
    load: async () => {
      // The extras only add rows, so the page still works without them.
      const optional = (path) => api(path, { signal }).catch(() => null);
      const [data, metrics, config] = await Promise.all([
        api('/overview', { signal }), optional('/metrics'),
        session.can('admin.config.read') ? optional('/config') : null,
      ]);
      return { data, traffic: metrics?.metrics, config };
    },
    render: ({ data, traffic, config }) => {
      const users = session.can('users.read');
      const link = (href) => (users ? href : null);
      return [
        statusBanner(data, warnings(data)),
        h('div', { class: 'stats' },
          stat('Users', data.users.total, `${number(data.users.new_24h)} new in 24 hours`, link('#/users')),
          stat('New this week', data.users.new_7d, 'Finished registering', link('#/users')),
          stat('Waiting to verify', data.registrations.pending, `${number(data.registrations.expired)} more expired`, link('#/registrations')),
          stat('Disabled users', data.users.disabled, 'Cannot sign in or sync', link('#/users?status=disabled'))),
        card('Sign-ups, last 14 days', {}, data.signups_by_day?.length ? signups(data.signups_by_day)
          : emptyState('No numbers yet', 'The server did not send sign-ups per day.')),
        ...details(data, traffic, config),
      ];
    },
  });
  load();
  return {
    title: 'Overview',
    view: [pageHead('Overview', 'Is Cotton healthy, and does anything need you?', button('Refresh', { iconName: 'refresh', onclick: load })), box],
  };
}
