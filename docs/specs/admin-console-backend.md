# Admin Console — Backend / Technical Design (Cotton)

**Status:** Proposed (design only, no implementation)  
**Scope:** `apps/backend` (Dart, `shelf` + `shelf_router`, SQLite/WAL) and a companion admin web UI  
**Date:** 2026-12-26

This document proposes a concrete, production-minded design for an Admin Console for Cotton. It is grounded in the current backend shape (`bin/server.dart`, `lib/src/*`) and respects Cotton's local-first, end-to-end encrypted (E2E) security model.

---

## 0. Security non-negotiables (MUST)

These constraints override convenience and feature requests.

1. **Backend/sync is ciphertext-only.** The server MUST NEVER store, send, accept, log, or derive:
   - plaintext note bodies / message content
   - PINs
   - raw decryption secret keys (AMK, DEK, KEK, password-derived key material, `secretKey`)
2. **`secretKey` is never synced or overwritten from remote.** (Already enforced by DTO/route forbidden-key checks.)
3. **Admin console MUST NEVER expose note plaintext or enable key recovery/decryption.** No admin endpoint may return ciphertext in a way that supports decryption workflows, no key material export, no "reset password and keep data" that implies server-side recovery, no impersonation that yields end-user decryption context.
4. **Least privilege + auditability.** Every admin action is authenticated, authorized, and audit-logged (metadata only).
5. **Safe defaults.** Deny by default; explicit allowlist for admin access; no secrets in code/logs.

Implication: the admin console is an **operations & account-management** surface, not a content-access surface.

---

## 1. Grounding in current backend shape

Current backend (`apps/backend`) is a single Dart process:

- **Entry/wiring:** `bin/server.dart` builds config (`AppConfig.fromEnv` + `.env`), opens `AppDb` (SQLite), registers routes, mounts protected API under `/api/` and `/v1/` with `requireAuth(db)`, applies middleware pipeline: `requestId` -> `securityHeaders` -> request log (json/text) -> `metrics` -> `CORS` -> `bodyLimit` -> `rateLimit`.
- **Auth (end-user):** `lib/src/auth.dart` + `routes/auth_routes.dart`. Argon2id password hashes (PHC), legacy hash migration on login; bearer access token (SHA-256 hash stored in `sessions`, 15 min TTL); refresh token (SHA-256 hash, 30 days, rotation, reuse detection revokes session). Per-device session records; session list/revoke endpoints.
- **Data model (SQLite, `lib/src/db.dart`):** `users`, `sessions`, `refresh_tokens`, `encryptboxes` (ciphertext + metadata + DEK wrap metadata), `user_key_bundles` (encrypted AMK bundle + KDF/wrap metadata only). Additive migrations at startup; readiness checks table presence.
- **Domain routes:** `encryptbox_routes.dart` (CRUD, owner-scoped), `sync_routes.dart` (LWW delta pull/push, ownership conflict protection), `keys_routes.dart` (encrypted bundle get/put, version/rotation rules), `health_routes.dart` (`/health`, `/ready`), metrics (`/metrics`, optional bearer `METRICS_TOKEN`).
- **Security controls already present:** JSON body size limit, trust-proxy-aware fixed-window rate limiting (memory/Redis), CORS allowlist, security headers (`no-store`, `DENY`, `nosniff`, `no-referrer`), request IDs, structured JSON logging, safe counters, request timeout, graceful shutdown.
- **Ops:** `scripts/backup_db.ps1`, `restore_db.ps1`, `docker-compose.redis.yml`, env-based config (`APP_ENV`, `DB_PATH`, `CORS_ORIGIN`, `TRUST_PROXY`, `METRICS_TOKEN`, rate-limit/Redis vars).

The admin console must fit this shape: small, explicit, SQLite-first, single deployable, no plaintext.

---

## 2. Architecture options

### Option A — Same backend, same process, admin routes + separate admin auth (RECOMMENDED)

