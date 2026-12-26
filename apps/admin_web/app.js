const state = {
  apiBase: localStorage.getItem('cotton_admin_api') || 'http://127.0.0.1:8080',
  token: localStorage.getItem('cotton_admin_token') || '',
  me: null,
  selectedUserId: null,
};

const $ = (id) => document.getElementById(id);
const views = ['login', 'overview', 'users', 'audit', 'admins', 'settings'];

function showBanner(msg, kind = 'warn') {
  const el = $('banner');
  if (!msg) { el.classList.add('hidden'); el.textContent = ''; return; }
  el.classList.remove('hidden');
  el.textContent = msg;
  el.style.borderColor = kind === 'error' ? '#7a2f3e' : '#5a3d1f';
  el.style.background = kind === 'error' ? '#2a1216' : '#2a1d10';
  el.style.color = kind === 'error' ? '#ffd7dc' : '#ffdca8';
}

function setView(name) {
  for (const v of views) {
    const el = $(`view-${v}`);
    if (el) el.classList.toggle('hidden', v !== name);
  }
  document.querySelectorAll('.nav-item').forEach((b) => b.classList.toggle('active', b.dataset.view === name));
  const titles = {
    login: ['Sign in', 'Operator access to Cotton backend metadata.'],
    overview: ['Overview', 'Service/admin status. Metadata only.'],
    users: ['Users', 'Lookup end-user metadata and manage server access.'],
    audit: ['Audit log', 'Privileged admin actions.'],
    admins: ['Admin users', 'Owner-only admin account metadata and MFA reset.'],
    settings: ['My security', 'Manage your own MFA. Secrets shown once.'],
  };
  const t = titles[name] || titles.login;
  $('page-title').textContent = t[0];
  $('page-sub').textContent = t[1];
}

function apiUrl(path) {
  return state.apiBase.replace(/\/$/, '') + path;
}

async function api(path, opts = {}) {
  const headers = { 'Content-Type': 'application/json', ...(opts.headers || {}) };
  if (state.token) headers.Authorization = `Bearer ${state.token}`;
  const res = await fetch(apiUrl(path), { ...opts, headers });
  const text = await res.text();
  let data;
  try { data = text ? JSON.parse(text) : null; } catch { data = { raw: text }; }
  if (!res.ok) {
    const err = new Error((data && (data.error || data.code)) || `HTTP ${res.status}`);
    err.status = res.status;
    err.data = data;
    throw err;
  }
  return data;
}

function saveAuth() {
  localStorage.setItem('cotton_admin_api', state.apiBase);
  if (state.token) localStorage.setItem('cotton_admin_token', state.token);
  else localStorage.removeItem('cotton_admin_token');
}

function setAuthed(me, token) {
  state.me = me;
  if (token !== undefined) state.token = token;
  saveAuth();
  const authed = !!state.me && !!state.token;
  $('nav').classList.toggle('hidden', !authed);
  $('logout-btn').classList.toggle('hidden', !authed);
  $('actor').textContent = authed ? `${me.username} (${me.role})` : '';
  $('env-pill').textContent = `API: ${state.apiBase.replace(/^https?:\/\//, '')}`;
  $('m-role').textContent = me?.role || '-';
  $('m-mfa').textContent = me ? (me.mfa_enabled ? 'enabled' : 'not enabled') : '-';
  $('mfa-state').textContent = me ? (me.mfa_enabled ? 'MFA enabled' : 'MFA not enabled') : '-';
  document.querySelectorAll('.owner-only').forEach((el) => el.classList.toggle('hidden', me?.role !== 'owner'));
}

function clearAuth() {
  state.token = '';
  state.me = null;
  saveAuth();
  setAuthed(null, '');
  setView('login');
}

function fmt(v) {
  if (v === null || v === undefined || v === '') return '-';
  return String(v);
}
function fmtTs(v) {
  if (!v) return '-';
  try { return new Date(v).toLocaleString(); } catch { return String(v); }
}
function esc(s) {
  return String(s ?? '').replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;');
}

