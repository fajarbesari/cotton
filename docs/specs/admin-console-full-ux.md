# Admin Console Full UX Spec (Cotton)

- **Status:** Draft
- **Owner:** UI/UX
- **Date:** 2026-12-26
- **Scope:** Full admin console UX/UI (beyond MVP). No implementation in this doc.
- **Surface:** Separate web admin app (`apps/admin_web`), desktop-first, responsive. No end-user vault routes/state.
- **Related:** `docs/specs/admin-console.md`, `docs/specs/admin-console-ux.md`, `docs/specs/admin-console-backend.md`, `docs/specs/admin-console-passkey-ux.md`, `docs/DECISIONS.md`, `apps/admin_web/*`

## 0. Non-negotiables (carry into every screen)

1. **Metadata-only.** Admin console manages accounts, sessions, sync health, and operations. It never exposes note plaintext, ciphertext payloads, PINs, raw keys, AMK/DEK material, password-derived key material, or auth token values.
2. **"No content access (E2E)" is always visible.** Global shell shows a persistent trust indicator on every authenticated and unauthenticated screen.
3. **No secrets displayed.** The only exception is one-time enrollment/recovery secrets explicitly generated for the signed-in admin (TOTP setup secret/QR payload and recovery codes). These are shown once, with copy/download caution and explicit confirmation; never logged, never re-shown.
4. **Separate admin auth.** Admin identities/sessions are distinct from end-user Cotton accounts.
5. **Every privileged action is auditable.** Mutations and sensitive reads produce audit events with actor, action, target, reason (when required), request/result, timestamp.
6. **Server-side enforcement.** UI hides/disables unauthorized actions, but backend RBAC is authoritative (handle 401/403/404/409/429 safely).
7. **Local-first boundary is explicit.** Admin actions affect server access/sync state only. Admin cannot delete or decrypt notes already on a user's device.

**Global trust copy (shell, persistent):**
- Badge: `No content access (E2E)`
- Subtext: `Metadata-only operations. No note plaintext, no keys.`
- Login footer: `Admin access only. All actions are audited. This console cannot read encrypted notes.`

---

## 1. Full IA / navigation and role-based views

### 1.1 IA map (full)

```text
Admin Console
├─ Sign in
│  ├─ Password + TOTP/recovery code
│  ├─ Passkey sign-in (preferred when available)
│  └─ Session expired / locked / MFA required states
├─ Overview (Dashboard)
│  ├─ Service health / readiness
│  ├─ Key metrics (users, sessions, sync, errors, rate limits)
│  └─ Needs attention / recent audit
├─ Users (end-user accounts)
│  ├─ User list (search + filters)
│  └─ User detail
│     ├─ Account overview (metadata)
│     ├─ Sessions / devices
│     ├─ Activity timeline (metadata only)
│     └─ Admin actions (disable/enable/revoke/reset-sync marker*)
├─ Audit log
│  ├─ Event list (filters)
│  ├─ Event detail drawer
│  └─ Export (metadata, redacted)*
├─ Admin users
│  ├─ Admin list
│  ├─ Admin detail / role / status
│  ├─ Create/invite admin*
│  ├─ Disable/enable admin*
│  ├─ Reset MFA / recovery*
│  └─ Force password reset marker*
├─ Sessions & devices
│  ├─ My admin sessions
│  ├─ Admin sessions (global, owner/ops)*
│  └─ End-user sessions (via user detail; global lookup optional later)
├─ System / Config
│  ├─ Runtime/config status (read-only, safe subset)
│  ├─ Feature/operational flags* (safe only)
│  └─ Maintenance controls* (high-risk, audited)
└─ My security
   ├─ My profile / role
   ├─ Passkeys (preferred)
   ├─ Authenticator app (TOTP) + recovery codes (one-time reveal)
   ├─ Password change*
   ├─ My active sessions / sign out others
   └─ Security policy status (read-only)
```

`*` = beyond current MVP backend; see delivery mapping.

### 1.2 Navigation model

- **Persistent left sidebar (desktop >= 1200px):** product mark + "Cotton Admin", nav groups, environment pill, current admin identity/role, sign out.
- **Collapsed rail (768-1199px):** icons + tooltip labels; same items.
- **Mobile (< 768px):** top bar + menu drawer; read/support-lite by default (lookup, view detail, view audit, own security). Hide complex bulk/config actions.
- **Top bar:** page title, breadcrumb, global safe search (user/admin/audit ID where supported), environment indicator (`Production`/`Staging`/`Local`), connection/API base indicator (non-secret), "No content access (E2E)" badge.
- **URL/deep links:** `/login`, `/overview`, `/users`, `/users/:id`, `/audit`, `/admins`, `/admins/:id`, `/sessions`, `/system`, `/security`. Preserve safe filters in query params (no secrets/tokens).

