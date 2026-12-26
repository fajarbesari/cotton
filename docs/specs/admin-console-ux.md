# Admin Console — UX/UI Spec (Draft)

- **Status:** Draft
- **Owner:** UI/UX
- **Date:** 2026-12-26
- **Scope:** Product UX/UI direction for a Cotton admin console (no implementation in this doc)
- **Related:** `docs/DECISIONS.md` (security principles, auth/sync model), `apps/backend` (Dart/shelf, SQLite), `apps/frontend` (Flutter)

## 1. Product & security context (non-negotiable)

Cotton is a **privacy-first, local-first, end-to-end encrypted (E2E)** notes app.

- The backend is **ciphertext-only**. It stores metadata + encrypted payloads (`cipherText`, `nonce`, `mac`, `algorithm`, schedule/status). It must never receive or store note plaintext, PINs, raw decryption keys, or AMK/DEK material in clear.
- **Admin MUST NEVER see note plaintext, PINs, or secret keys.** The admin console is for operations/support management, not content access.
- Existing backend reality (scaffold): DB-persisted auth (Argon2id password hashing, Bearer access token + rotated refresh token, per-device sessions, revocation endpoints), delta sync pull/push (LWW), per-user key bundle metadata (ciphertext-only), in-memory rate limit, safe logging, `/metrics` (token-gated), `/ready`.
- Frontend today is Flutter. The admin console may be web.

**Design implication:** every screen, label, and action must reinforce trust. The UI must make "no content access" obvious by default, not hidden in a policy page.

## 2. Recommended surface

### Recommendation (MVP): Separate web admin app, desktop-first, responsive

**Decision:** Build the admin console as a **separate web admin application** (standalone deployable, separate origin/subdomain, separate auth session) — **not** a route inside the end-user Cotton Flutter app.

| Option | Verdict | Rationale |
|---|---|---|
| **A. Separate web admin app (recommended)** | **Recommended** | Clean security boundary: admin surface is not bundled into the user vault app, reducing accidental exposure and attack surface. Separate deploy/origin allows stricter CSP, admin-only CORS, IP/VPN restrictions, and independent release cadence. Desktop-first ops workflows (tables, filters, audit review) fit web naturally. Can be implemented as a small Flutter Web app (`apps/admin_web`) to reuse Dart/Flutter skills and `cotton_ui` tokens, or as a lightweight web stack; the UX spec is surface-agnostic. |
| B. Flutter web route inside end-user app | Not recommended | Mixes threat models and auth states (user vault vs admin). Risks shipping admin code/routes to all users. Harder to enforce separate session storage, CSP, and network controls. Responsive layout conflicts with note-taking UI. |
| C. Flutter desktop-only admin app | Later (optional) | Good for locked-down internal ops, but higher distribution friction. Web is easier to deploy and gate behind SSO/VPN. |

**Implementation note (non-binding):** prefer `apps/admin_web` (Flutter Web) or a minimal web frontend that consumes the same backend. Reuse Cotton visual tokens (sober palette, typography, spacing) but keep a distinct "Admin" shell so operators never confuse it with the user vault.

### Platform & responsiveness
- **Desktop-first (wide):** primary target 1280–1680px width. Optimized for keyboard + mouse, dense-but-readable tables, side-by-side detail panels.
- **Responsive:** supports tablet (>= 768px) with collapsed nav and stacked panels; mobile (< 768px) is **read-only/support-lite** for critical actions (view status, find user, view audit) — no complex bulk ops on small screens.
- **Breakpoints (guidance):** compact `< 768`, medium `768–1199`, wide `>= 1200` (primary), max content width 1600px with comfortable margins.
- **Browser support:** latest Chrome/Edge/Firefox/Safari (desktop). No offline requirement for admin (unlike the user app).

## 3. Information architecture & navigation

### 3.1 IA map