async function login() {
  $('login-error').textContent = '';
  state.apiBase = $('api-base').value.trim() || state.apiBase;
  saveAuth();
  const body = { username: $('login-username').value.trim(), password: $('login-password').value };
  const otp = $('login-otp').value.trim();
  if (otp) body.otp = otp;
  try {
    $('login-btn').disabled = true;
    const data = await api('/admin/v1/auth/login', { method: 'POST', body: JSON.stringify(body) });
    state.token = data.accessToken;
    setAuthed(data.admin, data.accessToken);
    $('login-password').value = ''; $('login-otp').value = '';
    showBanner(null);
    setView('overview');
    await refreshOverview();
  } catch (e) {
    $('login-error').textContent = e.data?.error || e.message;
  } finally {
    $('login-btn').disabled = false;
  }
}

async function refreshOverview() {
  try {
    const meRes = await api('/admin/v1/me');
    const me = meRes.admin || meRes;
    setAuthed(me, state.token);
    const health = await api('/admin/v1/health');
    $('health-json').textContent = JSON.stringify(health, null, 2);
    $('m-status').textContent = (health.ok || health.status === 'ready' || health.status === 'ok') ? 'ready' : 'not ready';
    await loadMetrics();
  } catch (e) {
    $('health-json').textContent = JSON.stringify({ error: e.message, detail: e.data }, null, 2);
    $('m-status').textContent = 'error';
    if (e.status === 401) { clearAuth(); showBanner('Session expired. Sign in again.'); }
  }
}

async function loadUsers() {
  const q = $('user-query').value.trim();
  const qs = q ? `?query=${encodeURIComponent(q)}` : '';
  const body = $('users-body');
  body.innerHTML = '<tr><td colspan="8" class="muted">Loading...</td></tr>';
  try {
    const data = await api('/admin/v1/users' + qs);
    const items = data.items || [];
    if (!items.length) { body.innerHTML = '<tr><td colspan="8" class="muted">No users found.</td></tr>'; return; }
    body.innerHTML = items.map((u) => `
      <tr>
        <td class="small mono">${esc(u.id)}</td>
        <td>${esc(u.username)}</td>
        <td>${u.disabled_at ? '<span style="color:#ff9aa6">disabled</span>' : '<span style="color:#8ff0b8">active</span>'}</td>
        <td>${fmt(u.session_count)}</td>
        <td>${fmt(u.encryptbox_count)} (${fmt(u.deleted_count)} del)</td>
        <td class="small">${esc(fmtTs(u.last_seen_at))}</td>
        <td class="small">${esc(fmtTs(u.last_sync_received_at))}</td>
        <td><button class="btn ghost" data-user="${esc(u.id)}">View</button></td>
      </tr>`).join('');
    body.querySelectorAll('[data-user]').forEach((btn) => btn.addEventListener('click', () => selectUser(btn.dataset.user)));
  } catch (e) {
    body.innerHTML = `<tr><td colspan="8" class="error">${esc(e.data?.error || e.message)}</td></tr>`;
    handleAuthError(e);
  }
}

async function selectUser(id) {
  state.selectedUserId = id;
  $('user-detail-id').textContent = id;
  $('user-detail').textContent = 'Loading...';
  try {
    const data = await api(`/admin/v1/users/${encodeURIComponent(id)}`);
    $('user-detail').textContent = JSON.stringify(data, null, 2);
  } catch (e) {
    $('user-detail').textContent = JSON.stringify({ error: e.message, detail: e.data }, null, 2);
    handleAuthError(e);
  }
}