### 1.3 Navigation groups and items

| Group | Item | Purpose | MVP now |
|---|---|---|---|
| Operations | Overview | Health + key metrics + attention | Yes (basic) |
| Operations | Users | End-user lookup/support actions | Yes |
| Operations | Audit log | Security/ops audit trail | Yes |
| Administration | Admin users | Operator account/role management | Partial (list + reset MFA) |
| Administration | Sessions & devices | Admin session visibility/revocation | Partial (own via security; global later) |
| Administration | System / Config | Safe runtime/config visibility | Partial (health/read-only) |
| Account | My security | Passkeys/TOTP/password/sessions | Yes (MFA/passkeys) |

### 1.4 Role-based views (RBAC)

Roles align with backend direction: `owner`, `ops`, `support_readonly` (shown as Support), `auditor`. UI uses capability checks from `/admin/v1/me`.

| Area / action | Owner | Ops | Support (read-only role) | Auditor |
|---|---:|---:|---:|---:|
| Sign in + own MFA/passkey | Yes | Yes | Yes | Yes |
| Overview metrics/health | Yes | Yes | Limited (status + safe counts) | Yes (read) |
| User lookup/detail metadata | Yes | Yes | Yes | Yes (read) |
| User disable/enable | Yes | Yes | Policy-gated (default No; can be Yes later) | No |
| Revoke user sessions | Yes | Yes | Yes (policy-gated) | No |
| User sync reset marker* | Yes | Yes | No | No |
| Audit log (all) | Yes | Yes | Own actions / scoped (policy) | Yes |
| Audit export* | Yes | Policy-gated | No | Policy-gated |
| Admin users list | Yes | Read-only optional | No | Read-only optional |
| Admin create/disable/role change* | Yes | No | No | No |
| Admin reset MFA/recovery* | Yes | No | No | No |
| Global admin sessions view/revoke* | Yes | Yes (limited) | No | No |
| System config read | Yes | Yes | No | Yes (read-only) |
| Safe config/flags change* | Yes | Limited | No | No |

**UI rules:**
- Hide actions not granted; show disabled action with reason only when useful ("Requires Owner role").
- If role changes mid-session, next API call may return 403; show permission-denied state without leaking new data.
- Support read-only is not fully read-only in product terms; it may perform low-risk, policy-approved account actions (revoke sessions / disable) when explicitly granted by backend permission.

### 1.5 Permission-denied UX (global)

- Page-level 403: "You don't have access to this page." + required role hint if safe + link to Overview.
- Action-level 403: inline error near action: "You don't have permission to perform this action." Keep page data visible.
- Do not reveal whether a hidden resource exists beyond already-authorized context.

---

## 2. Screen specs

## 2.1 Dashboard / metrics (Overview)

**Goal:** give operators confidence in system health and fast paths to problems; metadata only.

**Layout (desktop):**
- Header: "Overview", "Updated Xs ago", Refresh button.
- Row 1 metric cards (4): Service health, End users, Admin/security, Sync/rate-limit.
- Row 2: "Needs attention" panel + "Recent audit activity" compact table.
- Row 3 (full): "System signals" read-only panel (safe counters/timestamps).

**Metric cards (metadata only):**

| Card | Fields | Source (now/planned) |
|---|---|---|
| Service health | Ready/Degraded, DB ready, uptime/started indicator, request timeout/rate-limit store status | `GET /admin/v1/health` now; extend with signals later |
| End users | Total users, disabled, active sessions (count), users with key bundle present (count/%) | planned aggregate endpoint; MVP can show partial/"Not available" |
| Admin/security | Current role, MFA enrolled, passkey count, recent admin login failures (aggregate) | `/admin/v1/me`, passkey list, audit/metrics later |
| Sync & abuse | sync push/pull counts, conflicts, 4xx/5xx, 429/rate-limit hits | extend `/admin/v1/health`/metrics; later dedicated metrics endpoint |

