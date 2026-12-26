# Spec: Admin Console Full Roadmap (Cotton)

- **Status:** Proposed (roadmap/spec)
- **Owner:** Product
- **Date:** 2026-12-26
- **Target surfaces:** `apps/backend` (`/admin/v1/*`), `apps/admin_web` (static SPA), ops/runbook, CI/docs
- **Related specs:** `docs/specs/admin-console.md`, `docs/specs/admin-console-backend.md`, `docs/specs/admin-console-ux.md`, `docs/specs/admin-console-passkey.md`, `docs/specs/admin-console-passkey-backend.md`, `docs/specs/admin-console-passkey-ux.md`
- **Related decisions:** `docs/DECISIONS.md` (ciphertext-only backend, Argon2id auth, hashed sessions/refresh tokens, delta sync LWW, AMK/DEK envelope, safe metrics/logging)

## 0. Non-negotiables (apply to every phase)

These constraints override feature requests and convenience:

- **Ciphertext-only backend/sync.** Admin console MUST NOT store, send, accept, log, export, or display plaintext notes, note titles/bodies/attachments, PINs, raw decryption secret keys, AMK/DEK material, password-derived key material, or secretKey.
- **No key recovery / no decrypt / no impersonation.** Admin cannot decrypt user content, recover keys, reset passwords in a way that implies content recovery, mint end-user sessions, or call user sync/data endpoints as a user.
- **Metadata-only operations.** Admin may access only account/sync/ops metadata needed for support, abuse response, and service health.
- **No secret leakage.** No passwords, password hashes, OTPs, recovery codes, MFA secrets, session/access/refresh tokens (or hashes), WebAuthn private keys, raw assertion/attestation payloads, or ciphertext/key-bundle secret fields in UI, API responses, logs, metrics, or exports.
- **Least privilege + auditability.** Every privileged action is authenticated, authorized server-side, and audit-logged (metadata only). Deny by default.
- **Local-first boundary is explicit.** Server-side admin actions affect server access/sync state only; they do not remove or decrypt data already on a user device.
- **Safe defaults.** Production defaults must be secure (MFA required, strict rate limits, explicit origin/RP config, no debug backdoors).

## 1. MVP gap summary (what exists now)

Grounded in current specs and implementation structure (`apps/backend/lib/src/routes/admin_routes.dart`, `admin/*`, `apps/admin_web/*`) on `feat/admin-console-full`.

### Exists now (MVP baseline)

- **Separate admin auth surface:** `/admin/v1/*` with separate admin identity/session model and `requireAdmin` middleware (separate from end-user `/api/*` auth).
- **Admin login hardening:** username + password (Argon2id) + TOTP MFA, recovery codes (hashed, shown once), MFA lockout/failure handling, session revocation/logout.
- **Passkey phase 1 (additive):** passkey registration options/verify, login options/verify, credential list/delete for own admin; admin web has passkey register/list/revoke UI and sign-in-with-passkey entry. (Policy/passwordless phase-2 hardening remains limited; see gaps.)
- **Owner admin management (limited):** owner-only admin-user listing and target admin MFA reset endpoint/UI action.
- **User support actions (safe):** user list/search (metadata), user detail (metadata), disable/enable server access, revoke user sessions.
- **Audit log:** admin audit events stored and viewable in admin web (metadata only).
- **Health:** admin health endpoint and basic overview/health JSON view.
- **Admin web MVP:** separate static SPA (`apps/admin_web`) with sign-in, overview, users, audit log, admin users (owner), my security (TOTP/recovery/passkeys).
- **Ops primitives reused:** request ID, security headers, CORS, body limit, rate limiting, safe logging, `/metrics` (token-gated) patterns.

### Gaps / limits (why full roadmap is needed)