Add an admin router mounted at `/admin/v1/*` (or `/api/admin/*`) inside the existing Dart server, protected by a **separate** admin-auth middleware. Ship a **separate admin web app** (static SPA) deployed independently (same origin behind reverse proxy, or distinct admin origin).

**Pros**
- Fits Cotton's small single-binary Dart backend; reuses config, DB, migrations, logging, metrics, rate limiting, deployment, backups.
- Strong logical boundary with low operational cost: distinct route prefix, distinct middleware, distinct DB tables, distinct tokens/sessions.
- One DB transaction domain for admin actions + audit log writes.
- Incremental: can ship read-only health/user-count view first.

**Cons**
- Shared process blast radius (an admin bug can affect API process) — mitigated by isolated router/middleware, strict tests, feature flag.
- Needs careful CORS/origin separation.

### Option B — Same backend, embedded admin UI served by Dart backend

Same as A, but Dart also serves static admin UI assets.

**Pros:** single deployable.  
**Cons:** mixes API and UI concerns in the small backend; CSP/static-serving surface added; harder cache/version story. Acceptable only for tiny internal MVP.

### Option C — Separate admin service (new Dart process) sharing the DB

A second Dart service for admin API/UI, same SQLite DB.

**Pros:** process isolation.  
**Cons:** SQLite single-writer contention / WAL coordination risk across processes; duplicated config/migrations/deploy; operational overhead disproportionate for current scale. Better when moving to Postgres/multi-node.

### Option D — Separate admin service with its own DB/read replica

**Pros:** strongest isolation.  
**Cons:** over-engineered for current SQLite single-node stage; requires sync/replication and new infra.

### Recommendation: **Option A now, with an extraction path to C**

Implement **admin routes in the same Dart backend** (Option A), **do not embed UI in the mobile Flutter app**, and serve a **separate admin SPA** as static files behind the same reverse proxy (different path/origin). Keep admin code in an isolated module (`lib/src/admin/*`) with its own router, middleware, and DB methods so it can be extracted to a separate service (Option C) when moving to Postgres/multi-instance.

**MVP deployment shape**
- `api.example.com` -> existing Cotton backend (end-user routes).
- `admin.example.com` (or `api.example.com/admin/` blocked except via admin origin) -> admin SPA; SPA calls `api.example.com/admin/v1/*`.
- Reverse proxy enforces TLS, optional IP allowlist, and security headers.

---

## 3. AuthN / AuthZ

### 3.1 Separate admin identity (not end-user accounts)

Admin identities are stored separately from `users` (end-user table). Never reuse end-user password hashes/sessions/tokens for admin access.

**New tables (additive migration)**
- `admin_users`:
  - `id` TEXT PK
  - `email` TEXT UNIQUE NOT NULL (login identifier; normalized lowercase)
  - `display_name` TEXT
  - `password_hash` TEXT NOT NULL (Argon2id PHC, same hashing standard as existing `auth.dart`)
  - `mfa_totp_secret_encrypted` TEXT NULL (encrypted at rest with server-side key; see Secrets) — or `mfa_totp_secret` stored only as encrypted blob; MVP may require enrollment before activation
  - `mfa_enabled` INTEGER NOT NULL DEFAULT 0
  - `role` TEXT NOT NULL (MVP simple role) or use join table for RBAC
  - `status` TEXT NOT NULL (`active`|`disabled`|`locked`)
  - `failed_login_count` INTEGER NOT NULL DEFAULT 0
  - `locked_until` TEXT NULL
  - `last_login_at` TEXT NULL
  - `password_changed_at` TEXT NULL
  - `created_at` TEXT NOT NULL
  - `updated_at` TEXT NOT NULL
  - `created_by_admin_id` TEXT NULL