**Needs attention (actionable):**
- Examples: "Admin MFA not enrolled", "Rate-limit store errors detected", "Sync conflict spike", "Disabled user count increased", "Backup freshness unknown".
- Each item has severity (`info/warn/critical`), short reason, CTA link.
- Empty: "No issues detected."

**Recent activity:** last 8-10 audit events (time, actor, action, target, result). Click row opens Audit detail drawer; "View all" goes to Audit.

**States:**
- Loading: skeleton cards/table rows; keep headers.
- Partial error: card-level "Couldn't load this metric" + Retry; other cards remain.
- Empty/new deployment: show zeros/"No data yet" with explanation.
- Stale data: banner "Showing last successful data from <time>. Refresh failed."
- 403: page-level permission state.

**UX notes:** no charts required for MVP; use clear numbers and timestamps. Never show request bodies, tokens, ciphertext, or key identifiers.

## 2.2 Users (end-user accounts)

**Goal:** find an account quickly and perform safe, audited support actions.

### A. User list

**Layout:** filter bar + table + pagination.

**Filters:**
- Search: exact username or user ID (MVP). Placeholder: "Search username or user ID".
- Status: All / Active / Disabled.
- Has active session: All / Yes / No.
- Key bundle: All / Present / Missing.
- Last sync: Any / Never / Last 24h / 7d / 30d (later if backend supports).
- Sort: Created (newest), Last seen, Username.

**Table columns (metadata only):**
- User (username + copyable ID)
- Status (Active/Disabled/Locked by policy if applicable)
- Created
- Last seen
- Last sync (`received_at`/last push/pull)
- Sessions (active/total)
- Records (active/deleted counts)
- Key bundle (Present/Missing, version)
- Actions (View; overflow: Disable/Enable, Revoke sessions)

**Actions/behavior:**
- Row click opens detail.
- Pagination: 25/50/100, server-side.
- URL preserves filters.
- No bulk actions in MVP.

**States:** loading skeleton; no results; filtered empty + Clear filters; error + Retry; 403.

### B. User detail

**Layout:** breadcrumb `Users / <username>`, header (username, ID copy, status badge), action bar, tabs.

**Header summary (always visible):**
- User ID (copy), username, created at, status.
- Trust notice: "No note content available. Cotton is end-to-end encrypted. This view shows account/sync metadata only."

**Tabs:**
1. **Overview**
2. **Sessions & devices**
3. **Activity timeline** (metadata)
4. **Admin actions**

#### Overview tab
- Account: status, created_at, disabled reason code (if disabled), disabled by/at (if permitted).
- Auth/sessions: active session count, last login/last seen, revoked/expired counts.
- Sync health: last push, last pull, last `received_at` cursor, push/pull/conflict/error counts (windowed), tombstone/record counts.
- Key bundle metadata: present/missing, version, created/updated/rotated timestamps. **No key bytes, no params preview.**
- Data counts: encryptbox active/deleted/total counts only.

#### Sessions & devices tab
- Table columns: Session/device label (or ID), device ID (masked/copyable if safe), created, last seen, expires, status (Active/Revoked/Expired), last IP (masked/hashed display policy-dependent), actions.
- Actions: Revoke session (row), Revoke all sessions (header action).
- No raw access/refresh tokens.

#### Activity timeline tab
- Chronological metadata events for this user: login success/failure aggregate markers, session revoked, sync push/pull/conflict summaries, account disabled/enabled, admin actions targeting user.
- Filters: event type, date range, actor type (system/admin/end-user auth system).
- Event row opens detail drawer (metadata only).
- Empty: "No activity recorded for this period."

#### Admin actions tab
- Primary actions: Disable access, Enable access, Revoke all sessions, Reset sync marker* (ops/owner), Force password reset marker* (policy-gated).
- Each action panel shows: impact, required reason, confirmation, audit note.
- Recent actions targeting this user (small audit subset).

**User actions (MVP now):**

| Action | UI | Effect | Required |
|---|---|---|---|
| Disable access | Danger dialog | Blocks login/refresh/sync; revokes sessions | Reason + confirmation |
| Enable access | Confirm dialog | Allows login again; no session restore | Reason |
| Revoke sessions | Danger dialog | Revokes active end-user sessions/refresh tokens | Reason + confirmation |

**Future actions (labeled):**
- Reset sync marker: records admin marker / forces resync flow as defined by backend; never deletes ciphertext or key bundles.
- Force password reset marker: invalidates sessions and requires password reset flow; copy must state "cannot recover encrypted notes/keys".

