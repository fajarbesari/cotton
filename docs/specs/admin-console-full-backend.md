# Admin Console Full Backend Spec (Cotton)

- **Status:** Proposed (design, no implementation)
- **Scope:** `apps/backend` (Dart `shelf` + `shelf_router`, SQLite/WAL), branch `feat/admin-console-full`
- **Date:** 2026-12-26
- **Supersedes/extends:** `docs/specs/admin-console-backend.md`, `docs/specs/admin-console-passkey-backend.md`

This spec defines the full backend implementation beyond MVP for the Cotton admin console. It is grounded in the current implementation (`lib/src/admin/*`, `routes/admin_routes.dart`, `db.dart`, `config.dart`, `middleware/rate_limit.dart`, `bin/server.dart`) and the existing MVP specs.

## 0. Non-negotiables

These are hard constraints for every endpoint, DB field, log, metric label, audit record, export, and test:

1. **Ciphertext-only backend.** The server MUST NOT store, accept, return, log, or derive plaintext note bodies, PINs, secret keys, AMK/DEK/KEK material, password-derived note keys, or `secretKey`.
2. **Metadata-only admin.** Admin APIs MUST NOT return encryptbox ciphertext/payload fields (`cipherText`, `nonce`, `mac`, `dekWrap*`, `codecrypt`, note content/title), key-bundle secrets (`amk_nonce`, `amk_cipher_text`, `amk_mac`, `kdf_salt`, `kdf_params`), or end-user auth secrets (password hashes/salts/tokens).
3. **No key recovery / no impersonation.** No admin endpoint may decrypt, rewrap, export, or recover E2E keys; no admin endpoint may mint end-user sessions or act as an end user.
4. **Separate principals.** Admin auth uses `admin_users`/`admin_sessions`/admin passkey tables and `requireAdmin`; never reuse end-user tokens/sessions.
5. **Deny by default.** Every admin endpoint requires explicit authentication and permission checks. Mutations require reason and audit.
6. **No secret leakage.** No passwords, OTPs, TOTP secrets, recovery codes, session tokens, passkey private keys, assertion signatures, `clientDataJSON`, `attestationObject`, or raw challenge values in logs/audit/metrics/responses (except the existing one-time TOTP secret/otpauth URI and recovery-code display responses, which are never logged/audited).

## 1. Current MVP baseline (implemented)

Grounded in code:

- **Auth:** `POST /admin/v1/auth/login` (username/password + TOTP or recovery code when MFA enabled), `POST /admin/v1/auth/logout`, `GET /admin/v1/me`.
- **MFA (TOTP):** enroll/confirm/disable/recovery-codes/regenerate; AES-256-GCM encrypted TOTP secret at rest (`ADMIN_MFA_ENCRYPTION_KEY`), previous-key fallback for rotation, replay guard (`mfa_last_used_step`), per-admin failed-attempt lockout (`mfa_failed_attempts`, `mfa_locked_until`), recovery code hashes (SHA-256 of normalized code), one-time recovery code display.
- **Passkeys phase 1:** ES256 (`-7`) only; attestation `none`; UV required; RP/origin allowlist; challenge hash stored (raw challenge not stored); password step-up login + passkey assertion (`/auth/passkey/login/options|verify`) using `admin_pending_logins`; authenticated registration (`/auth/passkey/register/options|verify`); list/revoke credential; sign-count regression rejected only when both stored and new counters are non-zero.
- **RBAC:** roles `owner|ops|support_readonly`; permissions `users.read`, `users.sessions.read`, `users.disable_enable`, `users.revoke_sessions`, `audit.read`, `health.read`, `metrics.read`, `admin.users.manage`.
- **User management:** list/detail/disable/enable/revoke-sessions for end users (metadata only).
- **Admin user management:** list admin users, reset target admin MFA (owner only).
- **Audit:** append-only by convention table `admin_audit_log`; metadata sanitized by forbidden-key allowlist/drop rules.
- **Ops/security:** request ID, security headers, CORS allowlist, body limit, fixed-window rate limiting (memory/Redis), JSON/text logging, safe metrics, `/health` `/ready` `/metrics`, feature flag `ADMIN_CONSOLE_ENABLED`.
- **Gaps to close (full):** no admin refresh/step-up sessions, no passwordless passkey, no passkey policy matrix/multi-credential admin controls, no admin-user create/disable/role/password reset endpoints, no admin session list/revoke endpoints, no audit export/retention/immutability enforcement, no readiness split for admin, limited observability labels/counters, no DB-level audit tamper guard.

## 2. Passkeys (phase 2) and phase 1 hardening

### 2.1 Phase 1 hardening (required before/with phase 2)

