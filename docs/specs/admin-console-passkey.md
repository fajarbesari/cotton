# PRD / Spec: Admin Console Passkey (WebAuthn) Support (Cotton)

- **Status:** Proposed (product/engineering spec)
- **Owner:** Product
- **Date:** 2026-12-26
- **Target surfaces:** `apps/backend` (`/admin/v1/*` admin auth), `apps/admin_web` (admin console UI), ops/runbook
- **Related specs:** `docs/specs/admin-console.md`, `docs/specs/admin-console-backend.md`, `docs/specs/admin-console-ux.md`
- **Related decisions:** `docs/DECISIONS.md` (ciphertext-only backend; Argon2id auth; hashed session tokens; no plaintext/keys on backend)

## 1. Context (grounded baseline)

Current admin console (MVP) is a separate operator surface with separate admin auth:

- **Backend:** admin routes under `/admin/v1/*` with separate admin identity/session model (`admin_users`, `admin_sessions`, admin audit log). Admin auth is username + password (Argon2id) + TOTP MFA, with hashed recovery codes, MFA lockout, session revocation, and owner-managed admin-user actions (including MFA reset/break-glass path). Admin API/UI must expose metadata only.
- **Admin web:** separate static app (`apps/admin_web`) with sign-in, MFA code entry, MFA enrollment, recovery-codes handling, and admin session UX.
- **Security baseline:** backend/sync is ciphertext-only; admin can manage account/sync/ops metadata only.

This spec adds **WebAuthn passkeys** as a stronger, phishing-resistant admin authentication factor/method. It does **not** change Cotton's E2E model.

### Non-negotiables

- Backend remains **ciphertext-only**. Passkey support MUST NOT store, log, return, or accept plaintext notes, PINs, raw decryption secret keys, AMK/DEK material, password-derived key material, or note-encryption secrets.
- Passkeys are for **admin authentication only** (operator access to admin console). They are **never** used for note decryption, key wrapping, AMK recovery, or end-user vault access.
- Admin endpoints/responses remain metadata-only and allowlisted. No secret-bearing fields in logs/audit/metrics (no passwords, OTP codes, recovery codes, WebAuthn private keys, raw assertion/attestation blobs beyond minimal safe audit metadata).
- Least privilege, auditable actions, and safe defaults apply to all passkey enrollment/use/removal/reset flows.

## 2. Goal & scope

### Goal

Give Cotton operators a phishing-resistant, low-friction way to sign in to the admin console using passkeys, while preserving safe fallback/recovery paths for small self-hosted teams.

### MVP scope (v1: admin console only)

- Add WebAuthn passkey **registration (enroll)** and **authentication (sign-in)** for existing admin users.
- Support **multiple passkeys per admin** (e.g., laptop + hardware key).
- Allow admins to **list, rename, and remove** their own passkeys (with safeguards).
- Allow Superadmin/Owner to **revoke an admin's passkeys** as part of account recovery/break-glass.
- Keep **password + TOTP** and **recovery codes** as fallback/recovery methods during migration.
- Add audit events, rate limits, and UI/ops copy for passkey flows.
- Define policy/config for when passkey is required, optional, or can be used for passwordless sign-in.

### Out of scope (v1)

- **End-user (note app) passkey sign-in.** Not in this MVP; see Section 10 for implications.
- Passkeys for note encryption/unlock, AMK/DEK wrapping, or "E2E recovery".
- Cross-device sync of Cotton-specific secrets (passkeys sync by platform/provider, not by Cotton).
- WebAuthn attestation verification beyond `none` (no enterprise attestation allowlist in MVP).
- SSO/OIDC/SCIM, external IdP integration.
- Mandatory hardware-key-only policy engine (can be later).
- Bulk admin migration tooling beyond normal UI/API flows.

## 3. User stories