**States:** skeleton per tab; not found; partial section error; action pending; action success toast; action failure inline.

## 2.3 Audit log

**Goal:** trustworthy review of privileged/admin and sensitive operational events.

### A. List / filters

**Filters:**
- Date range presets: 24h, 7d, 30d, custom.
- Actor (admin username/ID).
- Actor role.
- Action type/category.
- Target type (user/admin_user/session/system/config).
- Target ID.
- Result (Success/Failure/Denied).
- Request ID (exact).
- Free-text safe search (action/target label) only if backend supports.

**Table columns:**
- Time (local, tooltip UTC)
- Actor
- Role
- Action
- Target
- Result
- Request ID (copyable)
- Details

**Row behavior:** opens right-side detail drawer; preserves filters/scroll.

### B. Event detail drawer

**Fields (allowlisted):**
- Event ID, timestamp (UTC + local), actor admin ID/name, role at time.
- Action, target type/id, result, reason code/text (safe).
- Request ID, source IP (masked/full per policy), user-agent summary (optional).
- Changed fields (before/after) for non-sensitive metadata only.
- Related events/request link (same request ID).

**Never show:** tokens/hashes, passwords, OTP/TOTP secrets, recovery codes, passkey credential secrets/public key blobs/assertion payloads, note plaintext/ciphertext, key material, request bodies.

### C. Export

- Owner/Ops/Auditor by policy; default off for Support.
- Export scope = current filtered metadata view.
- Dialog: date range, format (CSV/JSON), redaction notice, reason.
- Warning: "Export contains metadata only. No secrets or note content."
- Large exports run as background job/download link when implemented; MVP can disable with "Coming soon".

**States:** loading skeleton; empty period; filtered empty; export unavailable; 403; backend unavailable.

## 2.4 Admin user management

**Goal:** manage operator accounts safely with least privilege.

### A. Admin list

**Columns:** Admin (name/username/email as configured), ID, role, status (Active/Disabled/Locked), MFA, passkey count, last login, last seen, actions.

**Filters:** role, status, MFA enrolled, search by username/email/ID.

**Row actions by role:** View, Disable/Enable (owner), Reset MFA (owner), Force password reset marker (owner), Change role* (owner).

### B. Admin detail

- Profile metadata: ID, username/email, display name, role, status, created at, created by, last login.
- Security status: MFA enabled, recovery codes remaining (count only), passkey count, last passkey used.
- Sessions: active admin sessions/devices (owner can view others; admin can always view own in My security).
- Recent admin actions by/against this admin (audit subset).

### C. Actions

| Action | Role | Confirmation | Notes |
|---|---|---|---|
| Create/invite admin* | Owner | Yes | Sends invite/reset flow; no password shown except one-time temp secret if unavoidable by policy (prefer invite link flow). |
| Disable admin | Owner | Danger + reason + typed confirm | Revokes sessions; cannot disable last active owner. |
| Enable admin | Owner | Confirm | Requires re-auth/MFA setup as policy dictates. |
| Change role* | Owner | Danger + step-up | Prevent removing last owner. |
| Reset MFA/recovery* | Owner | Danger + reason + step-up | Revokes admin sessions optionally; forces re-enroll. One-time recovery secrets shown only if generated now. |
| Force password reset marker* | Owner | Danger + reason | Blocks old password use per backend design; no key recovery. |

**Safeguards:** cannot self-disable, cannot self-demote last owner, cannot remove own final strong factor without replacement.

## 2.5 Sessions / devices

This area covers **admin sessions/devices**. End-user sessions are managed in User detail.

### A. My admin sessions (all roles)

Located in My security and optionally summarized in Sessions & devices.

- Table: current session badge, device/browser label, created, last seen, expires, IP (masked/policy), location (optional, coarse), status.
- Actions: Sign out current session, Revoke other sessions, Revoke all sessions.
- "This device" clearly marked.

### B. Global admin sessions (Owner/Ops)

- Filters: admin, role, status, date range, device label.
- Table: admin, session ID (masked/copyable), device, created/last seen/expires, status, source IP (policy), action.
- Actions: Revoke session, Revoke all sessions for admin (owner).
- Use for incident response (compromised admin account).

### C. End-user sessions/devices (inside Users)

- See 2.2B. No global cross-user session table in MVP (avoids noisy/unsafe surface). Later global search by session ID only for Ops/Owner.

