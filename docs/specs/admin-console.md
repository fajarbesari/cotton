# PRD: Admin Console (Cotton)

- **Status:** Draft (product discussion/spec)
- **Owner:** Product
- **Date:** 2026-12-26
- **Target surfaces:** `apps/backend` (Dart/shelf, admin API), new admin web surface (recommended), ops/runbook integration
- **Related context:** `docs/DECISIONS.md` (ciphertext-only backend, Argon2id auth, session/refresh model, delta sync LWW, AMK/DEK key envelope, rate limit/metrics/logging hardening)

## 1. Context (confirmed baseline)

This spec is grounded in the current implementation (not aspirational):

- Cotton is a **privacy-first, local-first, end-to-end encrypted (E2E)** notes app.
- Backend (`apps/backend`, Dart/shelf, SQLite WAL) is **ciphertext-only**. It stores auth/session records and encryptbox records containing encrypted payload/envelope metadata (`cipher_text`, `nonce`, `mac`, `algorithm`, key-wrap envelope fields, `schedule_at`, `deleted_at`, `reminder_enabled`, `updated_at`, `received_at`, `user_id`). It also stores `user_key_bundles` (AMK wrapped as ciphertext + KDF metadata).
- Current auth is simple user auth: register/login/logout/refresh, Argon2id password hashes (legacy hash verify+rehash), Bearer access tokens (SHA-256 hash stored, 15-min TTL), refresh tokens (30-day TTL, rotation, reuse detection revokes session), per-device session records, session revocation endpoints.
- Sync is delta pull/push with server `received_at` cursor ordering, LWW conflict handling by `updated_at`, per-user ownership enforcement, and forbidden-field validation that rejects plaintext/note/pin/secretKey/AMK/DEK/privateKey-style fields.
- Ops/security primitives already exist: request ID, CORS/security headers, in-memory/Redis rate limiting, structured JSON logging option (no secrets/bodies/tokens/ciphertext), safe `/metrics` (optional token), `/ready`, SQLite backup/restore scripts, env-based config.
- **No admin role, admin API, or admin UI exists today.**

### Non-negotiables (must carry into every admin decision)

- Backend/sync remains **ciphertext-only**.
- Admin surfaces MUST NEVER store, send, accept, log, export, or display **plaintext notes, PINs, raw decryption secret keys, raw AMK/DEK material, or password-derived key material**.
- `secretKey` (note DEK) is local client material; it is **never synced and never overwritten from remote/admin input**.
- E2E key recovery is **not possible by design**. Admin cannot decrypt user content.
- Local-first means server-side admin actions affect server access/sync state, **not** data already decrypted/stored on a user's device.

## 2. Problem & goals

### Problem

As Cotton moves beyond a single-developer scaffold, operators need a safe way to operate the service without DB-console access and without violating the E2E trust model. Today, basic operational/support actions (find a user, revoke abusive sessions, inspect sync health, confirm rate-limit/5xx spikes, respond to account-access reports) require direct database access or log spelunking. That is slow, error-prone, over-privileged, and unauditable.

We need an admin capability that improves operational safety and support response while preserving Cotton's core promise: **the server/operator cannot read user notes**.

### Goals

1. **Safe operations:** give authorized operators visibility into service health and account/sync metadata needed to run Cotton.
2. **Account support without content access:** enable support actions (locate account, inspect session/device state, disable/re-enable access, revoke sessions) using metadata only.
3. **Abuse/risk response:** enable fast containment for compromised/abusive accounts (disable, revoke sessions/refresh tokens, inspect rate-limit/auth anomalies).
4. **Auditability:** every privileged admin view/action is attributable, logged, and reviewable.
5. **Least privilege:** role-based access with explicit permissions; no "god mode" over encrypted content.
6. **Self-hosted friendly MVP:** practical for a small team/single-tenant deployment first; scalable to larger ops later.

### Non-goals

- Viewing, searching, exporting, or decrypting note plaintext/ciphertext content.
- Key recovery, PIN reset that recovers note content, AMK/DEK reissuance that bypasses client E2E, or any "master key" backdoor.
- Remote wipe of local decrypted data on user devices (local-first limitation; server can only revoke access/sync).
- Full customer-support CRM, ticketing, billing, or marketing tooling.
- Multi-tenant organization management (unless a later deployment model requires it).
- Building a general analytics/BI platform; MVP uses focused operational metrics.
- Editing user encryptbox records from admin console (ciphertext records are user-owned sync data).
- Replacing normal user auth flows inside the note-taking app.

