# Admin Console Passkey / WebAuthn Backend (Cotton)

**Status:** Proposed (design only, no implementation)  
**Scope:** `apps/backend` (Dart `shelf` + `shelf_router`, SQLite/WAL) admin console only  
**Date:** 2026-12-26

This spec designs WebAuthn/passkey support for the Cotton admin console. It fits the existing admin model (`admin_users`, `admin_sessions`, `admin_audit_log`, Argon2id password, TOTP, recovery codes, lockout, RBAC, metadata-only audit) and respects Cotton security non-negotiables.

## 0. Security non-negotiables

- Passkeys are **admin authentication credentials only**. They MUST NOT be used for end-user note encryption, key recovery, AMK/DEK wrapping, or any ciphertext access.
- No plaintext notes, PINs, secret keys, AMK/DEK, raw TOTP secrets, raw recovery codes, raw WebAuthn private keys, or raw session tokens in logs, audit metadata, API responses, or DB plaintext fields beyond what WebAuthn requires (public keys are not secrets but still handled carefully).
- Responses/logs/audit metadata are metadata-only. Never return or log: `clientDataJSON`, full attestation objects, raw credential public key bytes except internal storage, assertion signatures, or challenge secrets beyond opaque IDs.
- Deny by default; explicit RBAC permission checks; rate limit auth/MFA/passkey endpoints; audit every mutation and meaningful auth decision.
- Admin passkey auth remains separate from end-user auth (`/admin/v1/*`, `admin_*` tables, `requireAdmin` middleware).

## 1. Recommended approach

### Recommendation: WebAuthn passkey as a **second factor / strong MFA method** first (Phase 1), with optional passwordless later (Phase 2)

**Phase 1 (recommended now): passkey as MFA alternative to TOTP during admin login, plus authenticated passkey management.**

Login flow:
1. `POST /admin/v1/auth/login` verifies username + Argon2id password (existing behavior).
2. If the account has passkeys (or policy requires phishing-resistant MFA), server does **not** issue an admin session yet. It returns a pending MFA challenge response with available methods (`passkey`, `totp`, `recovery_code`) and a short-lived `login_challenge` token.
3. Client completes one MFA method:
   - existing TOTP/recovery path (adapted to pending login challenge), or
   - `POST /admin/v1/auth/passkey/auth/options` + `POST /admin/v1/auth/passkey/auth/verify` bound to that pending login challenge.
4. On successful passkey/TOTP/recovery verification, server issues the normal admin bearer session (same TTL/policy as today), updates last login, writes audit, clears MFA failure counters as appropriate.

**Why this over passwordless-first:**
- **Fits current control model.** The codebase already has password verification, TOTP enrollment/confirm/disable, recovery codes, lockout, and `adminMfaRequired` policy. Passkeys as an MFA method extends this with minimal semantic churn.
- **Lower account-takeover risk.** Password + passkey requires both knowledge/credential compromise and possession/user verification of the passkey. Passwordless-only would make passkey device compromise/loss policy the sole gate; acceptable later but needs stronger recovery controls.
- **Recovery is clearer.** Existing TOTP recovery codes and owner MFA reset remain valid fallback paths. Passwordless would require careful recovery redesign to avoid lockout/self-service bypass.
- **Phishing resistance where it matters.** WebAuthn origin/rpId binding gives strong phishing resistance even as MFA, which is the main security gain for an admin console.
- **Rollout safety.** Can enroll passkeys for admins while keeping TOTP/recovery functional. No flag day.
- **Supports step-up later.** The same assertion verification primitive can protect sensitive actions (admin-user reset, disable MFA, recovery-code regeneration, passkey deletion) without redesign.

**Why not TOTP-only:** TOTP is phishable and shared-secret based; passkeys provide origin-bound, public-key authentication and better UX on supported devices.

**Phase 2 (optional, policy-gated): passwordless passkey login**
- Enable only for admins who have at least one passkey and have completed policy checks.
- Use discoverable credentials (`residentKey` preferred, `userVerification=required`).
- Still require recovery code / owner reset / break-glass path; do not make passkey the only recoverable factor for the sole owner unless explicitly accepted.
- Add `ADMIN_PASSKEY_PASSWORDLESS_ENABLED` (default false). Keep password+MFA as default.

**Decision summary**

| Mode | Recommendation | Use |
|---|---|---|
| Password + passkey (WebAuthn MFA) | **Recommended MVP** | Default admin login after password; phishing-resistant MFA. |
| Password + TOTP/recovery | Keep | Existing fallback/recovery; may be policy-controlled. |
| Passkey passwordless | Phase 2, opt-in | Convenience for enrolled admins; not default. |
| Passkey-only, no recovery | Reject | Unsafe lockout / recovery risk. |

## 2. Data model

