// Pure text helpers. No DOM here, so `node --test` can check them.

const DATE_TIME = { dateStyle: 'medium', timeStyle: 'short' };

export function parseDate(value) {
  if (!value) return null;
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? null : date;
}

export function exactTime(value) {
  const date = parseDate(value);
  return date ? date.toLocaleString(undefined, DATE_TIME) : '';
}

const STEPS = [
  ['year', 31536000],
  ['month', 2592000],
  ['day', 86400],
  ['hour', 3600],
  ['minute', 60],
];

/** "3 hours ago", "in 5 minutes", "just now". */
export function relativeTime(value, now = Date.now()) {
  const date = parseDate(value);
  if (!date) return '';
  const seconds = (date.getTime() - now) / 1000;
  const size = Math.abs(seconds);
  if (size < 45) return seconds > 0 ? 'in a moment' : 'just now';
  // Up to the next unit once rounding would show "60 minutes" or "24 hours".
  const at = STEPS.findIndex(([, length], i) => {
    const smaller = STEPS[i + 1]?.[1];
    return size >= length || !smaller || Math.round(size / smaller) * smaller >= length;
  });
  const [unit, length] = STEPS[at];
  const text = plural(Math.max(1, Math.round(size / length)), unit);
  return seconds > 0 ? `in ${text}` : `${text} ago`;
}

/** "4 days 3 hours", "12 minutes". */
export function duration(seconds) {
  const total = Math.max(0, Math.floor(Number(seconds) || 0));
  if (total < 60) return 'less than a minute';
  const parts = [];
  let rest = total;
  for (const [unit, length] of [['day', 86400], ['hour', 3600], ['minute', 60]]) {
    const count = Math.floor(rest / length);
    rest -= count * length;
    if (count) parts.push(plural(count, unit));
    if (parts.length === 2) break;
  }
  return parts.join(' ');
}

export function number(value) {
  return (Number(value) || 0).toLocaleString();
}

export function plural(count, one, many = `${one}s`) {
  return `${number(count)} ${Number(count) === 1 ? one : many}`;
}

export function bytes(value) {
  let size = Number(value) || 0;
  const units = ['bytes', 'KB', 'MB', 'GB', 'TB'];
  let unit = 0;
  while (size >= 1024 && unit < units.length - 1) {
    size /= 1024;
    unit += 1;
  }
  const digits = unit === 0 || size >= 100 ? 0 : 1;
  return `${size.toLocaleString(undefined, { maximumFractionDigits: digits })} ${units[unit]}`;
}

/** A UTC day such as "2026-12-27" as "27 Dec", without a time zone shift. */
export function shortDay(day) {
  const date = parseDate(`${day}T00:00:00Z`);
  if (!date) return String(day ?? '');
  return date.toLocaleDateString(undefined, { day: 'numeric', month: 'short', timeZone: 'UTC' });
}

/** Enough of an id to tell two apart; the full id stays available elsewhere. */
export function shortId(id) {
  const text = String(id ?? '');
  return text.length > 10 ? `${text.slice(0, 8)}…` : text;
}

export const ROLES = {
  owner: { name: 'Owner', help: 'Everything, including managing other admins.' },
  ops: { name: 'Operations', help: 'Service status, users, registrations and the audit log.' },
  support_readonly: {
    name: 'Support',
    help: 'Users and registrations, including disabling accounts and signing them out.',
  },
  auditor: { name: 'Auditor', help: 'Service status and the audit log. Cannot change anything.' },
};

export function roleName(role) {
  return ROLES[role]?.name ?? String(role ?? 'Unknown role');
}