## 3. Personas & access model

### Personas

| Persona | Who | Primary jobs | Trust/privilege |
|---|---|---|---|
| **Support Agent** | Handles user account-access reports ("can't log in", "suspicious session", "delete/disable my server access") | Find account by identifier, view account/session/sync metadata, perform low-risk account actions under policy | Low-medium; no config, no key/security internals beyond metadata, no bulk destructive ops |
| **Ops / SRE** | Runs the service | Monitor health/sync/rate limits/errors, diagnose incidents, perform containment actions, manage operational config flags within safe bounds | Medium-high; can act on availability/abuse, cannot access content |
| **Superadmin** | Small trusted owner (initially engineering/owner) | Manage admin users/roles, approve high-risk actions, configure admin security policy, review audit logs | Highest; still cannot decrypt content or recover keys |

> "Admin" is a **privileged operator principal**, not a normal Cotton note-taking user. Admin identities are managed separately from end-user note accounts (same DB possible in MVP, but distinct role/model and stricter auth policy).

### RBAC roles & permissions (MVP)

Principle: **deny by default, least privilege, explicit grants, auditable elevation**.

| Permission | Support Agent | Ops/SRE | Superadmin |
|---|---:|---:|---:|
| `admin.auth.login` (MFA required) | Yes | Yes | Yes |
| `users.read.metadata` (id, username, created_at, status, counts) | Yes | Yes | Yes |
| `users.read.sessions` (device/session metadata, no token values) | Yes | Yes | Yes |
| `users.read.sync_health` (timestamps/cursor/conflict/rate-limit metadata) | Limited | Yes | Yes |
| `users.disable_enable` | Yes (policy-gated) | Yes | Yes |
| `users.revoke_sessions` | Yes | Yes | Yes |
| `users.force_password_reset_marker` (invalidates sessions; no content recovery) | No (or policy-gated) | Yes | Yes |
| `abuse.rate_limits.read` | No | Yes | Yes |
| `metrics.read` | No | Yes | Yes |
| `audit.read` | Own actions only | Yes | Yes |
| `config.flags.read` | No | Yes | Yes |
| `config.flags.write` (safe operational flags only) | No | Limited | Yes |
| `admin.users.manage` (admin accounts/roles) | No | No | Yes |
| `admin.policy.manage` (MFA/session policy) | No | No | Yes |
| `audit.export` (metadata, redacted) | No | No | Yes |

**Permission guardrails (enforced by backend, not only UI):**
- No permission grants access to note plaintext/ciphertext bodies or key material.
- High-risk actions (`disable user`, `revoke all`, `role change`, flag changes) require reason, confirmation, and audit entry; Superadmin policy may require recent re-auth/MFA.
- Support actions are scoped to individual-user lookup; no bulk export/search over user content (there is none) and no bulk account mutation in MVP.

### Authentication & access control model

- **Separate admin auth surface** (e.g. `/api/admin/auth/*`) with distinct session policy.
- **MFA required for all admin roles** (TOTP MVP; WebAuthn/passkey later). No password-only admin access in production.
- Reuse hardened primitives where sensible (Argon2id, hashed tokens, session records, rotation/revocation), but with stricter policy: shorter access TTL, shorter idle/session lifetime, mandatory MFA, no long-lived refresh without re-auth for privileged actions.
- Admin sessions bound to device/session metadata; visible and revocable by Superadmin.
- IP allowlist / private-network deployment recommended for self-hosted MVP (ops control; not a substitute for auth).
- Rate limits stricter than user auth endpoints; lockout/throttle on repeated MFA failures.
- All admin endpoints require `admin.*` permission checks server-side.

## 4. Core capabilities

### MVP (v1) — recommended