### 2.1 `admin_webauthn_credentials`

Stores one registered passkey/public-key credential per row. Public key material is credential verification data, not a user secret; still avoid exposing it.

```sql
CREATE TABLE IF NOT EXISTS admin_webauthn_credentials (
  id TEXT PRIMARY KEY,                      -- internal opaque id (random hex/uuid)
  admin_user_id TEXT NOT NULL,
  credential_id BLOB NOT NULL,              -- raw credential ID bytes (canonical)
  credential_id_b64url TEXT NOT NULL,       -- base64url(no pad) for lookup/API display
  credential_type TEXT NOT NULL DEFAULT 'public-key',
  public_key_cose BLOB NOT NULL,            -- COSE_Key bytes as received/normalized
  public_key_alg INTEGER NOT NULL,          -- COSE alg (e.g. -7 ES256, -257 RS256, -8 EdDSA)
  sign_count INTEGER NOT NULL DEFAULT 0,    -- last accepted authenticator signCount
  transports_json TEXT,                     -- JSON array of transport hints, e.g. ["internal","hybrid"]
  aaguid TEXT,                              -- optional 16-byte AAGUID hex/uuid string; metadata only
  name TEXT NOT NULL,                       -- admin-assigned label, sanitized/length-limited
  created_at TEXT NOT NULL,                 -- UTC ISO8601
  last_used_at TEXT,
  revoked_at TEXT,                          -- soft revoke (preferred for auditability)
  revoked_reason TEXT,                      -- short reason code/text, sanitized
  backup_eligible INTEGER,                  -- nullable bool from authenticator flags if known
  backed_up INTEGER,                        -- nullable bool from authenticator flags if known
  uv_required INTEGER NOT NULL DEFAULT 1,    -- policy snapshot
  FOREIGN KEY(admin_user_id) REFERENCES admin_users(id) ON DELETE CASCADE
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_admin_webauthn_cred_id
  ON admin_webauthn_credentials(credential_id_b64url);
CREATE INDEX IF NOT EXISTS idx_admin_webauthn_admin_user
  ON admin_webauthn_credentials(admin_user_id, revoked_at, created_at DESC);
```

Field notes:
- `credential_id`: store both raw bytes and canonical base64url. Lookup uses canonical base64url to avoid encoding ambiguity.
- `public_key_cose`: keep original COSE key bytes for verification; do not store private keys.
- `sign_count`: store last accepted value. For multi-device passkeys, signCount may be 0/unsupported; do not hard-fail on zero.
- `transports`: optional hints from registration response; JSON array of known strings only.
- `aaguid`: metadata only; do not use as trust decision without attestation trust roots.
- `name`: max 64 chars, printable trimmed text; no secrets.
- `revoked_at`: soft-revoke keeps audit/history and prevents credential ID reuse confusion. Hard delete may be an owner-only cleanup job later.

### 2.2 `admin_webauthn_challenges`

Stores short-lived WebAuthn ceremony challenges. Challenges must be single-use and bound to purpose/admin/session.

```sql
CREATE TABLE IF NOT EXISTS admin_webauthn_challenges (
  id TEXT PRIMARY KEY,                      -- opaque challenge id returned to client
  admin_user_id TEXT,                       -- nullable for discoverable/passwordless pre-identification (Phase 2)
  session_id TEXT,                          -- admin session id for authenticated registration ceremonies
  login_challenge_id TEXT,                  -- pending-login binding for MFA login (Phase 1)
  purpose TEXT NOT NULL,                    -- 'registration' | 'authentication' | 'passwordless_authentication'
  challenge_hash TEXT NOT NULL,             -- SHA-256 hash of random challenge bytes (never store raw if avoidable)
  challenge_b64url TEXT,                    -- OPTIONAL: store only if implementation needs exact replay; prefer hash-only
  rp_id TEXT NOT NULL,
  origin TEXT NOT NULL,                     -- expected origin bound to challenge
  user_verification TEXT NOT NULL,          -- 'required'|'preferred'|'discouraged' (use required)
  created_at TEXT NOT NULL,
  expires_at TEXT NOT NULL,
  used_at TEXT,
  request_id TEXT,                          -- request correlation metadata
  ip_hash TEXT                              -- optional hashed/truncated metadata per policy
);
CREATE INDEX IF NOT EXISTS idx_admin_webauthn_challenges_expires
  ON admin_webauthn_challenges(expires_at);
CREATE INDEX IF NOT EXISTS idx_admin_webauthn_challenges_user
  ON admin_webauthn_challenges(admin_user_id, purpose, expires_at);
```

