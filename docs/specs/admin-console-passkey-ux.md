# Admin Console – Passkey (WebAuthn) UX Spec

- **Status:** Draft
- **Owner:** UI/UX
- **Date:** 2026-12-26
- **Scope:** UX/UI for WebAuthn passkeys in the Cotton admin console (no implementation in this doc)
- **Related:** `docs/specs/admin-console-ux.md`, `docs/specs/admin-console-backend.md`, `docs/specs/admin-console.md`, `apps/admin_web/index.html`, `apps/admin_web/app.js`

## 1. Context and non-negotiable constraints

Cotton admin is a metadata-only operations console. Passkeys improve admin account security; they do **not** change Cotton's E2E model.

- **No content access.** Admins never see note plaintext, PINs, raw keys, AMK/DEK material, or ciphertext. Passkey UX must not imply content recovery or decryption.
- **Separate admin auth.** Passkeys belong to admin accounts (`/admin/v1/*`), never end-user accounts.
- **MFA is required by policy.** Existing MVP uses password + TOTP/recovery code. Passkeys become the preferred strong/phishing-resistant factor; TOTP/recovery codes remain fallback.
- **Safe, auditable actions.** Enroll, rename, remove, sign-in success/failure, and policy-impacting changes are audit-visible (metadata only; no credential secrets).
- **No secrets displayed.** Unlike TOTP enrollment, WebAuthn has no shared secret or recovery secret to show. The UI must never display raw credential IDs, attestation objects, challenge/response blobs, or private key material.
- **Desktop-first web.** Primary target is desktop browsers; flows must remain usable on tablet/mobile where supported.

**Assumption (label):** backend will add WebAuthn registration/authentication endpoints and store only public-key credential metadata (credential ID hash/identifier as needed for lookup, public key, sign count, transports/aaguid metadata if used, user-chosen name, created/last-used timestamps). Final storage shape is a backend decision; UX assumes no secret is user-displayable.

## 2. IA placement

### 2.1 Primary location: My security

Passkeys live in **My security** (`#view-settings`, existing nav label "My security") as a new card/section below the existing TOTP card.

Rationale: "My security" already owns MFA enrollment/confirm/disable/recovery codes for the signed-in admin. Passkeys are the same mental model: "how I prove it's me."

**My security structure (proposed):**
1. **Security status summary** (top of page): role, MFA enabled, passkeys enrolled count, policy note "Metadata-only console. No note content or keys."
2. **Passkeys** card (new, primary going forward):
   - List of registered passkeys.
   - "Add passkey" action.
   - Per-passkey actions: rename, remove.
3. **Authenticator app (TOTP)** card (existing): keep current enroll/confirm/disable/regenerate recovery codes.
4. **Sessions / sign-out** (existing global sign-out remains in top bar; optional later "active admin sessions" list fits here).

### 2.2 Login flow placement

Passkey appears on **Sign in** (`#view-login`) as an optional, progressive-enhancement path.

**Login layout (proposed):**
- Existing fields remain: API base URL, Username, Password, OTP/recovery code (for TOTP fallback).
- Add a secondary/primary alternative action: **"Sign in with passkey"**.
- Add small helper text: "Use a passkey for phishing-resistant sign-in, or use password + authenticator/recovery code."
- Keep "Admin access only. All actions are audited. This console cannot read encrypted notes." (add last clause if space allows; already aligned with trust principle).

Do not hide password/TOTP fallback behind obscure navigation; passkey is preferred but fallback must be reachable in <= 1 click.

### 2.3 Navigation / discoverability

- No new top-level nav item. Keep under **My security**.
- Overview health card may show "Passkey: registered / not registered" as a metadata signal (optional, low noise) next to existing "Admin MFA".
- When policy requires strong auth and admin has no passkey/TOTP configured, existing MFA-required banner behavior (`mfa_required` -> My security) remains; banner copy should mention passkey or authenticator.

## 3. User flows

### 3.1 Enroll / register passkey

**Entry points:** My security > Passkeys > "Add passkey".

**Preconditions:** admin is authenticated; browser supports WebAuthn (`window.PublicKeyCredential`); admin session is valid.