**Session metadata rules:** show device label/UA summary, timestamps, status, masked network info per policy. Never show token, refresh token, cookie, or session secret.

## 2.6 Settings / security (MFA policy, passkey/password)

Split into **My security** (self) and **System / Config > Security policy** (admin policy).

### A. My security (self)

Sections:
1. **Profile:** username, role, last sign-in, account status.
2. **Passkeys (preferred):** list/add/rename/remove. Uses existing passkey UX spec rules.
3. **Authenticator app (TOTP):** status, enroll, confirm, disable, regenerate recovery codes, remaining count.
4. **Password:** change password* (current + new + confirm), requires recent re-auth/step-up; show "Changing password does not recover note content."
5. **Sessions:** my sessions list, revoke others/all.
6. **Recovery codes:** one-time reveal only on generation/regeneration. Confirmation checkbox: "I saved these codes."

**One-time secret reveal pattern (TOTP/recovery codes only):**
- Modal/panel with warning icon and text: "This is shown only once."
- Show secret/code block in monospace; allow copy; optional download as `.txt`.
- Require "I have stored this securely" before closing when first generated.
- After close, replace with "Secrets are hidden. Generate new codes if needed."
- Never include in audit log payload.

### B. Security policy (Owner/Ops read, Owner change*)

Read-only in MVP; configurable later.

- Admin MFA required: On (locked).
- Allowed factors: Passkey, TOTP, Recovery code (break-glass).
- Passkey policy: enabled/required-for-new-admins (later).
- Step-up required for: role changes, admin disable, MFA reset, config changes.
- Session TTL/idle timeout (read-only display).
- Password policy (length/complexity/rate-limit) summary.

**Policy change UX (later):** diff preview, reason required, step-up, explicit impact summary, audit event.

## 2.7 System / config

**Goal:** safe operational visibility and narrowly-scoped controls.

### A. Read-only system status (MVP+)

- Environment/app version/build (if available), server time.
- DB: ready, size, WAL/checkpoint status (if exposed), last backup timestamp (if reported).
- Rate limit: backend/store mode, store errors/timeouts.
- Auth/sync: key endpoints health, conflict counters, request timeout config.
- Config (safe subset only): CORS allowlist count/origins masked per policy, trust proxy enabled, metrics enabled, admin console enabled, MFA required.

**Never display:** DB path secrets in shared screenshots by default (mask), API tokens, MFA secrets, private config values, env secrets.

### B. Safe operational flags (later)

| Flag/action | Default | Risk | Role | UX |
|---|---|---|---|---|
| Maintenance mode (read-only admin message) | Off | Medium | Owner/Ops | Confirm + reason |
| Registration toggle (end-user) | Product-defined | High | Owner | Typed confirm + reason |
| Login throttle/lockout visibility | Read-only | Low | Ops/Owner | N/A |
| Feature flags (safe allowlist only) | Off | Medium | Owner | Diff + audit |

**Rules:** no arbitrary config editing. Only pre-defined safe flags with known blast radius. Every change audited and reversible.

---

## 3. Component / system patterns

### 3.1 Visual system

- Reuse Cotton sober/trustworthy visual language: neutral surfaces, clear typography, strong spacing, restrained color.
- Admin shell is visually distinct from end-user vault (admin label, environment pill, metadata-only badge).
- Tokens: color (text/surface/border/primary/danger/warning/success), type scale, spacing, radius, shadow, focus ring, motion.
- Prefer existing components/tokens in `admin_web` before adding new ones.

### 3.2 Core components

| Component | Use | Spec |
|---|---|---|
| App shell | All pages | Sidebar + top bar + content; persistent env/trust indicators. |
| Page header | Every view | Title, description, primary action, refresh/export where relevant. |
| Metric card | Overview | Label, value, delta/status, "as of", loading/error states. |
| Data table | Users/audit/admins/sessions | Sort, sticky header, row click, keyboard focus, pagination, empty/error row. |
| Filter bar | List views | Search, selects, date range, active filter chips, Clear all. |
| Detail drawer | Audit event/session quick view | Right panel, Esc closes, focus trapped, return focus to trigger. |
| Detail panel/tabs | User/admin detail | Tabs for Overview/Sessions/Timeline/Actions. |
| Status badge | states/roles/results | Text + icon/shape; never color-only. |
| Confirm dialog | destructive actions | Impact summary, reason field, confirmation control, Cancel default. |
| Step-up auth dialog* | high-risk actions | Re-enter password/passkey/MFA before action token issued. |
| Inline alert/banner | warnings/errors/trust | Info/warn/error/success; actionable. |
| Toast | success | Short, non-blocking; no undo for destructive server actions unless real. |
| Secret reveal panel | TOTP/recovery only | One-time display, copy/download, explicit acknowledgment. |
| Copyable ID | IDs/request IDs | Monospace, truncate middle, copy button, "Copied" feedback. |
| JSON/metadata viewer | debug-safe metadata | Redacted/allowlisted fields only; collapsible. |