Notes:
- Prefer storing only `challenge_hash` (random 32+ bytes generated server-side) and returning the raw challenge once in options response. Verify by hashing client-returned challenge. This minimizes stored secret material.
- If a chosen WebAuthn library requires server-side challenge object persistence, store raw challenge encrypted-at-rest with the same `ADMIN_MFA_ENCRYPTION_KEY` pattern (versioned) and document it. Default design: hash-only.
- `single-use`: consume atomically (`UPDATE ... SET used_at=? WHERE id=? AND used_at IS NULL AND expires_at > ?`).

### 2.3 `admin_pending_login_challenges` (Phase 1 login integration)

Needed because current login issues session immediately. For MFA/passkey step, password must be verified first without creating session.

```sql
CREATE TABLE IF NOT EXISTS admin_pending_login_challenges (
  id TEXT PRIMARY KEY,                      -- opaque random id (returned as login_challenge_token)
  token_hash TEXT NOT NULL UNIQUE,          -- SHA-256 hash of token returned to client
  admin_user_id TEXT NOT NULL,
  created_at TEXT NOT NULL,
  expires_at TEXT NOT NULL,
  used_at TEXT,
  password_verified_at TEXT NOT NULL,
  mfa_method TEXT,                          -- set on successful completion
  request_id TEXT,
  ip_hash TEXT,
  FOREIGN KEY(admin_user_id) REFERENCES admin_users(id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS idx_admin_pending_login_user
  ON admin_pending_login_challenges(admin_user_id, expires_at);
```

Notes:
- Return only opaque `login_challenge_token` once; store hash only.
- TTL short (2-5 minutes).
- Bind passkey assertion challenge to this pending login.
- Revoke/expire on use, timeout, password change, admin disable, or MFA reset.

### 2.4 Optional config/state fields (no schema required initially)

- Reuse `admin_users` MFA lockout/failure counters for passkey verification failures? Recommended: **separate passkey counters** only if operationally needed; otherwise reuse existing admin MFA failure/lockout counters to avoid parallel brute-force channels.
- Add `admin_users.passkey_enrolled_at` only if quick checks are needed; otherwise derive from active credentials.

## 3. Endpoints

All under `/admin/v1`, JSON, `Cache-Control: no-store`, existing request-id/security headers/body limits.

### 3.1 Registration (authenticated)

#### `POST /admin/v1/auth/passkey/register/options`
- **Auth:** `requireAdmin` (authenticated admin session).
- **RBAC:** self only (no extra permission beyond authenticated admin). Optional future: owner managing others.
- **Rate limit:** `admin_mfa` bucket (add path classification for `/admin/v1/auth/passkey/*` to MFA limiter) or dedicated `admin_passkey` bucket.
- **Body:** `{ "name"?: string }` (optional friendly label hint; actual stored name set/confirmed at verify).
- **Behavior:**
  1. Load current admin; reject disabled.
  2. Require step-up/recent MFA if policy demands (recommended for adding authenticators): accept recent TOTP/passkey step-up token or require confirm code path; MVP can require current session + TOTP confirmation in verify step per product policy.
  3. Generate challenge (32 random bytes), store hashed challenge row (`purpose=registration`, admin_user_id, session_id, expires_at=now+5m).
  4. Return WebAuthn PublicKeyCredentialCreationOptions JSON.
- **Response 200:**
```json
{
  "ok": true,
  "challengeId": "...",
  "options": {
    "rp": {"id": "admin.example.com", "name": "Cotton Admin"},
    "user": {"id": "<base64url admin user handle>", "name": "admin_username", "displayName": "admin_username"},
    "challenge": "<base64url>",
    "pubKeyCredParams": [{"type":"public-key","alg":-7},{"type":"public-key","alg":-257}],
    "timeout": 300000,
    "attestation": "none",
    "excludeCredentials": [{"type":"public-key","id":"<base64url>","transports":["internal"]}],
    "authenticatorSelection": {
      "residentKey": "preferred",
      "userVerification": "required"
    }
  }
}
```
- **Audit:** `admin.passkey.register_options` outcome success/failure (no challenge).

#### `POST /admin/v1/auth/passkey/register/verify`
- **Auth:** `requireAdmin`.
- **RBAC:** self.
- **Rate limit:** `admin_mfa`.
- **Body:**
```json
{
  "challengeId": "...",
  "name": "MacBook Touch ID",
  "credential": {
    "id": "<base64url>",
    "rawId": "<base64url>",
    "type": "public-key",
    "response": {
      "clientDataJSON": "<base64url>",
      "attestationObject": "<base64url>",
      "transports": ["internal"]
    },
    "clientExtensionResults": {}
  }
}
```
- **Behavior:**
  1. Validate input sizes/types (name 1..64; base64url fields bounded; no unknown giant payloads).
  2. Load active challenge by `challengeId+admin_user_id+session_id+purpose=registration`; reject missing/expired/used.
  3. Verify attestation (section 4). Require `attestation=none` (no attestation trust chain).
  4. Ensure credential ID not already registered (any admin). If exists for same admin and revoked, either reject and require explicit restore flow or create new row; prefer reject.
  5. Persist credential row, mark challenge used atomically.
  6. Optionally revoke other admin sessions except current (configurable; default keep current, consistent with MFA confirm behavior) or no session revocation for additive factor; recommend **do not revoke sessions** on registration, only on revoke/reset/disable.
  7. Audit success.