- **RBAC is coarse:** effectively role checks (owner vs non-owner) rather than a granular permission model enforced per action/resource.
- **Admin lifecycle incomplete:** no invite/accept flow, no admin disable/enable, no role change flow, no forced password rotation/reset flow, no admin session inventory/revocation UI.
- **MFA policy is basic:** passkey exists but not policy-driven (no passkey-required mode, no passwordless phase 2, no step-up policy matrix, no trusted-device/session policy beyond basics).
- **User support is minimal:** no structured support case metadata, no safe "force re-login" marker semantics beyond revoke, no account deletion workflow, no end-user session detail UX beyond basic counts/actions.
- **Observability is shallow:** health JSON only; no aggregate sync-failure dashboards, no rate-limit/abuse views, no request/error trend visuals, no backup freshness/job status surface.
- **Audit operations missing:** no export, no retention policy controls, no integrity verification tooling, no SIEM/webhook delivery, no pagination/filter depth for investigations.
- **Config/feature-flag management missing:** no safe runtime/admin-managed flags (maintenance/registration/passkey policy) with audited changes.
- **No alerts:** no threshold-based alerting for 5xx/429/auth anomalies/sync backlog/backup staleness.
- **Multi-env safety missing:** no strong environment labeling/guardrails, production confirmation patterns, or tenant/env separation guidance in UI.
- **Break-glass/runbook incomplete:** owner reset exists, but no fully documented/tested break-glass procedure, recovery drills, or emergency access controls.
- **Self-service hardening incomplete:** no step-up for sensitive actions, no admin password change, no session/device management, no "last strong factor" policy UX across all methods.

## 2. Full feature scope (prioritized)

Priority definitions:
- **P0 (v1.x, immediate next):** security/operability gaps required for safe production use by a small team.
- **P1 (v1.1-v1.2):** high-value scale/support/observability features after P0 controls are solid.
- **P2 (v2+):** maturity/enterprise/self-hosted fleet features; only when justified by usage.

### P0 �?" Safe production operations

#### P0.1 RBAC granularity (permission-based)
- **User value:** Operators get only the access they need; reduces accidental or malicious misuse.
- **Acceptance criteria:**
  - Backend enforces explicit permissions per endpoint/action (not only role string checks).
  - MVP roles map to permission sets (`owner/superadmin`, `ops`, `support`, `auditor/read_only`) with deny-by-default.
  - Admin web hides/disables unauthorized actions and handles 403 gracefully.
  - Permission changes (if supported) are audited and require owner/superadmin.
  - Tests cover allow/deny matrix for sensitive endpoints.
- **Security constraints:** No permission grants content/key access. No client-only authorization. No end-user impersonation permission exists.
- **Dependencies:** P0.2 admin identity lifecycle; audit log maturity (P0.6/P1.5) for role-change traceability.

#### P0.2 Admin user lifecycle (invite/disable/enable/reset)
- **User value:** Safe onboarding/offboarding and recovery without DB-console surgery.
- **Acceptance criteria:**
  - Owner can create/invite admin user (username/email identifier per decision), assign role, and set initial status.
  - Invite/initial-password flow uses one-time secure token or temporary password with forced rotation; token shown once or delivered via approved channel (assumption: out-of-band; no email service required in MVP).
  - Owner can disable/enable admin accounts; disabled admins cannot login/refresh/use existing sessions.
  - Owner can trigger MFA reset and/or password reset; target sessions are revoked per policy.
  - Self-lockout protections: cannot disable/demote/remove last active owner.
  - All lifecycle actions require reason and are audited.
- **Security constraints:** No password/token/MFA secret in logs/audit. Reset does not expose old credentials. No end-user account reuse.
- **Dependencies:** P0.1 RBAC; P0.4 session management; P0.5 break-glass runbook.

#### P0.3 Stronger MFA policy (passkey-required, WebAuthn phase 2)
- **User value:** Stronger phishing resistance and clearer login policy.
- **Acceptance criteria:**
  - Configurable policy modes: `password+totp` (legacy), `password+totp_or_passkey` (migration), `passkey_required_for_owner` / `passkey_required_for_all` (phased), `passwordless_passkey_enabled` (phase 2, flag-gated).
  - Backend enforces policy at login/registration; UI reflects allowed methods.
  - "Last strong factor" rule enforced: cannot remove last allowed factor when MFA/policy requires one.
  - Passkey ceremonies enforce RP ID/origin allowlist, challenge TTL/one-time use, UP/UV per policy.
  - Passwordless phase 2 (if enabled) uses discoverable credentials only with explicit config and tested recovery path.
- **Security constraints:** Attestation `none` by default (MVP/phase 2 unless policy changes). No secret material stored/logged. Keep recovery/break-glass path; no silent lockout.
- **Dependencies:** Existing passkey phase 1; P0.2 lifecycle; P0.5 break-glass; ops config (P1.3).