| ID | Story | Priority |
|---|---|---|
| P1 | As an admin, I can enroll a passkey after signing in so future sign-ins are phishing-resistant and faster. | MVP |
| P2 | As an admin, I can sign in with a passkey (with safe fallback) so I can access the console without typing a TOTP code. | MVP |
| P3 | As an admin, I can register multiple passkeys so I have a backup device/key. | MVP |
| P4 | As an admin, I can rename a passkey so I know which device/key it is. | MVP |
| P5 | As an admin, I can remove a passkey I no longer use so lost/old credentials cannot be used. | MVP |
| P6 | As an admin, if my passkey is unavailable, I can sign in using password + TOTP or a recovery code (when allowed) so I am not locked out. | MVP |
| P7 | As an Owner/Superadmin, I can revoke an admin's passkeys and require re-enrollment/reset under a controlled break-glass procedure so access can be recovered safely. | MVP |
| P8 | As an operator, I can see audit records for passkey enrollment/use/removal/reset so privileged access changes are reviewable. | MVP |
| P9 | As an end user (future), I may use passkey to sign in to the note app without affecting E2E encryption. | Later (explicitly out of scope) |

## 4. Policy (MFA / passkey) — recommendation for Cotton

### Options considered

| Option | Description | Pros | Cons | Cotton fit |
|---|---|---|---|---|
| A. Passkey as second factor only | Password first, then passkey assertion as MFA | Simple mental model; close to current password+TOTP | Still phishable password step; less UX gain | Acceptable fallback mode |
| B. Passwordless passkey only | Discoverable passkey + UV, no password | Best UX; phishing-resistant | Requires strong recovery; platform support variance; migration risk | Good later/optional |
| C. **Passkey as phishing-resistant sign-in method, with password+TOTP/recovery fallback (recommended)** | Passkey can satisfy admin MFA and may be used for passwordless sign-in when policy allows; password+TOTP remains fallback during migration | Strong security, pragmatic migration, supports small teams | Slightly more policy/UX complexity | **Recommended MVP** |

### Recommendation (MVP)

1. **MFA remains required for production admin access.** No password-only admin access in production.
2. **A verified passkey counts as a phishing-resistant MFA factor** (possession + user verification). When an admin signs in with a passkey (UV required), the TOTP prompt is not required for that sign-in.
3. **Default MVP policy:** `password_plus_totp_or_passkey` (migration-friendly).
   - Allowed sign-in paths:
     - password + TOTP (existing)
     - password + passkey (passkey used as MFA step)
     - password + recovery code (break-glass fallback)
     - passkey passwordless sign-in (**optional**, enabled by config; recommended for operators who have enrolled >=2 passkeys or still have recovery path)
4. **Recommended production hardening (post-migration / v1.1 policy):** `phishing_resistant_required` for Owner/Superadmin (and optionally all admins) — passkey or equivalent phishing-resistant factor required; TOTP/recovery kept only as controlled break-glass fallback per policy.
5. **Do not disable password+TOTP globally until:** all active admins have >=1 passkey enrolled, recovery path verified, and owner break-glass runbook tested.
6. **Step-up for sensitive actions:** role/admin-user changes, MFA/passkey policy changes, passkey removal of another admin, and recovery-code regeneration continue to require recent strong re-auth (password + MFA/passkey or recent passkey step-up). MVP can reuse existing "recent MFA" rule and extend it to recent passkey verification.

### Policy config (proposed)

- `ADMIN_MFA_REQUIRED=true` (default true in prod).
- `ADMIN_PASSKEY_ENABLED=false` by default (feature flag for rollout).
- `ADMIN_PASSKEY_MODE=password_plus_totp_or_passkey` (MVP default) | `passkey_required` | `passwordless_allowed`.
- `ADMIN_PASSKEY_PASSWORDLESS_ENABLED=false` by default in MVP; enable per deployment after enrollment.
- `ADMIN_PASSKEY_MAX_PER_ADMIN` (default 10).

## 5. User flows / UX behavior

### 5.1 Enroll passkey (authenticated)

**Entry:** Settings/Profile/Security section -> "Passkeys".