### 3.3 Standard states (all data views)

| State | Pattern | Copy/behavior |
|---|---|---|
| Loading (initial) | Skeleton matching layout | Keep filters/headers visible; no blank page. |
| Loading (refresh) | Inline "Updating…" | Keep previous data visible. |
| Empty | Neutral empty state | "No <items> yet." + context. |
| Filtered empty | Empty + action | "No results match these filters." + Clear filters. |
| Error (recoverable) | Inline error + Retry | "Couldn't load <thing>. Try again." Safe details optional. |
| Permission denied (403) | Page/action denied state | "You don't have access." No data leak. |
| Not found (404) | Neutral not found | "User/admin/event not found." |
| Unauthorized/expired (401) | Re-auth modal/redirect | "Session expired. Sign in again." Preserve safe return URL. |
| Rate limited (429) | Calm warning | "Too many attempts/requests. Try again in a few minutes." |
| Locked/disabled | Blocked state | "This admin account is disabled/locked. Contact an owner." |
| Offline/network | Banner | "Connection lost. Retrying…" Retry. |
| Partial data | Section-level error | Load available sections; isolate failures. |
| Success | Toast/banner | "Account disabled", "Sessions revoked", "Passkey added". |

### 3.4 Confirmation patterns for destructive actions

**All destructive dialogs include:**
- Title: verb + object ("Disable account?", "Revoke all sessions?", "Remove passkey?").
- Plain-language impact.
- "What will happen" bullets.
- "What will NOT happen" bullets (include local-device/E2E boundary where relevant).
- Reason field (required for admin mutations affecting others).
- Confirmation control:
  - checkbox for standard destructive actions;
  - typed confirmation (`DISABLE`, username, or admin ID) for highest-risk actions (disable admin, role change, config flag).
- Buttons: `Cancel` (default focus) + danger/primary action (disabled until valid).
- Audit note: "This action will be recorded in the audit log."
- Inline error area; keep dialog open on failure.

**Action-specific copy requirements:**

| Action | Must say | Must not say |
|---|---|---|
| Disable end-user | "Blocks server login, refresh, and sync. Revokes active sessions." | "Deletes user data/notes." |
| Revoke sessions | "Signs devices out. User/admin must sign in again." | "Deletes device data." |
| Reset sync marker* | "Forces resync/re-auth flow as designed. No ciphertext/key changes." | "Repairs/fixes encrypted content." |
| Reset MFA | "Removes current MFA/passkey factors per policy. User must re-enroll." | No secret values. |
| Disable admin | "Blocks admin sign-in and revokes sessions." | Imply content access. |

### 3.5 Form and interaction patterns

- Visible labels; helper text below fields.
- Validate on submit and on blur for required fields.
- Preserve safe inputs on error (username, filters, reason); clear sensitive inputs (password, OTP) appropriately.
- Buttons show loading state and prevent double submit.
- Use optimistic UI only for non-critical local toggles; never for destructive server mutations.
- Destructive actions placed away from primary navigation; danger styling + text + icon.

---

## 4. Accessibility, responsive, and security UX

### 4.1 Accessibility

- Target WCAG 2.2 AA.
- Contrast: 4.5:1 normal text, 3:1 large text/UI components.
- Keyboard operable: nav, filters, tables, tabs, dialogs, drawers, menus.
- Visible focus ring on all interactive elements.
- Focus management: dialogs/drawers trap focus; Esc closes; focus returns to trigger.
- Semantic structure: landmarks (`nav`, `main`, `header`), headings, table `th/scope`, labeled controls.
- Errors: text + icon; associated to fields; announced via polite live region.
- Status updates: toasts/banners use `aria-live="polite"`; urgent errors use assertive sparingly.
- Touch targets: >= 24x24 CSS px, prefer 44px on tablet/mobile.
- Motion: respect `prefers-reduced-motion`; no essential info conveyed by motion.
- Zoom/reflow: usable at 200% zoom and 320px width (support-lite).
- Copy: plain language, no jargon-only labels. "Passkey", "MFA", "metadata" explained where first used.