- `admin_sessions`:
  - `token_hash` TEXT PK (SHA-256, like existing sessions)
  - `id` TEXT NOT NULL
  - `admin_user_id` TEXT NOT NULL FK
  - `created_at`, `expires_at`, `last_seen_at`, `revoked_at`
  - `ip_hash` TEXT NULL (hash/prefix, not raw IP in long-lived form; see logging policy)
  - `user_agent_hash` TEXT NULL / truncated UA
  - `mfa_verified_at` TEXT NULL
  - `step_up_at` TEXT NULL (for sensitive actions)
- `admin_refresh_tokens` (optional; MVP can use short-lived access + longer idle session with re-auth): same rotation/reuse-detection pattern as end-user refresh tokens.
- `admin_roles` / `admin_permissions` / `admin_role_permissions` / `admin_user_roles` (Phase 2) or a single `role` column (MVP).

### 3.2 MFA

- **MVP:** TOTP (RFC 6238) required for all admin users. Enrollment on first login; recovery codes generated once, shown once, stored as hashes.
- **Phase 2:** WebAuthn/passkey as preferred factor; TOTP fallback.
- MFA secret/recovery codes are **admin-auth secrets**, not end-user E2E keys; store encrypted/hashed appropriately. Never log.

### 3.3 Admin session model

- Separate middleware: `requireAdminAuth(db, permission: ...)`.
- Bearer token format can mirror end-user tokens but is validated only against `admin_sessions` (never `sessions`).
- Short access TTL (10-15 min), idle timeout, absolute max session life (e.g. 8-12 hours).
- Refresh token rotation and revoked-token reuse detection (reuse existing pattern from `RefreshTokenRecord`).
- Session binding: record request-id, IP hash, UA; revoke on suspicious reuse.
- **Step-up auth** (re-enter password + MFA) for sensitive actions: disable user, revoke-all sessions, role changes, admin-user creation/disable.
- Logout revokes current admin session and associated refresh tokens.

### 3.4 RBAC model

**MVP roles (least privilege)**

| Role | Purpose | Permissions |
|---|---|---|
| `owner` | bootstrap/break-glass, minimal use | all admin perms; can manage admins/roles; requires step-up + MFA |
| `ops` | operate service | read dashboard/metrics/health, read user metadata, disable/enable user, revoke user sessions, reset sync state, view audit log |
| `support_readonly` | support lookup | read dashboard, search/list user metadata, read sync health for a user, view own actions; no mutations |
| `auditor` | compliance review | read audit log, read admin user list, read dashboard; no mutations |

**Permission catalog (explicit)**
- `admin.users.read` — list/search end-user metadata.
- `admin.users.disable` — disable/enable end-user.
- `admin.users.sessions.revoke` — force logout / revoke end-user sessions.
- `admin.users.sync.reset` — reset sync cursor/state metadata (no data/key deletion).
- `admin.metrics.read` — metrics/health/sync stats.
- `admin.audit.read` — view audit log.
- `admin.admin_users.read` — view admin accounts.
- `admin.admin_users.manage` — create/disable/reset admin accounts, assign roles.
- `admin.roles.manage` — role/permission changes (Phase 2).

Implementation note: keep permission checks in one place (middleware + handler guard) and test every denied path.

### 3.5 How to separate admin auth from end-user auth

| Concern | End-user | Admin |
|---|---|---|
| Route prefix | `/api/auth/*`, `/api/*`, `/v1/*` | `/admin/v1/auth/*`, `/admin/v1/*` |
| Tables | `users`, `sessions`, `refresh_tokens` | `admin_users`, `admin_sessions`, `admin_refresh_tokens` |
| Middleware | `requireAuth(db)` (`lib/src/auth.dart`) | `requireAdminAuth(db)` (`lib/src/admin/auth.dart`) |
| Context keys | `cotton.userId`, `cotton.sessionId` | `cotton.adminUserId`, `cotton.adminSessionId`, `cotton.adminRole` |
| Token validation | `db.sessionForTokenHash` | `adminDb.adminSessionForTokenHash` (separate table/method) |
| CORS origin | mobile/web app origins | admin origin only (separate allowlist) |
| Rate limit bucket | `auth` / `data` | `admin_auth` / `admin` (stricter) |
| Audit | request logs/metrics (no actor admin model) | mandatory admin audit log row per action |
| Password reset | end-user flow (local-first/E2E implications) | admin account reset by owner; never affects end-user E2E keys |