- **Response 200:** `{ "ok": true, "credential": { "id": "...", "name": "...", "createdAt": "...", "transports": ["internal"] } }` (no public key).
- **Audit:** `admin.passkey.register` metadata `{ "credentialIdHash": "<sha256 prefix>", "transports": [...], "aaguidPresent": true/false, "uv": true }`.

### 3.2 Authentication (login MFA / passwordless)

#### `POST /admin/v1/auth/passkey/auth/options`
- **Auth:** unauthenticated for login ceremony, but must be bound to a pending password-verified login challenge in Phase 1.
- **Rate limit:** `admin_auth` or `admin_mfa` (classify as MFA-sensitive).
- **Body (Phase 1 MFA):** `{ "loginChallengeToken": "..." }`
- **Body (Phase 2 passwordless, optional):** `{ "username": "..." }` or empty for discoverable; if username accepted, return uniform response to avoid enumeration.
- **Behavior:**
  1. Validate pending login challenge (exists, not expired/used, password verified, admin active/not disabled).
  2. Load active (not revoked) passkey credentials for admin.
  3. Create `admin_webauthn_challenges` row (`purpose=authentication`, bound to admin_user_id and login_challenge_id).
  4. Return `PublicKeyCredentialRequestOptions` with `allowCredentials` for that admin (MFA mode). For passwordless mode, omit allowCredentials only when discoverable credentials are supported/policy-enabled.
- **Response 200:**
```json
{
  "ok": true,
  "challengeId": "...",
  "options": {
    "challenge": "<base64url>",
    "timeout": 300000,
    "rpId": "admin.example.com",
    "allowCredentials": [{"type":"public-key","id":"<base64url>","transports":["internal"]}],
    "userVerification": "required"
  }
}
```
- **Audit:** `admin.passkey.auth_options` success/failure/unknown_challenge (no user enumeration details to client).

#### `POST /admin/v1/auth/passkey/auth/verify`
- **Auth:** unauthenticated; bound to pending login challenge.
- **Rate limit:** `admin_mfa`.
- **Body:**
```json
{
  "loginChallengeToken": "...",
  "challengeId": "...",
  "credential": {
    "id": "<base64url>",
    "rawId": "<base64url>",
    "type": "public-key",
    "response": {
      "clientDataJSON": "<base64url>",
      "authenticatorData": "<base64url>",
      "signature": "<base64url>",
      "userHandle": "<base64url|null>"
    },
    "clientExtensionResults": {}
  }
}
```
- **Behavior:**
  1. Validate pending login challenge and WebAuthn challenge (both active, matching admin/purpose).
  2. Lookup credential by `credential_id_b64url`; ensure belongs to admin and not revoked.
  3. Verify assertion (section 4): origin/rpId hash/type/challenge/userVerification/signature/signCount.
  4. On success: mark both challenges used atomically; clear MFA failures; create admin session (same as existing login success); update `last_used_at`; update sign count; audit; return session payload.
  5. On failure: increment MFA failure/lockout counter (same as TOTP failure path); audit failure with method `passkey`; return generic invalid credentials/MFA error.
- **Response 200 (success):** same shape as `/admin/v1/auth/login` success (`ok`, `admin`, `accessToken`, `tokenType`, `expiresInSeconds`, `mfa_required`/`mfa_method` metadata).
- **Audit:** `admin.login.success` with metadata `{ "mfa": true, "method": "passkey" }`; failures as `admin.login.failure`.

### 3.3 Credential management (authenticated)

#### `GET /admin/v1/auth/passkey/credentials`
- **Auth:** `requireAdmin`.
- **RBAC:** self.
- **Response:** list of metadata only: `id`, `name`, `createdAt`, `lastUsedAt`, `revokedAt`, `transports`, `aaguid` (optional), `backupEligible`, `backedUp`, `credentialIdPreview` (last 6 chars of base64url, not full ID if desired) or full base64url id (non-secret but can be treated as identifier; prefer internal id for API operations).
```json
{ "items": [ { "id": "cred_internal_id", "name": "MacBook Touch ID", "createdAt": "...", "lastUsedAt": null, "revokedAt": null, "transports": ["internal"] } ] }
```