async function userAction(action) {
  const id = state.selectedUserId;
  const reason = $('reason').value.trim();
  const sessionId = $('session-id') ? $('session-id').value.trim() : '';
  const msg = $('user-action-msg');
  msg.textContent = '';
  if (!id) { msg.textContent = 'Select a user first.'; return; }
  if (!reason) { msg.textContent = 'Reason is required.'; return; }
  if (!confirm(`Confirm ${action} for user ${id}? This affects server access/sync only (not local device data).`)) return;
  try {
    let path = `/admin/v1/users/${encodeURIComponent(id)}/${action}`;
    const body = { reason };
    if (action === 'revoke-sessions' && sessionId) { path = `/admin/v1/users/${encodeURIComponent(id)}/sessions/revoke`; body.sessionId = sessionId; }
    const data = await api(path, { method: 'POST', body: JSON.stringify(body) });
    msg.textContent = `Done: ${action}. sessionsRevoked=${data.sessionsRevoked ?? data.revokedCount ?? '-'}`;
    $('reason').value = ''; if ($('session-id')) $('session-id').value = '';
    await selectUser(id);
    await loadUsers();
  } catch (e) {
    msg.textContent = e.data?.error || e.message;
    handleAuthError(e);
  }
}

function auditQuery() {
  const p = new URLSearchParams();
  p.set('limit','100');
  const map = {action:'audit-action', actorAdminId:'audit-actor', targetType:'audit-target-type', targetId:'audit-target-id', outcome:'audit-outcome'};
  for (const [k,id] of Object.entries(map)) { const v=$(id)?.value?.trim(); if(v) p.set(k,v); }
  return p.toString();
}
async function loadAudit() {
  const body = $('audit-body');
  body.innerHTML = '<tr><td colspan="6" class="muted">Loading...</td></tr>';
  try {
    const data = await api('/admin/v1/audit?' + auditQuery());
    const items = data.items || [];
    if (!items.length) { body.innerHTML = '<tr><td colspan="6" class="muted">No audit events.</td></tr>'; return; }
    body.innerHTML = items.map((a) => `
      <tr>
        <td class="small">${esc(fmtTs(a.created_at))}</td>
        <td class="small">${esc(fmt(a.actor_admin_id))}<br><span class="muted">${esc(fmt(a.actor_role))}</span></td>
        <td>${esc(fmt(a.action))}</td>
        <td class="small">${esc(fmt(a.target_type))} ${esc(fmt(a.target_id))}</td>
        <td>${esc(fmt(a.outcome))}</td>
        <td class="small">${esc(fmt(a.reason))}</td>
      </tr>`).join('');
  } catch (e) {
    body.innerHTML = `<tr><td colspan="6" class="error">${esc(e.data?.error || e.message)}</td></tr>`;
    handleAuthError(e);
  }
}
async function exportAudit() {
  const msg = $('audit-msg'); msg.textContent = '';
  try {
    const res = await fetch(apiUrl('/admin/v1/audit/export?' + auditQuery() + '&format=jsonl'), { headers: { ...(state.token ? { Authorization: 'Bearer ' + state.token } : {}) } });
    const text = await res.text();
    if (!res.ok) { let d; try{d=JSON.parse(text);}catch{d={raw:text};} throw Object.assign(new Error(d.error||d.code||('HTTP '+res.status)), {status:res.status,data:d}); }
    const blob = new Blob([text], {type:'application/x-ndjson'});
    const a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = 'admin-audit.jsonl'; a.click(); URL.revokeObjectURL(a.href);
    msg.textContent = 'Export downloaded.';
  } catch (e) { msg.textContent = e.data?.error || e.message; handleAuthError(e); }
}
async function pruneAudit() {
  const msg = $('audit-msg'); msg.textContent = '';
  const reason = $('audit-prune-reason').value.trim();
  if (!reason) { msg.textContent = 'Prune reason is required.'; return; }
  if (!confirm('Prune old audit rows per retention config? This is controlled but destructive.')) return;
  try {
    const data = await api('/admin/v1/audit/prune', { method:'POST', body: JSON.stringify({ reason }) });
    msg.textContent = 'Pruned. deleted=' + (data.deletedCount ?? '-') + ' cutoff=' + (data.cutoff ?? '-');
    await loadAudit();
  } catch (e) { msg.textContent = e.data?.error || e.message; handleAuthError(e); }
}
async function loadMetrics() {
  const el = $('metrics-json'); if(!el) return;
  try {
    const [metrics, config, featureFlags, abuse] = await Promise.all([
      api('/admin/v1/metrics').catch(e=>({error:e.message, detail:e.data})),
      api('/admin/v1/config').catch(e=>({error:e.message, detail:e.data})),
      api('/admin/v1/feature-flags').catch(e=>({error:e.message, detail:e.data})),
      api('/admin/v1/abuse/summary').catch(e=>({error:e.message, detail:e.data})),
    ]);
    el.textContent = JSON.stringify({metrics, config, featureFlags, abuse}, null, 2);
  } catch (e) { el.textContent = JSON.stringify({error:e.message}, null, 2); }
}