**Flow:**
1. Admin clicks **"Add passkey"**.
2. UI shows a small inline form/dialog: **Passkey name** (required, max 64 chars, e.g. "MacBook Touch ID", "YubiKey office"). Default suggestion: empty; placeholder gives examples. Name is for operator recognition only.
3. Admin clicks **"Continue"** (default focus after name field).
4. UI calls backend to create registration options (challenge). Loading state: button busy, "Waiting for browser security prompt…".
5. Browser/OS prompts for platform authenticator (Touch ID/Windows Hello/Android screen lock) or security key. UI shows non-blocking hint: "Complete the security prompt from your device or browser. No passkey secret is shown or stored by Cotton."
6. On success, UI sends attestation result to backend for verification + storage.
7. Success state: "Passkey added." List refreshes showing name, type hint (if available), added date, last used = "Just now"/never as appropriate. Audit event recorded.
8. On failure/cancel: show specific recoverable message (see section 4); keep form values where safe (name preserved).

**Policy/step-up (recommended):**
- If session is older than a step-up window or action is sensitive by policy, require step-up before registration options are issued (password + existing MFA/passkey). MVP can start with normal authenticated session + explicit confirmation; label as assumption if step-up not implemented.
- Enrollment must not weaken existing MFA policy.

### 3.2 Sign in with passkey

**Entry point:** Sign in page.

**Recommended sign-in modes (policy-aware):**

| Mode | When available | Satisfies | Notes |
|---|---|---|---|
| **Passkey sign-in** (preferred) | Admin has enrolled passkey; browser supports WebAuthn; policy allows passkey auth | Strong phishing-resistant admin auth | One user gesture + OS/browser verification. Use discoverable credential when possible; otherwise username-first. |
| **Password + TOTP / recovery code** (fallback) | Always when account/password active; required when passkey unavailable or not enrolled | Existing MFA policy | Current flow remains intact. |
| **Password + passkey as second factor** (future-compatible) | Optional policy mode | Password + strong second factor | Not required for MVP; design keeps room for it. |

**Flow A – username-first passkey sign-in (recommended MVP, compatible with non-discoverable credentials):**
1. Admin enters **Username** (and API base URL as today).
2. Admin clicks **"Sign in with passkey"**.
3. UI requests authentication options for that username (generic response; no account enumeration). Loading: "Waiting for security prompt…".
4. Browser shows passkey chooser/verification.
5. Backend verifies assertion, checks admin status/lock/policy, creates admin session.
6. Success: same as current login success (store token, load `/admin/v1/me`, route to Overview). Banner/toast not needed; normal navigation.
7. Failure: generic safe error (see copy).

**Flow B – discoverable/passkey autofill (progressive enhancement):**
- If supported, allow conditional UI / passkey autofill on username field. This is an enhancement; the explicit "Sign in with passkey" button remains.

**Combination with password/TOTP policy:**
- **Default recommended policy:** passkey sign-in is accepted as a strong factor for admins who enrolled it. Password+TOTP remains valid fallback.
- **If org policy requires password + MFA:** passkey may be used as the MFA step after password (Flow C) OR as passwordless only when explicitly allowed. Do not silently bypass policy.
- **Recovery code:** remains a break-glass fallback for TOTP/MFA loss; it does not replace passkey and is not shown during normal passkey use.
- **Disabled/locked admin:** passkey sign-in fails with the same generic/locked messaging class as password login (no bypass).
- **No passkey enrolled:** passkey button can remain visible but returns clear "No passkey available" guidance after attempt, or UI can de-emphasize with helper text; avoid account enumeration.

### 3.3 Manage passkeys

**List view (My security > Passkeys):**
- Table/list rows: **Name**, **Type** (Platform / Security key / Passkey, when known), **Added**, **Last used**, **Status** (Active). 
- Show only metadata. No credential ID, no public key, no attestation.
- Empty state: "No passkeys yet. Add a passkey for faster, phishing-resistant sign-in." Action: "Add passkey".

**Rename:**
- Action: "Rename" (inline edit or small dialog).
- Fields: Name (required).
- Save/Cancel. Default focus on name.
- Success: "Passkey name updated." Audit logged.

**Remove:**
- Action: "Remove" (danger text/button, separated from rename).
- Opens confirmation dialog (see section 4/5).
- Requires explicit confirmation; if it is the last strong factor and policy requires MFA, backend rejects and UI explains.
- Success: "Passkey removed." List refreshes. Audit logged.

### 3.4 Fallback when passkey unavailable

Fallbacks must be obvious and non-shaming.

