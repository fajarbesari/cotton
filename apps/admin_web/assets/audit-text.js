// Turns audit records into sentences. No DOM here, so `node --test` can check it.

import { roleName } from './format.js';

// [label for the filter, sentence after the admin's name]. {target} is the
// account the action was about.
const ACTIONS = {
  'admin.login.success': ['Signed in', 'signed in'],
  'admin.login.code_required': ['Asked for a sign-in code', 'entered the right password and was asked for a code'],
  'admin.login.failure': ['Sign-in failed', 'tried to sign in and failed'],
  'admin.logout': ['Signed out', 'signed out'],
  'admin.password.change': ['Changed own password', 'changed their password'],
  'admin.user.disable': ['Disabled a user', 'disabled {target}'],
  'admin.user.enable': ['Enabled a user', 'enabled {target}'],
  'admin.user.revoke_sessions': ['Signed a user out', 'signed {target} out on every device'],
  'admin.user.revoke_session': ['Signed out one device', 'signed out one device of {target}'],
  'admin.registration.cancel': ['Cancelled a registration', 'cancelled the registration of {target}'],
  'admin.admin_user.create': ['Added an admin', 'added {target} as an admin'],
  'admin.admin_user.disable': ['Disabled an admin', 'disabled {target}'],
  'admin.admin_user.enable': ['Enabled an admin', 'enabled {target}'],
  'admin.admin_user.role_change': ['Changed a role', 'changed the role of {target}'],
  'admin.admin_user.password_reset': ['Reset an admin password', 'reset the password of {target}'],
  'admin.mfa.reset': ['Reset two-step sign-in', 'reset two-step sign-in for {target}'],
  'admin.mfa.enroll': ['Started two-step setup', 'started setting up two-step sign-in'],
  'admin.mfa.confirm': ['Turned on two-step sign-in', 'turned on two-step sign-in'],
  'admin.mfa.disable': ['Turned off two-step sign-in', 'turned off two-step sign-in'],
  'admin.mfa.recovery_codes.regenerate': ['Made new recovery codes', 'made new recovery codes'],
  'admin.session.revoke': ['Ended admin sessions', 'ended sessions of {target}'],
  'admin.passkey.register_options': ['Started adding a passkey', 'started adding a passkey'],
  'admin.passkey.register.success': ['Added a passkey', 'added a passkey'],
  'admin.passkey.register.failure': ['Adding a passkey failed', 'tried to add a passkey and failed'],
  'admin.passkey.revoke': ['Removed a passkey', 'removed a passkey'],
  'admin.passkey.login.success': ['Signed in with a passkey', 'signed in with a passkey'],
  'admin.passkey.login.failure': ['Passkey sign-in failed', 'tried to sign in with a passkey and failed'],
  'admin.passkey.login_options.failure': ['Passkey sign-in refused', 'tried to start a passkey sign-in and failed'],
  'admin.bootstrap.owner_created': ['Created the first owner', 'created the first owner account, {target}'],
  'admin.audit.export': ['Exported the audit log', 'exported the audit log'],
  'admin.audit.prune': ['Deleted old audit entries', 'deleted old audit entries'],
  'admin.authz.denied': ['Blocked by permissions', 'was blocked: their role does not allow this'],
};

export function auditActions() {
  return Object.entries(ACTIONS).map(([value, [label]]) => ({ value, label }));
}

export const OUTCOMES = {
  success: { label: 'Done', tone: 'good' },
  failure: { label: 'Failed', tone: 'bad' },
  denied: { label: 'Blocked', tone: 'warn' },
  not_found: { label: 'Not found', tone: 'warn' },
};

export function auditMetadata(entry) {
  if (entry.metadata && typeof entry.metadata === 'object') return entry.metadata;
  try {
    const parsed = JSON.parse(entry.metadataJson ?? 'null');
    return parsed && typeof parsed === 'object' ? parsed : {};
  } catch {
    return {};
  }
}

/** The end user or admin an entry is about: `{ kind, id, name }`, or null. */
export function auditTarget(entry) {
  const meta = auditMetadata(entry);
  const name = entry.targetUsername ?? meta.targetUsername ?? null;
  switch (entry.targetType) {
    case 'user':
      return { kind: 'user', id: entry.targetId, name };
    case 'session':
      return meta.userId ? { kind: 'user', id: meta.userId, name } : null;
    case 'admin_user':
      return { kind: 'admin', id: entry.targetId, name: name ?? meta.username ?? null };
    case 'admin_session':
      return meta.targetAdminId ? { kind: 'admin', id: meta.targetAdminId, name } : null;
    default:
      return entry.targetId ? { kind: 'other', id: entry.targetId, name: name ?? meta.email ?? null } : null;
  }
}

/** `{ before, target, after }`: the parts of the sentence around the target. */
export function auditSentence(entry) {
  const known = ACTIONS[entry.action];
  const meta = auditMetadata(entry);
  let text = known
    ? known[1]
    : `did “${String(entry.action ?? 'something').replace(/^admin\./, '').replace(/[._]/g, ' ')}”`;

  // An attempt must not read like something that happened.
  if (known && entry.outcome !== 'success' && !/fail|denied/.test(entry.action)) {
    text = `tried, without success: ${text}`;
  }
  const target = auditTarget(entry);
  const self = target?.kind === 'admin' && target.id && target.id === entry.actorAdminId;
  if (entry.action === 'admin.session.revoke' && (self || meta.self === true || !target)) {
    text = 'ended their own sessions';
  }
  if (entry.action === 'admin.admin_user.role_change' && meta.newRole) {
    text += ` from ${roleName(meta.oldRole)} to ${roleName(meta.newRole)}`;
  }
  if (entry.action === 'admin.audit.prune' && Number.isFinite(meta.deletedCount)) {
    text += ` (${meta.deletedCount})`;
  }
  const [before, after] = text.split('{target}');
  return { before, target: after === undefined ? null : target, after: after ?? '' };
}