async function loadAdmins() {
  const body = $('admins-body');
  body.innerHTML = '<tr><td colspan="6" class="muted">Loading...</td></tr>';
  try {
    const data = await api('/admin/v1/admin-users');
    const items = data.items || [];
    if (!items.length) { body.innerHTML = '<tr><td colspan="6" class="muted">No admin users.</td></tr>'; return; }
    body.innerHTML = items.map((a) => `
      <tr>
        <td class="small mono">${esc(a.id)}</td>
        <td>${esc(a.username)} ${a.disabled_at ? '<span class="muted">(disabled)</span>' : ''}</td>
        <td>${esc(a.role)}</td>
        <td>${a.mfa_enabled ? 'enabled' : 'not enabled'}</td>
        <td class="small">${esc(fmtTs(a.last_login_at))}</td>
        <td><button class="btn ghost" data-admin-id="${esc(a.id)}">Use id</button></td>
      </tr>`).join('');
    body.querySelectorAll('[data-admin-id]').forEach((btn) => btn.addEventListener('click', () => { $('admin-target').value = btn.dataset.adminId; }));
  } catch (e) {
    body.innerHTML = `<tr><td colspan="6" class="error">${esc(e.data?.error || e.message)}</td></tr>`;
    handleAuthError(e);
  }
}

function adminTarget() { return $('admin-target').value.trim(); }
function adminReason() { return $('admin-reason').value.trim(); }

async function createAdminUser() {
  const msg = $('admins-msg'); msg.textContent = '';
  const username = $('new-admin-username').value.trim();
  const password = $('new-admin-password').value;
  const role = $('new-admin-role').value;
  const reason = adminReason();
  if (!username || !password || !reason) { msg.textContent = 'Username, password, and reason are required.'; return; }
  try {
    await api('/admin/v1/admin-users', { method: 'POST', body: JSON.stringify({ username, password, role, reason }) });
    msg.textContent = 'Admin created.';
    $('new-admin-username').value = ''; $('new-admin-password').value = '';
    await loadAdmins();
  } catch (e) { msg.textContent = e.data?.error || e.message; handleAuthError(e); }
}

async function adminAction(action, bodyExtra = {}, confirmText) {
  const id = adminTarget(); const reason = adminReason();
  const msg = $('admins-msg'); msg.textContent = '';
  if (!id || !reason) { msg.textContent = 'Target admin id and reason are required.'; return; }
  if (confirmText && !confirm(confirmText)) return;
  try {
    const data = await api(`/admin/v1/admin-users/${encodeURIComponent(id)}/${action}`, { method: 'POST', body: JSON.stringify({ reason, ...bodyExtra }) });
    msg.textContent = `Done: ${action}.${data.sessionsRevoked !== undefined ? ' sessionsRevoked=' + data.sessionsRevoked : ''}`;
    await loadAdmins();
  } catch (e) { msg.textContent = e.data?.error || e.message; handleAuthError(e); }
}

async function resetAdminPassword() {
  const password = $('admin-new-password').value;
  if (!password) { $('admins-msg').textContent = 'New password is required.'; return; }
  await adminAction('reset-password', { password }, 'Reset password for this admin? This revokes their sessions.');
  $('admin-new-password').value = '';
}
async function resetAdminMfa() { await adminAction('reset-mfa', {}, 'Reset MFA for this admin? This revokes sessions and clears MFA/recovery codes.'); }
async function setAdminRole() { await adminAction('role', { role: $('admin-role').value }, 'Change role for this admin? This revokes their sessions.'); }
async function disableAdmin() { await adminAction('disable', {}, 'Disable this admin account?'); }
async function enableAdmin() { await adminAction('enable', {}, 'Enable this admin account?'); }
async function revokeAdminSessions() { await adminAction('revoke-sessions', {}, 'Revoke sessions for this admin?'); }