| Area | Current | Full hardening |
|---|---|---|
| Credential algorithm | ES256 only accepted; options advertise ES256 only | Keep ES256-only default. Add config allowlist `ADMIN_PASSKEY_ALLOWED_ALGS=-7` (CSV of COSE alg ints). Reject unknown algs at config parse and verification. Do not broaden without test vectors. |
| Attestation | `none` only | Keep `none` for MVP/full unless enterprise attestation is required. If enabled later, store only attestation trust result metadata (`fmt`, `aaguid`, trust decision), never raw attestation statement. |
| UV/UP | UP+UV required | Keep `userVerification=required` for registration and authentication. Config `ADMIN_PASSKEY_USER_VERIFICATION=required` only (reject other values in prod). |
| Challenge binding | Hash stored; clientDataJSON challenge hashed and compared | Keep hash-only storage. Add constant-time hash compare. Bind challenge to `admin_user_id` (or pending login), `purpose`, `rp_id`, `origin`, `session_id` when authenticated. Consume atomically (`used_at IS NULL AND expires_at > now`) before side effects. |
| Pending login | `admin_pending_logins` stores challenge hash | Add `token_hash` (return opaque token only), `attempt_count`, `last_attempt_at`, `ip_hash` (optional, truncated/hashed), `password_verified_at` already present. Consume atomically. Invalidate on admin disable/password reset/MFA reset/passkey reset. |
| Sign count | Reject only when both non-zero and `new <= stored` | Keep default behavior (synced passkeys may use zero). Add anomaly audit `admin.passkey.sign_count_anomaly` and metric when non-zero regression detected; reject auth. Add config `ADMIN_PASSKEY_STRICT_SIGN_COUNT=false` default. If strict true, also reject when stored non-zero and new is zero. |
| Credential lifecycle | Revoke only; no rename; no "last factor" check except delete | Add rename, revoke, admin-targeted revoke/reset. Block removal of last usable MFA factor when `ADMIN_MFA_REQUIRED=true` unless owner reset flow with reason and session revocation is used. |
| Origin/RP validation | Startup validates RP ID/origins; production requires https | Keep. Add explicit `ADMIN_PASSKEY_ALLOWED_RP_IDS` (CSV) only for controlled multi-env; default single RP ID. Reject wildcard origins, non-https prod, and origin not matching RP ID registrable-domain policy where feasible. |
| Replay/abuse | Rate limited by path | Add per-admin/per-pending-login attempt counters; lock pending login after N failed assertions (e.g. 5). Add audit for invalid challenge, origin mismatch, credential mismatch, UV missing, sign-count anomaly. |
| Response/errors | Generic invalid credentials for login verify | Keep generic client errors. Use structured internal reason codes in audit metadata (`challenge_mismatch`, `origin_mismatch`, `credential_not_found`, `uv_required`, `sign_count_regression`). |
| Audit metadata | Stores credential id (internal), transports, aaguid present | Never store raw credential public key, rawId bytes except maybe base64url length not needed; store internal credential row id and `credential_id_fp` = SHA-256(base64url credential id) prefix (first 12 hex chars) for correlation. |

### 2.2 Phase 2: passwordless + multi-credential policy

Phase 2 is opt-in. Default remains password + MFA (TOTP or passkey step-up).

#### Modes

| Mode | Config | Behavior |
|---|---|---|
| Password + TOTP/recovery | existing | Current behavior. |
| Password + passkey step-up (MVP/Phase 1) | `ADMIN_PASSKEYS_ENABLED=true` | After password verify, require passkey assertion when admin has active passkey and policy requires passkey or admin chooses passkey. |
| Passwordless passkey (Phase 2) | `ADMIN_PASSKEY_PASSWORDLESS_ENABLED=true` | Discoverable-credential assertion can start login without username/password. Only for admins with active passkey and policy `passwordless_allowed=true`. |
| Hybrid | both enabled | UI offers passwordless passkey first; fallback to password + MFA. |

Passwordless is **not** enabled by default. It requires:

- `ADMIN_PASSKEYS_ENABLED=true`
- `ADMIN_PASSKEY_PASSWORDLESS_ENABLED=true`
- per-admin policy allowing passwordless (`admin_users.passkey_passwordless_enabled=1` or role policy)
- at least one active passkey with UV-capable registration
- recovery path: recovery codes or owner reset; do not allow sole-owner passwordless without documented break-glass runbook.

#### Passwordless flow (Phase 2)

1. `POST /admin/v1/auth/passkey/passwordless/options`
   - Body: `{}` (no username; discoverable).
   - Creates challenge (`purpose=passwordless_authentication`, no admin_user_id, no allowCredentials).
   - Returns `PublicKeyCredentialRequestOptions` with `rpId`, `userVerification=required`, `challenge`.
2. `POST /admin/v1/auth/passkey/passwordless/verify`
   - Body: `challengeId`, credential assertion.
   - Resolve credential by `credential_id_b64url`; load admin; reject if disabled/revoked/not passwordless-eligible.
   - Verify assertion same as phase 1 plus `userHandle` maps to expected admin handle.
   - Enforce MFA lockout/failure counters.
   - Create admin session; audit `admin.login.success` method `passkey_passwordless`.

Anti-enumeration: options endpoint always returns a challenge (even if no credentials exist) when feature enabled; verify failure is generic.

#### Multi-credential policy

- Max active passkeys per admin: `ADMIN_PASSKEY_MAX_PER_ADMIN` default 10 (min 1, max 50).
- Allow multiple credentials per admin (different devices). Each has internal id, label, created/last-used, revoked state.
- Registration rejects when active count >= max.
- Credential name uniqueness is not required; internal id is authoritative.
- Optional policy: require at least one platform authenticator not enforced server-side; record `transports`/`backup_eligible`/`backed_up` as metadata only.

#### signCount policy

- Store integer `sign_count` (default 0).
- On registration: store authenticator signCount.
- On assertion: if stored==0 or new==0 accept and update to new; if both non-zero require `new > stored`.
- On regression: reject, increment MFA failure, audit anomaly, increment metric `admin_passkey_sign_count_regressions_total`. Do not auto-revoke credential in v1 (avoid DoS); owner can revoke via audit alert. Configurable future `ADMIN_PASSKEY_REVOKE_ON_SIGNCOUNT_REGRESSION=false`.

### 2.3 RP/origin environment matrix

