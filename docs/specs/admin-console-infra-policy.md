# Spec: Admin Console Infra & Operations Policy (Cotton)

- **Status:** Proposed (product/policy spec; implementation guardrails)
- **Owner:** Product + Ops
- **Date:** 2026-12-26
- **Related specs:** `docs/specs/admin-console.md`, `docs/specs/admin-console-full-roadmap.md`, `docs/specs/admin-console-backend.md`, `docs/specs/admin-console-full-backend.md`, `docs/specs/admin-console-ux.md`, `docs/specs/admin-console-passkey.md`, `docs/specs/admin-console-passkey-backend.md`
- **Related decisions:** `docs/DECISIONS.md` (ciphertext-only backend, Argon2id, hashed session/refresh tokens, safe logging/metrics, Redis/rate-limit hardening, backup/restore scripts)

## 1. Purpose

Define the product/ops policy decisions that must be settled alongside admin-console infrastructure and deployment. This spec closes the MVP policy gaps called out in `docs/specs/admin-console.md` (open questions) and `docs/specs/admin-console-full-roadmap.md` (P0.2/P0.3/P0.5/P1.4/P1.8/P1.7) without changing Cotton's E2E trust model.

## 2. Non-negotiables (inherited)

These are hard constraints, not policy options:

- **Ciphertext-only / no E2E backdoor.** Backend, admin API/UI, logs, metrics, audit, exports, and runbooks MUST NOT expose or accept plaintext notes, PINs, raw decryption secret keys, AMK/DEK material, password-derived key material, or secretKey. No key recovery, no server-side decrypt, no escrow/master key.
- **Metadata-only admin.** Admin actions are limited to account/sync/ops metadata and server-access controls (disable/enable, session revoke, admin auth/security management). No content inspection/mutation.
- **No impersonation.** Admins cannot mint end-user sessions or call user sync/data endpoints as a user.
- **No secret leakage.** No passwords, password hashes, OTP/TOTP secrets, recovery codes, session/access/refresh tokens (or hashes), WebAuthn private keys, raw attestation/assertion payloads, or raw challenge values in logs/audit/metrics/exports/responses (except one-time display flows already specified: TOTP secret/otpauth URI and recovery codes shown once, never logged/audited).
- **Least privilege + auditability.** Every privileged admin action is server-authorized (deny by default) and audit-logged with actor, action, target, reason (when applicable), outcome, request_id, timestamp.
- **Local-first boundary.** Server-side admin actions affect server access/sync state only. They do **not** delete/decrypt/wipe notes already on a user device.
- **Safe defaults.** Production defaults are secure: explicit origins/RP config, no wildcard CORS, MFA required, strict rate limits, no debug backdoors, secrets from secret manager/env (not repo).

## 3. Operating model

### 3.1 MVP decision: who operates the admin console

| Mode | MVP decision | Policy |
|---|---|---|
| **Self-hosted (single-tenant)** | **Default / supported in MVP** | The operator who deploys the Cotton backend (small trusted team/owner) operates the admin console for that instance. They control infra, secrets, backups, network controls, and break-glass physical/logical access. Cotton ships safe defaults and runbooks; operator is accountable for deployment compliance. |
| **Cotton-hosted (managed service)** | **Not in MVP; future option** | Requires separate trust/compliance program: formal support roles, SSO/IdP, tenant isolation, DPA/privacy policy updates, on-call rotation, incident/legal workflows, customer-visible transparency docs, and stricter audit export/approval controls. Do not market hosted admin access until this is designed. |

**Rationale:** aligns with `admin-console.md` A1/A3 and `admin-console-full-roadmap.md` A1 (small-team/self-hosted, single-tenant, Dart/shelf + SQLite). Avoids premature multi-tenant/compliance promises.

### 3.2 Operator responsibilities (self-hosted)

- Deploy backend/admin web behind TLS; keep admin surface private (VPN/private network/IP allowlist/reverse-proxy auth as defense-in-depth, never as auth substitute).
- Provision secrets (`ADMIN_MFA_ENCRYPTION_KEY`, metrics token, Redis auth/TLS where used, session/config secrets) via secret manager; rotate per runbook.
- Maintain verified backups/restores (existing `apps/backend/scripts/backup_db.ps1` / `restore_db.ps1` guidance) and off-host backup storage.
- Enforce admin access policy, device hygiene, and offboarding SLA.
- Run incident/break-glass procedures and preserve audit evidence.
- Communicate E2E boundary to support staff and end users (Section 8).