async function loadAdminSessions() {
  const id = adminTarget(); const msg = $('admins-msg');
  if (!id) { msg.textContent = 'Target admin id is required.'; return; }
  $('admin-sessions').textContent = 'Loading...';
  try {
    const data = await api(`/admin/v1/admin-users/${encodeURIComponent(id)}/sessions`);
    $('admin-sessions').textContent = JSON.stringify(data, null, 2);
  } catch (e) { $('admin-sessions').textContent = JSON.stringify({ error: e.message, detail: e.data }, null, 2); handleAuthError(e); }
}

async function loadMySessions() {
  try {
    const data = await api('/admin/v1/me/sessions');
    $('my-sessions').textContent = JSON.stringify(data, null, 2);
  } catch (e) { $('my-sessions').textContent = JSON.stringify({ error: e.message, detail: e.data }, null, 2); handleAuthError(e); }
}
async function revokeMySessions() {
  const msg = $('my-sessions-msg'); msg.textContent = '';
  const sessionId = $('my-session-id').value.trim();
  const body = { reason: 'self revoke from admin console' };
  if (sessionId) body.sessionId = sessionId; else body.all_except_current = true;
  if (!confirm('Revoke selected session (or all except current)?')) return;
  try {
    const data = await api('/admin/v1/me/sessions/revoke', { method: 'POST', body: JSON.stringify(body) });
    msg.textContent = 'Revoked. ' + JSON.stringify(data);
    await loadMySessions();
  } catch (e) { msg.textContent = e.data?.error || e.message; handleAuthError(e); }
}

function showSecret(title, payload) {
  $('secret-box').classList.remove('hidden');
  $('secret-content').textContent = `${title}\n\n${JSON.stringify(payload, null, 2)}`;
}

async function mfaEnroll() {
  $('mfa-msg').textContent = '';
  try {
    const data = await api('/admin/v1/auth/mfa/enroll', { method: 'POST' });
    showSecret('MFA enrollment (save secret/otpauth URI now; shown once):', data);
    $('mfa-msg').textContent = 'Enrollment created. Scan/enter secret in authenticator, then confirm with a 6-digit code.';
  } catch (e) { $('mfa-msg').textContent = e.data?.error || e.message; handleAuthError(e); }
}

async function mfaConfirm() {
  $('mfa-msg').textContent = '';
  const code = $('mfa-code').value.trim();
  const revoke_all_sessions = $('revoke-all').checked;
  if (!code) { $('mfa-msg').textContent = 'Code is required.'; return; }
  try {
    const data = await api('/admin/v1/auth/mfa/confirm', { method: 'POST', body: JSON.stringify({ code, revoke_all_sessions }) });
    showSecret('MFA enabled. Recovery codes (shown once):', data);
    $('mfa-msg').textContent = data.sessions_note || 'MFA enabled.';
    await refreshOverview();
    if (revoke_all_sessions) { clearAuth(); showBanner('MFA confirmed and all sessions revoked. Sign in again.'); }
  } catch (e) { $('mfa-msg').textContent = e.data?.error || e.message; handleAuthError(e); }
}

async function mfaDisable() {
  $('mfa-msg').textContent = '';
  const code = $('mfa-code').value.trim();
  const reason = $('mfa-reason').value.trim();
  const revoke_all_sessions = $('revoke-all').checked;
  if (!code || !reason) { $('mfa-msg').textContent = 'Code and reason are required.'; return; }
  if (!confirm('Disable your MFA?')) return;
  try {
    const data = await api('/admin/v1/auth/mfa/disable', { method: 'POST', body: JSON.stringify({ code, reason, revoke_all_sessions }) });
    $('secret-box').classList.add('hidden');
    $('mfa-msg').textContent = data.sessions_note || 'MFA disabled.';
    await refreshOverview();
    if (revoke_all_sessions) { clearAuth(); showBanner('MFA disabled and all sessions revoked. Sign in again.'); }
  } catch (e) { $('mfa-msg').textContent = e.data?.error || e.message; handleAuthError(e); }
}

