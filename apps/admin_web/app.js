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
    const me = await api('/admin/v1/me');
    setAuthed(me, state.token);
    const health = await api('/admin/v1/health');
    $('health-json').textContent = JSON.stringify(health, null, 2);
    $('m-status').textContent = health.ok ? 'ready' : 'not ready';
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
  const msg = $('user-action-msg');
  msg.textContent = '';
  if (!id) { msg.textContent = 'Select a user first.'; return; }
  if (!reason) { msg.textContent = 'Reason is required.'; return; }
  if (!confirm(`Confirm ${action} for user ${id}? This affects server access/sync only (not local device data).`)) return;
  try {
    const data = await api(`/admin/v1/users/${encodeURIComponent(id)}/${action}`, { method: 'POST', body: JSON.stringify({ reason }) });
    msg.textContent = `Done: ${action}. sessionsRevoked=${data.sessionsRevoked ?? '-'}`;
    $('reason').value = '';
    await selectUser(id);
    await loadUsers();
  } catch (e) {
    msg.textContent = e.data?.error || e.message;
    handleAuthError(e);
  }
}

async function loadAudit() {
  const body = $('audit-body');
  body.innerHTML = '<tr><td colspan="6" class="muted">Loading...</td></tr>';
  try {
    const data = await api('/admin/v1/audit?limit=100');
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
        <td>${esc(a.username)}</td>
        <td>${esc(a.role)}</td>
        <td>${a.mfa_enabled ? 'enabled' : 'not enabled'}</td>
        <td class="small">${esc(fmtTs(a.last_login_at))}</td>
        <td><button class="btn ghost" data-admin-id="${esc(a.id)}">Use id</button></td>
      </tr>`).join('');
    body.querySelectorAll('[data-admin-id]').forEach((btn) => btn.addEventListener('click', () => { $('reset-target').value = btn.dataset.adminId; }));
  } catch (e) {
    body.innerHTML = `<tr><td colspan="6" class="error">${esc(e.data?.error || e.message)}</td></tr>`;
    handleAuthError(e);
  }
}

async function resetAdminMfa() {
  const id = $('reset-target').value.trim();
  const reason = $('reset-reason').value.trim();
  const msg = $('admins-msg');
  msg.textContent = '';
  if (!id || !reason) { msg.textContent = 'Target admin id and reason are required.'; return; }
  if (!confirm(`Reset MFA for admin ${id}? This revokes their sessions and clears MFA/recovery codes.`)) return;
  try {
    const data = await api(`/admin/v1/admin-users/${encodeURIComponent(id)}/reset-mfa`, { method: 'POST', body: JSON.stringify({ reason }) });
    msg.textContent = `Reset done. sessionsRevoked=${data.sessionsRevoked ?? '-'} mfa_enabled=${data.admin?.mfa_enabled}`;
    await loadAdmins();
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
  if (view === 'settings') await refreshOverview();
}

function bind() {
  $('api-base').value = state.apiBase;
  $('login-btn').addEventListener('click', login);
  $('logout-btn').addEventListener('click', async () => { try { await api('/admin/v1/auth/logout', { method: 'POST' }); } catch {} clearAuth(); });
  document.querySelectorAll('.nav-item').forEach((btn) => btn.addEventListener('click', () => navigate(btn.dataset.view)));
  $('refresh-health').addEventListener('click', refreshOverview);
  $('user-search').addEventListener('click', loadUsers);
  $('disable-user').addEventListener('click', () => userAction('disable'));
  $('enable-user').addEventListener('click', () => userAction('enable'));
  $('revoke-user').addEventListener('click', () => userAction('revoke-sessions'));
  $('refresh-audit').addEventListener('click', loadAudit);
  $('refresh-admins').addEventListener('click', loadAdmins);
  $('reset-mfa').addEventListener('click', resetAdminMfa);
  $('mfa-enroll').addEventListener('click', mfaEnroll);
  $('mfa-confirm').addEventListener('click', mfaConfirm);
  $('mfa-disable').addEventListener('click', mfaDisable);
  $('mfa-regen').addEventListener('click', mfaRegen);
  $('mfa-remaining').addEventListener('click', mfaRemaining);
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