| Env | RP ID (`ADMIN_RP_ID`) | Origins (`ADMIN_ORIGINS`) | Notes |
|---|---|---|---|
| local dev | `localhost` | `http://localhost:<admin-ui-port>`, `http://127.0.0.1:<port>` only if explicitly listed | HTTP allowed only for localhost dev; never wildcard. |
| staging | `staging-admin.example.com` | `https://staging-admin.example.com` | Separate RP ID from prod; credentials not portable across RP IDs. |
| production | `admin.example.com` | `https://admin.example.com` | HTTPS required. No extra origins by default. |

Rules:
- `ADMIN_RP_ID` must be a valid host, no scheme/path/port.
- Every origin must be https in prod/staging, exact origin, no trailing path semantics.
- Changing RP ID invalidates existing passkeys; require migration runbook: keep old RP ID active only by deploying separate environment; do not silently rewrite credentials.
- CORS admin origin and WebAuthn origins should match (`ADMIN_ORIGINS` used for passkeys; admin CORS allowlist configured separately at proxy/app for admin UI).
- Config startup validation fails closed when passkeys enabled.

### 2.4 Passkey DB additions (phase 2)

Additive columns/tables:

```sql
ALTER TABLE admin_webauthn_credentials ADD COLUMN updated_at TEXT;
ALTER TABLE admin_webauthn_credentials ADD COLUMN last_sign_count_at TEXT;
ALTER TABLE admin_webauthn_credentials ADD COLUMN backup_eligible INTEGER;
ALTER TABLE admin_webauthn_credentials ADD COLUMN backup_state INTEGER;
ALTER TABLE admin_webauthn_credentials ADD COLUMN uv_required INTEGER NOT NULL DEFAULT 1;
ALTER TABLE admin_webauthn_credentials ADD COLUMN credential_id_fp TEXT; -- sha256 prefix, metadata only
ALTER TABLE admin_webauthn_credentials ADD COLUMN label_updated_at TEXT;

ALTER TABLE admin_webauthn_challenges ADD COLUMN request_ip_hash TEXT;
ALTER TABLE admin_webauthn_challenges ADD COLUMN failure_reason TEXT; -- internal, sanitized enum
ALTER TABLE admin_webauthn_challenges ADD COLUMN consumed_by_request_id TEXT;

ALTER TABLE admin_pending_logins ADD COLUMN token_hash TEXT; -- nullable for migration, then required
ALTER TABLE admin_pending_logins ADD COLUMN password_verified_at TEXT;
ALTER TABLE admin_pending_logins ADD COLUMN attempt_count INTEGER NOT NULL DEFAULT 0;
ALTER TABLE admin_pending_logins ADD COLUMN locked_until TEXT;
CREATE INDEX IF NOT EXISTS idx_admin_pending_logins_expires ON admin_pending_logins(expires_at);

ALTER TABLE admin_users ADD COLUMN passkey_passwordless_enabled INTEGER NOT NULL DEFAULT 0;
ALTER TABLE admin_users ADD COLUMN webauthn_user_handle TEXT; -- stable opaque random base64url(16 bytes), generated once
CREATE UNIQUE INDEX IF NOT EXISTS idx_admin_users_webauthn_user_handle ON admin_users(webauthn_user_handle) WHERE webauthn_user_handle IS NOT NULL;
```

Migration/backfill:
- generate `webauthn_user_handle` for existing admins lazily on first passkey registration/options.
- compute `credential_id_fp` for existing credentials.
- keep old rows readable.

## 3. Full RBAC/permissions matrix + enforcement

### 3.1 Roles

| Role | Purpose |
|---|---|
| `owner` | Break-glass/admin management. Smallest set of people. |
| `ops` | Operate service, handle account containment, view health/metrics/audit. |
| `support_readonly` | Metadata lookup and limited containment actions (per policy). No audit/metrics/admin management. |
| `auditor` (phase 2) | Read-only audit/health/admin-user list; no mutations. |

### 3.2 Permission catalog

Existing permissions remain. Full catalog:

| Permission | Meaning |
|---|---|
| `users.read` | List/get end-user metadata. |
| `users.sessions.read` | Read end-user session/device metadata. |
| `users.disable_enable` | Disable/enable end-user access. |
| `users.revoke_sessions` | Revoke end-user sessions/refresh tokens. |
| `audit.read` | Read audit log and exports status. |
| `audit.export` | Create/download audit export (metadata only). |
| `health.read` | Read admin health/readiness. |
| `metrics.read` | Read admin metrics/safe counters. |
| `admin.users.read` | List admin users and own/target metadata. |
| `admin.users.manage` | Create/disable/enable admin, role change, reset password/MFA/passkeys. |
| `admin.sessions.read` | List admin sessions (self/target per policy). |
| `admin.sessions.revoke` | Revoke admin sessions. |
| `admin.policy.read` | Read effective auth/policy config (safe subset). |
| `admin.policy.manage` | Change safe runtime policy flags (phase 2, DB-backed). |

### 3.3 Matrix

| Permission | owner | ops | support_readonly | auditor |
|---|---:|---:|---:|---:|
| `users.read` | Y | Y | Y | N |
| `users.sessions.read` | Y | Y | Y | N |
| `users.disable_enable` | Y | Y | Y (policy) | N |
| `users.revoke_sessions` | Y | Y | Y | N |
| `audit.read` | Y | Y | N | Y |
| `audit.export` | Y | Y | N | Y |
| `health.read` | Y | Y | N | Y |
| `metrics.read` | Y | Y | N | Y |
| `admin.users.read` | Y | Y (limited: self + list basic) | N | Y |
| `admin.users.manage` | Y | N | N | N |
| `admin.sessions.read` | Y | self only | self only | Y |
| `admin.sessions.revoke` | Y | self only | self only | N |
| `admin.policy.read` | Y | Y | N | Y |
| `admin.policy.manage` | Y | N | N | N |