| Situation | UX behavior |
|---|---|
| Browser doesn't support WebAuthn | Hide/disable "Sign in with passkey" and "Add passkey" primary actions; show inline note: "Passkeys aren't supported in this browser. Use password + authenticator code, or try a modern browser." TOTP flows remain fully available. |
| No passkey enrolled | Sign-in: show "Use password + authenticator code" as normal; passkey action can show "No passkey enrolled for this account. Sign in with password and add one in My security." (generic where needed to avoid enumeration on login surface). |
| User cancels browser prompt | Non-destructive message: "Passkey sign-in canceled. Try again or use password + authenticator code." |
| Passkey prompt times out / no matching credential | "Couldn't use this passkey. Try again, choose a different passkey, or use password + authenticator code." |
| Security key not inserted / platform authenticator unavailable | Same as above; do not guess device-specific cause beyond safe generic copy. |
| User lost passkey device | Sign in with password + TOTP/recovery code; then remove lost passkey in My security. If all factors lost, owner/support recovery follows existing admin recovery runbook (out of scope; no self-service key recovery). |
| Backend/WebAuthn error | "Couldn't complete passkey action. Try again." with retry; keep password/TOTP path available. |
| Policy disallows passkey sign-in | Do not offer passkey sign-in; show TOTP/password path. In My security, explain "Passkeys are managed by policy" only if true. |

## 4. Screen states and copy

### 4.1 Sign in

**Default (supported):**
- Title: "Admin sign in"
- Body: "Separate admin account. Use a passkey or password with authenticator code. All actions are audited. This console cannot read encrypted notes."
- Primary: "Sign in" (password path, existing)
- Secondary: "Sign in with passkey"
- Fields: API base URL, Username, Password, OTP / recovery code (if MFA enabled)

**Passkey loading:**
- Button label: "Waiting for passkey…" + spinner/disabled state.
- Disable duplicate submits; keep Cancel/try-another path by allowing user to dismiss browser prompt.

**Unsupported browser:**
- Inline notice (info/neutral): "Passkeys aren't supported in this browser. Use password + authenticator code."
- "Sign in with passkey" disabled or hidden (prefer disabled with explanation when space allows).

**Errors (safe/generic):**
- Invalid credentials/assertion: "Sign-in failed. Check your details and try again." (Do not reveal whether username exists or passkey matched.)
- Canceled: "Passkey sign-in canceled."
- Not allowed/timed out: "Passkey sign-in didn't complete. Try again or use password + authenticator code."
- Account disabled/locked: "This admin account can't sign in. Contact an owner." (same class as existing; no bypass.)
- MFA/policy required: "Strong authentication is required. Use your passkey or password + authenticator code."
- Rate limited: "Too many attempts. Try again in a few minutes."

### 4.2 My security – Passkeys card

**Header:** "Passkeys"
**Subtext:** "Passkeys are phishing-resistant sign-in methods for this admin account. No note content or keys are accessible."

**List states:**
- Loading: skeleton rows (name/type/added/last used/actions).
- Empty: "No passkeys yet." + "Add a passkey for faster, phishing-resistant sign-in."
- Error: "Couldn't load passkeys." + Retry.
- Populated: rows with actions Rename / Remove.

**Add passkey dialog/form:**
- Title: "Add a passkey"
- Body: "Name this passkey so you recognize it later. You'll confirm with your device or security key."
- Field label: "Passkey name"
- Placeholder: "e.g., MacBook Touch ID"
- Helper: "Use a name like device or key location. No secret is shown."
- Buttons: "Cancel" (default) / "Continue"
- Browser prompt hint: "Complete the security prompt from your browser or device."
- Success: "Passkey added."
- Cancel: "Passkey setup canceled."
- Unsupported: "This browser doesn't support passkeys."
- Already registered: "This passkey is already registered."
- Verification failed: "Couldn't verify this passkey. Try again."

**Remove dialog (destructive):**
- Title: "Remove passkey?"
- Body: "Remove **{name}** from this admin account. You won't be able to use it to sign in."
- Impact bullets:
  - "This passkey will no longer work for admin sign-in."
  - "Other passkeys and password + authenticator/recovery code may still work, depending on policy."
  - "This action is recorded in the audit log."
  - "No notes or keys are affected. This console has no content access."