Never accept an end-user bearer token on `/admin/*`; never accept an admin token on end-user routes.

---

## 4. Data model / API surface (high level)

### 4.1 New/extended persistence

Additive SQLite tables (created by `AppDb`/admin migration module at startup, same pattern as existing best-effort `CREATE TABLE IF NOT EXISTS` / `ALTER TABLE`):

- `admin_users`, `admin_sessions`, `admin_refresh_tokens` (section 3).
- `admin_audit_log` (append-only; see section 5).
- `end_user_admin_state` (optional, or columns on a new table; avoid mutating `users` semantics blindly):
  - `user_id` TEXT PK FK users(id)
  - `status` TEXT (`active`|`disabled`) default `active`
  - `disabled_at`, `disabled_by_admin_id`, `disable_reason` (enum/code, no freeform secrets)
  - `sync_reset_at`, `sync_reset_by_admin_id`
  - `note` TEXT NULL (internal ops note, short, no PII beyond operational need) — optional.

Alternatively MVP can add `status`/`disabled_at` via additive columns on a dedicated admin-state table to avoid overloading auth `users`.

### 4.2 Admin API surface (proposed)

All under `/admin/v1`, JSON only, `Cache-Control: no-store`, request-id required/returned.

**Auth**
- `POST /admin/v1/auth/login` — email+password step 1; returns MFA challenge/session nonce (no full access token yet).
- `POST /admin/v1/auth/mfa/verify` — TOTP/recovery code; issues admin access+refresh.
- `POST /admin/v1/auth/refresh` — rotate refresh token.
- `POST /admin/v1/auth/logout` — revoke current session.
- `POST /admin/v1/auth/step-up` — re-auth for sensitive action token (short-lived).

**Admin self/session**
- `GET /admin/v1/me` — current admin profile/role/permissions (no secrets).
- `GET /admin/v1/sessions` / `POST /admin/v1/sessions/revoke-current` / `POST /admin/v1/sessions/revoke-all`.

**Dashboard / health**
- `GET /admin/v1/health` — same readiness shape as `/ready` plus admin-surface status (no secrets).
- `GET /admin/v1/metrics` — safe counters only (reuse/extend `AppMetrics` snapshot); requires `admin.metrics.read`. Do not expose raw DB paths, tokens, or config secrets.
- `GET /admin/v1/sync/health` — aggregate sync health: counts (active users, sessions, encryptboxes rows, tombstones, key bundles present), last received_at max, 24h push/pull/conflict/error counters, rate-limit store status. **Metadata/counts only.**

**End-user management (metadata only)**
- `GET /admin/v1/users?query=&status=&limit=&cursor=` — search/list. Returns: `id`, `username` (as currently stored), `created_at` (if available), `status`, `session_count_active`, `last_seen_at` (from sessions), `encryptbox_count` (count only), `deleted_encryptbox_count` (count only), `has_key_bundle` (boolean), `key_bundle_version` (integer only), `key_bundle_updated_at`, `last_sync_received_at` (max received_at). No payloads.
- `GET /admin/v1/users/:id` — same metadata detail.
- `POST /admin/v1/users/:id/disable` — body `{ "reasonCode": "support_request|abuse|security|other", "note"?: short }`. Sets admin-state disabled; revokes all end-user sessions/refresh tokens; blocks new login/refresh (requires check in end-user auth path). **Does not touch encryptboxes/key bundles.**
- `POST /admin/v1/users/:id/enable` — re-enable.
- `POST /admin/v1/users/:id/sessions/revoke` — force logout (revoke all sessions/refresh tokens). Reuse existing DB methods.
- `POST /admin/v1/users/:id/sync/reset` — resets server-side sync coordination metadata only (see below). Requires step-up + `ops`/`owner`.