#### P0.4 Admin session management
- **User value:** Operators can see and revoke active admin sessions during incident response.
- **Acceptance criteria:**
  - Admin can list own sessions (created/last seen/expires/IP-hash/UA summary if stored; no token values) and revoke one/all.
  - Owner can list/revoke sessions for another admin (reason required, audited).
  - Password/MFA/passkey reset and disable actions revoke sessions per defined policy.
  - UI shows "current session" marker and confirmation before revoke-all.
- **Security constraints:** Never expose token/session hash values. Revoke is server-side only. Audit includes actor/target/reason/outcome.
- **Dependencies:** P0.1 RBAC; P0.2 lifecycle.

#### P0.5 Break-glass & recovery hardening
- **User value:** Prevent permanent lockout while keeping emergency access tightly controlled.
- **Acceptance criteria:**
  - Runbook documents owner lockout recovery (offline DB/CLI procedure), required approvals, and post-incident rotation steps.
  - Break-glass action requires out-of-band process (not normal UI bypass), is audited/recorded in ops log, and triggers mandatory credential/MFA rotation.
  - "Last active owner" protection enforced in backend.
  - Recovery drill checklist exists and is executed before production policy hardening.
- **Security constraints:** No hidden backdoor endpoint. No recovery via note/E2E key material. Break-glass does not expose secrets.
- **Dependencies:** P0.2 lifecycle; P0.3 MFA policy; P1.8 multi-env safety.

#### P0.6 Audit log hardening (minimum operational)
- **User value:** Investigations are trustworthy and complete.
- **Acceptance criteria:**
  - All admin mutations and auth-sensitive events produce audit rows with actor, action, target type/id, reason (when applicable), outcome, request_id, timestamp.
  - Audit list supports filters (time, actor, action, target, outcome) and pagination.
  - Audit is append-only at application layer; DB-level protections (trigger/constraints) evaluated and documented (implementation decision).
  - Redaction tests ensure no secrets/ciphertext in audit records.
- **Security constraints:** No PII/content/secret overcapture. Support role access to audit is scoped by policy (own actions or all, explicit).
- **Dependencies:** P0.1 RBAC; P0.2/P0.3/P0.4 actions emit events.

### P1 �?" Support, observability, and controlled operations

#### P1.1 Safe user support actions (expanded)
- **User value:** Faster resolution of common account/sync access issues without unsafe power.
- **Acceptance criteria:**
  - Supported actions (metadata-only): view account status, session/device metadata, key-bundle presence/version metadata (no bytes), sync timestamps/cursor metadata, force session revoke, disable/enable, mark "support note" as non-sensitive reason code/reference.
  - "Force re-sync/re-login" is defined as session revoke + optional sync-reset marker/flag; no encryptbox/key-bundle mutation.
  - Clear UI impact copy before action (server access/sync only; local device data unchanged).
  - Optional internal case/reference ID field (non-PII policy-defined) attached to audit reason metadata.
- **Security constraints:** No ciphertext/key export, no record editing, no remote wipe claim, no password reset that implies data recovery.
- **Dependencies:** P0.1, P0.6, schema decision for admin-state markers.

#### P1.2 Sync health dashboard (aggregate + per-user)
- **User value:** Ops/support can diagnose sync issues quickly.
- **Acceptance criteria:**
  - Global view: push/pull counts, conflict counts, 4xx/5xx/409/429 rates, last error categories, last received_at progression, DB ready status.
  - Per-user view: last push/pull timestamps, active/deleted encryptbox counts, key-bundle presence/version metadata, last sync cursor/received_at metadata, recent sync error categories/counts.
  - Data freshness timestamp and "metrics unavailable" degraded state.
- **Security constraints:** Aggregate/count/timestamp only. No payload/ciphertext samples. No per-note identifiers beyond existing metadata IDs where strictly necessary.
- **Dependencies:** Existing metrics/counters; P1.6 instrumentation; P0.1 RBAC.

#### P1.3 Rate-limit / abuse views
- **User value:** Faster detection and containment of brute-force/abuse.
- **Acceptance criteria:**
  - Dashboard shows rate-limit hits by bucket (`auth`, `admin_auth`, `admin_mfa`, sync/data), 401/403/429 spikes, lockout counts, and time window.
  - Views are aggregated/redacted (no raw passwords, tokens, OTPs). IP shown only as policy-approved masked/hash/prefix form.
  - Drill-down links to audit events and affected admin/user metadata views.
- **Security constraints:** Minimize PII; no raw IP retention unless explicitly configured. No user-content signals.
- **Dependencies:** P1.6 observability, P0.6 audit, rate-limit store metadata.