```
Admin Console
├── Sign in
│   ├── Email/username + password
│   ├── MFA verification (TOTP)
│   └── MFA enrollment / recovery (gated)
├── Overview (Dashboard)                 [MVP]
├── Users                                 [MVP]
│   ├── User list (search/filter)
│   └── User detail
│       ├── Account status & actions      [MVP]
│       ├── Sessions/devices              [MVP]
│       └── User-scoped audit trail       [Later]
├── Sync health                           [MVP-lite]
├── Audit log                             [MVP]
└── Settings                              [Later / MVP shell]
    ├── Admin profile & MFA               [MVP]
    ├── RBAC / admin users                [Later]
    └── System config (read-only)         [Later]
```

### 3.2 Navigation model
- **Persistent left sidebar** (wide): app mark + "Cotton Admin" label, primary nav items, current admin identity + role badge, sign out.
- **Collapsed sidebar** (medium/tablet): icon-only rail with tooltips; expand on hover/tap.
- **Top bar:** page title, breadcrumb (for detail pages), global search (user by email/id, later), environment indicator (`Production` / `Staging` pill — always visible), and a compact "No content access" trust indicator.
- **Navigation items (MVP):** Overview, Users, Sync health, Audit log, Settings.
- **URL routing (web):** deep-linkable routes (`/overview`, `/users`, `/users/:id`, `/sync`, `/audit`, `/settings`). Preserves filters via query params where safe (no secrets).

### 3.3 MVP vs later

| Area | MVP | Later |
|---|---|---|
| Overview | Key health/status cards, recent alerts, quick links | Trend charts, SLO widgets, custom time ranges |
| Users | Search/list, detail, disable/enable, revoke sessions, view metadata | Bulk actions, user-scoped audit, export CSV, notes/tags (admin-only, non-user-content) |
| Sync health | Basic counters/rates, last error summary, queue/conflict indicators | Per-device drilldown, latency histograms, replay tools |
| Audit log | Paginated table, filters (actor/action/date), detail drawer | Export, saved views, alerting hooks |
| Settings/RBAC | Own profile, MFA setup, sign out | Admin user management, roles/permissions, IP allowlist config, read-only system config |
| Auth | Password + TOTP MFA, session expiry | SSO/OIDC, hardware key/WebAuthn, step-up auth for critical actions |

## 4. Key screens & states

### 4.1 Admin login + MFA

**Goal:** secure access for operators; no ambiguity about which system is being accessed.

**Layout (desktop):** centered card on neutral background, max width 440px. Cotton mark small + "Cotton Admin" wordmark + environment pill. No marketing imagery.

**Flow:**
1. **Sign in** — Email/username + password. Primary CTA: "Sign in". Helper: "Admin access only. All actions are audited."
2. **MFA verification** (if enrolled) — 6-digit TOTP code (or backup code link). Show "Trust this device" only if policy allows (default OFF for MVP). Submit: "Verify".
3. **MFA enrollment** (first login / policy-required) — QR/secret setup, verify one code, show recovery codes once with explicit "I saved these codes" confirmation.
4. **Success** — redirect to Overview (or last safe route).

**States:**
- *Loading:* button shows spinner + disabled inputs; no layout shift.
- *Invalid credentials:* generic error "Incorrect email, password, or code." (do not reveal which field). Preserve entered email, clear password/code.
- *MFA required/expired:* clear message, return to code step.
- *Account disabled/locked:* "This admin account is disabled. Contact an owner." (no self-service bypass).
- *Rate limited:* "Too many attempts. Try again in a few minutes." with calm tone; no countdown guess unless server provides it.
- *Session expired (global):* modal/banner "Your session expired. Sign in again." Preserve current URL for post-login redirect (safe routes only).
- *Permission denied (authenticated but unauthorized):* dedicated 403 page (see 4.7).

**Copy notes:** never mention "notes", "vault contents", or imply content access. Use "Cotton Admin", "operations console", "account management".

### 4.2 Overview (Dashboard)

**Goal:** at-a-glance operational confidence; highlight issues needing action.

**Layout (wide):** page header ("Overview") + time context ("Updated 12s ago" + refresh). Grid of metric cards (2–4 columns) + "Needs attention" panel + recent audit activity table (compact).