## 4. Admin identity, onboarding, and offboarding

### 4.1 Identity model (policy)

- **Separate admin principals only.** Admins are `admin_users` (or equivalent admin identity store), not end-user note accounts and not role flags on end-user `users`. No shared credentials/sessions with end-user auth.
- **Named individuals, no shared accounts.** Each human operator gets a unique admin account; shared "admin/admin2" accounts are prohibited in production.
- **Minimum roles for MVP:** `owner/superadmin` and least-privilege operator roles (support/ops/read-only) as RBAC matures per roadmap P0.1. Until granular RBAC ships, treat non-owner as constrained and do not grant owner actions.

### 4.2 Onboarding (MVP policy)

1. **Authorize.** Owner approves access request with role, scope, and reason (ticket/internal record). Default to least privilege.
2. **Create account.** Owner creates admin user (roadmap P0.2). Initial credential is a one-time temporary password or out-of-band invite token; never shared in plaintext ticket comments.
3. **First login + MFA bootstrap.** Admin signs in on trusted device, must enroll MFA before non-allowlisted admin routes (`ADMIN_MFA_REQUIRED=true` in prod). Enroll TOTP; recovery codes shown once and stored by admin in approved password manager/secure vault.
4. **Passkey enrollment.** After baseline MFA works, admin enrolls at least 2 passkeys (primary + backup) when passkeys are enabled (Section 5). Passkey is for admin sign-in only.
5. **Verify access.** Owner confirms role-appropriate access and records onboarding completion (audit + internal ops record).
6. **Session hygiene.** Admin reviews active sessions/devices; old bootstrap sessions revoked.

**MVP bootstrap constraint:** first owner may be created by offline/CLI/bootstrap procedure; this action must be documented, access-controlled, and followed by MFA enrollment immediately.

### 4.3 Offboarding / role change

- **SLA:** disable admin access within 1 hour of termination/role-removal decision (immediate for suspected compromise).
- **Action:** owner disables admin account (or removes role access when RBAC exists), revokes all admin sessions/refresh tokens, revokes passkeys, and resets/invalidates MFA/recovery codes as applicable (roadmap P0.2/P0.4). Require reason; audit all steps.
- **Assets:** recover operator devices/keys where company-managed; remove from VPN/IP allowlists/secret-manager access/repo/admin chat channels.
- **Review:** owner reviews audit log for the offboarded admin's recent actions; export evidence if incident-related (Section 6).
- **No deletion by default:** retain disabled admin identity/audit references for accountability; delete/anonymize only per retention/legal policy.
- **Last-owner protection:** cannot disable/demote/remove last active owner (backend-enforced per roadmap).

## 5. MFA / passkey policy by environment

### 5.1 Environment tiers

| Environment | Purpose | Data | Admin exposure |
|---|---|---|---|
| **local/dev** | Developer testing | Synthetic/non-production only | Localhost only; no real user data |
| **staging** | Pre-prod verification/drills | Synthetic or scrubbed; no real user secrets/content | Private network; production-like controls |
| **production** | Real service | Real user metadata + ciphertext records (no plaintext) | Private/restricted; highest controls |

### 5.2 Policy matrix

| Control | local/dev | staging | production |
|---|---:|---:|---:|
| `ADMIN_MFA_REQUIRED` | Optional (default may be off for local bootstrap) | **On** | **On (required)** |
| Allowed baseline sign-in | password + TOTP (or local bootstrap config) | password + TOTP; passkey opt-in when enabled | password + TOTP during migration; move to phishing-resistant-required per rollout |
| Passkeys (`ADMIN_PASSKEYS_ENABLED`) | Optional for dev/testing | **On for rehearsal** when feature is deployed | **On after Phase 1 readiness** (runbook + RP/origin config validated) |
| Passkey policy mode (target) | `password_plus_totp_or_passkey` | `password_plus_totp_or_passkey`, then rehearse `passkey_required` for owner | Phase 1: `password_plus_totp_or_passkey`; Phase 2: `passkey_required_for_owner`; Phase 3: `passkey_required_for_all` (per roadmap decision) |
| Passwordless passkey (phase 2) | Optional test | Test behind flag only | Off by default; enable only after owner has >=2 passkeys + recovery/break-glass drill passed |
| Recovery codes | Optional | Required; stored in secure vault | Required; generated once, stored in approved secure vault; used only for break-glass/recovery |
| Max active passkeys/admin | dev default | 10 (or lower) | 10 default; >=2 required per admin before passkey-required enforcement |
| Step-up for sensitive actions | Optional | Required for owner/admin-management actions | **Required** for role/admin disable/reset-MFA/reset-passkeys/recovery regeneration/audit export/policy changes (per roadmap P0.3/P2.2) |
| Admin origins / WebAuthn RP ID | localhost/dev config | Explicit staging origin/RP ID, HTTPS | Explicit prod origin/RP ID, HTTPS, no wildcard; startup fails closed when misconfigured |
| Rate limits / lockout | Relaxed allowed | Prod-like | Strict; fail-closed for admin auth/MFA per backend config decision |
| Audit log | Enabled | Enabled; review in drills | Enabled; immutable operational handling; export restricted |