#### P1.4 Audit export & retention
- **User value:** Compliance/review and incident evidence handling.
- **Acceptance criteria:**
  - Owner/auditor can export filtered audit metadata as JSON/CSV (metadata-only, redacted allowlist).
  - Export action is itself audited (actor, filters/time range, row count).
  - Configurable retention window (default recommendation 365 days for self-hosted; assumption) and documented prune procedure.
  - Prune job is controlled (not request-path), audited, and preserves backup/restore expectations.
- **Security constraints:** Export excludes secrets/content and uses allowlisted columns. Access limited to high-trust roles. Secure delivery (download over authenticated session; no public links).
- **Dependencies:** P0.6 audit schema/filters; P0.1 RBAC; P1.8 env safety.

#### P1.5 Config / feature flags (safe subset)
- **User value:** Operators can safely control rollout and incident modes.
- **Acceptance criteria:**
  - Admin-managed safe flags only (examples): admin console enabled/read-only mode, passkey enabled/mode, registration maintenance toggle, rate-limit tuning within bounds (if supported).
  - Each change validates bounds, records before/after (safe values only), reason, actor, and timestamp.
  - Dangerous flags require owner + confirmation/step-up.
  - Effective config source is explicit (env vs DB override precedence documented).
- **Security constraints:** No flags can disable ciphertext-only protections, audit logging for mutations, or expose secrets. Secret values never shown.
- **Dependencies:** P0.1, P0.3, P0.6; deployment config model.

#### P1.6 Metrics & observability hardening
- **User value:** Reliable operations and faster incident diagnosis.
- **Acceptance criteria:**
  - Standardized metrics/log fields: request_id, route class, outcome, latency bucket, actor role (admin only, coarse), error category.
  - Dashboards for availability, auth failures, rate limits, sync conflicts/errors, admin action counts.
  - `/metrics` remains safe/no-secret; admin dashboard reads aggregate data via authenticated admin API.
  - Log/metric redaction tests cover tokens, OTPs, recovery codes, passkey payloads, ciphertext.
- **Security constraints:** No high-cardinality secrets/PII labels. No content-derived metrics.
- **Dependencies:** Existing metrics/logging; P1.2/P1.3.

#### P1.7 Alerts (minimum viable)
- **User value:** Operators learn about incidents before users report them.
- **Acceptance criteria:**
  - Alert rules (configurable): 5xx rate, 429 spike, admin auth/MFA failure spike, sync conflict/error spike, DB not ready, backup stale/missing (where signal exists).
  - Delivery channel(s) defined for self-hosted (initially webhook/email via ops stack; assumption).
  - Alert events include runbook link/reference and severity; no secrets.
- **Security constraints:** Alert payloads metadata-only. No alert channel receives ciphertext/keys/tokens.
- **Dependencies:** P1.6 metrics; backup job signal; ops runbook.

#### P1.8 Multi-env safety
- **User value:** Prevents staging/prod mistakes.
- **Acceptance criteria:**
  - UI shows prominent environment label (`prod/staging/dev`) from safe config.
  - Destructive actions in production require stronger confirmation (typed confirm/reason) per policy.
  - Separate admin origins/RP IDs/CORS allowlists per environment documented and validated.
  - Read-only production auditor mode supported.
- **Security constraints:** No cross-env token reuse assumptions. Environment config cannot weaken auth/audit defaults silently.
- **Dependencies:** P0.1, P0.3, P0.5, deploy/runbook.

### P2 �?" Maturity and scale

#### P2.1 Admin SSO/OIDC (optional)
- **User value:** Centralized enterprise identity and offboarding.
- **Acceptance criteria:** OIDC login for admins with role mapping, MFA/step-up policy compatibility, and local break-glass owner path retained.
- **Security constraints:** No end-user SSO coupling by default; no token/claims leakage; preserve metadata-only model.
- **Dependencies:** P0.1 RBAC, P0.5 break-glass, P1.8 multi-env.

#### P2.2 Step-up auth for sensitive actions
- **User value:** Reduces damage from stolen active admin session.
- **Acceptance criteria:** Sensitive actions require recent passkey/TOTP re-auth (configurable window); denials audited.
- **Security constraints:** Step-up proof is short-lived and bound to actor/session/action class.
- **Dependencies:** P0.3 MFA policy, P0.4 sessions.