**Sync reset (allowed, carefully scoped)**
"Reset sync state" must NOT delete user data or keys. Allowed MVP meaning:
- revoke end-user sessions (forces re-auth/sync re-init), and/or
- record a `sync_reset_at` marker for operator visibility, and/or
- provide a client-facing "full resync required" flag in end-user session/auth payload (additive, client change required).
It MUST NOT: delete `encryptboxes`, delete/alter `user_key_bundles`, modify ciphertext/wrap fields, modify `key_version`, or change record ownership.

**Admin user / role management (owner only)**
- `GET /admin/v1/admin-users`
- `POST /admin/v1/admin-users` (create/invite)
- `POST /admin/v1/admin-users/:id/disable`
- `POST /admin/v1/admin-users/:id/role`
- `POST /admin/v1/admin-users/:id/reset-mfa` (requires step-up)

**Audit**
- `GET /admin/v1/audit?actor=&action=&targetUserId=&from=&to=&limit=&cursor=`

### 4.3 Explicitly forbidden fields/endpoints

These MUST NOT exist in admin API contracts, handlers, DTOs, logs, or UI:

**Forbidden endpoints/actions**
- `GET/POST/PUT /admin/v1/users/:id/encryptboxes*` (no note record access, even "metadata" that includes payload fields)
- `GET /admin/v1/users/:id/keys/*` returning key bundle content
- Any endpoint to decrypt, re-encrypt, export, or preview note content
- Any endpoint to return or accept `secretKey`, raw AMK/DEK/KEK, password, PIN, recovery key material
- Any endpoint to "impersonate user" / "login as user" / issue end-user access token
- Any endpoint to modify ciphertext, `cipherText`, `nonce`, `mac`, `dekWrap*`, `amk_*`, `kdf_salt`/`kdf_params` in a way that breaks decryption
- Any endpoint to reset end-user password while preserving/rewrapping keys server-side (impossible in E2E; would be misleading)
- Bulk export of user data containing encrypted payloads

**Forbidden response fields (never return)**
- From encryptboxes: `cipherText`, `nonce`, `mac`, `dekWrapNonce`, `dekWrapCipherText`, `dekWrapMac`, `dekWrapAlg` (except maybe not even algorithm; prefer omit), `codecrypt`, `latestDecryptionAt`, `scheduleAt` (content-adjacent metadata — avoid), any note body/title/plaintext.
- From key bundles: `amk_nonce`, `amk_cipher_text`, `amk_mac`, `kdf_salt`, `kdf_params` (KDF params can aid offline guessing; treat as sensitive), `wrap_alg` details unnecessary.
- From end-user auth: `password_hash`, `salt`, refresh/access token values/hashes.
- From admin auth: `password_hash`, `mfa_totp_secret*`, recovery codes, token hashes.

**Allowed admin-visible user fields (safe metadata)**
- user id, username (already account identifier; consider masking in UI/logs where possible), created_at, disabled status/reason code.
- counts: active/deleted encryptbox counts, session count.
- booleans/timestamps: has_key_bundle, key_bundle_version number, key_bundle_updated_at/rotated_at (non-secret), last_sync_received_at, last_seen_at.
- never the encrypted payloads themselves.

---

## 5. Audit logging, immutability, retention

### 5.1 What to log

Create `admin_audit_log` (append-only):