Notes:
- `support_readonly` keeps existing MVP mutation powers (`disable_enable`, `revoke_sessions`) only if product confirms; otherwise move to ops. The matrix is configurable by role map, but default must be explicit in code and tests.
- `auditor` is read-only; cannot mutate users/admins.

### 3.4 Enforcement

1. **Route-level guard:** `requireAdmin(db, permission: ...)` for every authenticated admin route. No unguarded handler in mounted router except login/logout options endpoints which are unauthenticated by design.
2. **Resource-level guard:** self-vs-target checks for admin sessions and passkey credentials (`admin_user_id == currentAdminId` unless `admin.users.manage`/`admin.sessions.read`).
3. **Step-up guard (phase 2):** sensitive actions require recent MFA/step-up token (`admin_step_up_at` within 5 minutes): role change, admin disable, reset password/MFA/passkeys, recovery-code regeneration, passkey deletion, audit export.
4. **MFA-required guard:** keep `requireAdminMfaPolicy` for enrollment bootstrap; extend allowlist to include passkey registration options/verify for self-enrollment when policy allows.
5. **Deny audit:** on permission denial, write `admin.authz.denied` with permission/action/path metadata (no body).
6. **Central policy map:** move role->permissions to `admin_auth.dart` constant map (existing) and add tests for every endpoint/permission combination.
7. **No client trust:** UI role/permission is display only; backend is authoritative.

## 4. Admin user management

All endpoints are under `/admin/v1/admin-users` and require authenticated admin. Mutations require `reason` (except create may also require it for consistency) and audit.

### 4.1 Endpoints

| Method | Path | Permission | Purpose |
|---|---|---|---|
| GET | `/admin-users` | `admin.users.read` | List admin users (metadata). |
| POST | `/admin-users` | `admin.users.manage` | Create admin user. |
| GET | `/admin-users/:id` | `admin.users.read` (self or owner/auditor) | Admin detail. |
| POST | `/admin-users/:id/disable` | `admin.users.manage` | Disable admin account. |
| POST | `/admin-users/:id/enable` | `admin.users.manage` | Enable admin account. |
| POST | `/admin-users/:id/role` | `admin.users.manage` | Change role. |
| POST | `/admin-users/:id/reset-password` | `admin.users.manage` or self-with-step-up | Set temporary password/reset marker. |
| POST | `/admin-users/:id/reset-mfa` | `admin.users.manage` | Existing; clears TOTP/recovery/lockout, revokes sessions. |
| POST | `/admin-users/:id/reset-passkeys` | `admin.users.manage` | Revoke all passkeys + challenges + sessions. |
| POST | `/admin-users/:id/revoke-sessions` | `admin.sessions.revoke` (owner or self) | Revoke admin sessions. |

### 4.2 Behavior rules

- **Create:** `{username, role, temporaryPassword?, reason}`. Normalize username. Password must meet min length (12). Hash with Argon2id. Status active, MFA not enrolled. If `ADMIN_MFA_REQUIRED=true`, admin can login only for MFA bootstrap allowlist. Audit `admin.admin_user.create`.
- **Disable:** cannot disable self if sole active owner. Cannot disable last active owner. Revokes all sessions, pending logins, challenges. Audit `admin.admin_user.disable`.
- **Enable:** audit `admin.admin_user.enable`.
- **Role change:** cannot demote last active owner. Role change revokes sessions (privilege change). Audit includes old/new role.
- **Reset password:** owner sets temporary password (or generates one-time random password returned once, never logged). Sets `password_changed_at`, `must_change_password=true` (new column), revokes sessions and pending logins. Audit `admin.admin_user.password_reset`. Do not email passwords.
- **Reset MFA:** existing behavior; also clear `mfa_failed_attempts`/`mfa_locked_until` and pending logins/passkey auth challenges. Audit.
- **Reset passkeys:** soft-revoke all active passkey credentials for target, mark challenges used/expired, revoke sessions. Audit per target with count.
- **Self-service:** admin may change own password and manage own passkeys/TOTP with step-up; cannot change own role or disable self.

### 4.3 Validation

- username: lowercase, trimmed, 3..64, allowed charset `[a-z0-9._@-]` (or existing convention).
- role: enum allowlist.
- reason: required, 1..500.
- no self-escalation, no last-owner lockout.

## 5. Session/device management

### 5.1 End-user sessions (admin view/action)

Already partially implemented. Full:

- `GET /admin/v1/users/:id/sessions` (or include in detail) — permission `users.sessions.read`. Returns metadata: session id, deviceId, deviceName, createdAt, lastSeenAt, expiresAt, revokedAt, isActive. No token hashes.
- `POST /admin/v1/users/:id/revoke-sessions` — existing; revokes all sessions/refresh tokens. Add optional body `{reason, sessionId?}`:
  - if `sessionId` omitted: revoke all (existing).
  - if `sessionId` provided: revoke one session and related refresh tokens. Permission same (`users.revoke_sessions`) but audit target is session.
- `POST /admin/v1/users/:id/sessions/:sessionId/revoke` (alternative explicit path) — preferred over overload.

### 5.2 Admin sessions (self and targeted)

New endpoints:

| Method | Path | Permission | Purpose |
|---|---|---|---|
| GET | `/admin/v1/sessions` | `admin.sessions.read` (self) | List current admin sessions. |
| POST | `/admin/v1/sessions/revoke` | `admin.sessions.revoke` (self) | Revoke one/all for self. |
| GET | `/admin/v1/admin-users/:id/sessions` | `admin.sessions.read` (owner) | List target admin sessions. |
| POST | `/admin/v1/admin-users/:id/sessions/revoke` | `admin.sessions.revoke` (owner) | Revoke target admin sessions. |

Body for revoke: `{ "reason": "...", "sessionId"?: "...", "revokeAll"?: boolean, "includeCurrent"?: boolean }`.

Rules:
- Default self-revoke excludes current unless `includeCurrent=true`.
- Revoking another admin requires owner and reason; always allowed to revoke all.
- On password reset, role change, disable, MFA reset, passkey reset: revoke all sessions by default (or all except current only for self passkey registration; never keep current on reset by owner).
- Audit `admin.session.revoke` with target session/admin metadata.

### 5.3 Session invalidation rules

| Event | End-user sessions | Admin sessions |
|---|---|---|
| End-user disable | Revoke all access+refresh | none |
| End-user revoke-sessions action | Revoke selected/all | none |
| Admin logout | none | Revoke current token/session |
| Admin password reset (self/owner) | none | Revoke all (owner reset) / all except current optional for self change |
| Admin role change | none | Revoke all target sessions |
| Admin disable | none | Revoke all + pending logins + challenges |
| Admin MFA confirm/reset | none | Revoke others or all per existing flags; reset by owner revokes all |
| Admin passkey revoke/delete | none | Revoke others, keep current (self) unless policy requires reauth |
| Admin passkey reset by owner | none | Revoke all |
| Recovery code regeneration | none | Revoke others or all (existing) |
| Refresh token reuse detected (end-user) | Revoke session | n/a |

Session validity check must enforce: token hash exists, not revoked, not expired, admin/user not disabled. Current code checks admin disabled on auth; keep and also invalidate pending logins.

## 6. Audit log completeness and immutability

### 6.1 Completeness requirements

Every admin-auth/admin-mutation event MUST emit an audit record (success/failure/denied). Minimum actions:

- Auth: `admin.login.success|failure`, `admin.logout`, `admin.passkey.login_options.failure`, `admin.passkey.login.success|failure`, `admin.mfa.enroll|confirm|disable|recovery_codes.regenerate|reset`.
- Passkeys: `admin.passkey.register_options`, `admin.passkey.register.success|failure`, `admin.passkey.revoke`, `admin.passkey.reset`, `admin.passkey.rename`.
- AuthZ: `admin.authz.denied`.
- End-user ops: `admin.user.disable|enable|revoke_sessions|revoke_session`.
- Admin-user ops: `admin.admin_user.create|disable|enable|role_change|password_reset|sessions_revoke`.
- Sessions: `admin.session.revoke`.
- Audit/export: `admin.audit.export.create|download|failure`.
- Policy/config: `admin.policy.change`.

Audit fields (existing + normalized): `id`, `occurred_at`, `actor_admin_id`, `actor_role`, `action`, `target_type`, `target_id`, `reason`, `request_id`, `ip_hash`/`ip` (see below), `user_agent_hash` (optional), `outcome`, `metadata_json`.

Metadata rules:
- allowlist keys per action where practical; keep global forbidden-key sanitizer.
- no raw IP in long-term storage by default; store truncated/hashed IP (`ip_hash = sha256(ip + server_salt)` prefix) and keep full IP only in short-lived request logs if already configured. Existing code stores first XFF value; full spec moves to `ip_hash` + optional `ip_prefix`.
- size cap 4KB.

### 6.2 Immutability strategy (SQLite)

Application-level: no update/delete methods (already).

DB-level enforcement (additive migration):

```sql
CREATE TRIGGER IF NOT EXISTS trg_admin_audit_log_no_update
BEFORE UPDATE ON admin_audit_log
BEGIN
  SELECT RAISE(ABORT, 'admin_audit_log is append-only');
END;

CREATE TRIGGER IF NOT EXISTS trg_admin_audit_log_no_delete
BEFORE DELETE ON admin_audit_log
BEGIN
  SELECT RAISE(ABORT, 'admin_audit_log is append-only');
END;
```

Operational controls:
- backup DB includes audit table.
- export for external retention/SIEM.
- optional hash chain phase 2+: `prev_hash`, `entry_hash` over canonicalized record (excluding mutable DB internals) for tamper evidence.

### 6.3 Retention/export

- Config: `ADMIN_AUDIT_RETENTION_DAYS` default 365, min 30, max 3650.
- Prune job is offline/CLI/admin-maintenance task only (never request path): export-before-prune, then delete rows older than cutoff in a transaction and write audit event `admin.audit.prune` with count/time range.
- Export endpoint (owner/ops/auditor with `audit.export`): `POST /admin/v1/audit/exports` creates async export metadata; `GET /admin/v1/audit/exports/:id` downloads JSONL/CSV. MVP can be synchronous for small ranges with hard row limit.
- Export format: metadata only, redacted, includes export filters and checksum.
- No export of secrets/ciphertext. Export actions audited.

## 7. Observability

### 7.1 Metrics

Extend `AppMetrics` with safe counters/gauges (no PII, no usernames, no tokens):