#### P2.3 Audit integrity verification & SIEM export
- **User value:** Stronger tamper evidence and centralized monitoring.
- **Acceptance criteria:** Hash chain/signature for audit entries (optional), verification tool/command, SIEM/webhook export with retry and audit of delivery.
- **Security constraints:** Export is redacted metadata-only; signing keys managed as secrets.
- **Dependencies:** P0.6, P1.4.

#### P2.4 Safe server-side account deletion workflow
- **User value:** Supports policy-driven account lifecycle requests.
- **Acceptance criteria:** Explicit workflow distinguishes "disable server access" vs "delete server-side encrypted records/metadata" with legal/retention hold checks and audited approvals.
- **Security constraints:** Never claims local-device wipe. Deletion scope documented; key bundles/ciphertext handling follows policy; no decryption.
- **Dependencies:** Product/legal policy decision, P0.6, P1.4 retention.

#### P2.5 Multi-instance/Postgres readiness
- **User value:** Scale beyond single-node SQLite.
- **Acceptance criteria:** Migration path for admin/audit/session/rate-limit state; concurrency-safe challenge/rate-limit stores; unchanged security guarantees.
- **Security constraints:** No weakening of audit immutability/transaction semantics.
- **Dependencies:** P1.6, P1.7, ops roadmap.

## 3. Feature details (user value, acceptance, security, dependencies)

The table below summarizes each scoped feature (P0-P2) for planning and review.

| ID | Feature | User value | Acceptance criteria (summary) | Security constraints | Dependencies |
|---|---|---|---|---|---|
| P0.1 | RBAC granularity | Least-privilege operations | Permission checks per endpoint; role->permission mapping; 403-safe UI; tests | No client-only authZ; no content/key permissions | P0.2, P0.6 |
| P0.2 | Admin lifecycle | Safe onboarding/offboarding | Invite/create/disable/enable/role/reset flows; reason+audit; last-owner protection | No credential/secret leakage; no end-user reuse | P0.1, P0.4, P0.5 |
| P0.3 | MFA/passkey policy + phase 2 | Phishing-resistant admin auth | Policy modes; enforced login/registration; passwordless flag-gated; last-factor rule | RP/origin/challenge/UV enforcement; no secrets logged | Passkey phase 1, P0.2, P0.5 |
| P0.4 | Session management | Incident response | List/revoke own and (owner) others; revoke on reset/disable | No token/hash exposure; audited | P0.1, P0.2 |
| P0.5 | Break-glass | Lockout recovery without backdoor | Runbook + offline recovery + drill + owner protections | No hidden endpoint; no E2E/key recovery | P0.2, P0.3, P1.8 |
| P0.6 | Audit hardening | Trustworthy investigations | Complete event coverage; filters/pagination; append-only protections; redaction tests | Metadata-only; no secrets/content | P0.1-P0.4 |
| P1.1 | Safe support actions | Faster support | Metadata actions; clear impact copy; optional case ref | No decrypt/recover/impersonate/remote wipe | P0.1, P0.6 |
| P1.2 | Sync health dashboards | Diagnose sync issues | Global/per-user aggregates; freshness/degraded states | No payload/ciphertext samples | P1.6, P0.1 |
| P1.3 | Abuse/rate-limit views | Detect abuse quickly | Bucketed 401/403/429/lockout views; redacted drill-down | Minimize PII; no raw secrets/IP by default | P1.6, P0.6 |
| P1.4 | Audit export/retention | Evidence/compliance ops | Redacted export; audited export; retention/prune procedure | Allowlisted fields only; restricted access | P0.6, P0.1, P1.8 |
| P1.5 | Safe config/flags | Controlled rollout/incident mode | Bounded safe flags; before/after audit; step-up for dangerous changes | Cannot weaken E2E/audit/log redaction | P0.1, P0.3, P0.6 |
| P1.6 | Metrics/observability | Operational visibility | Standard metrics/log fields; dashboards; redaction tests | No PII/secrets/content labels | Existing metrics/logging |
| P1.7 | Alerts | Proactive incident response | Threshold rules; runbook-linked notifications | Metadata-only payloads | P1.6, backup signals |
| P1.8 | Multi-env safety | Prevent prod mistakes | Env labels; prod confirmations; per-env origin/RP config | No cross-env weakening; secure defaults | P0.1, P0.3, P0.5 |
| P2.1 | Admin SSO/OIDC | Enterprise identity | OIDC + role map + break-glass retained | No end-user coupling; no claim leakage | P0.1, P0.5, P1.8 |
| P2.2 | Step-up auth | Session-theft resistance | Recent re-auth for sensitive actions | Bound short-lived proof; audited | P0.3, P0.4 |
| P2.3 | Audit integrity/SIEM | Tamper evidence | Hash chain/verify/export | Redacted export; key management | P0.6, P1.4 |
| P2.4 | Server-side deletion workflow | Policy lifecycle | Scoped deletion with approvals/retention checks | No local wipe claim; no decrypt | Legal/policy, P0.6, P1.4 |
| P2.5 | Multi-instance/Postgres readiness | Scale | Portable state + concurrency-safe stores | Preserve audit/security semantics | P1.6, P1.7 |