#### `DELETE /admin/v1/auth/passkey/credentials/<id>`
- **Auth:** `requireAdmin`.
- **RBAC:** self. Owner managing other admins via `/admin/v1/admin-users/<id>/passkeys/<credId>` is Phase 2.
- **Rate limit:** `admin_mfa` / sensitive action.
- **Body:** `{ "reason": "...", "code": "<totp_or_recovery_code_or_step_up_token>" }`
- **Behavior:**
  1. Require reason (same rule as existing reason-required mutations).
  2. Require step-up verification (TOTP/recovery code, or recent passkey step-up) before deletion. Do not allow deletion with only bearer session if policy requires MFA.
  3. Soft-revoke credential (`revoked_at`, `revoked_reason`).
  4. If this was last MFA factor and `ADMIN_MFA_REQUIRED=true`, reject unless another factor remains (TOTP enabled or another active passkey) or require owner reset flow. Define policy clearly.
  5. Revoke other admin sessions except current by default; optional `revoke_all_sessions`.
  6. Audit.
- **Response:** `{ "ok": true }`
- **Audit:** `admin.passkey.revoke` with target credential internal id.

#### `POST /admin/v1/admin-users/<id>/reset-passkeys` (owner recovery)
- **Auth:** `requireAdmin`.
- **RBAC:** `AdminPermissions.adminUsersManage` (owner).
- **Rate limit:** `admin_mfa` / admin sensitive.
- **Body:** `{ "reason": "..." }`
- **Behavior:** revoke all active passkeys for target admin, revoke admin sessions, audit. Mirrors `reset-mfa` semantics.
- **Audit:** `admin.passkey.reset` target admin id.

### 3.4 Endpoint/rate-limit note

The current rate limiter classifies `admin/v1/auth/mfa` as `admin_mfa` and `admin/v1/auth/*` as `admin_auth`. The requested `/admin/v1/auth/passkey/*` paths fall under `admin_auth` today. Implementation should either:
- add `path.startsWith('admin/v1/auth/passkey')` to the `admin_mfa` bucket (preferred; these are MFA-sensitive), or
- mount passkey verify/options under `/admin/v1/auth/mfa/passkey/*` and keep management under `/admin/v1/auth/passkey/*` with explicit limiter rules.
Document the chosen path in code and tests. Do not leave passkey verification on the looser auth bucket.

## 4. Crypto / protocol details

### 4.1 WebAuthn configuration

| Setting | Recommendation | Notes |
|---|---|---|
| `rpId` | `ADMIN_WEBAUTHN_RP_ID` (required in prod when enabled) | Must be effective domain of admin origin (e.g. `admin.example.com`). No scheme/port. Stable; changing breaks existing credentials. |
| `rpName` | `ADMIN_WEBAUTHN_RP_NAME` default `Cotton Admin` | Display only. |
| Allowed origins | `ADMIN_WEBAUTHN_ORIGINS` CSV allowlist, required in prod | Exact origin match (`https://admin.example.com`). No wildcard. Must align with admin CORS/origin policy. |
| Challenge TTL | `ADMIN_WEBAUTHN_CHALLENGE_TTL_SECONDS` default 300, min 60 max 600 | Short-lived; single-use. |
| Pending login TTL | 300s default | Same/stricter than challenge TTL. |
| `userVerification` | `required` | Admin console is high-sensitivity. |
| Attestation | `none` | No attestation CA trust chain in MVP; do not store attestation statements beyond minimal metadata. |
| Resident/discoverable | `preferred` for registration; `required` only for passwordless phase | MFA mode uses allowCredentials. |
| Algorithms | ES256 (`-7`) required; RS256 (`-257`) optional | Prefer ES256 only for minimal surface. |

### 4.2 Registration verification (attestation=none)

For `POST /register/verify`:
1. Parse `clientDataJSON` (JSON) and validate:
   - `type == "webauthn.create"`
   - `challenge` equals expected challenge bytes for challengeId (base64url compare in canonical form)
   - `origin` is in configured allowlist
   - `crossOrigin` is false (unless explicitly supporting cross-origin iframes; default reject)
2. Parse `attestationObject` (CBOR map) and extract `authData`, `fmt`.
3. Require `fmt == "none"` (or reject unsupported formats).
4. Parse `authenticatorData`:
   - `rpIdHash` == SHA-256(rpId)
   - flags: `UP` (user present) required; `UV` required when policy requires user verification
   - `AT` flag required for registration; parse attested credential data
   - `credentialId` length sane (<= 1023 bytes)
   - `credentialPublicKey` is valid COSE key
5. Ensure credential alg is allowed.
6. Reject if credential ID already exists.
7. Store credential public key, sign count, metadata. No attestation trust verification.

### 4.3 Authentication verification (assertion)