- `id` TEXT PK
- `occurred_at` TEXT NOT NULL (UTC ISO8601)
- `actor_admin_user_id` TEXT NOT NULL
- `actor_role` TEXT NOT NULL (role at time of action)
- `action` TEXT NOT NULL (e.g. `admin.login.success`, `admin.user.disable`, `admin.user.sessions.revoke`, `admin.user.sync.reset`, `admin.admin_user.create`)
- `target_type` TEXT NULL (`end_user`|`admin_user`|`system`)
- `target_id` TEXT NULL
- `result` TEXT NOT NULL (`success`|`denied`|`failure`)
- `reason_code` TEXT NULL
- `request_id` TEXT NULL (correlate with request logs)
- `ip_hash` TEXT NULL
- `user_agent` TEXT NULL (truncated/sanitized)
- `metadata_json` TEXT NOT NULL DEFAULT '{}' (safe, bounded, schema-validated)

**Metadata rules**
- Allow only specific keys per action (allowlist). Example: `{ "disabled": true, "reasonCode": "support_request", "sessionCountRevoked": 3, "syncReset": true }`.
- NEVER include: request/response bodies, tokens, passwords, MFA codes, ciphertext, key bundle fields, note metadata beyond counts/timestamps, secrets, stack traces with secrets.
- Size cap (e.g. 4 KB) and scalar/short-string values only.

**Events to audit (minimum)**
- admin login success/failure/MFA failure/logout/session revoke
- admin user create/disable/role change/MFA reset
- end-user list/search detail views? (optional; can be high volume — at least log detail views and exports; MVP log mutations + auth events; consider sampling/aggregate for reads)
- end-user disable/enable, force logout, sync reset
- authorization denials for admin endpoints
- config-sensitive actions (if any)

### 5.2 Immutability

- Application path: **insert-only** API; no update/delete methods for audit rows.
- DB enforcement: SQLite triggers to prevent `UPDATE`/`DELETE` on `admin_audit_log`.
- Operationally: ship audit log in backup; optionally stream/export to external append-only sink (file/syslog/SIEM) in Phase 2.
- Include hash chain (`prev_hash`, `entry_hash`) only in Phase 2 if tamper-evidence is required; MVP: trigger + backups + external copy.

### 5.3 Retention

- Default retention: 365 days (configurable). Legal/compliance may require longer.
- Prune only by a controlled maintenance job that records a pruning audit event (count/time range), or export-then-prune.
- Do not prune on request path.

---

## 6. Security controls

### 6.1 Transport / network

- TLS only behind reverse proxy; HSTS at proxy.
- Admin origin separate from end-user origin. CORS allowlist admin origin only for `/admin/*`.
- Optional IP allowlist at reverse proxy (preferred) and/or app-level check for `/admin/*` (`ADMIN_IP_ALLOWLIST`, CIDRs). App-level is defense-in-depth, not primary.
- Consider mTLS/VPN for internal admin access.

### 6.2 Request handling

- Reuse existing middleware: body limit, request id, security headers, timeout. Add stricter body limit for admin JSON (e.g. 64 KiB).
- Rate limits: dedicated stricter `admin_auth` bucket (e.g. 5-10/min/IP) and `admin` bucket; lockout/backoff on failed admin logins per account+IP.
- CSRF: for browser SPA using bearer tokens in `Authorization` header (not cookies), CSRF risk is low; still enforce `Content-Type: application/json`, strict CORS, no credentialed cookies. If cookies are introduced later, require SameSite=Strict + CSRF token.
- Validate all IDs (`^[A-Za-z0-9._:-]+$`, max length) as existing routes do.
- Deny unknown fields where practical for admin mutation endpoints.

### 6.3 Secrets handling

- No secrets in source, logs, or audit metadata.
- Passwords hashed with Argon2id (reuse `hashPassword`/`verifyPassword` policy).
- MFA secrets/recovery codes encrypted at rest with an app key from env/secret manager (`ADMIN_MFA_ENCRYPTION_KEY`), versioned; key rotation plan documented.
- `METRICS_TOKEN` pattern already exists; admin uses session auth, not static shared token.
- `.env` only for local dev; production uses secret manager / injected env.

### 6.4 Secure defaults

