// Names for the ids in the audit log, kept for as long as the page is open.

import { api, session } from './api.js';

const admins = new Map();
const users = new Map();

export function remember(kind, id, name) {
  if (id && name) (kind === 'admin' ? admins : users).set(id, name);
}

export function nameOf(kind, id) {
  return (kind === 'admin' ? admins : users).get(id) ?? null;
}

export function forgetNames() {
  admins.clear();
  users.clear();
}

export async function loadAdmins(options) {
  const { items } = await api('/admin-users', options);
  items.forEach((item) => remember('admin', item.id, item.username));
  return items;
}

/** Looks up a few users that are still unknown; the API is rate limited. */
export async function lookUpUsers(ids, { signal, most = 8 } = {}) {
  if (!session.can('users.read')) return;
  const unknown = [...new Set(ids)].filter((id) => id && !users.has(id)).slice(0, most);
  await Promise.all(unknown.map(async (id) => {
    try {
      const { user } = await api(`/users/${encodeURIComponent(id)}`, { signal });
      remember('user', id, user.username);
    } catch {
      // Deleted or not readable: the log keeps showing the short id.
    }
  }));
}