- Confirmation control: checkbox "I understand this passkey will be removed." For last-passkey / last-strong-factor cases, require typed passkey name (recommended) or explicit server-enforced block.
- Buttons: "Cancel" (default focus) / "Remove passkey" (danger, disabled until confirmed)
- Error (last factor): "Can't remove this passkey because strong authentication would no longer be available. Add another passkey or enable authenticator app first."

**Rename dialog:**
- Title: "Rename passkey"
- Field: "Passkey name"
- Buttons: "Cancel" / "Save"
- Success: "Passkey name updated."

### 4.3 Authenticator (TOTP) coexistence copy

Update TOTP card subtext to: "Use an authenticator app or recovery codes as a fallback strong factor. Passkeys are preferred when available."

No change to TOTP secret/recovery-code one-time reveal behavior.

### 4.4 "No content access" unchanged

The following trust cues remain visible and unchanged in meaning:
- Sidebar pill: "No content access (E2E)"
- Sidebar foot: "Metadata-only operations. No note plaintext, no keys."
- Login body includes "cannot read encrypted notes".
- Users/detail notice remains: "No note content, no ciphertext, no keys, no PIN, no tokens are shown."
- Passkey dialogs include "No notes or keys are affected" / "No note content or keys are accessible" where relevant.

## 5. Accessibility and safe defaults

### 5.1 Accessibility

- **Keyboard:** all passkey actions reachable by Tab/Shift+Tab; Enter/Space activates buttons; Esc closes dialogs and returns focus to trigger.
- **Focus management:** opening add/remove/rename dialog moves focus to title or first field; closing returns focus to the originating "Add passkey"/row action.
- **Labels:** visible labels for passkey name and all form fields; no placeholder-only labels.
- **Errors:** inline, text-based, associated with the action/field (`aria-describedby` equivalent). Do not rely on color only.
- **Status announcements:** loading/success/error messages exposed via polite live region (e.g., "Waiting for security prompt…", "Passkey added").
- **Target size:** buttons/row actions >= 24x24 CSS px (prefer 44px on touch).
- **Contrast:** WCAG 2.2 AA minimum for text and controls.
- **Motion:** no decorative animation; respect `prefers-reduced-motion`.
- **Plain language:** "passkey", "security key", "device prompt" explained briefly; avoid WebAuthn jargon in primary UI.

### 5.2 Safe defaults

- **Default to Cancel** on destructive dialogs.
- **No accidental removal:** remove requires explicit confirmation; last-factor removal blocked by policy/backend.
- **No secret display:** never show credential IDs, raw public keys, attestation/authentication payloads, challenges, or tokens.
- **No account enumeration:** login/passkey failures use generic messages.
- **Audit-visible actions:** log (metadata only) at minimum:
  - `admin.passkey.register.options` (optional) / `admin.passkey.register.success|failure`
  - `admin.passkey.rename`
  - `admin.passkey.remove`
  - `admin.login.success` with method `passkey` (and existing failure categories)
  - `admin.passkey.auth.failure` (reason code only: canceled/timeout/not_allowed/invalid/locked/policy)
- **Rate limiting:** passkey registration/auth endpoints rate-limited like admin auth.
- **Step-up for sensitive changes:** removing a passkey or changing security settings should require recent strong auth when step-up is available.
- **Session safety:** optional "Revoke other sessions after passkey change" checkbox for remove/add only if product decides; default unchecked. Do not silently revoke current session.
- **Policy guardrails:** cannot disable/remove last strong factor when MFA required.
- **Local data handling:** UI stores no passkey secret; only displays backend-returned metadata (name, dates, type label).

## 6. Handoff notes

### 6.1 Frontend (`apps/admin_web`)

**`index.html`:**
- Add a **Passkeys** card in `#view-settings` above the existing TOTP card (preferred) or below with clear heading.
- Add container elements: `#passkeys-list` (table/list), `#passkey-add`, `#passkey-support-note`, `#passkey-msg`.
- Add "Sign in with passkey" button in `#view-login` (`#login-passkey-btn`) near existing sign-in button.
- Add a small status/compatibility note area (`#login-passkey-note`).
- Keep existing OTP field for fallback; consider relabeling helper to "Authenticator or recovery code (if using password sign-in)".