1. Admin signs in using existing method (password+TOTP/recovery as applicable).
2. Admin clicks "Add passkey".
3. UI explains: "Passkeys are used only to sign in to Cotton Admin. They cannot decrypt notes or recover keys." 
4. Backend creates registration options (challenge, RP, user, excludeCredentials, UV preference, timeout) and stores short-lived challenge bound to admin session/user.
5. Browser calls `navigator.credentials.create()`.
6. UI sends attestation response to backend for verification.
7. Backend verifies challenge/origin/rpId, stores public credential metadata (no private key), writes audit event.
8. UI asks for passkey name/label (default: "Passkey 1" / platform hint if safe; user-editable).
9. Success state shows: "Passkey added. Keep another sign-in method until you confirm this device works." 

**States/edges:** unsupported browser (`PublicKeyCredential` unavailable) -> show non-blocking "Passkeys not supported on this browser/device"; user cancels ceremony -> no change; challenge expired -> retry; duplicate credential -> friendly error; max passkeys reached -> block with guidance.

### 5.2 Sign in with passkey

Two supported entry patterns (same backend capability; UI can expose progressively):

**A. Password + passkey (MVP default compatible)**
1. Admin enters username/password.
2. If policy allows passkey as MFA and admin has passkeys, UI offers "Use passkey" (and keeps "Use authenticator code"/recovery code).
3. Backend issues authentication challenge bound to username/admin + pending login.
4. Browser calls `navigator.credentials.get()` with allowCredentials for that admin.
5. Backend verifies assertion, marks passkey used, creates admin session, audits success.

**B. Passwordless passkey (optional, discoverable)**
1. Admin clicks "Sign in with passkey".
2. Backend issues discoverable-credential challenge (no username required) or username-scoped challenge depending on UX choice.
3. Browser shows resident credentials; UV required.
4. Backend resolves credential ID -> admin user, verifies assertion and user status, creates session, audits success.

**Recommendation:** implement username-scoped flow first (simpler, less enumeration risk), add discoverable passwordless as optional follow-up behind config.

### 5.3 Manage passkeys

- **List:** show label, created at, last used at, transports/hint (if available, non-sensitive), credential type "Passkey". Never show credential public key raw bytes.
- **Rename:** inline/modal edit; max length; audited.
- **Remove:** confirmation dialog. If removing last passkey, warn: "You'll still be able to sign in with password + authenticator/recovery code if those methods are enabled." Block removal if it would leave admin with no allowed sign-in method under current policy.
- **Lost passkey:** admin uses fallback sign-in, then removes lost passkey.

### 5.4 Owner/Superadmin recovery (lost passkey / lost MFA device)

- Owner can reset admin MFA (existing capability) and in same controlled flow **revoke registered passkeys** for the target admin when appropriate.
- Action requires step-up auth, reason, audit event, and (recommended) confirmation text.
- Recovery does not create a passkey for the target admin; target must re-enroll after regaining access.
- If owner is locked out: use existing offline break-glass runbook (DB/CLI/bootstrap procedure documented by ops) — not a silent backdoor.

## 6. Security & UX constraints

### WebAuthn/security requirements

- **Origin/RP ID binding:**
  - `rpId` must be the admin console effective domain (e.g., `admin.example.com`), configured explicitly (`ADMIN_PASSKEY_RP_ID`).
  - Allowed origin(s) must be explicit allowlist (`ADMIN_PASSKEY_ORIGINS`, aligned with admin CORS/origin). No wildcard.
  - Registration/authentication must reject origin/rpId mismatch.
  - Because admin web is a separate surface, passkeys registered for admin origin are not valid for end-user app origin and vice versa.