### 5.3 Passkey rollout rules

- Passkeys are **admin-auth only**. They do not decrypt notes, do not wrap AMK/DEK, and do not create E2E recovery.
- Require **user verification (UV)** and origin/RP ID allowlist enforcement (per passkey spec).
- Keep TOTP/recovery fallback until: (a) all active admins have >=2 passkeys enrolled, (b) break-glass runbook tested in staging, (c) owner sign-off recorded.
- Do not disable fallback globally by config change without audited change record and rollback plan (roadmap P1.5).
- When an admin loses a passkey: use fallback sign-in, revoke lost credential, enroll replacement, review audit.

## 6. Break-glass procedure

Break-glass is for **owner lockout / lost MFA / lost all passkeys**. It is an emergency controlled path, not a normal support flow.

### 6.1 Preconditions and controls

- No hidden backdoor endpoint. No E2E/key recovery capability.
- Break-glass may use offline DB/CLI/hosting-console access only by authorized infra owner(s).
- Requires out-of-band approval by two trusted operators when available (small team minimum: owner + one witness; single-founder exception must be documented post-facto).
- Must be performed from trusted, access-controlled environment with secret-manager access.
- All actions are recorded in: (1) admin audit log when possible, (2) infrastructure/operator incident record (ticket) with timestamp, actor, reason, target admin, and commands/procedure reference (no secrets).

### 6.2 Procedure (minimum)

1. **Identify & contain.** Confirm lockout/compromise signal. If compromise suspected, disable target admin account and revoke sessions first (if any other owner session exists).
2. **Authorize.** Open incident/ticket; record reason, approver(s), and scope.
3. **Offline recovery.** Use documented offline procedure (DB/CLI runbook) to restore owner access only to the minimum needed (e.g., reset MFA / set temporary password / re-enable owner) per backend-supported mechanism. Do not create shared accounts.
4. **Force rotation.** On next access, rotate password, re-enroll TOTP, regenerate recovery codes, enroll new passkeys, and revoke all old admin sessions.
5. **Revoke old factors.** Ensure lost/stale passkeys, recovery codes, and sessions are invalidated/revoked.
6. **Review audit.** Review admin audit log and infra logs for unauthorized actions during lockout/incident window.
7. **Post-incident.** Document root cause, rotate affected infra secrets if needed, and run staging drill if procedure changed.

### 6.3 Drill and readiness

- Staging break-glass drill required before production passkey-required enforcement and at least quarterly (or after major admin-auth change).
- Runbook must include: exact bootstrap/CLI command reference, required env/secret access, expected audit evidence, rollback, and owner lockout recovery.
- "Last active owner" protection is backend-enforced; drill verifies it.

## 7. Audit retention, legal policy, and export access

### 7.1 Audit log policy

- **What is logged:** admin auth events, MFA/passkey events, account/session management, admin-user lifecycle, config/flag changes, audit exports, and privileged reads per policy (metadata only). Fields: actor admin id/role, target type/id, action, reason/category, outcome, request_id, timestamp, source IP metadata per policy.
- **What is never logged:** secrets, tokens/hashes, passwords, OTP/TOTP secrets/codes, recovery codes, passkey private keys/assertion/attestation raw payloads, ciphertext, plaintext notes, key material.
- **Integrity:** append-only at application layer; DB-level protections per backend roadmap (P0.6). No delete permission in MVP. Back up audit DB with normal DB backups.

### 7.2 Retention (default recommendation)