## 4. Phased delivery plan

### Phase 0 �?" Baseline hardening (P0, 1-2 weeks)

**Scope:** P0.1 RBAC granularity, P0.6 audit hardening, P0.4 admin session management basics.

**Deliverables:**
- Permission map and server-side enforcement for existing admin endpoints.
- Audit filter/pagination improvements and event coverage audit.
- Own-session list/revoke (and owner revoke target admin sessions) API/UI.
- Tests for RBAC deny paths and audit redaction.

**Done means (exit checklist):**
- [ ] Every `/admin/v1/*` mutation/read endpoint has an explicit permission check.
- [ ] 403/401 behavior is consistent and UI handles it without leaking metadata.
- [ ] Critical actions emit audit records with actor/action/target/outcome/request_id/timestamp.
- [ ] No secret/ciphertext fields appear in admin API responses, logs, or audit payloads (tests added).
- [ ] Admin can revoke own active session(s); owner can revoke another admin's sessions.

### Phase 1 �?" Admin lifecycle & MFA policy (P0, 1-2 weeks)

**Scope:** P0.2 admin lifecycle, P0.3 passkey policy hardening (passkey-required modes; passwordless behind flag only), P0.5 break-glass runbook.

**Deliverables:**
- Admin invite/create/disable/enable/role/reset flows (owner only) with reason + audit.
- MFA policy config and enforcement; last-strong-factor checks across TOTP/passkey/recovery.
- Passwordless passkey mode implemented only behind explicit flag and disabled by default.
- Break-glass runbook and recovery drill checklist.

**Done means:**
- [ ] Cannot create/leave system with zero active owners.
- [ ] Disabled admin cannot login/refresh/call admin APIs; sessions revoked.
- [ ] MFA policy modes are enforced server-side and reflected in admin web.
- [ ] Removing last allowed auth factor is blocked by policy with clear UI error.
- [ ] Passkey/WebAuthn verification enforces configured RP ID/origin, challenge TTL, one-time use, UP/UV.
- [ ] Break-glass procedure is documented and dry-run tested in staging.

### Phase 2 �?" Support & observability (P1, 2-3 weeks)

**Scope:** P1.1 safe support actions, P1.2 sync health dashboards, P1.3 abuse/rate-limit views, P1.6 observability hardening.

**Deliverables:**
- Expanded user detail/support actions with explicit safe impact copy.
- Global/per-user sync health dashboard (aggregates only).
- Rate-limit/auth anomaly views and drill-down to audit.
- Metrics/log schema cleanup and redaction tests.

**Done means:**
- [ ] Support can resolve "cannot login / suspicious session / sync not progressing" using metadata-only UI.
- [ ] Dashboards show freshness and degraded-state messaging when data unavailable.
- [ ] No ciphertext/key-bundle secret fields or note content appear in any support/health view.
- [ ] 401/403/409/429/5xx and sync conflict/error signals are visible and filterable by time window.
- [ ] On-call can identify abuse spikes (admin auth or end-user auth/sync rate-limit buckets) within 5 minutes.

### Phase 3 �?" Governed operations (P1, 1-2 weeks)

**Scope:** P1.4 audit export/retention, P1.5 safe config/flags, P1.7 alerts, P1.8 multi-env safety.

**Deliverables:**
- Audited audit export (allowlisted fields) and retention/prune procedure.
- Safe feature-flag/config surface with bounded values and audit trail.
- Minimum alert rules and notification wiring.
- Environment labels/guardrails and prod confirmation UX.