**MVP metric cards (metadata only):**
- **Users:** total, active (last 7d), disabled. No personal content.
- **Sync health:** successful syncs (24h), sync errors (24h), conflict rate (24h) — aggregate only.
- **Sessions:** active admin sessions, active user sessions (count). 
- **System:** API health/ready status, rate-limit hits (24h), key-bundle coverage (% users with bundle metadata present) — *coverage is a metadata signal, not key material*.

**"Needs attention" panel:** actionable items only (e.g., "Sync error rate above normal", "3 admin accounts without MFA", "Backup status unknown" [if available]). Each item links to relevant screen. Empty state: "No issues detected." with calm neutral icon.

**Recent activity:** last 10 audit events (time, actor, action, target, result). Link "View all audit log".

**States:** loading skeleton cards/rows; partial-error (card-level error with "Retry" without breaking whole page); empty metrics (new deployment) show "0" / "No data yet" with explanation; stale-data banner if last fetch failed.

### 4.3 Users: list/search/detail

**Goal:** find an account quickly and perform safe support actions.

#### User list
**Layout:** filter bar + results table + pagination.

**Filters (MVP):** search (email/username/user ID), status (Active/Disabled/All), has active session (All/Yes/No), sort (Created newest, Last seen, Email). Filters persist in URL query params.

**Table columns (MVP, metadata only):**
- User (email/username + truncated ID)
- Status (badge: Active / Disabled)
- Created
- Last seen / last sync (relative time + tooltip absolute)
- Devices/sessions (count)
- Notes (count only — metadata; **never** note titles/content)
- Actions (kebab: View, Disable/Enable, Revoke sessions)

**Row click** opens User detail.

**States:**
- *Loading:* skeleton rows (preserve column layout).
- *Empty (no users):* "No users yet." 
- *Empty (filtered):* "No users match these filters." + "Clear filters".
- *Error:* inline panel with "Couldn't load users." + Retry; keep filters visible.
- *Permission denied:* 403 state (no partial data leak).

#### User detail
**Layout:** breadcrumb `Users / user@example.com` + header (identity, status badge, user ID copy button) + action bar (contextual) + content tabs/sections.

**Header actions (MVP, role-gated):** Disable account / Enable account, Revoke all sessions. Destructive actions are separated (right side / overflow) and styled as danger.