**`app.js`:**
- Add WebAuthn capability check: `const passkeySupported = !!window.PublicKeyCredential;` (and optionally `PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable()` for hint only).
- Add API helpers for passkey endpoints (JSON fetches with bearer token for manage flows; no token for login options/verify).
- Add render function `renderPasskeys(items)` with empty/loading/error states.
- Add flows:
  - `passkeyEnroll(name)`: POST options -> `navigator.credentials.create({ publicKey })` -> POST verify. Convert ArrayBuffer/base64url as needed.
  - `passkeyLogin(username)`: POST options -> `navigator.credentials.get({ publicKey })` -> POST verify -> store token/me same as `login()`.
  - `passkeyRename(id, name)` / `passkeyRemove(id, confirmation)`.
- Reuse existing patterns: `setBusy`/disabled buttons, `showSecret` is **not** used for passkeys, `handleAuthError`, banner, generic error rendering.
- Preserve username on passkey error; clear password/OTP only on successful login (same as today).
- Do not log credential objects to console.

**`styles.css`:**
- Reuse existing `.card`, `.table`, `.row.actions`, `.btn`, `.btn.danger`, `.muted`, `.notice`, `.secret` styles. 
- Add minimal styles for passkey type badge/list and inline add form if needed; keep visual language consistent.

**UX implementation notes:**
- Use base64url encoding helpers for WebAuthn binary fields.
- Handle `NotAllowedError` (cancel/timeout) distinctly from verification failures.
- Keep all user-facing copy metadata-safe and E2E-trust-consistent.

### 6.2 Backend endpoints (proposed)

All endpoints admin-auth scoped as noted; JSON only; `Cache-Control: no-store`; rate-limited; audit-logged; no secret material in responses.

**Manage (authenticated admin, `/admin/v1/auth/passkeys/*`):**
- `GET /admin/v1/auth/passkeys` – list current admin passkeys. Returns metadata only: `id`, `name`, `created_at`, `last_used_at`, `transports`/`type` label (optional), `backup_eligible`/`backup_state` (optional, non-secret). Never return raw credential ID/public key.
- `POST /admin/v1/auth/passkeys/register/options` – body `{ "name": "..." }`. Returns WebAuthn creation options + opaque challenge id. Requires auth; may require step-up.
- `POST /admin/v1/auth/passkeys/register/verify` – body `{ "name": "...", "challenge_id": "...", "credential": { ...publicKeyCredential JSON... } }`. Verifies attestation, stores credential metadata/public key, returns created passkey metadata.
- `PATCH /admin/v1/auth/passkeys/:id` – body `{ "name": "..." }`. Rename.
- `POST /admin/v1/auth/passkeys/:id/delete` (or `DELETE`) – body `{ "reason"?: "...", "confirmation": "..." }`. Enforces policy (cannot remove last strong factor when MFA required). Returns `{ ok: true }`.

**Sign-in (unauthenticated, rate-limited, no enumeration):**
- `POST /admin/v1/auth/passkey/options` – body `{ "username": "..." }`. Returns assertion options (or generic challenge even when user unknown, to reduce enumeration). 
- `POST /admin/v1/auth/passkey/verify` – body `{ "username"?: "...", "challenge_id": "...", "credential": { ...assertion JSON... } }`. Verifies assertion, checks admin active/not locked/policy, creates admin session, returns same shape as existing login success (`token`, `expires_at`, `admin`, `mfa_required`/policy fields as applicable).

**Data/audit requirements:**
- Store: admin user id, credential public key, credential ID (stored safely; not exposed), sign count, transports, aaguid/type (optional), name, created/last used timestamps, revoked/deleted marker.
- Audit metadata allowlist: passkey id (internal), name (or hash/label per policy), action, method=`passkey`, reason code, result. No credential blobs/challenges/responses.
- Enforce origin/rpId validation server-side; challenges single-use and short-lived.
- Update sign count / clone-detection policy per backend security decision.

### 6.3 Rollout / acceptance checklist (UX)

- Passkey section appears in My security; login shows passkey option when supported.
- Add/rename/remove flows have loading, success, cancel, unsupported, and error states.
- Login passkey flow works alongside existing password+TOTP fallback.
- No UI exposes secrets or credential internals.
- Remove passkey requires confirmation and respects last-strong-factor policy.
- "No content access (E2E)" / "metadata-only" trust cues remain unchanged.
- All new actions are designed for audit visibility.
- Keyboard/focus/labels/live-region behavior is specified for implementation.