For `POST /auth/verify`:
1. Load challenge + pending login + credential row; all must match and be active.
2. Parse `clientDataJSON`:
   - `type == "webauthn.get"`
   - `challenge` matches
   - `origin` allowlisted
   - `crossOrigin` false
3. Parse `authenticatorData`:
   - `rpIdHash` == SHA-256(rpId)
   - `UP` required
   - `UV` required
   - `AT` must not be required
4. Build signature base: `authenticatorData || SHA-256(clientDataJSON)`.
5. Verify signature using stored COSE public key and credential alg.
6. **Sign counter handling:**
   - If both stored and new `signCount` are non-zero: require `new > stored`; otherwise treat as possible cloned authenticator. Recommended action: reject authentication, revoke credential or mark suspicious, revoke admin sessions for that admin, require re-enrollment/reset; audit as high-severity.
   - If either is zero: accept (common for synced passkeys/multi-device credentials) and update stored count to new value.
   - Make behavior configurable (`ADMIN_WEBAUTHN_STRICT_SIGN_COUNT=false` default) with secure logging/audit.
7. Update `last_used_at`, `sign_count`, optionally `backed_up` flags if provided by client extensions/metadata (only if trustworthy; treat as informational).
8. Consume challenge and pending login atomically.

### 4.4 Origin / RP binding

- Bind both RP ID hash (in authenticatorData) and exact origin (in clientDataJSON).
- Origin allowlist is explicit config; never derive from request `Host` alone.
- For local dev only, allow `http://localhost:<port>` origins via explicit config; production requires HTTPS origins.
- `rpId` must match admin domain suffix rules per WebAuthn spec; validate config at startup.

### 4.5 Challenge generation/storage

- Generate 32 bytes from CSPRNG (`Random.secure()`).
- Encode as base64url (no padding) for transport.
- Store SHA-256 hash (or encrypted value) server-side; compare in constant-time.
- Single-use: atomic consume before side effects that should not repeat.
- Expire aggressively (5 min). Garbage-collect expired rows opportunistically.

### 4.6 User handle

- `user.id` in creation options should be a stable, opaque, non-PII per-admin identifier (e.g. random 16-byte handle stored on admin user record, or HMAC of admin id with server secret). Do not use username/email raw bytes.
- Phase 1 (non-passwordless) can use a derived stable handle; Phase 2 discoverable credentials require stable handle.

## 5. Dart implementation notes

### 5.1 Library / implementation choice

**Constraint:** current backend deps are `shelf`, `shelf_router`, `sqlite3`, `crypto`, `cryptography`, `hashlib`; no CBOR/WebAuthn package.

**Recommended path (safest practical): add a small, audited CBOR decoder and implement a narrow RP verifier in-repo.**

1. **CBOR:** add `cbor` (or similarly small, well-maintained package) for parsing `attestationObject` and COSE public keys. Pin version; review API surface.
2. **Crypto:** use existing `package:cryptography` for signature verification (ES256 P-256 / Ed25519 if supported/needed) and SHA-256. Use `package:crypto` only where appropriate.
3. **WebAuthn logic:** implement a constrained verifier in `lib/src/admin/webauthn/` (or similar) covering only:
   - registration `none` attestation
   - assertion verification
   - ES256 (`-7`) first; optionally RS256 (`-257`) only if needed
   - strict parsing/length limits
4. **Do not implement full attestation trust chains** (packed/android-key/tpm/apple/etc.) in MVP.

**Why not manual CBOR/COSE parsing from scratch:** CBOR has canonicalization/major-type edge cases and COSE key parsing is error-prone; handwritten parsers are a common source of auth bugs. A small vetted CBOR package is lower risk than custom binary parsing.

**Why not a large/unreviewed WebAuthn framework:** Dart server-side WebAuthn ecosystem is smaller than Node/Go; avoid pulling heavy frameworks with unclear maintenance. If a mature Dart RP package is adopted, it must be audited for dependency size, maintenance, algorithm support, and constant-time/signature validation correctness.

**Decision rule:**
- If a maintained, small Dart WebAuthn RP package exists and passes review: use it for ceremony verification primitives only.
- Otherwise: `cbor` package + in-house narrow verifier + extensive test vectors.

### 5.2 Suggested code structure

- `lib/src/admin/webauthn/webauthn_models.dart` - parsed request/response DTOs, size limits.
- `lib/src/admin/webauthn/webauthn_config.dart` - rpId/origins/TTL/policy from env.
- `lib/src/admin/webauthn/webauthn_verifier.dart` - registration/assertion verification.
- `lib/src/admin/webauthn/cose.dart` - COSE key parsing/signature verification adapters.
- `lib/src/admin/passkey_service.dart` - challenge lifecycle, DB orchestration, audit hooks.
- `lib/src/routes/admin_routes.dart` - endpoint wiring only (keep handlers thin).
- `lib/src/db.dart` / `lib/src/admin/*` - schema + queries.