| Record | Default | Notes |
|---|---:|---|
| Admin audit events | **365 days** (configurable 180-365 for small self-hosted) | Keep minimum needed for incident/compliance; document chosen value. |
| Admin sessions/auth metadata | Until expired/revoked + short operational window, then prune per ops policy | Do not retain raw tokens; only hashed/metadata records as designed. |
| Rate-limit/abuse counters | Short window (minutes/days) operational only | No long-term raw IP retention by default (A4). Use masked/hash/prefix if needed. |
| Audit exports | As incident/compliance artifact | Stored in approved secure location; access logged; retention per legal policy. |
| Backups containing audit DB | Per backup policy (recommend >=30 days rolling, >=1 offline copy) | Backups inherit same sensitivity; encrypt at rest/in transit. |

**Legal/compliance note:** MVP has no jurisdiction-specific legal workflow encoded. Self-hosted operators must set retention to meet local obligations before launch. For a future hosted service, legal/privacy review must define DPA, lawful basis, DSAR handling for admin audit metadata, and retention/hold exceptions.

### 7.3 Audit export access policy

- **Default (MVP):** no self-serve export unless explicitly implemented; Superadmin/Owner only when P1.4 is shipped.
- **Allowed roles (when implemented):** Owner/Superadmin; Auditor/read-only may be granted export only by explicit policy decision (default: no). Support/Ops do not get export by default.
- **Controls:** authenticated admin session + MFA/step-up; reason/ticket reference required; time-range/filters required; allowlisted metadata columns only; row count recorded.
- **Audit of export:** export action creates audit event (`admin.audit.exported`) with actor, filters/time range, row count, request_id, destination/channel.
- **Delivery:** authenticated download over TLS only; no public links; no email attachments containing raw exports unless encrypted and approved. Store in restricted evidence location.
- **Prohibited:** exporting secrets, tokens, ciphertext, key-bundle bytes, or note content (none should exist in audit data; schema allowlist is mandatory).

## 8. Incident response (admin key leak / suspicious admin activity)

### 8.1 Severity model (policy)

- **SEV-1:** confirmed/likely admin takeover, leaked active admin credential/token/infra secret with production access, unauthorized privileged mutation, or evidence of data exfiltration attempt.
- **SEV-2:** suspicious admin login/MFA/passkey activity, repeated lockouts, unexpected audit events, or leaked inactive/rotated credential.
- **SEV-3:** policy violation or misconfiguration without evidence of abuse.

### 8.2 "Admin key" scope (what to treat as sensitive)

Treat as potential incident triggers:
- Admin password, TOTP secret/QR/otpauth URI, recovery codes.
- Admin session/access/refresh tokens or cookies.
- Passkey registration/authentication ceremony secrets (challenges) or lost passkey device (private key is device-bound; treat device loss as credential loss).
- Infra secrets: `ADMIN_MFA_ENCRYPTION_KEY`, metrics token (`METRICS_TOKEN`), Redis credentials/TLS material, DB backup encryption keys, reverse-proxy/admin-origin secrets, hosting credentials.

### 8.3 Immediate containment playbook

For leaked admin credential/token or suspicious activity:

1. **Contain (minutes).** Disable affected admin account; revoke all admin sessions/refresh tokens; revoke passkeys and regenerate/revoke recovery codes for affected admin. If owner is affected, use break-glass (Section 6).
2. **Rotate secrets.** Rotate affected infra secrets (metrics token, Redis auth, admin MFA encryption key per migration plan, deploy secrets). For `ADMIN_MFA_ENCRYPTION_KEY` rotation, follow two-key migration/rewrap runbook; do not log secrets.
3. **Block access paths.** Tighten IP allowlist/VPN/reverse-proxy rules; temporarily restrict admin origin/CORS if misconfiguration suspected; increase rate-limit scrutiny.
4. **Preserve evidence.** Snapshot/export relevant audit rows (metadata-only), request logs, metrics window, and hosting/provider logs. Record request IDs and timestamps. Do not copy secrets into tickets.
5. **Assess blast radius.** Review audit actions by actor/time window: admin-user changes, disables/enables, session revokes, config changes, exports, user lookups. Confirm no end-user impersonation path exists/was attempted (should be impossible by design).
6. **Eradicate & recover.** Re-issue clean admin account or re-enroll MFA/passkeys on trusted device after root cause understood. Patch misconfig/vulnerability.
7. **Notify.** Internal owner/security notification immediately. For hosted future model, follow contractual/regulatory user notification process; for self-hosted MVP, operator follows their local obligations.