- Admin console feature flag: `ADMIN_CONSOLE_ENABLED=false` by default.
- No default admin password in code. Bootstrap via one-time CLI command/runbook that creates first owner with random password and forces MFA enrollment.
- `APP_ENV=production` requires explicit admin CORS origin, TLS/proxy assumptions, and disabled debug behaviors.
- `TRUST_PROXY` only when behind trusted proxy (existing rule).
- Fail closed for authZ; fail closed for admin-auth store errors on admin routes.

### 6.5 Data minimization / response shaping

- Admin handlers use explicit response DTOs (allowlisted fields). Never serialize raw DB rows for end-user tables.
- Do not return encryptbox/key-bundle records to admin handlers at all; only aggregate counts/timestamps via dedicated SQL `COUNT`/`MAX`/`EXISTS` queries.
- Log only metadata (existing logger discipline: no bodies/tokens/ciphertext).

### 6.6 Migration plan

1. **Schema (additive):** create admin tables + audit log + end-user admin-state table. No destructive changes.
2. **Config:** add `ADMIN_CONSOLE_ENABLED`, `ADMIN_CORS_ORIGIN`, `ADMIN_IP_ALLOWLIST` (optional), `ADMIN_MFA_ENCRYPTION_KEY`, rate-limit settings.
3. **Code:** new `lib/src/admin/` module (`admin_auth.dart`, `admin_db.dart`, `routes/*`, `middleware/*`, `audit.dart`). Mount only when enabled.
4. **End-user auth hook:** on login/refresh/session check, reject if user is disabled in admin-state table (small, explicit check; preserves E2E data).
5. **Bootstrap:** CLI/script to create first owner.
6. **Backfill/defaults:** existing users default active.
7. **Rollback:** disable `ADMIN_CONSOLE_ENABLED`; admin tables remain harmless. No E2E data migration.

---

## 7. Deployment / ops considerations (Dart backend, this repo)

### 7.1 Fits existing ops

- **Process:** same `dart run bin/server.dart` / compiled binary; no new runtime.
- **DB:** same SQLite file (`DB_PATH`); WAL mode already enabled. Admin writes are low-volume.
- **Backups:** extend existing `scripts/backup_db.ps1`/`restore_db.ps1` usage to include admin tables (they are in same DB). Run restore drills.
- **Metrics:** extend `AppMetrics` with safe admin counters (`admin_login_failures`, `admin_actions_total`, `admin_authz_denied`, etc.). Keep `/metrics` token-protected in prod.
- **Logging:** JSON structured logs with `request_id`, admin actor id (not token), action, result. Reuse `JsonLogger`.
- **Health/readiness:** `/ready` remains DB/schema readiness; `/admin/v1/health` can report admin schema readiness when enabled.

### 7.2 Reverse proxy / deployment

- Put Dart behind TLS-terminating reverse proxy (nginx/caddy/traefik) as README already recommends.
- Route admin origin/path to same backend; apply IP allowlist/WAF/rate limits at proxy too.
- Set `TRUST_PROXY=true` only for trusted proxy hops; configure real client IP correctly.
- Serve admin SPA as static files (CDN/object storage/nginx) separate from Dart process (preferred over embedding).

### 7.3 Observability

- Dashboards/alerts on: 401/403/429 spikes on admin auth, failed admin logins, admin mutations count, sync push conflicts (`sync_push_conflicts` already tracked), request timeouts, rate-limit store errors, DB readiness failures.
- Alert on audit-log write failures (action should fail closed if audit cannot be written for mutations).
- Correlate `X-Request-Id` across proxy, backend, and audit rows.

### 7.4 Incremental rollout (MVP)

**Phase 0 — foundations (no UI)**
- Add admin schema + audit log + feature flag + config.
- Add `requireAdminAuth` and isolated admin router.
- Add bootstrap owner CLI.

**Phase 1 — read-only MVP**
- Admin login + MFA.
- Dashboard: `/ready` status, safe metrics, aggregate user/sync counts.
- End-user search/list/detail (metadata only).
- Audit log viewer.