async function mfaRegen() {
  $('mfa-msg').textContent = '';
  const code = $('mfa-code').value.trim();
  const reason = $('mfa-reason').value.trim();
  const revoke_all_sessions = $('revoke-all').checked;
  if (!code || !reason) { $('mfa-msg').textContent = 'Code and reason are required.'; return; }
  if (!confirm('Regenerate recovery codes? Old codes will stop working.')) return;
  try {
    const data = await api('/admin/v1/auth/mfa/recovery-codes/regenerate', { method: 'POST', body: JSON.stringify({ code, reason, revoke_all_sessions }) });
    showSecret('New recovery codes (shown once):', data);
    $('mfa-msg').textContent = data.sessions_note || 'Recovery codes regenerated.';
    if (revoke_all_sessions) { clearAuth(); showBanner('Recovery codes regenerated and all sessions revoked. Sign in again.'); }
  } catch (e) { $('mfa-msg').textContent = e.data?.error || e.message; handleAuthError(e); }
}

async function mfaRemaining() {
  $('mfa-msg').textContent = '';
  try {
    const data = await api('/admin/v1/auth/mfa/recovery-codes');
    $('mfa-msg').textContent = `Remaining recovery codes: ${data.remaining}`;
  } catch (e) { $('mfa-msg').textContent = e.data?.error || e.message; handleAuthError(e); }
}

// ---- Passkey / WebAuthn helpers ----
function b64urlToBuf(b64url) {
  const pad = '='.repeat((4 - (b64url.length % 4)) % 4);
  const b64 = (b64url + pad).replace(/-/g, '+').replace(/_/g, '/');
  const bin = atob(b64);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  return bytes.buffer;
}
function bufToB64url(buf) {
  const bytes = new Uint8Array(buf);
  let bin = '';
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '');
}
function publicKeyFromOptions(options) {
  const pk = JSON.parse(JSON.stringify(options.publicKey || options));
  pk.challenge = b64urlToBuf(pk.challenge);
  if (pk.user && pk.user.id) pk.user.id = b64urlToBuf(pk.user.id);
  if (Array.isArray(pk.excludeCredentials)) pk.excludeCredentials = pk.excludeCredentials.map(c => ({ ...c, id: b64urlToBuf(c.id) }));
  if (Array.isArray(pk.allowCredentials)) pk.allowCredentials = pk.allowCredentials.map(c => ({ ...c, id: b64urlToBuf(c.id) }));
  return pk;
}
function credentialToJSON(cred) {
  if (!cred) return null;
  const obj = { id: cred.id, rawId: bufToB64url(cred.rawId), type: cred.type, authenticatorAttachment: cred.authenticatorAttachment || null };
  const r = cred.response;
  obj.response = { clientDataJSON: bufToB64url(r.clientDataJSON) };
  if (r.attestationObject) obj.response.attestationObject = bufToB64url(r.attestationObject);
  if (r.authenticatorData) obj.response.authenticatorData = bufToB64url(r.authenticatorData);
  if (r.signature) obj.response.signature = bufToB64url(r.signature);
  if (r.userHandle) obj.response.userHandle = bufToB64url(r.userHandle);
  if (typeof r.getTransports === 'function') obj.response.transports = r.getTransports();
  return obj;
}
function passkeySupported() { return !!(window.PublicKeyCredential && navigator.credentials); }