- `admin_login_success_total`, `admin_login_failure_total{reason=invalid_credentials|mfa_required|locked|disabled|other}` (reason as fixed enum label only).
- `admin_mfa_failure_total{method=totp|recovery_code|passkey}`
- `admin_passkey_register_success_total`, `admin_passkey_register_failure_total{reason=...enum...}`
- `admin_passkey_auth_success_total`, `admin_passkey_auth_failure_total{reason=...enum...}`
- `admin_passkey_sign_count_regressions_total`
- `admin_authz_denied_total{permission=...}` (careful: bounded permission labels only)
- `admin_mutations_total{action=...outcome=...}` bounded enum labels
- `admin_audit_write_failures_total`
- `admin_rate_limited_total{bucket=admin_auth|admin_mfa|admin|other}`
- existing: request counts/latency, 4xx/5xx, 429, timeouts, rate-limit store errors.

Expose via existing `/metrics` (token-protected in prod) and/or admin health endpoint summary. Do not expose per-user identifiers.

### 7.2 Health/readiness

- `/health` (public, existing): liveness only.
- `/ready` (public, existing): DB ready.
- `GET /admin/v1/health` (authed, `health.read`): includes app readiness, DB, admin schema readiness, rate-limit store mode, audit-write probe status, config flags safe subset (`adminConsoleEnabled`, `adminMfaRequired`, `adminPasskeysEnabled`, `adminPasskeyPasswordlessEnabled`), build/version metadata if available. No secrets.
- Add admin schema readiness check: required admin tables present (`admin_pending_logins`, passkey tables, audit). `AppDb.isReady()` currently checks 12 tables; update when schema grows.

### 7.3 Rate-limit / abuse counters

- Keep fixed-window store (memory/Redis). Buckets:
  - `admin_auth`: login, password step-up, passwordless options.
  - `admin_mfa`: TOTP/passkey verify/register verify/recovery-code operations.
  - `admin`: other authenticated admin endpoints.
- Add per-account lockout (already for MFA) for login/password failures: `admin_login_failed_attempts`, `admin_login_locked_until` (new columns) to complement IP rate limit.
- Emit `Retry-After` on 429/lockout.
- On rate-limit store error: fail open only for non-admin buckets per config; consider `ADMIN_RATE_LIMIT_FAIL_OPEN=false` default for admin auth/MFA in prod (explicit config).

### 7.4 Structured logs

- JSON logs include `request_id`, `method`, `path`, `status`, `duration_ms`, `admin_action` (optional enum), `admin_actor_id` (internal id only, no username unless policy allows), `outcome`.
- Never log request bodies, auth headers, tokens, OTPs, secrets, ciphertext.
- Audit write failure is ERROR log + metric + mutation fails closed.

## 8. Safe config/feature-flag model

### 8.1 Env flags (startup, safe)

| Flag | Default | Purpose |
|---|---:|---|
| `ADMIN_CONSOLE_ENABLED` | false | Master mount/feature gate. |
| `ADMIN_MFA_REQUIRED` | false (recommend true in prod) | Require MFA bootstrap before non-allowlisted admin routes. |
| `ADMIN_PASSKEYS_ENABLED` | false | Enable passkey endpoints. |
| `ADMIN_PASSKEY_PASSWORDLESS_ENABLED` | false | Enable discoverable passwordless login. |
| `ADMIN_PASSKEY_MAX_PER_ADMIN` | 10 | Active passkey cap. |
| `ADMIN_PASSKEY_STRICT_SIGN_COUNT` | false | Strict sign-count handling. |
| `ADMIN_AUDIT_RETENTION_DAYS` | 365 | Export/prune policy. |
| `ADMIN_STEP_UP_TTL_SECONDS` | 300 | Step-up validity for sensitive actions. |
| `ADMIN_LOGIN_MAX_ATTEMPTS` / `ADMIN_LOGIN_LOCK_MINUTES` | 10 / 15 | Password login lockout. |

Rules:
- prod startup validation: explicit admin CORS/origins, no wildcard CORS, passkey RP/origins configured when enabled, MFA encryption key set when MFA/passkeys in use, metrics token recommended.
- feature flags are immutable at runtime (env-only) in full v1; DB-backed dynamic flags only in phase 2 with audit and allowlist.

### 8.2 Safe runtime policy model (phase 2)

If runtime toggles are needed, store in `admin_policy_flags`:

```sql
CREATE TABLE admin_policy_flags (
  key TEXT PRIMARY KEY,
  value_json TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  updated_by_admin_id TEXT NOT NULL,
  reason TEXT NOT NULL
);
```

Only allowlisted keys (e.g. `maintenance_mode`, `admin_passwordless_enabled` if already deployed) can be changed. Every change audited and versioned. No secrets.

## 9. DB migrations/indexes, API endpoint map, error model

### 9.1 Migration strategy

- Additive, forward-only migrations at `AppDb.open` using `CREATE TABLE IF NOT EXISTS` and guarded `ALTER TABLE`.
- Track schema version in `schema_migrations(version INTEGER PRIMARY KEY, applied_at TEXT NOT NULL, name TEXT NOT NULL)`.
- For new tables/indexes, add idempotent SQL.
- Update `isReady()` to include required admin tables for enabled features (or all admin tables after migration).
- Never destructive in automatic startup. Destructive cleanup only via explicit maintenance command.

### 9.2 Indexes

Existing indexes are good baseline. Add:

```sql
CREATE INDEX IF NOT EXISTS idx_admin_audit_action_created ON admin_audit_log(action, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_admin_audit_target ON admin_audit_log(target_type, target_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_admin_audit_actor_created ON admin_audit_log(actor_admin_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_admin_sessions_active ON admin_sessions(admin_user_id, revoked_at, expires_at);
CREATE INDEX IF NOT EXISTS idx_admin_pending_logins_token_hash ON admin_pending_logins(token_hash);
CREATE INDEX IF NOT EXISTS idx_admin_pending_logins_expires ON admin_pending_logins(expires_at);
CREATE INDEX IF NOT EXISTS idx_admin_webauthn_cred_fp ON admin_webauthn_credentials(credential_id_fp);
CREATE INDEX IF NOT EXISTS idx_admin_webauthn_challenges_purpose_expires ON admin_webauthn_challenges(session_purpose, expires_at);
```

### 9.3 API endpoint map (versioned `/admin/v1`)

| Area | Method | Path | Auth | Permission | Notes |
|---|---|---|---|---|---|
| Auth | POST | `/auth/login` | no | - | password + optional TOTP/recovery; may return MFA challenge. |
| Auth | POST | `/auth/logout` | optional token | - | revoke current session token. |
| Auth | GET | `/me` | yes | authenticated | current admin profile. |
| MFA | POST | `/auth/mfa/enroll` | yes | authenticated self | one-time secret/otpauth URI. |
| MFA | POST | `/auth/mfa/confirm` | yes | authenticated self | confirm + recovery codes once. |
| MFA | POST | `/auth/mfa/disable` | yes | authenticated self + step-up | disable MFA. |
| MFA | POST | `/auth/mfa/recovery-codes/regenerate` | yes | authenticated self + step-up | regenerate codes once. |
| Passkey auth | POST | `/auth/passkey/login/options` | no | - | password step-up -> challenge. |
| Passkey auth | POST | `/auth/passkey/login/verify` | no | - | verify assertion -> session. |
| Passkey auth | POST | `/auth/passkey/passwordless/options` | no | - | phase 2, feature-flagged. |
| Passkey auth | POST | `/auth/passkey/passwordless/verify` | no | - | phase 2. |
| Passkey mgmt | POST | `/auth/passkey/register/options` | yes | authenticated self | registration challenge. |
| Passkey mgmt | POST | `/auth/passkey/register/verify` | yes | authenticated self | verify+store credential. |
| Passkey mgmt | GET | `/auth/passkey/credentials` | yes | authenticated self | list metadata. |
| Passkey mgmt | PATCH | `/auth/passkey/credentials/:id` | yes | authenticated self + step-up | rename label. |
| Passkey mgmt | DELETE | `/auth/passkey/credentials/:id` | yes | authenticated self + step-up | revoke. |
| End users | GET | `/users` | yes | `users.read` | search/list. |
| End users | GET | `/users/:id` | yes | `users.read` (+sessions.read) | detail. |
| End users | GET | `/users/:id/sessions` | yes | `users.sessions.read` | session list. |
| End users | POST | `/users/:id/disable` | yes | `users.disable_enable` | reason required. |
| End users | POST | `/users/:id/enable` | yes | `users.disable_enable` | reason required. |
| End users | POST | `/users/:id/revoke-sessions` | yes | `users.revoke_sessions` | all or one. |
| Admin users | GET | `/admin-users` | yes | `admin.users.read` | list. |
| Admin users | POST | `/admin-users` | yes | `admin.users.manage` | create. |
| Admin users | GET | `/admin-users/:id` | yes | `admin.users.read` | detail. |
| Admin users | POST | `/admin-users/:id/disable` | yes | `admin.users.manage` | reason required. |
| Admin users | POST | `/admin-users/:id/enable` | yes | `admin.users.manage` | reason required. |
| Admin users | POST | `/admin-users/:id/role` | yes | `admin.users.manage` | reason required. |
| Admin users | POST | `/admin-users/:id/reset-password` | yes | `admin.users.manage` | reason required. |
| Admin users | POST | `/admin-users/:id/reset-mfa` | yes | `admin.users.manage` | existing. |
| Admin users | POST | `/admin-users/:id/reset-passkeys` | yes | `admin.users.manage` | reason required. |
| Admin sessions | GET | `/sessions` | yes | authenticated self | own sessions. |
| Admin sessions | POST | `/sessions/revoke` | yes | authenticated self | own sessions. |
| Admin sessions | GET | `/admin-users/:id/sessions` | yes | `admin.sessions.read` | owner. |
| Admin sessions | POST | `/admin-users/:id/sessions/revoke` | yes | `admin.sessions.revoke` | owner. |
| Audit | GET | `/audit` | yes | `audit.read` | paged/filter. |
| Audit | POST | `/audit/exports` | yes | `audit.export` | phase 2. |
| Audit | GET | `/audit/exports/:id` | yes | `audit.export` | phase 2. |
| Health | GET | `/health` | yes | `health.read` | safe status. |
| Metrics | GET | `/metrics` | yes | `metrics.read` | safe counters (optional; can also use global `/metrics`). |

Compatibility: keep existing paths; add new ones additively.

### 9.4 Error model

JSON error envelope (consistent with current style, extended):

```json
{
  "error": "Human-safe message",
  "code": "machine_code",
  "requestId": "..."
}
```

Rules:
- 400 `bad_request` / specific validation codes.
- 401 `unauthorized` / `invalid_credentials` (generic for auth failures).
- 403 `forbidden`, `mfa_required`, `step_up_required`.
- 404 `not_found` (and for disabled feature use 404 `passkeys_disabled` as today).
- 409 `conflict` / `last_owner` / `last_mfa_factor` / `credential_exists`.
- 429 `rate_limited` / `mfa_locked` with `Retry-After`.
- 500 `internal_error`; 503 `service_unavailable` / `passkey_config_error`.
- Never leak whether username exists in public auth endpoints beyond existing behavior; prefer generic `invalid_credentials`.
- Validation errors must not echo secrets.