### 5.3 Verification implementation details

- Use constant-time comparison for challenge hashes/signature-related comparisons where applicable.
- Enforce maximum input sizes before decode (clientDataJSON, attestationObject, authenticatorData, credentialId).
- Canonicalize base64url decoding (reject invalid padding/characters).
- Reject unknown credential `type` values except `public-key`.
- Reject unexpected CBOR types/extra nested structures.
- For ES256, verify DER/JOSE signature format as required by WebAuthn (`authenticatorData` signature is ASN.1 DER for ECDSA in WebAuthn). Normalize carefully.
- Store/compare rpId hash as raw bytes.
- Keep all parsing/verification errors generic to clients (`invalid_credential` / `invalid_challenge`), detailed only in server logs/audit-safe codes.

### 5.4 DB/migration notes

- Add tables via additive `CREATE TABLE IF NOT EXISTS` in `AppDb.open`, same pattern.
- Update `isReady()` required table list when adding new tables.
- Add DB methods with explicit allowlisted columns; no `SELECT *` exposure to handlers.
- Use transactions for: challenge consume + credential insert, challenge consume + signCount update + session create, credential revoke + session revoke.

## 6. Recovery / fallback interaction

### 6.1 Interaction with existing TOTP/recovery codes

- Passkeys are an additional MFA method, not a replacement for recovery codes.
- Keep TOTP and recovery codes functional in Phase 1.
- Login policy matrix (recommended):

| Account state | Allowed MFA methods at login |
|---|---|
| Password ok, no MFA enrolled, `ADMIN_MFA_REQUIRED=false` | Issue session (current behavior) |
| Password ok, no MFA enrolled, `ADMIN_MFA_REQUIRED=true` | Deny with `mfa_setup_required` (current behavior) |
| Password ok, TOTP enabled | TOTP or recovery code (current); plus passkey if enrolled |
| Password ok, passkey enrolled but TOTP not enabled | Passkey or recovery code (if recovery codes issued) |
| Password ok, TOTP and passkey enrolled | Passkey or TOTP or recovery code |
| MFA locked (`mfa_locked_until`) | Reject MFA verification attempts (current 429); allow owner reset path out-of-band |

- Recovery codes remain one-time, hashed at rest, shown once.
- When passkey is enrolled, offer to generate recovery codes if none remain (do not auto-show codes except explicit regeneration flow).

### 6.2 Owner reset / break-glass

- Existing owner action `POST /admin/v1/admin-users/<id>/reset-mfa` should be extended (or paired with `reset-passkeys`) to also revoke passkeys and pending challenges when appropriate. Recommended:
  - `reset-mfa`: clears TOTP secret/pending/lockout/recovery codes and revokes sessions (current).
  - `reset-passkeys`: revokes passkeys and pending passkey challenges and revokes sessions.
  - Optional `reset-authenticators`: does both (owner-only, reason required, audited).
- This preserves the current break-glass pattern.
- At least one owner account must retain a documented recovery path before disabling TOTP/recovery.

### 6.3 Lost passkey / device

- Admin can remove a lost passkey from another enrolled session (requires step-up).
- If no other MFA method remains and MFA required: require owner reset or recovery code flow.
- Revoking a passkey should not delete audit history.

### 6.4 Session/MFA change semantics

- Registration of a new passkey: keep current session; audit.
- Passkey revocation/reset: revoke other sessions by default; support `revoke_all_sessions` like TOTP flows.
- Password change (future endpoint): revoke sessions and pending login/passkey challenges.
- Admin disable: revoke sessions and reject pending challenges.

## 7. Tests, rollout, migration

### 7.1 Tests

**Unit tests (verifier):**
- Valid ES256 registration (`none`) and assertion using known WebAuthn test vectors.
- Reject wrong rpId hash, wrong origin, wrong challenge, wrong type (`webauthn.create/get` mismatch), missing UP/UV, expired/used challenge, cross-origin=true.
- Reject credential ID not owned by admin / revoked credential.
- Reject replayed challenge and replayed pending login token.
- Sign-count regression behavior (non-zero regression rejects when strict; zero accepted).
- Base64url/CBOR parsing bounds (oversized payloads, malformed CBOR, invalid COSE key).

**DB tests:**
- Schema migration creates tables/indexes.
- Challenge consume is atomic/single-use.
- Credential uniqueness by credential_id_b64url.
- Revoke/list filters (`revoked_at`).
- Pending login challenge expiry/use.