async function loginWithPasskey() {
  $('login-error').textContent = '';
  if (!passkeySupported()) { $('login-error').textContent = 'Passkeys are not supported in this browser.'; return; }
  state.apiBase = $('api-base').value.trim() || state.apiBase;
  saveAuth();
  const username = $('login-username').value.trim();
  const password = $('login-password').value;
  if (!username || !password) { $('login-error').textContent = 'Username and password are required for passkey sign-in.'; return; }
  try {
    $('login-passkey-btn').disabled = true;
    const opt = await api('/admin/v1/auth/passkey/login/options', { method: 'POST', body: JSON.stringify({ username, password }) });
    const assertion = await navigator.credentials.get({ publicKey: publicKeyFromOptions(opt.options) });
    const data = await api('/admin/v1/auth/passkey/login/verify', { method: 'POST', body: JSON.stringify({ pendingLoginId: opt.pendingLoginId, challengeId: opt.challengeId, credential: credentialToJSON(assertion) }) });
    state.token = data.accessToken;
    setAuthed(data.admin, data.accessToken);
    $('login-password').value = ''; $('login-otp').value = '';
    showBanner(null);
    setView('overview');
    await refreshOverview();
  } catch (e) {
    if (e && e.name === 'NotAllowedError') $('login-error').textContent = 'Passkey sign-in was cancelled.';
    else $('login-error').textContent = e.data?.error || e.message;
  } finally {
    $('login-passkey-btn').disabled = false;
  }
}

async function loadPasskeys() {
  const body = $('passkeys-body');
  if (!body) return;
  body.innerHTML = '<tr><td colspan="5" class="muted">Loading...</td></tr>';
  try {
    const data = await api('/admin/v1/auth/passkey/credentials');
    const items = data.items || [];
    $('passkey-state').textContent = items.length ? (items.length + ' passkey(s)') : 'No passkeys';
    if (!items.length) { body.innerHTML = '<tr><td colspan="5" class="muted">No passkeys registered.</td></tr>'; return; }
    body.innerHTML = items.map((p) => `
      <tr>
        <td>${esc(p.name || '-')}</td>
        <td class="small">${esc(fmtTs(p.createdAt))}</td>
        <td class="small">${esc(fmtTs(p.lastUsedAt))}</td>
        <td>${fmt(p.signCount)}</td>
        <td><button class="btn danger" data-passkey-del="${esc(p.id)}">Remove</button></td>
      </tr>`).join('');
    body.querySelectorAll('[data-passkey-del]').forEach((btn) => btn.addEventListener('click', () => deletePasskey(btn.dataset.passkeyDel)));
  } catch (e) {
    body.innerHTML = `<tr><td colspan="5" class="error">${esc(e.data?.error || e.message)}</td></tr>`;
    $('passkey-state').textContent = 'Unavailable';
    handleAuthError(e);
  }
}

async function registerPasskey() {
  const msg = $('passkey-msg');
  msg.textContent = '';
  if (!passkeySupported()) { msg.textContent = 'Passkeys are not supported in this browser.'; return; }
  const name = $('passkey-name').value.trim() || 'Passkey';
  try {
    $('passkey-register').disabled = true;
    const opt = await api('/admin/v1/auth/passkey/register/options', { method: 'POST' });
    const created = await navigator.credentials.create({ publicKey: publicKeyFromOptions(opt.options) });
    await api('/admin/v1/auth/passkey/register/verify', { method: 'POST', body: JSON.stringify({ challengeId: opt.challengeId, name, credential: credentialToJSON(created) }) });
    msg.textContent = 'Passkey registered.';
    $('passkey-name').value = '';
    await loadPasskeys();
  } catch (e) {
    if (e && e.name === 'NotAllowedError') msg.textContent = 'Passkey registration was cancelled.';
    else msg.textContent = e.data?.error || e.message;
    handleAuthError(e);
  } finally {
    $('passkey-register').disabled = false;
  }
}