**Done means:**
- [ ] Audit export contains metadata-only allowlisted columns and export action is audited.
- [ ] Retention window is configured/documented; prune job is controlled and audited.
- [ ] Flag/config changes are validated, audited (before/after safe values), and permission-gated.
- [ ] Alerts fire for defined thresholds (5xx, 429 spike, admin auth/MFA failure spike, DB not ready, backup stale) in staging test.
- [ ] Production environment is visually unmistakable; destructive actions require explicit confirmation.

### Phase 4 �?" Maturity (P2, as needed)

**Scope:** P2.1-P2.5 based on real operator needs.

**Done means (phase gate):**
- [ ] Product/security signoff confirms no E2E boundary regression.
- [ ] Migration/rollback/runbook updated for each P2 feature.
- [ ] Load/abuse/security tests pass for new auth/config/audit paths.

## 5. Cross-cutting acceptance criteria (release gates)

- **Security/E2E:** No plaintext note/PIN/secret key/AMK/DEK exposure in API/UI/logs/audit/exports/metrics.
- **AuthZ:** All admin endpoints deny by default; permission matrix tests pass.
- **Auditability:** 100% of admin mutations and sensitive auth events generate audit records.
- **Safety UX:** Destructive actions show impact copy, require reason/confirmation as policy dictates, and never claim local-device wipe.
- **Reliability:** Rate limits and lockouts protect admin auth/passkey/MFA endpoints; degraded dependencies fail safely.
- **Operability:** Health/metrics/audit views are sufficient to diagnose common incidents without DB access.
- **Rollback:** Feature flags/config allow safe disable of new admin capabilities without affecting end-user ciphertext data.

## 6. Out of scope / forbidden features (reaffirmed)

The following are explicitly out of scope for the admin console roadmap unless Cotton's core security model changes (separate product/security decision):

- Viewing/searching/exporting/decrypting note plaintext or ciphertext content.
- Viewing note titles/bodies/attachments, PINs, secret keys, AMK/DEK, key-bundle secret bytes, or password-derived key material.
- Key recovery, PIN reset that restores note content, AMK/DEK reissuance that bypasses client E2E, escrow keys, master keys, or any backdoor.
- Server-side decryption/re-encryption of user notes.
- Editing/injecting/replacing encryptbox ciphertext or key-bundle records on behalf of users.
- Impersonating end users, minting end-user sessions, or using admin auth to access end-user sync/data as a user.
- Remote wipe of local decrypted data on user devices.
- Bulk export of user data containing encrypted payloads or secrets.
- Disabling audit logging for privileged actions.
- "Support" actions that require content access (content moderation, note preview, attachment scanning, plaintext search).
- End-user passkey sign-in and passkey-based E2E key recovery (future separate specs; not admin-console MVP/full scope).

## 7. Assumptions / open decisions

- **A1:** Target remains small-team/self-hosted single-tenant for P0-P1.
- **A2:** Admin web remains a separate static SPA; backend remains Dart/shelf + SQLite for P0-P1.
- **A3:** "Disable user" means block login/refresh/sync and revoke sessions; no legal erasure workflow.
- **A4:** IP masking/hashing policy is acceptable for abuse views; raw IP retention is off by default.
- **A5:** Notification channel for alerts is provided by deployment environment (webhook/email/ops stack), not built as a full paging product.
- **A6:** Postgres/multi-instance is deferred until scale requires it (P2.5).

Decisions needed before/ during implementation:
1. Permission model source of truth (static role->permission map vs DB-managed RBAC).
2. Admin identifier and invite delivery model (username-only vs email; out-of-band token vs SMTP).
3. Passkey-required rollout policy (owner-only first vs all admins) and passwordless phase-2 eligibility.
4. Audit access policy for support role (own actions only vs read all audit).
5. Retention defaults and legal/compliance requirements for audit/rate-limit metadata.
6. Whether to add explicit `end_user_admin_state` table vs additive user status columns.
7. Export format/channels and approval workflow for production audit exports.
8. Alert delivery mechanism for self-hosted default (stdout/webhook/file) vs external integration.

## 8. Recommended next action (execution order)

1. Implement **P0.1 RBAC + P0.6 audit hardening** first (security foundation).
2. Implement **P0.2/P0.4 admin lifecycle + sessions**.
3. Harden **P0.3 passkey policy** and finalize **P0.5 break-glass** runbook.
4. Then build **P1 observability/support** (sync health, abuse views, audit export/retention, safe flags/alerts, env safety). 

This order keeps Cotton's E2E trust boundary intact while making the admin console operationally complete.