**Route/integration tests:**
- Password login returns pending MFA when passkey/TOTP enrolled.
- Passkey options/verify success issues admin session.
- Passkey verify failure increments lockout counter and audits failure.
- TOTP and recovery code still work after passkey enrollment.
- RBAC: only owner can reset another admin's passkeys; normal admin cannot.
- Audit records written for register options/verify success/failure, auth success/failure, revoke/reset.
- No secret leakage: responses contain no public key bytes, signatures, clientDataJSON, raw challenges after creation response, tokens/hashes.
- Rate limit classification applies to passkey endpoints.

**Security regression tests:**
- Origin allowlist enforcement (reject lookalike origins).
- Credential from different admin cannot authenticate another admin.
- Disabled admin cannot register/authenticate.
- Pending login token cannot be reused after session issuance.

### 7.2 Rollout

1. **Design/docs** (this spec).
2. **Schema + config** behind `ADMIN_PASSKEYS_ENABLED=false` (default off).
3. **DB/service/verifier** with unit tests and WebAuthn vectors.
4. **Authenticated registration + management endpoints** (no login-path change yet).
5. **Login integration**: password step returns pending MFA with passkey option when enabled/enrolled.
6. **Admin UI**: register/list/delete passkeys; login passkey button.
7. **Policy controls**: optional `ADMIN_PASSKEY_REQUIRED_FOR_OWNER`, passwordless flag (later).
8. **Metrics/alerts**: `admin_passkey_register_success/failure`, `admin_passkey_auth_success/failure`, sign-count anomaly counter.

Feature flags / config:
- `ADMIN_PASSKEYS_ENABLED=false`
- `ADMIN_WEBAUTHN_RP_ID`
- `ADMIN_WEBAUTHN_RP_NAME=Cotton Admin`
- `ADMIN_WEBAUTHN_ORIGINS=https://admin.example.com`
- `ADMIN_WEBAUTHN_CHALLENGE_TTL_SECONDS=300`
- `ADMIN_WEBAUTHN_STRICT_SIGN_COUNT=false` (default; audit anomalies)
- `ADMIN_PASSKEY_PASSWORDLESS_ENABLED=false` (Phase 2)

### 7.3 Migration

- Additive DB tables only; no destructive changes.
- No backfill required.
- Existing admins continue using password + TOTP/recovery codes unchanged.
- Rollback: disable `ADMIN_PASSKEYS_ENABLED`; keep tables. Existing TOTP/recovery remains.
- If rpId/origins are misconfigured, registration/login must fail closed with clear server startup validation/log.

## 8. Risks / open questions

- **Dart WebAuthn ecosystem maturity:** server-side RP libraries are limited. *Mitigation:* narrow in-house verifier + small CBOR dep + test vectors; avoid full attestation.
- **CBOR/COSE correctness risk:** parsing bugs can become auth bypasses. *Mitigation:* strict type/length checks, known vectors, fuzz/property tests, minimal algorithm set (ES256 first).
- **Sign-count semantics for synced passkeys:** many passkeys report zero signCount. *Mitigation:* do not block on zero; alert/audit on non-zero regression.
- **User handle privacy/stability:** needed for Phase 2 discoverable credentials. *Mitigation:* opaque random per-admin handle.
- **Login-flow change complexity:** current login is one-shot. *Mitigation:* introduce pending login challenge model; keep old TOTP flow compatible behind same pending challenge.
- **Rate-limit bucket mismatch:** requested path falls under `admin_auth` today. *Mitigation:* classify `/admin/v1/auth/passkey` as MFA-sensitive.
- **Recovery lockout:** admins may remove last factor. *Mitigation:* enforce "at least one MFA/recovery path" when MFA required; owner reset path.
- **Origin/rpId misconfiguration:** breaks auth or causes unsafe binds if poorly handled. *Mitigation:* startup validation, explicit allowlist, no Host-header fallback.
- **Attestation "none":** no hardware provenance guarantee. Acceptable for MVP; passkey still phishing-resistant.
- **Multi-instance deployment:** DB-backed challenges/rate limits work in single SQLite process; Redis rate-limit store already exists. No in-memory challenge store.
- **Audit metadata leakage:** WebAuthn payloads can be large/sensitive. *Mitigation:* strict allowlist/sanitization; store only IDs/hashes/counts/method/outcome.
- **Owner-only break-glass:** if sole owner loses all factors, DB-level recovery procedure is needed. *Mitigation:* documented runbook; keep recovery codes offline.

**Open questions for product/security:**
1. Should passkeys satisfy `ADMIN_MFA_REQUIRED` by themselves, or require TOTP enrollment too during transition?
2. Should passkey deletion require TOTP/recovery code, or can a recent passkey assertion step up?
3. Do we need passwordless login in MVP for any admin persona, or MFA-only?
4. Should owners be allowed to register passkeys for other admins, or self-only?
5. Is ES256-only acceptable for the target admin devices/browsers?
6. Do we need audit-log visibility in UI for passkey events (recommended yes, metadata only)?
