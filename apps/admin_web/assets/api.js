// The admin API and the session. The token stays in sessionStorage: it goes away
// with the tab and is never written to the page, the address or the console.

const TOKEN_KEY = 'cotton_admin_token';
const EXPIRES_KEY = 'cotton_admin_expires';
const BASE_KEY = 'cotton_admin_api';

/** Only a developer's own machine may point the console at another server. */
export const isLocal = ['localhost', '127.0.0.1', '[::1]'].includes(window.location.hostname);

// Earlier versions kept the token in localStorage, where it outlived the tab.
localStorage.removeItem(TOKEN_KEY);
if (!isLocal) localStorage.removeItem(BASE_KEY);

export function apiBase() {
  return (isLocal && localStorage.getItem(BASE_KEY)) || window.location.origin;
}

export function setApiBase(value) {
  if (!isLocal) return;
  const base = value.trim().replace(/\/+$/, '');
  if (base && base !== window.location.origin) localStorage.setItem(BASE_KEY, base);
  else localStorage.removeItem(BASE_KEY);
}

export const session = {
  me: null,
  get token() {
    return sessionStorage.getItem(TOKEN_KEY) || '';
  },
  /** When the token stops working, in milliseconds, or null if unknown. */
  get expiresAt() {
    return Number(sessionStorage.getItem(EXPIRES_KEY)) || null;
  },
  start(token, expiresInSeconds) {
    sessionStorage.setItem(TOKEN_KEY, token);
    if (expiresInSeconds > 0) {
      sessionStorage.setItem(EXPIRES_KEY, String(Date.now() + expiresInSeconds * 1000));
    } else {
      sessionStorage.removeItem(EXPIRES_KEY);
    }
  },
  clear() {
    this.me = null;
    sessionStorage.removeItem(TOKEN_KEY);
    sessionStorage.removeItem(EXPIRES_KEY);
  },
  can(permission) {
    return this.me?.permissions?.includes(permission) ?? false;
  },
};

export class ApiError extends Error {
  constructor(message, { status = 0, code = '' } = {}) {
    super(message);
    this.name = 'ApiError';
    this.status = status;
    this.code = code;
  }
}

const MESSAGES = {
  forbidden: 'Your role does not allow this. Ask an owner if you need it.',
  invalid_code: 'That code did not work. Each code works only once. If you just used a code, wait for your authenticator app to show a new 6-digit code (they change about every 30 seconds), then try again.',
  mfa_code_replayed: 'This code was already used. Wait for your authenticator app to show a new 6-digit code (they change about every 30 seconds), then enter that new code and try again.',
  mfa_locked: 'Too many wrong codes. Wait a few minutes and try again.',
  mfa_required_by_policy: 'Two-step sign-in is required on this server, so it cannot be turned off.',
  weak_password: 'Choose a password of at least 12 characters.',
  password_unchanged: 'The new password must be different from the current one.',
  username_exists: 'An admin with this username already exists.',
  last_owner: 'This is the last active owner. Make someone else an owner first.',
  last_mfa_factor: 'This is your only second step. Set up an authenticator app before removing it.',
  own_account: 'For your own account, use My security instead.',
  audit_prune_disabled: 'Deleting old entries is turned off on this server.',
  passkeys_disabled: 'Passkeys are not turned on for this server.',
  passkey_config_error: 'Passkeys are not set up correctly on this server.',
  passkey_not_registered: 'No passkey is registered for this account. Use a code instead.',
  credential_exists: 'This passkey is already registered.',
  invalid_credential: 'The passkey could not be checked. Try again.',
  invalid_challenge: 'That took too long. Try again.',
};

function describe(status, code, serverText) {
  if (MESSAGES[code]) return MESSAGES[code];
  if (status === 429) return 'Too many requests. Wait a minute and try again.';
  if (status === 404) return 'This no longer exists. Refresh the page to see the current state.';
  if (status === 403) return MESSAGES.forbidden;
  if (status >= 500) return 'The server had a problem. Try again in a moment.';
  if (typeof serverText === 'string' && serverText) {
    const text = serverText.charAt(0).toUpperCase() + serverText.slice(1);
    return /[.!?]$/.test(text) ? text : `${text}.`;
  }
  return 'The request failed. Try again.';
}

let gate = () => {};
/** Called when the session ended or first sign-in steps are still open. */
export function onGate(handler) {
  gate = handler;
}

/**
 * Calls the admin API. Options: `method`, `body` (sent as JSON), `signal`,
 * `text` (return the raw text instead of parsed JSON).
 */
export async function api(path, { method = 'GET', body, signal, text = false } = {}) {
  const token = session.token;
  const headers = {};
  if (token) headers.Authorization = `Bearer ${token}`;
  if (body !== undefined) headers['Content-Type'] = 'application/json';

  let response;
  let raw;
  try {
    response = await fetch(`${apiBase()}/admin/v1${path}`, {
      method,
      headers,
      body: body === undefined ? undefined : JSON.stringify(body),
      signal,
      cache: 'no-store',
      credentials: 'omit',
    });
    raw = await response.text();
  } catch (error) {
    if (error.name === 'AbortError') throw error;
    throw new ApiError('Could not reach the server. Check your connection and try again.', { code: 'network' });
  }

  let data = null;
  try {
    data = raw ? JSON.parse(raw) : null;
  } catch {
    // Checked below: a proxy may answer with an HTML page.
  }
  if (response.ok) {
    if (text) return raw;
    if (data && typeof data === 'object') return data;
    throw new ApiError('The server sent an answer this page does not understand.', { status: response.status });
  }

  const code = typeof data?.code === 'string' ? data.code : '';
  const error = new ApiError(describe(response.status, code, data?.error), { status: response.status, code });
  if (token && token === session.token) {
    // 401 also answers a wrong password or a missing code; only the others end
    // the session.
    if (response.status === 401 && !['invalid_credentials', 'mfa_code_required'].includes(code)) gate('expired');
    else if (code === 'password_change_required' || code === 'mfa_required' || code === 'mfa_enrollment_required') gate('setup');
  }
  throw error;
}

export async function loadMe() {
  const data = await api('/me');
  const me = { ...data, ...(data.admin ?? {}) };
  session.me = {
    id: me.id,
    username: me.username ?? '',
    role: me.role ?? '',
    lastLoginAt: me.lastLoginAt ?? null,
    mfaEnabled: me.mfa_enabled === true,
    permissions: Array.isArray(me.permissions) ? me.permissions : [],
    passwordChangeRequired: me.password_change_required === true,
    mfaEnrollmentRequired: me.mfa_enrollment_required === true,
  };
  return session.me;
}