### 4.2 Responsive behavior

| Breakpoint | Layout | Behavior |
|---|---|---|
| >= 1200px (desktop) | Full sidebar + content | Primary ops workflow; tables with full columns; detail drawer side-by-side. |
| 768-1199px (tablet) | Collapsed rail/sidebar drawer | Stack detail panels below tables; keep key actions visible. |
| < 768px (mobile) | Top bar + drawer nav | Support-lite: search/view users, view audit, own security actions. No complex config/bulk ops. Tables become stacked cards or horizontal scroll with sticky key column. |

Responsive rules:
- Filters collapse into "Filters" panel on small screens.
- Primary action remains visible; secondary actions move to overflow menu.
- Dialogs become full-screen sheets on mobile with pinned actions.
- Do not hide critical status (environment, no-content-access badge, role).

### 4.3 Security UX

- **Trust boundary always visible:** no-content-access badge on login and every page.
- **Least privilege in UI:** show only permitted nav/actions; server still enforces.
- **Generic auth errors:** no account enumeration. "Sign-in failed. Check your details and try again."
- **Rate-limit/lockout messaging:** calm, no precise bypass hints.
- **Session expiry:** clear re-auth path; preserve safe route.
- **Step-up auth for high-risk actions:** role changes, admin disable, MFA reset, config flags.
- **Reason required:** all mutations affecting another account.
- **Audit transparency:** "This action will be recorded in the audit log" in dialogs.
- **No secret leakage:** no tokens, hashes, OTP secrets, recovery codes (except one-time reveal), passkey credential internals, key material.
- **Copy/paste safety:** copy buttons only for IDs/request IDs and one-time recovery secrets during explicit reveal.
- **Safe defaults:** Cancel focused, destructive buttons disabled until confirmed, no preselected dangerous option.
- **Environment awareness:** strong Production indicator; optional extra confirmation for Production destructive actions.
- **Timeout/idle:** warn before admin session expiry when possible; auto-handle 401 gracefully.

---

## 5. Incremental delivery plan mapped to backend endpoints

### Endpoint inventory (current)

**Existing (apps/backend admin routes):**
- Auth: `POST /admin/v1/auth/login`, `POST /admin/v1/auth/logout`, `POST /admin/v1/auth/passkey/login/options`, `POST /admin/v1/auth/passkey/login/verify`
- Self/security: `GET /admin/v1/me`, `POST /admin/v1/auth/mfa/enroll`, `POST /admin/v1/auth/mfa/confirm`, `POST /admin/v1/auth/mfa/disable`, `GET /admin/v1/auth/mfa/recovery-codes`, `POST /admin/v1/auth/mfa/recovery-codes/regenerate`, `POST /admin/v1/auth/passkey/register/options`, `POST /admin/v1/auth/passkey/register/verify`, `GET /admin/v1/auth/passkey/credentials`, `DELETE /admin/v1/auth/passkey/credentials/<id>`
- Users: `GET /admin/v1/users`, `GET /admin/v1/users/<id>`, `POST /admin/v1/users/<id>/disable`, `POST /admin/v1/users/<id>/enable`, `POST /admin/v1/users/<id>/revoke-sessions`
- Admin users: `GET /admin/v1/admin-users`, `POST /admin/v1/admin-users/<id>/reset-mfa`
- Audit/health: `GET /admin/v1/audit`, `GET /admin/v1/health`

**End-user/session reference endpoints (not admin UI calls):** `/api/auth/*`, `/auth/sessions*`.

### Phased delivery