**Sections (MVP):**
1. **Account overview (safe metadata):** user ID, email, created at, last login, last sync, account status, MFA status (enabled/not — admin's own MFA is in Settings; user MFA only if product has it), note count (number only), device/session count, key bundle status (`Present` / `Not set` / `Error` metadata only — never show key material).
2. **Sessions/devices:** table of sessions (device name/ID if available, created, last seen, expires, status, IP masked/partial if stored, "Revoke" action). Explicit note: "Session metadata only. No device content is accessible."
3. **Admin actions history (user-scoped):** later; MVP can link to Audit log pre-filtered by target user.

**Explicit "No content access" block (always visible on detail):**
> **No note content available.** Cotton is end-to-end encrypted. This console shows account and sync metadata only — note titles, bodies, attachments, PINs, and keys are never accessible to admins.

**States:** loading skeleton; not found ("User not found. It may have been deleted."); error with retry; partial section error (sessions fail to load but overview renders).

### 4.4 Disable/enable account (danger/safe actions)

**Goal:** prevent accidental lockout/harm; make consequences clear.

#### Disable account (destructive)
- Trigger: "Disable account" button (danger style) on user detail / row action.
- Opens **confirmation dialog** (modal, focus-trapped).
- Dialog content:
  - Title: "Disable account?"
  - Body: "This prevents **{user}** from signing in and syncing. Existing sessions will be revoked. Notes remain encrypted on the user's devices; admins cannot view or recover note content."
  - Impact list (bullets): "Sign-in blocked", "Active sessions revoked", "Sync stopped", "User data on device unchanged".
  - Required confirmation: type the user's email or `DISABLE` (for high-risk environments; MVP can use checkbox + button). Default MVP: checkbox "I understand this will block sign-in and revoke sessions" + danger button.
  - Actions: "Cancel" (secondary, default focus) + "Disable account" (danger, disabled until confirmed).
- On success: toast "Account disabled", status badge updates to Disabled, audit event created. 
- On failure: keep dialog open, show inline error, allow retry.

#### Enable account (recovering)
- Trigger: "Enable account" (secondary/neutral).
- Confirmation dialog (lighter): "Enable account for {user}? They will be able to sign in again." Actions: Cancel / Enable account.
- On success: toast "Account enabled", status updates.

#### Revoke sessions (destructive)
- Dialog: "Revoke all sessions for {user}?" Explain: signs out all devices, user must sign in again. Does not delete notes or keys. Confirm + "Revoke sessions".

**Safeguards (all destructive actions):**
- Default focus on Cancel.
- Danger button visually distinct (red/destructive token) but not the only cue (icon + label + confirmation text).
- No destructive action on single misclick; always confirm.
- Show actor + timestamp in resulting audit event.
- Rate-limit/permission errors shown clearly.

### 4.5 Audit log table/filter

**Goal:** trustworthy, reviewable record of admin actions.

**Layout:** filter bar + table + detail drawer/panel.

**Filters (MVP):** date range (presets: 24h / 7d / 30d / custom), actor (admin), action type, target type (user/session/admin/system), result (Success/Failure/Denied), search by target ID/email.

**Table columns:**
- Time (absolute + local timezone; tooltip UTC)
- Actor (admin email/id)
- Action (e.g., `user.disable`, `user.enable`, `session.revoke`, `admin.login`, `admin.mfa.verify`)
- Target (user/admin/session ID; safe label)
- Result (badge: Success / Failed / Denied)
- Source (IP masked if shown, user agent summary) — optional/MVP-lite
- Details (open drawer)

**Detail drawer:** full event metadata (event ID, request ID, actor, action, target, timestamp UTC, result, reason/error code, changed fields as before/after for non-sensitive metadata only). **Never show secrets, tokens, ciphertext, keys, or note content.**

**States:**
- *Loading:* skeleton rows.
- *Empty:* "No audit events for this period." / "No events match these filters."
- *Error:* "Couldn't load audit log." + Retry.
- *Permission denied:* 403.
- *Export unavailable (MVP):* hide or show disabled with "Coming later".

**Integrity cues:** show "Audit log is append-only" / "Events are recorded for security review" in page description. If backend guarantees immutability, state it; otherwise label as "audit records".

### 4.6 Settings / RBAC

**MVP:**
- **Admin profile:** current admin identity, role, last sign-in.
- **MFA:** status, enroll/reset (with step-up confirmation), recovery codes regeneration (one-time display).
- **Sessions:** own active sessions, revoke others / revoke all.
- **Sign out.**

**Later (RBAC):**
- Admin users list/invite/disable.
- Roles: `Owner`, `Admin`, `Support` (read + limited actions), `Auditor` (read-only audit/metrics). 
- Permission matrix visible in UI (read-only table).
- Step-up auth required for role changes, MFA reset, disable admin.

**RBAC UX principle:** show the current role badge in the shell; hide actions the role cannot perform, but also handle 403 gracefully if policy changes mid-session.

### 4.7 Global states (all screens)

| State | Pattern | Behavior |
|---|---|---|
| Loading (initial) | Skeleton matching final layout | No spinner-only blank pages; preserve table headers/filters. |
| Loading (refresh) | Subtle inline spinner / "Updating…" | Keep previous data visible; avoid layout jump. |
| Empty | Icon + short title + one-line explanation + primary action | Calm, neutral; no blame. |
| Filtered empty | "No results match filters" + "Clear filters" | Preserve filter controls. |
| Error (recoverable) | Inline error panel/banner + Retry | Human-readable message; technical code in expandable details (support use). Never expose secrets. |
| Error (fatal page) | Full-page error with Retry / Go to Overview | Keep nav visible when possible. |
| Permission denied (403) | Dedicated state: "You don't have access to this page/action." | Show required role if safe; link to Overview; do not leak whether a specific resource exists beyond what was already visible. |
| Not found (404) | "Not found" + back link | Neutral copy. |
| Session expired (401) | Re-auth modal/redirect | Preserve safe return path. |
| Offline / network | Banner "Connection lost. Retrying…" / Retry | Admin is online-only; be explicit. |
| Success | Toast (short, non-blocking) | For actions: "Account disabled", "Sessions revoked". |

## 5. Design principles for an E2E product admin

### 5.1 Trust & safety cues
- **No-content-access by design:** show a persistent, low-noise trust indicator in the shell (e.g., shield icon + "Metadata only — no note content"). Repeat on User detail and any data-heavy screen.
- **Data classification in UI:** label fields as metadata where helpful (e.g., "Note count (metadata)", "Encrypted payloads: not accessible").
- **No dangerous affordances:** no fields, buttons, or API-driven views for note title/body/attachments, PIN, secret key, AMK, DEK, token values. Do not create "preview" placeholders that imply future content access.
- **Transparency:** show what an action will do before it happens; show audit confirmation after.
- **Calm, sober tone:** neutral colors, precise language, no alarmist red except real destructive actions. Security product = confidence, not anxiety.

### 5.2 Make "no content access" explicit
Concrete UI placements:
- **Global shell:** "No content access" badge near environment indicator.
- **User detail:** prominent info banner/block: "No note content available. Cotton is end-to-end encrypted…" (see 4.3).
- **Overview/Users table:** column is "Notes (count)", never "Notes". Tooltip: "Count only. Note content is end-to-end encrypted."
- **Audit log details:** "Sensitive fields are never logged (no plaintext, no keys, no tokens)."
- **Login page:** footer text "Operations console. All actions are audited. Note content is not accessible."

### 5.3 Destructive-action safeguards
- Confirm dialogs for: disable/enable account, revoke sessions, revoke admin sessions, MFA reset, role changes, any bulk action.
- Default focus on Cancel; destructive CTA requires explicit confirmation (checkbox or typed token for highest-risk actions).
- Describe consequences in plain language (what changes, what does NOT change).
- Show irreversible vs reversible clearly (disable is reversible; revocation is disruptive but recoverable by re-login; data deletion is out of MVP).
- Prevent self-lockout where possible: warn if admin is disabling own account / removing own owner role; require another owner.
- All destructive actions produce audit events with actor, target, timestamp, result.

### 5.4 Clarity & operational ergonomics
- Prefer tables + detail panels over cards for dense ops data.
- Use exact timestamps (with relative helper) for audit/security events.
- Keep IDs copyable (monospace, small copy button).
- Show environment clearly to prevent prod/staging mistakes.
- Use consistent action labels: "Disable account", not "Deactivate/Suspend/Ban" mixed.

## 6. Components & patterns

### 6.1 Core components (design system)
Reuse/adapt Cotton visual language (sober, secure, high-contrast) into an admin design system:

| Component | Usage | Notes |
|---|---|---|
| App shell | Sidebar + top bar + content | Collapsible nav; environment + trust badges fixed. |
| Metric card | Overview KPIs | Label, value, delta/status, optional "as of" time; card-level loading/error. |
| Data table | Users, sessions, audit log | Sortable columns, sticky header, row hover, selectable rows (later), pagination. |
| Filter bar | Above tables | Search input, selects, date range, chips for active filters, "Clear all". |
| Badge / status pill | Status, role, result, env | Active (green/neutral-positive), Disabled (gray), Failed/Denied (red), Warning (amber), Production (distinct). Never color-only. |
| Confirm dialog | Destructive actions | Title, consequence text, impact list, confirmation control, Cancel + Danger CTA. |
| Detail drawer | Audit event / quick view | Right-side panel; preserves table context; close on Esc. |
| Inline alert/banner | Errors, warnings, trust notices | Info/warning/error/success variants; icon + text + action. |
| Toast/snackbar | Action success/failure | Short, auto-dismiss; undo only when truly safe (rare). |
| Empty state | No data / no results | Icon/illustration minimal, title, body, action. |
| Skeleton | Loading | Matches table/card shape. |
| Copyable ID | User/session/event IDs | Monospace, truncate middle, copy button, "Copied" feedback. |
| Pagination | Tables | Page size (25/50/100), next/prev, total count when available. |

### 6.2 Table pattern (standard)
- Header: column labels, sort indicator, optional help tooltip.
- Row: 48px min height, clear hover/focus, click target for detail.
- Actions: kebab menu at row end; destructive actions inside menu separated by divider and red text.
- Keyboard: Tab to table/actions, Enter to open row/detail, Esc closes drawer/dialog.
- Long values: truncate with tooltip; IDs copyable.

### 6.3 Confirmation dialog pattern
1. Clear title (verb + object).
2. What will happen (1–2 sentences).
3. Impact bullets (including what will NOT happen).
4. Confirmation control (checkbox/typed token) for high risk.
5. Cancel (default focus) + primary action (danger/neutral as appropriate).
6. Inline error area for failed submission.

### 6.4 Accessibility basics
- **Color contrast:** meet WCAG 2.2 AA for text/UI (minimum 4.5:1 normal text, 3:1 large text/UI components). Do not rely on color alone for status (badge text + icon/shape).
- **Keyboard:** full keyboard operation for nav, filters, tables, dialogs, drawers. Visible focus ring (consistent with Cotton style). No keyboard traps.
- **Focus management:** open dialog -> focus first meaningful element; close -> return focus to trigger. Drawer same.
- **Semantics:** proper headings, landmarks (`nav`, `main`, `header`), table markup (`th`, scope), form labels, button names.
- **Forms:** labels always visible (no placeholder-only). Error messages linked to fields (`aria-describedby` equivalent). Inline validation on submit/blur as appropriate.
- **Targets:** minimum 24x24 CSS px target (prefer 44px for touch/tablet).
- **Motion:** respect `prefers-reduced-motion`; avoid decorative animation.
- **Text:** plain language, no jargon-only labels. Timestamps readable.
- **Live updates:** toasts/status updates announced politely (aria-live polite) where applicable.
- **Responsive/zoom:** usable at 200% zoom and narrow widths without loss of content/function.

## 7. Handoff notes

### 7.1 Frontend implementation notes
- **Surface:** create `apps/admin_web` (recommended) as a separate deployable. Do not reuse end-user vault routes/state.
- **Auth:** separate admin auth session storage (not the user note app session). Store access token in memory; refresh via httpOnly cookie or secure storage per threat model decision (see Open Questions). Handle 401 -> re-auth; 403 -> permission state.
- **Role-aware UI:** gate actions by role from `/api/admin/me` (or equivalent). Hide unauthorized actions; still handle server 403.
- **Data handling:** render only metadata fields returned by admin APIs. Never log/inspect ciphertext payloads in UI. No client-side decryption paths.
- **UI states:** implement skeleton, empty, filtered-empty, error+retry, permission-denied, session-expired for every data view.
- **Table infra:** server-side pagination/sort/filter; debounce search; URL-synced filters.
- **Environment banner:** configure via build-time env (`APP_ENV`, API base URL). Prominent Production indicator.
- **Design tokens:** reuse Cotton sober palette/typography/spacing where possible; add admin-specific tokens for danger/warning/status badges.
- **i18n:** EN-first (match product), structure for FR later (DECISIONS notes EN/FR). All strings externalized.

### 7.2 Backend/API needs (admin, to be designed/implemented)

All admin endpoints must be **admin-authenticated**, **RBAC-authorized**, **rate-limited**, and **audit-logged**. No endpoint may return note plaintext/ciphertext content or key material.

| Need | Endpoint (proposed) | Purpose / UI state |
|---|---|---|
| Admin auth | `POST /api/admin/auth/login`, `POST /api/admin/auth/mfa/verify`, `POST /api/admin/auth/refresh`, `POST /api/admin/auth/logout` | Login + MFA + session. Generic errors; no user enumeration. |
| Current admin | `GET /api/admin/me` | Role, MFA status, permissions for UI gating. |
| Overview metrics | `GET /api/admin/metrics/overview` | Aggregate counts (users/sessions/sync/errors/rate-limit). Metadata only. |
| User list | `GET /api/admin/users?query=&status=&page=&pageSize=&sort=` | Paginated metadata list. No content fields. |
| User detail | `GET /api/admin/users/:id` | Account metadata, session/device count, note count, key-bundle status (present/not set). |
| Disable/enable | `POST /api/admin/users/:id/disable`, `POST /api/admin/users/:id/enable` | Body: reason (optional), confirmation token/idempotency key. Revokes user sessions on disable. |
| Revoke user sessions | `POST /api/admin/users/:id/sessions/revoke-all` | Support action; audited. |
| User sessions | `GET /api/admin/users/:id/sessions` | Session metadata (no tokens). |
| Sync health | `GET /api/admin/sync/health` | Aggregate sync counters/conflict/error rates. |
| Audit log | `GET /api/admin/audit?from=&to=&actor=&action=&target=&result=&page=` | Paginated audit events. Append-only. |
| Audit detail | `GET /api/admin/audit/:id` | Full safe metadata; redacted sensitive fields. |
| Admin sessions | `GET /api/admin/auth/sessions`, revoke endpoints | Self-management. |
| RBAC (later) | `GET/POST/PATCH /api/admin/admin-users`, roles | Owner-managed. |

**API response/state requirements:**
- Consistent error shape: `{ code, message, requestId }` (safe message; no secrets). Map to UI states (401/403/404/409/429/5xx).
- Pagination: `items`, `page`, `pageSize`, `total` (or cursor).
- Audit events: immutable IDs, UTC timestamps, actor, action, target, result, safe metadata.
- Rate limit headers / 429 with retry guidance (safe).
- No ciphertext/key/token fields in any admin response. Redaction enforced server-side (defense in depth).

### 7.3 Audit events (minimum)
- `admin.login.success` / `admin.login.failure` / `admin.mfa.failure`
- `admin.logout` / `admin.session.revoke`
- `user.disable` / `user.enable` / `user.sessions.revoke_all`
- `admin.rbac.change` / `admin.mfa.reset` (later)
- Each event: `eventId`, `timestampUtc`, `actorAdminId`, `action`, `targetType`, `targetId`, `result`, `reason` (safe), `requestId`, `ip` (policy-controlled/masked).

## 8. Open questions

1. **Admin auth model:** separate admin accounts/table vs role flag on existing users? (Recommended: separate admin identities or explicit admin role with stronger auth policy; avoid normal-user session granting admin power.)
2. **MFA requirement:** TOTP mandatory for all admins in MVP? (Recommended: yes.)
3. **Session storage for web admin:** httpOnly secure cookie + CSRF protection vs in-memory access token + refresh endpoint. Needs backend decision; affects XSS/CSRF posture.
4. **IP/VPN restriction:** is admin console reachable only on private network/VPN in production?
5. **"Disable account" semantics:** does it revoke refresh tokens/sessions immediately (recommended yes) and block new sync/login? Does it affect local already-decrypted data on user device? (It cannot — by E2E design; copy must be explicit.)
6. **User identifier shown:** email/username availability depends on product; ensure no sensitive overexposure in logs/UI.
7. **Note count source:** can backend safely expose per-user encrypted-note count (metadata) without privacy concern? (Likely yes; confirm.)
8. **Audit log immutability & retention:** storage policy, tamper-evidence, retention period, export controls.
9. **Support actions scope:** password reset / MFA reset for end users — how does this interact with E2E key bundle? (Password change affects key wrapping; must follow existing key-bundle lifecycle. No admin-side key recovery.)
10. **Flutter Web vs lightweight web stack for admin:** team skill/cost tradeoff; UX spec is compatible with either.
11. **Observability thresholds:** what sync error/conflict rates trigger "Needs attention"?
12. **Localization:** EN-only MVP or EN/FR parity with main app?

## 9. Acceptance criteria (UX)

- Admin console is specified as a separate, desktop-first, responsive surface with clear rationale.
- IA covers Overview, Users, Sync health, Audit log, Settings/RBAC with MVP/later split.
- Key screens include defined loading/empty/error/permission-denied states.
- Disable/enable and session-revoke flows require confirmation and explain consequences.
- "No note content / no keys / no PIN" is visible in shell, user detail, and relevant copy.
- Components/patterns and accessibility basics are concrete enough for frontend handoff.
- Handoff lists required API capabilities and safe-state requirements without exposing sensitive data.
- No design implies admin access to E2E encrypted content or secret material.