- **User verification (UV):** require/prefer `required` for passwordless and recommended for all passkey assertions; minimum acceptable policy is `preferred` only for legacy compatibility, but MVP should default to `required` where supported.
- **User presence (UP):** required (WebAuthn default).
- **Attestation:** `attestation=none` for MVP (privacy-preserving, self-hosted friendly). Do not require vendor attestation.
- **Authenticator selection:** `residentKey=preferred` (MVP) / `required` for passwordless-only mode; `userVerification=preferred|required` per policy.
- **Challenge handling:** cryptographically random challenge, one-time use, short TTL (e.g., 5 minutes), bound to admin user/session/purpose (`register` vs `authenticate`) and request context; delete/mark used on completion.
- **Credential storage (server):** store only credential ID, public key, sign count, transports (optional), aaguid (optional), label, created_at, last_used_at, revoked_at/active flag, admin_user_id. **Never store private key** (it never leaves authenticator).
- **Sign count:** store/update when provided; if counter decreases unexpectedly, flag/audit and apply configurable risk response (MVP: audit + allow with warning signal, not hard lockout unless configured).
- **Clone detection / anomaly:** log/audit suspicious counter behavior; do not expose internals to client.
- **No secrets leaked:** responses never include raw challenge secrets beyond the standard WebAuthn options needed for the active ceremony; never return stored public key material in normal list APIs (or return only non-sensitive metadata). Audit logs must not include assertion/attestation payloads, OTPs, recovery codes, tokens.
- **Rate limiting / abuse:** apply strict rate limits to passkey options/verify endpoints (separate admin-auth bucket), lockout/throttle repeated failures, and generic errors to avoid account enumeration.
- **Session safety:** passkey sign-in creates normal admin session with existing TTL/rotation/revocation rules; revoke sessions on sensitive recovery actions per existing policy.
- **CSRF/transport:** same-origin, HTTPS only in production, JSON content type, strict CORS allowlist for admin origin.

### UX constraints

- Clear copy: "Passkey signs you in to Cotton Admin. It does not decrypt notes and cannot recover E2E keys."
- Show browser/device support state gracefully.
- Provide fallback path on every passkey screen ("Use authenticator code" / "Use recovery code" / "Back to password sign-in" as applicable).
- Require confirmation before removing a passkey; prevent lockout by policy-aware checks.
- Accessibility: keyboard/focus-managed dialogs, visible labels/errors, no color-only status, screen-reader announcements for success/failure.
- Localization-ready copy (EN-first, structure for existing app locales).

## 7. Data model / API surface (product-level)

### Data model (additive)

- `admin_passkey_credentials` (or equivalent): `id`, `admin_user_id`, `credential_id` (unique), `public_key`, `sign_count`, `transports_json`, `aaguid` (nullable), `label`, `created_at`, `last_used_at`, `revoked_at`/`is_active`, `uv_required`/metadata as needed.
- `admin_webauthn_challenges`: `id`, `admin_user_id` (nullable for discoverable auth start), `session_id`/pending_login_id, `purpose` (`registration`|`authentication`), `challenge_hash` or challenge value with strict TTL, `expires_at`, `used_at`, `request_ip_hash` (optional).
- Reuse existing `admin_users`, `admin_sessions`, `admin_mfa_recovery_codes`, `admin_audit_log`.

No changes to end-user tables, encryptboxes, or key bundles.

### API surface (proposed, under `/admin/v1`)

- `POST /admin/v1/auth/passkey/register/options` (authed) -> registration options.
- `POST /admin/v1/auth/passkey/register/verify` (authed) -> verify/store credential.
- `GET /admin/v1/auth/passkeys` (authed) -> list own passkeys (metadata only).
- `PATCH /admin/v1/auth/passkeys/:id` (authed) -> rename.
- `DELETE /admin/v1/auth/passkeys/:id` (authed) -> remove (policy-checked).
- `POST /admin/v1/auth/passkey/login/options` (unauth/pending login) -> authentication options.
- `POST /admin/v1/auth/passkey/login/verify` (unauth/pending login) -> verify assertion, issue admin session.
- `POST /admin/v1/admin-users/:id/passkeys/revoke` (owner, step-up) -> break-glass revoke all for target admin.

Exact shapes to be finalized in engineering design; all responses allowlisted and no-secret.