async function deletePasskey(id) {
  const reason = $('mfa-reason').value.trim() || prompt('Reason for removing this passkey (required):') || '';
  const msg = $('passkey-msg');
  if (!reason.trim()) { msg.textContent = 'Reason is required to remove a passkey.'; return; }
  if (!confirm('Remove this passkey? This cannot be undone.')) return;
  try {
    const res = await fetch(apiUrl('/admin/v1/auth/passkey/credentials/' + encodeURIComponent(id)), {
      method: 'DELETE',
      headers: { 'Content-Type': 'application/json', ...(state.token ? { Authorization: 'Bearer ' + state.token } : {}) },
      body: JSON.stringify({ reason })
    });
    const text = await res.text();
    let data; try { data = text ? JSON.parse(text) : null; } catch { data = { raw: text }; }
    if (!res.ok) { const err = new Error((data && (data.error || data.code)) || ('HTTP ' + res.status)); err.status = res.status; err.data = data; throw err; }
    msg.textContent = 'Passkey removed.';
    await loadPasskeys();
  } catch (e) { msg.textContent = e.data?.error || e.message; handleAuthError(e); }
}

function handleAuthError(e) {
  if (e.status === 401) { clearAuth(); showBanner('Session expired or unauthorized. Sign in again.'); }
  if (e.status === 403 && e.data?.code === 'mfa_required') { showBanner('MFA is required by policy. Enroll and confirm MFA in My security.'); setView('settings'); }
}

async function navigate(view) {
  if (!state.token || !state.me) { setView('login'); return; }
  setView(view);
  if (view === 'overview') await refreshOverview();
  if (view === 'users') await loadUsers();
  if (view === 'audit') await loadAudit();
  if (view === 'admins') await loadAdmins();
  if (view === 'settings') { await refreshOverview(); await loadPasskeys(); await loadMySessions(); }
}

function bind() {
  $('api-base').value = state.apiBase;
  $('login-btn').addEventListener('click', login);
  $('login-passkey-btn').addEventListener('click', loginWithPasskey);
  $('logout-btn').addEventListener('click', async () => { try { await api('/admin/v1/auth/logout', { method: 'POST' }); } catch {} clearAuth(); });
  document.querySelectorAll('.nav-item').forEach((btn) => btn.addEventListener('click', () => navigate(btn.dataset.view)));
  $('refresh-health').addEventListener('click', refreshOverview);
  $('user-search').addEventListener('click', loadUsers);
  $('disable-user').addEventListener('click', () => userAction('disable'));
  $('enable-user').addEventListener('click', () => userAction('enable'));
  $('revoke-user').addEventListener('click', () => userAction('revoke-sessions'));
  $('refresh-audit').addEventListener('click', loadAudit);
  $('export-audit').addEventListener('click', exportAudit);
  $('prune-audit').addEventListener('click', pruneAudit);
  $('refresh-metrics').addEventListener('click', loadMetrics);
  $('refresh-admins').addEventListener('click', loadAdmins);
  $('create-admin').addEventListener('click', createAdminUser);
  $('set-admin-role').addEventListener('click', setAdminRole);
  $('disable-admin').addEventListener('click', disableAdmin);
  $('enable-admin').addEventListener('click', enableAdmin);
  $('reset-admin-password').addEventListener('click', resetAdminPassword);
  $('reset-mfa').addEventListener('click', resetAdminMfa);
  $('revoke-admin-sessions').addEventListener('click', revokeAdminSessions);
  $('view-admin-sessions').addEventListener('click', loadAdminSessions);
  $('refresh-my-sessions').addEventListener('click', loadMySessions);
  $('revoke-my-session').addEventListener('click', revokeMySessions);
  $('mfa-enroll').addEventListener('click', mfaEnroll);
  $('mfa-confirm').addEventListener('click', mfaConfirm);
  $('mfa-disable').addEventListener('click', mfaDisable);
  $('mfa-regen').addEventListener('click', mfaRegen);
  $('mfa-remaining').addEventListener('click', mfaRemaining);
  $('passkey-register').addEventListener('click', registerPasskey);
  $('passkey-refresh').addEventListener('click', loadPasskeys);
}

async function boot() {
  bind();
  setAuthed(null, state.token);
  if (state.token) {
    try {
      const me = await api('/admin/v1/me');
      setAuthed(me, state.token);
      setView('overview');
      await refreshOverview();
      return;
    } catch {
      clearAuth();
    }
  }
  setView('login');
}

boot();