## 10. Security hardening checklist and test plan

### 10.1 Hardening checklist

- [ ] Admin routes mounted only when `ADMIN_CONSOLE_ENABLED=true`; default off.
- [ ] Separate admin principal/session tables and middleware; no token cross-use.
- [ ] All admin handlers use allowlisted response DTOs; no raw DB row serialization for end-user/encryptbox/keybundle tables.
- [ ] No ciphertext/key material/password/token/hash/OTP/secret ever in responses/logs/audit/metrics.
- [ ] TOTP secrets encrypted at rest with primary key; previous-key rotation supported; fail-safe decrypt.
- [ ] Recovery codes hashed; shown once; one-time consume.
- [ ] MFA/passkey verification lockout and rate limits applied.
- [ ] Passkey challenges single-use, short TTL, hash-only, bound to purpose/admin/origin/RP.
- [ ] Passkey verify enforces RP ID hash, origin allowlist, UV, UP, alg allowlist, credential ownership, revocation, sign-count policy.
- [ ] Mutations require reason and write audit; audit write failure fails request.
- [ ] Audit log append-only trigger installed.
- [ ] Session invalidation on disable/reset/role change/MFA reset/passkey reset.
- [ ] Last-owner and last-MFA-factor protections enforced.
- [ ] CORS/origin/RP config validated at startup; prod requires HTTPS origins.
- [ ] Request body size limits and JSON-only parsing maintained.
- [ ] `TRUST_PROXY` handled safely; XFF used only when trusted.
- [ ] Metrics labels bounded enums; no user identifiers.
- [ ] Dependency review for CBOR/WebAuthn verification code; pinned versions.

### 10.2 Test plan

**Unit tests**
- Config parsing/validation (passkey RP/origin matrix, key rotation, flags, limits).
- TOTP verify/replay/step window; recovery-code normalization/hash/consume.
- Secret cipher encrypt/decrypt, wrong-key fail-safe, previous-key fallback, re-encrypt signal.
- WebAuthn verifier: valid ES256 registration/authentication vectors; reject bad origin, RP hash, challenge, type, UV/UP missing, alg mismatch, bad signature, credential mismatch, revoked credential, expired/used challenge, sign-count regression.
- RBAC matrix allows/denies for every role/permission.
- Audit metadata sanitizer drops forbidden keys and oversized payloads.

**DB/integration tests**
- Migration creates tables/indexes/triggers; `isReady()` reflects schema.
- Audit trigger blocks UPDATE/DELETE.
- Challenge/pending-login consume atomic and single-use.
- Session revocation rules for each event (disable/reset/role/MFA/passkey).
- Last-owner/last-factor protections.
- Admin login lockout and MFA lockout counters.

**Route tests (black-box)**
- Auth: login success/failure, MFA required, lockout, logout invalidates token.
- Passkeys: register options/verify success; login options/verify success; passwordless success when enabled; disabled returns 404; bad challenge/origin/credential returns generic error.
- RBAC: each endpoint forbidden for missing permission; 401 for missing/invalid token.
- Admin-user management: create/disable/enable/role/reset-password/reset-mfa/reset-passkeys; cannot demote/disable last owner.
- End-user management: list/detail no forbidden fields; disable blocks login/refresh/sync; revoke sessions works.
- Audit: mutation creates row; audit list pagination/filter; no secrets in metadata.
- No-leak assertions: responses and audit rows contain none of forbidden keys (`cipherText`, `nonce`, `mac`, `dekWrap*`, `amk_*`, `kdf_salt`, `secretKey`, `password`, `token`, `otp`, `clientDataJSON`, `attestationObject`, `signature`, `publicKey`).

**Security/regression tests**
- Token cross-use: end-user token rejected on admin routes; admin token rejected on end-user routes.
- Disabled admin cannot authenticate or use existing session.
- Replay: reused TOTP step rejected; reused recovery code rejected; reused passkey challenge/pending login rejected.
- Rate limiting: admin_auth/admin_mfa/admin buckets enforced; 429 includes Retry-After.
- Sign-count regression rejected and audited.
- CORS/security headers present; body too large rejected.

**Operational tests**
- Backup/restore includes admin tables and audit log.
- Metrics counters increment for login/passkey/authz/rate-limit events.
- Readiness fails when admin schema missing.

## 11. Rollout plan

1. **Phase 1 hardening:** add audit triggers, indexes, missing deny audits, rate-limit classification tests, isReady table updates.
2. **Admin sessions + admin-user management:** create/disable/enable/role/reset-password/reset-passkeys endpoints; session list/revoke; last-owner guards.
3. **Passkey hardening:** credential metadata fp, rename, stricter binding, sign-count anomaly metric, max credentials.
4. **Passwordless (feature-flagged):** discoverable options/verify, webauthn user handle, policy gates.
5. **Audit export/retention tooling:** export endpoint or CLI, prune job, hash chain optional.
6. **Observability/policy:** metrics expansion, admin health detail, optional runtime policy flags.

Rollback: disable `ADMIN_CONSOLE_ENABLED` / `ADMIN_PASSKEYS_ENABLED` / `ADMIN_PASSKEY_PASSWORDLESS_ENABLED`; additive schema remains. No destructive migrations.