| Capability | Description | Notes / guardrails |
|---|---|---|
| **Admin auth + MFA** | Admin login, MFA enrollment/verification, logout, session list/revoke (self). | Separate admin principal; no reuse of end-user note password assumptions. |
| **User lookup (metadata only)** | Search by exact username/user ID; show account metadata: user id, username, created_at, account status (active/disabled), session count, device count, last seen/auth activity, sync cursor/last push/pull timestamps, encryptbox record count/tombstone count, key-bundle presence/version metadata (no key bytes). | Exact-match lookup first to avoid fishing; no free-text content search. |
| **Account status management** | Disable/enable server access for an end-user account with reason. | Disabling blocks login/refresh/sync API access and revokes active sessions/refresh tokens. Does **not** delete local device data and does **not** decrypt anything. |
| **Session/device management** | View active/revoked/expired sessions and device labels/IDs/timestamps; revoke one session or all sessions for a user. | Metadata only; never show raw access/refresh tokens. |
| **Sync health view** | Per-user and global sync health: last pull/push, received_at cursor progression, push/pull conflict counts, rejected requests (4xx/5xx), tombstone counts, payload counts/sizes as aggregates, key-bundle version metadata. | No ciphertext payload inspection UI. Useful for "my notes didn't sync" support. |
| **Audit log (admin actions)** | Immutable append-only audit events for admin auth and privileged actions. | Includes actor, role, action, target type/id, reason, timestamp, request ID, source IP (per policy), outcome. No secrets/ciphertext. |
| **Operational dashboard** | Global health: `/ready` status, request/error rates, 401/403/409/429/5xx counts, sync conflict counters, rate-limit store errors/timeouts, DB size/backup freshness indicators (where available). | Builds on existing safe metrics/logging; no PII. |
| **Abuse/rate-limit view** | Recent throttled buckets/IP aggregates, auth-failure spikes, suspicious session patterns. | Aggregated/redacted; avoid storing raw sensitive identifiers longer than needed. |
| **Admin user/role management (Superadmin)** | Create/disable admin users, assign roles, reset admin MFA under controlled procedure. | Fully audited. |

### Later (v1.1+)

| Capability | Rationale / prerequisite |
|---|---|
| **Support case notes (metadata-only)** | Link admin actions to internal case ID; requires policy on retention. |
| **WebAuthn/passkey MFA** | Stronger phishing resistance for admins. |
| **Granular per-action approval / four-eyes** | For high-risk actions in larger teams. |
| **Config/feature flags UI (safe subset)** | Only for operational flags with clear blast radius (e.g., maintenance mode, registration toggle). Requires backend flag model and audit. |
| **Advanced audit export & SIEM integration** | JSON export/webhook to external log sink; requires secure delivery. |
| **User-initiated account deletion workflow** | Needs product/legal design; must clarify server-side deletion vs local device data. |
| **Aggregated analytics trends** | Retention/usage trends from metadata only; privacy review required. |
| **Alerting rules** | Threshold-based alerts for 5xx/429/auth anomalies/sync backlog. |

### What admin MUST NOT be able to do (explicit)

1. **No plaintext access:** cannot view, search, filter, export, or reconstruct note titles/bodies/attachments plaintext.
2. **No key recovery / decrypt capability:** cannot view or reset raw `secretKey`/DEK, AMK, key-bundle ciphertext in a decryptable form, or password-derived keys. Cannot trigger any server-side decrypt operation.
3. **No key/ciphertext injection:** cannot upload/replace user key bundles, envelopes, or encryptbox ciphertext on behalf of a user.
4. **No bypass of E2E:** cannot add a server-side "recovery key", escrow key, or hidden admin decryption path.
5. **No auth secret exposure:** cannot view raw passwords, password hashes, access/refresh tokens, MFA secrets (after setup), or session token hashes.
6. **No silent impersonation:** cannot log in as an end user, mint end-user sessions without the user's auth, or use admin session to call user sync/data endpoints as that user.
7. **No content mutation:** cannot edit/delete/restore individual encryptbox records except controlled account-level lifecycle actions explicitly approved by policy (and never by modifying ciphertext meaning).
8. **No unaudited privileged action:** every admin mutation/read of sensitive metadata scope is logged.
9. **No local-device wipe claim:** UI/copy must not claim admin can remove notes already on a user's device.

## 5. Key user flows

### 5.1 Admin login + MFA

**Entry:** Admin opens admin console URL (separate from end-user app).