| Phase | UX scope | Backend endpoints (existing) | New backend needed | Notes |
|---|---|---|---|---|
| **P0 MVP (current)** | Login (password+OTP/passkey), Overview basic health, Users list/detail/disable/enable/revoke, Audit list basic, Admin users list + reset MFA, My security (TOTP + passkeys) | all current endpoints above | none | Keep metadata-only and no-secrets rules. |
| **P1 UX hardening** | Better states (loading/empty/error/403/expired), confirmation dialogs with reason/impact, audit detail drawer, user detail tabs, copyable IDs, responsive polish, persistent trust badge refinements | existing endpoints | optional: audit detail `GET /admin/v1/audit/<id>`; richer health/metrics fields in `/admin/v1/health` | Mostly frontend; improves safety/clarity. |
| **P2 Dashboard + filters** | Dashboard metric cards/needs-attention, user filters (status/session/key-bundle), audit filters (date/actor/action/result/target/request ID), pagination | existing list endpoints where supported | `GET /admin/v1/metrics/overview`, audit query params, users query params/sort/pagination | Add allowlisted aggregate metrics only. |
| **P3 Sessions/devices** | My admin sessions, end-user session table in user detail, global admin sessions for owner/ops | revoke endpoints exist for end users | `GET /admin/v1/auth/sessions` (self), `POST /admin/v1/auth/sessions/revoke-current`, `POST /admin/v1/auth/sessions/revoke-all`, `GET /admin/v1/users/<id>/sessions`, `GET /admin/v1/admin-sessions*`, `POST /admin/v1/admin-sessions/<id>/revoke*` | Never expose token values. |
| **P4 Admin management** | Admin detail, disable/enable admin, create/invite admin, change role, force password reset marker, step-up auth | `GET /admin/v1/admin-users`, reset MFA exists | `POST /admin/v1/admin-users`, `GET /admin/v1/admin-users/<id>`, `POST /admin/v1/admin-users/<id>/disable|enable`, `POST /admin/v1/admin-users/<id>/role`, `POST /admin/v1/admin-users/<id>/force-password-reset*`, `POST /admin/v1/auth/step-up` | Owner-only; audited; prevent self-lockout/last-owner removal. |
| **P5 User timeline + sync detail** | User activity timeline, richer sync health, sync reset marker action | existing user detail/audit | `GET /admin/v1/users/<id>/timeline`, `GET /admin/v1/users/<id>/sync-health`, `POST /admin/v1/users/<id>/sync-reset-marker` (strictly metadata marker/no data mutation) | Timeline must be metadata-only; no payload content. |
| **P6 System/config & export** | Read-only config panel, safe flag controls, audit export | existing health | `GET /admin/v1/system/config` (safe allowlist), `GET/PATCH /admin/v1/system/flags*`, `GET /admin/v1/audit/export*` | High-risk flags require typed confirm + step-up + audit. |
| **P7 Polish/compliance** | Saved audit views, SIEM/webhook export, alert rules, accessibility audit pass, i18n EN/FR | n/a | export/webhook endpoints, alert config endpoints | Only after core workflows stable. |

### Mapping rules

- Every new endpoint must return **allowlisted metadata DTOs**; no ciphertext/key/token/secret fields.
- Every mutation endpoint requires: authn, RBAC, rate limit, reason (for sensitive actions), audit event, and safe error shape.
- UI should feature-detect unavailable endpoints and show "Not available yet" (not broken blank screens).
- Prefer additive backend changes; avoid coupling to end-user E2E payload schemas.

### Suggested implementation order (UX-first)

1. P1 hardening on existing endpoints (highest safety/clarity gain).
2. P2 filters/metrics for support/ops efficiency.
3. P3 sessions visibility.
4. P4 admin lifecycle management.
5. P5 timeline/sync marker after backend semantics are approved.
6. P6 config/export only with strict policy.

---

## 6. Acceptance criteria

- Full IA covers Overview, Users, Audit, Admin users, Sessions/devices, System/config, My security with role-aware visibility.
- Every screen spec includes states: loading, empty, filtered-empty (where relevant), error, forbidden, expired/locked as applicable.
- Destructive actions use confirmation dialogs with impact, reason, audit note, and local-first/E2E boundary copy.
- "No content access (E2E)" badge/copy is visible on login and all authenticated views.
- No design includes note plaintext/ciphertext, PINs, keys, AMK/DEK, or token/secret display (except one-time TOTP/recovery reveal for current admin).
- Delivery plan maps UX phases to existing and proposed backend endpoints.

## 7. Open questions

1. Should Support role be allowed to disable/enable end users or only revoke sessions?
2. Is global admin session view in scope for Ops, or Owner-only?
3. What is the approved "sync reset marker" behavior (client-visible contract) without touching ciphertext/key bundles?
4. Should audit read access be scoped (own actions) for Support by default?
5. Do we need IP display in admin UI, and if so masked or full (policy/legal)?
6. Password change for admins: self-serve now or owner-reset only?
7. Export format/policy: CSV/JSON, retention, and who can export?
8. Environment labels and production confirmation policy for destructive actions.