### 8.4 Suspicious-activity triggers

Investigate when any of the following occur:
- Spike in `admin.login.failure`, `admin.mfa` failures, passkey verification failures, or 401/403/429 on admin routes.
- Login from unexpected geo/IP/device pattern (if available) or outside maintenance window.
- Admin MFA reset/passkey revoke/role change/disable without ticket.
- Audit export attempt by unexpected actor.
- Metrics endpoint unauthorized/abnormal access pattern.
- Unexpected `service_unavailable`/config errors for admin auth/passkey.

### 8.5 Detection and response targets (MVP)

- Contain confirmed compromised admin account: **< 15 minutes** from confirmation (target; disable+revoke in < 60s once operator acts, per `admin-console.md`).
- Audit review for suspected incident: start within 30 minutes.
- Post-incident report: within 5 business days, metadata-only.

## 9. Infra controls required by policy (deployment checklist)

Minimum production controls (policy-level; implementation details in backend/ops specs):

- TLS everywhere; admin web/API on explicit HTTPS origins.
- `APP_ENV=production`-equivalent strict config: no wildcard CORS, explicit admin origins/RP ID, MFA encryption key set, metrics token set when `/metrics` exposed.
- Secrets in secret manager; no secrets in git, logs, tickets, or chat.
- Rate-limit store resilient (Redis where multi-instance) with admin-auth/MFA buckets; fail-closed decision documented.
- DB backups scheduled, encrypted, off-host, restore-tested.
- Monitoring/alerts for 5xx, 429 spikes, admin auth/MFA failures, DB not ready, backup stale (roadmap P1.7).
- Environment labels/guardrails (`prod/staging/dev`) and prod confirmation UX (roadmap P1.8).

## 10. E2E boundary communication (required)

All admin-facing and operator-facing surfaces must communicate this boundary clearly:

- **What admin can do:** view account/sync/ops metadata; help with server-access issues (disable/enable, revoke sessions, check sync health).
- **What admin cannot do:** read or recover note content; reset/decrypt/recover PIN, secret keys, AMK, DEK, or key bundles; bypass E2E; access local device data.
- **Local-first effect:** disabling/revoking blocks server login/refresh/sync. It does **not** delete or decrypt notes already on a user's device.
- **Passkeys:** passkeys sign in to Cotton Admin only; they do not decrypt notes or recover E2E keys.

Required placements:
- Admin login/security pages and risky-action confirmations (disable/revoke/reset-MFA/reset-passkeys).
- Support runbook/macros and incident templates.
- User-facing privacy/support docs for self-hosted operators.
- Internal onboarding training for admins.

**Approved short copy (baseline):** "Cotton Admin can manage server access and sync metadata only. It cannot read, decrypt, or recover notes, PINs, or encryption keys. Disabling access does not remove notes already on a user's device."

## 11. Decisions / assumptions / open items

### Decided by this policy (MVP)

- Self-hosted/single-tenant is the supported operating model for MVP.
- Separate admin principals; no shared admin accounts; no end-user account reuse.
- MFA required in staging/production; passkey rollout is phased and admin-sign-in only.
- Break-glass is offline/controlled; no hidden backdoor; no E2E recovery.
- Audit retention default recommendation 365 days (operator-configurable 180-365); exports are owner-only, audited, metadata-only.
- Admin-key/secret leak is a security incident with immediate revoke/rotate/contain steps.

### Assumptions

- **A1:** Small trusted operator team; at least one owner can access hosting/DB/secret manager.
- **A2:** No hosted multi-tenant Cotton service in MVP.
- **A3:** IP/source metadata is minimized (masked/hash/prefix where stored) per deployment policy.
- **A4:** Operators have an approved secure vault for recovery codes and break-glass records.

### Open decisions (need owner/ops sign-off)

1. Final retention period by jurisdiction/deployment (180 vs 365 vs longer legal hold).
2. Whether Support role can view all audit events or only own actions (admin-console open question #3).
3. Passkey-required rollout date/threshold (owner-only first vs all admins; roadmap decision #3).
4. Whether audit export is enabled in MVP or deferred to P1.4.
5. Two-person approval requirement for break-glass in single-founder deployments (compensating control).
6. Alert delivery channel for self-hosted default (webhook/email/chatops) and on-call ownership.
7. `ADMIN_MFA_ENCRYPTION_KEY` rotation runbook details (two-key window, rewrap procedure) and drill cadence.