1. Admin enters username/password on `/admin/login`.
2. Backend validates credentials (Argon2id; same hardened password verification discipline; no user-account cross-login).
3. If MFA not enrolled (bootstrap/invite flow only): require enrollment (TOTP QR/secret shown once, then verify code). MFA secret stored encrypted/hashed as appropriate; never logged.
4. If MFA enrolled: prompt for TOTP code (and recovery code path only under break-glass policy).
5. On success: create admin session (short-lived access token + refresh per admin policy), record audit event (`admin.login.success`), show console.
6. On failure: generic error (no user-enumeration), increment rate-limit/lockout counter, audit failure metadata.

**States/edges:** invalid creds; MFA invalid/expired; account disabled; rate limited; session expired -> re-auth; privileged action requires recent MFA (step-up) for Superadmin role changes/policy changes.

### 5.2 Find user (support)

**Entry:** Support Agent needs to handle an account report.

1. Agent opens "Users" and enters exact username or user ID.
2. System returns metadata-only result (or "not found" with same response shape/timing where practical to reduce enumeration; access still audited).
3. Agent views user detail: account status, created_at, last auth/sync activity, session/device list (deviceId/name/created/last_seen/expires/revoked), sync health summary, key-bundle presence/version metadata (boolean/version/timestamps only), encryptbox counts (total/active/deleted tombstones) as aggregates.
4. Agent can copy user ID/request-reference for ticket; no content/key fields are shown.

**States/edges:** not found; disabled account; no sessions; never synced; key bundle missing (user never set up / old account) — show as support signal, not recoverable by admin.

### 5.3 Disable account (containment/support)

**Entry:** Support/Ops confirms policy-approved request (abuse/compromise/user request).

1. Agent searches and opens user detail.
2. Clicks "Disable account access".
3. UI shows impact summary: "Blocks server login, refresh, and sync for this account. Revokes active sessions. Does NOT delete or decrypt notes on user devices. User can keep local data; server access is blocked until re-enabled."
4. Agent enters reason (required) and confirms (typed confirmation for bulkless but high-risk action).
5. Backend sets account status=`disabled`, revokes sessions/refresh tokens, writes audit event (`user.account.disabled`) with actor/reason/target/request_id.
6. UI shows updated status and revocation result.

**Re-enable:** Superadmin/Ops (per policy) can re-enable with reason; does not restore sessions or keys; user must log in again.

**States/edges:** already disabled; target is admin account (separate flow); self-disable prevention; DB failure => no partial state (transaction).

### 5.4 View sync health

**Entry:** Ops investigates "sync not working" / incident.

1. Ops opens Dashboard (global) or User detail (per-user).
2. Global view shows: ready/DB status, request volume, 2xx/4xx/5xx, 401/403/409/429 counts, sync push/pull/conflict counters, rate-limit store errors, request timeouts, backup freshness (from ops script/report input if available).
3. Per-user view shows: last push/pull timestamps, last `received_at` cursor seen, pending conflict indicators, recent sync error codes/counts, encryptbox record counts/tombstone counts, key-bundle version/presence.
4. Ops correlates with request IDs/audit logs; no payload/ciphertext displayed.

**States/edges:** metrics endpoint unavailable; Redis/rate-limit degraded; no sync history; clock skew indicators (server-side timestamps only).

### 5.5 Audit trail review

**Entry:** Superadmin/Ops reviews privileged activity or investigates incident.

1. Admin opens Audit Log.
2. Filters by time range, actor, action, target user ID, outcome.
3. Views event rows: timestamp, actor, role, action, target, reason, request_id, source IP (if policy allows), result.
4. For sensitive investigations, Superadmin can export redacted metadata (later) or capture evidence ID.

**States/edges:** empty range; access denied for Support viewing others' actions; export disabled in MVP unless policy-approved.

## 6. Metrics / success criteria

Metrics must be **operational and privacy-safe** (no content metrics, no note-derived signals).

### Success criteria (MVP)

- Authorized operator can locate a user account and determine access/sync state in < 2 minutes without DB console access.
- 100% of admin mutations produce an audit record with actor, target, reason, timestamp, and request ID.
- Admin can contain a compromised account (disable + revoke sessions) in < 60 seconds.
- Zero incidents of plaintext/key material exposure through admin API/UI/logs.
- Support/Ops can diagnose common "can't sync / can't log in / suspicious session" cases from metadata-only views.