## 8. Rollout / migration

### Migration for existing TOTP admins

1. **Phase 0 (dark launch):** ship backend schema + feature flag off (`ADMIN_PASSKEY_ENABLED=false`).
2. **Phase 1 (opt-in):** enable passkey enrollment for admins after normal sign-in. Existing password+TOTP unchanged.
3. **Phase 2 (preferred):** prompt admins in Settings to add passkey ("Recommended"). Allow passkey sign-in as alternative to TOTP.
4. **Phase 3 (policy hardening):** for new deployments or after adoption threshold, set policy to require passkey for Owner/Superadmin; keep TOTP/recovery as controlled fallback.
5. **Phase 4 (optional):** enable passwordless passkey sign-in for deployments that meet recovery/readiness checks.

### Compatibility / safeguards

- No forced cutover for existing admins in v1.
- Do not remove TOTP/recovery during passkey rollout.
- Owner break-glass runbook must be tested before requiring passkeys.
- If passkey verification fails due to server misconfig (RP ID/origin), keep password+TOTP path available and show actionable ops error.

## 9. Metrics & acceptance criteria

### Success metrics (privacy-safe)

- % active admins with >=1 passkey enrolled.
- % admin sign-ins by method (`password_totp`, `password_passkey`, `passwordless_passkey`, `recovery_code`) — aggregate counts only.
- Passkey sign-in success/failure rate (by coarse reason category: `challenge_expired`, `verification_failed`, `not_allowed`, `unsupported`).
- Admin lockout/support incidents related to MFA/passkey (downward trend).
- Time to sign in (qualitative/ops feedback; optional telemetry later).

### Audit events (minimum)

- `admin.passkey.register.options` (optional) / `admin.passkey.register.success|failure`
- `admin.passkey.login.success|failure`
- `admin.passkey.rename`
- `admin.passkey.remove`
- `admin.passkey.revoke_all` (owner action)
- `admin.passkey.policy.changed` (if policy configurable via UI later)

Audit metadata: actor admin id, target admin id, credential label/id fingerprint (non-secret truncated hash), action, result, reason category, request_id, timestamp. No raw credential/public key/assertion payloads.

### Acceptance criteria

- [ ] Admin can enroll a passkey from an authenticated admin session; browser ceremony succeeds on supported platforms.
- [ ] Enrolled passkey can be used to sign in per configured policy; successful sign-in creates normal admin session and audit record.
- [ ] Admin can register multiple passkeys, rename them, and remove them.
- [ ] Removing/losing a passkey does not lock out admin when fallback methods remain enabled.
- [ ] Password + TOTP and recovery-code fallback continue to work during migration.
- [ ] Owner can revoke target admin passkeys in a controlled, audited break-glass flow.
- [ ] WebAuthn verification enforces RP ID, origin allowlist, challenge TTL/one-time use, user presence, and configured user verification.
- [ ] Attestation policy is `none` (MVP); no vendor attestation required.
- [ ] No API response/log/audit/metric contains private keys, raw WebAuthn secrets, passwords, OTPs, recovery codes, session tokens, or any note/key material.
- [ ] Passkey data is admin-auth only; no end-user data tables/key-bundle/encryptbox flows are affected.
- [ ] Rate limits apply to passkey registration/auth endpoints; failures are generic to clients and detailed only in safe server logs/audit categories.
- [ ] Feature flag/config can disable passkey endpoints/UI without affecting existing TOTP login.

## 10. End-user auth implications (later, out of scope for MVP)

- **Possible future value:** passkey sign-in for end-user Cotton accounts could improve UX and phishing resistance.
- **Must remain separate:** end-user passkeys would use end-user origin/rpId, end-user auth tables/sessions, and end-user product UX; never shared with admin credentials.
- **E2E boundary remains:** passkey sign-in does not replace the user's E2E key hierarchy. If password-derived wrapping is used today, end-user passkey adoption requires an explicit key-unlock/key-wrapping design (e.g., device-local unlock, PRF extension evaluation, or retained password for key unwrap) — a separate security/product decision.
- **Do not block admin MVP on this:** admin passkey delivers operator security value now with no E2E key-recovery implications.