**Phase 2 — safe mutations**
- Force logout (revoke end-user sessions) — reuses existing DB methods.
- Disable/enable end-user (with auth-path enforcement).
- Audit every mutation; step-up auth.

**Phase 3 — controlled ops**
- Sync reset marker/flow (after client behavior defined).
- Admin user management UI.
- Redis-backed rate limit for admin in multi-instance setups.
- External audit export/SIEM.

**Phase 4 — hardening/scale**
- WebAuthn, finer RBAC permissions, anomaly alerts, Postgres migration path, possible service extraction (Option C).

Rollout controls: feature flag, admin allowlist, canary admin users, shadow audit logging before enforcing.

---

## 8. Risks and open questions

### Risks

- **Data leak via over-broad admin queries:** accidental inclusion of ciphertext/key fields in admin responses/logs. *Mitigation:* explicit DTOs, SQL column allowlists, code review rule, tests that assert forbidden keys absent.
- **Privilege escalation / auth confusion:** reusing end-user auth path by mistake. *Mitigation:* separate tables/middleware/prefix/context keys; tests.
- **Shared-process blast radius:** admin bug affects sync API. *Mitigation:* isolated module, feature flag, rate limits, later extraction.
- **SQLite contention:** low for admin MVP; becomes relevant with multiple processes. *Mitigation:* keep single writer, move to Postgres before multi-instance admin.
- **Audit log gaps/failure mode:** mutations without audit record. *Mitigation:* mutation transaction writes audit row first/atomically; fail closed.
- **Operator misuse:** disabling users/sync reset causing support load. *Mitigation:* step-up auth, reason codes, confirmation UI, runbooks.
- **Sensitive metadata exposure:** usernames, timestamps, counts can still be sensitive. *Mitigation:* RBAC, audit, least privilege, retention.

### Open questions for PM / Design / Security

1. **Admin personas:** who are the real operators (founder/support/ops)? Determines MVP roles.
2. **End-user identifier exposure:** is `username` considered sensitive PII in admin UI? Masking/export policy?
3. **Disable semantics:** should disabled users be blocked from login only, or also from refresh/sync with existing tokens immediately? (Recommended: revoke sessions immediately on disable.)
4. **"Reset sync state" definition:** which client-visible behavior is expected? MVP should be defined as "force re-login/re-sync" without data/key deletion.
5. **Password reset for end-users:** support may request it; with E2E, server-side reset cannot preserve decryptable notes. Need explicit product policy and UX copy.
6. **Audit read volume:** should read-only user lookups be audit-logged? (security vs noise/cost.)
7. **Admin hosting:** internal VPN-only vs public admin domain with IP allowlist + MFA.
8. **MFA requirement:** TOTP-only MVP acceptable, or WebAuthn required?
9. **Data retention/legal:** audit retention period and any compliance requirements.
10. **Future multi-instance/Postgres:** when expected? Influences whether to invest in Option C now.
11. **Support workflow:** do operators need reason codes/ticket IDs in actions? (recommended)
12. **Metrics exposure:** is aggregate sync health (counts) acceptable for support_readonly role?

---

## 9. Acceptance criteria for future implementation (non-code checklist)

- [ ] No admin endpoint returns encryptbox ciphertext, DEK wrap fields, or key-bundle secret metadata.
- [ ] No admin endpoint accepts `secretKey`/AMK/DEK/password/PIN/plaintext.
- [ ] Admin auth uses separate tables/middleware/prefix from end-user auth.
- [ ] All admin mutations write an audit log row; audit log is append-only.
- [ ] Disable user revokes sessions and blocks future login/refresh.
- [ ] Sync reset does not delete/modify ciphertext or key bundles.
- [ ] Tests cover authZ denial, forbidden-field rejection, and response-field allowlists.
- [ ] Runbook covers bootstrap owner, backup/restore, and incident response.