### Product/operational metrics

| Metric | Purpose | Target / guardrail |
|---|---|---|
| Time to locate account (support) | Support efficiency | Median < 2 min |
| Time to contain account (disable+revoke) | Incident response | Median < 60 sec |
| % admin mutations with audit record | Compliance/safety | 100% (release gate) |
| Admin auth failure / MFA failure rate | Abuse detection | Alert on spikes; no hard target pre-launch |
| Unauthorized admin access attempts blocked | Security | 100% blocked; investigated |
| # support cases resolved without DB access | Operational maturity | Upward trend after MVP |
| Sync-related support resolution time | Support quality | Downward trend |
| False-positive account disables | Safety | Track; require reason/review |

### Instrumentation (privacy-safe)

- Admin action events: `admin.login.success/failure`, `admin.mfa.enrolled/failed`, `admin.user.lookup`, `admin.account.disabled/enabled`, `admin.sessions.revoked`, `admin.role.changed`, `admin.flag.changed`, `admin.audit.viewed/exported`.
- Event fields allowed: actor admin id/role, target type/id (hashed/redacted where appropriate), action, outcome, reason category, request_id, timestamp, coarse source (not full secret/token). **Never** include passwords, tokens, MFA secrets, note content, ciphertext payloads, or key material.

## 7. Risks, compliance & privacy notes

| Risk | Impact | Mitigation |
|---|---|---|
| **Privilege abuse / insider misuse** | Unauthorized access to account metadata or harmful account actions | Least-privilege RBAC; audited actions; reason required; Superadmin-only role/policy changes; small admin set; periodic audit review. |
| **Admin surface becomes data-leak vector** | Erosion of E2E trust promise | Hard "no content/no keys" API contract; forbidden-field validation on admin endpoints too; response DTOs allowlist metadata fields only; code review/security tests assert no ciphertext/key fields returned. |
| **Admin bypass/backdoor pressure** | Product violates core promise | Make non-goals/non-capabilities explicit in UI/copy/docs; require product/security signoff for any key-related feature. |
| **Session/token leakage in logs/UI** | Account takeover | Reuse existing safe logging rules; never render raw tokens/hashes/secrets; redaction tests; short admin TTL. |
| **Account lockout / admin misconfiguration** | Operators locked out or wrong user disabled | Break-glass Superadmin recovery procedure (offline, documented), confirmation + reason, audit, re-enable flow, no bulk disable in MVP. |
| **Enumeration/fishing** | Reveals whether usernames exist | Exact-match lookup, audited lookups, rate limits, generic auth errors, consider uniform responses for not-found. |
| **Audit log tampering/incompleteness** | No trustworthy incident record | Append-only audit table; DB constraints; no delete permission in MVP; include request_id; backup audit data; later SIEM export. |
| **Local-first expectation mismatch** | User thinks disable/delete removes device data | Clear UI copy: server access/sync only; local device data unaffected. |
| **Compliance/retention ambiguity** | Over-retention of IP/audit metadata | Define retention policy before launch; minimize PII; document lawful basis/policy for self-hosted operators. |
| **MFA/reset weakness** | Admin takeover | MFA mandatory; rate-limit; recovery codes stored safely; Superadmin reset audited and step-up protected. |

### Privacy/compliance notes (MVP guidance)

- **Data minimization:** admin views expose only metadata required for support/ops.
- **No sensitive content:** note ciphertext/key material is not displayed; treat even ciphertext as unnecessary exposure.
- **Audit retention:** define retention window (recommendation: 180–365 days, configurable by self-hosted operator) and access policy.
- **Access logging:** admin access to user metadata is itself an auditable event.
- **User transparency:** privacy policy/support docs should state that operators can access account/sync metadata but cannot decrypt notes.
- **Self-hosted note:** single-tenant operators control infrastructure; product must still provide safe defaults (no secrets in logs, least privilege, MFA).

## 8. Delivery plan (MVP slice)

### MVP (v1) — smallest valuable, safe