## 11. Risks & mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| Admin lockout (lost all passkeys) | Operator cannot access console | Keep password+TOTP/recovery fallback; owner break-glass reset; encourage >=2 passkeys. |
| RP ID/origin misconfiguration | Passkey registration/login fails in prod | Explicit env config, startup validation warnings, runbook checklist, keep TOTP fallback. |
| Browser/platform incompatibility | Some admins cannot use passkeys | Feature detection, graceful fallback, support matrix in docs. |
| Confused mental model (passkey vs E2E key) | Dangerous product expectations | Explicit copy in UI/docs: "sign-in only, cannot decrypt notes/recover keys". |
| Credential theft/loss of device | Unauthorized access risk / lockout | UV required, session revocation, remove-lost-passkey flow, audit alerts. |
| Enumeration via login options | Account existence leakage | Generic responses, uniform timing where practical, rate limits, username-scoped flows. |
| Audit/log leakage | Secret exposure | Allowlisted audit metadata; redaction tests; no raw ceremonies/tokens/codes. |

## 12. Open questions for eng/design

### Engineering

1. **Ceremony binding:** store challenges in DB table vs signed short-lived server token? (Need one-time use + TTL; DB is consistent with existing SQLite style.)
2. **Login flow shape:** two-step (password then passkey/TOTP) vs separate passwordless endpoint. Recommendation: support both; start with password-then-passkey to minimize UX change.
3. **Discoverable/passwordless scope for MVP:** include now behind flag, or v1.1? (Recommend v1.1 unless low effort.)
4. **UV policy:** enforce `required` globally or `preferred` with compatibility fallback? (Recommend `required` for admin console.)
5. **Sign-count anomaly behavior:** audit-only vs block. (Recommend audit+metric; no hard block initially.)
6. **Credential public key format/storage:** store COSE key bytes/base64url; confirm library choice in Dart ecosystem.
7. **Existing session step-up:** treat recent passkey verification as satisfying "recent MFA" for sensitive actions.
8. **Admin-user reset semantics:** should `reset-mfa` also revoke passkeys, or add separate `reset-authenticators` action? (Recommend explicit combined/clear naming.)
9. **RP ID for local/dev:** document `localhost` behavior and HTTPS requirements (secure context).

### Design

1. **Settings IA:** where Passkeys live (Security section) and how they coexist with TOTP/recovery codes.
2. **Sign-in UX:** when to present "Sign in with passkey" vs password-first form; mobile/small-screen behavior.
3. **Rename/remove dialogs:** confirmation copy, last-passkey warning, and recovery guidance.
4. **Enrollment success:** how to prompt users to add a second passkey.
5. **Error copy:** unsupported browser, canceled ceremony, timeout, security-key not recognized.

### Product / policy

1. **Rollout default:** enable passkeys opt-in for all self-hosted deployments, or owner-controlled?
2. **Owner requirement:** should Owner role be required to enroll passkey after grace period?
3. **Recovery policy:** are recovery codes still allowed when passkey is required, or owner-reset only?
4. **Passwordless enablement:** allow per deployment now or defer until adoption evidence.
5. **Support playbook:** what proof/process is required before owner resets another admin's authenticators?

## 13. Assumptions

- **A1:** MVP targets self-hosted/small-team admin operators using modern browsers over HTTPS.
- **A2:** Admin console remains a separate origin/surface from the end-user app; RP ID/origin are configured accordingly.
- **A3:** Existing password+TOTP+recovery code implementation remains the baseline fallback during passkey rollout.
- **A4:** No external IdP/SSO is required for MVP.
- **A5:** Passkey support is additive and does not require schema changes to end-user E2E data models.
- **A6:** Operators can manage break-glass recovery via existing owner controls/runbook; no server-side E2E key recovery is introduced.