1. **Foundation:** admin principal/role model, admin auth + TOTP MFA, admin session policy, RBAC middleware, audit event store.
2. **Support core:** user lookup (metadata-only), user detail (sessions/sync/key-bundle metadata), disable/enable, revoke sessions.
3. **Ops core:** global health dashboard (existing `/metrics`/`/ready` signals + safe aggregates), per-user sync health, rate-limit/auth anomaly summary.
4. **Hardening:** audit log UI, permission tests, redaction/logging tests, "no plaintext/no key" API contract tests.

### v1.1

- Safe config/feature flags (maintenance/registration toggle) with audit.
- WebAuthn/passkey MFA.
- Audit export/SIEM hook.
- Alert thresholds.

### Acceptance criteria (cross-cutting)

- Admin API responses are allowlisted DTOs; no ciphertext/key/token/hash/secret fields.
- Forbidden-field validation rejects secret-bearing inputs on admin endpoints.
- Every mutation writes audit event transactionally (or with compensating failure strategy defined).
- Disabling a user prevents new login, refresh, and sync access; existing sessions are revoked.
- All admin pages show E2E boundary copy where relevant.
- Tests cover RBAC deny paths, audit creation, disable/revoke behavior, and no-secret leakage.

## 9. Open questions / decisions needed

### Engineering

1. **Admin identity model:** separate `admin_users` table vs role flag on `users`? (Recommendation: separate admin principals to avoid mixing end-user E2E account lifecycle with operator access.)
2. **MFA implementation:** TOTP library/secret storage format, recovery codes, enrollment/reset flow, step-up policy.
3. **Account disable representation:** add `users.status`/`disabled_at`/`disabled_reason` (or separate table) and enforce in auth+sync middleware.
4. **Audit storage:** SQLite table schema, append-only guarantees, retention/pruning job, request_id correlation.
5. **Metrics source:** extend existing in-process `/metrics` vs persist snapshots/events; how to expose per-user sync health safely/efficiently.
6. **Admin surface packaging:** separate web app vs served minimal UI from backend vs Flutter desktop/web admin build. (Recommendation: minimal separate web admin for ops; keep end-user Flutter app uncluttered.)
7. **Deployment/security controls:** IP allowlist/reverse-proxy auth expectations, TLS/mTLS, secret manager for admin MFA/config.
8. **Rate-limit keying for admin endpoints:** separate buckets and stricter thresholds.
9. **"Delete account (server-side)" semantics:** future decision; must define interaction with ciphertext records, key bundles, sessions, and audit/legal retention.

### Design

1. **Information architecture:** dashboard / users / audit / settings navigation; user-detail layout for metadata + sync health.
2. **Risky-action UX:** confirmation patterns, reason capture, impact copy for disable/revoke (must communicate local-first boundary).
3. **Empty/error states:** no results, metrics unavailable, Redis down, user never synced, key bundle missing.
4. **Accessibility & localization:** admin console language scope (EN-first recommended) and a11y baseline.
5. **E2E trust copy:** consistent wording that admin cannot read notes/recover keys.

### Product / policy

1. **Who can disable/re-enable?** Support vs Ops only; SLA/policy for user-requested disable.
2. **Lookup policy:** exact match only vs partial username search (privacy vs support convenience).
3. **Audit visibility:** can Support see only own actions or all support actions?
4. **Retention:** audit log and rate-limit event retention periods.
5. **Break-glass procedure:** how Superadmin recovery works when MFA/device is lost.
6. **Self-hosted vs hosted roadmap:** does v1 target only self-hosted operators, or also a future hosted Cotton service?

## 10. Assumptions

- **A1:** MVP is for a small trusted operator team (self-hosted/single-tenant) managing one Cotton backend instance.
- **A2:** Existing backend stack (Dart/shelf + SQLite) remains the base; admin v1 should not require Postgres/microservices.
- **A3:** Admin console is an internal/operator surface, not exposed to end users.
- **A4:** Username/user ID exact lookup is sufficient for MVP support volume.
- **A5:** "Disable account" means server-side access denial + session revocation; it does not imply GDPR/legal erasure workflow in MVP (separate decision).
- **A6:** Aggregate metrics from existing counters/logs are acceptable for MVP; no new content telemetry is added.
- **A7:** Admins are trained/operators; still, UI must prevent dangerous misunderstandings about E2E/local data.
