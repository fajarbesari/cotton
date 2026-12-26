# Admin Console Backend Infra Spec (Cotton)

- **Status:** Proposed (design/ops guidance, no implementation in this task)
- **Scope:** `apps/backend` admin console infrastructure decisions
- **Date:** 2026-12-26
- **Grounding:** `bin/server.dart`, `lib/src/config.dart`, `lib/src/db.dart`, `lib/src/middleware/rate_limit.dart`, `lib/src/middleware/rate_limit_store.dart`, `lib/src/admin/secret_cipher.dart`, `lib/src/admin/passkey_service.dart`, `lib/src/routes/admin_routes.dart`, `bin/prune_admin_audit.dart`, `bin/reencrypt_admin_mfa_secrets.dart`, `scripts/backup_db.ps1`, `scripts/restore_db.ps1`, `.env.example`, `docker-compose.redis.yml`, `README.md`

This doc focuses on backend-side infra decisions needed to run the full admin console safely. It does not change the ciphertext-only / no-key-recovery / no-end-user-impersonation invariants.

## 1. Non-negotiables (infra must preserve)

- Backend remains ciphertext-only. Admin infra must never add plaintext note/secret-key storage, logging, export, or decryption paths.
- Admin is a separate principal/surface (`/admin/v1/*`, `admin_users/admin_sessions`, `requireAdmin`). No end-user token reuse.
- No secrets in logs/audit/metrics: no passwords, tokens, OTPs, TOTP secrets, recovery codes, session tokens, passkey private material, `clientDataJSON`, `attestationObject`, assertion signatures, or raw WebAuthn challenges.
- Safe-by-default: admin console disabled unless explicitly enabled (`ADMIN_CONSOLE_ENABLED=false` default).

## 2. SQLite vs Postgres trigger point

### Current state (code)

- Persistence is SQLite only: `AppDb.open()` calls `sqlite3.open(path)`, sets `PRAGMA foreign_keys = ON` and `PRAGMA journal_mode = WAL` (`lib/src/db.dart`).
- Schema is additive at startup (`CREATE TABLE IF NOT EXISTS` + best-effort `ALTER TABLE`). There is no migration framework/version table.
- Readiness is a fixed table-presence check (`isReady()` expects 12 tables, including admin tables).
- `DATABASE_URL` is parsed/validated for obvious scheme mismatch but not used to select a backend (`config.dart` warns; DB path is `DB_PATH`).
- Deployment is single-process Dart server (`bin/server.dart`) with optional Redis only for rate-limit counters.

### SQLite is acceptable when

- Single backend instance / single writer.
- Admin usage is low-volume (internal ops/support/audit review), not high-concurrency staff workload.
- Audit volume is bounded by retention/export discipline (see §4).
- Backup/restore can tolerate SQLite file snapshots and controlled maintenance windows.

### Trigger points to move to Postgres (or managed SQL)

Move when any of these become true:

1. **Multi-instance API/admin deployment**: SQLite single-writer/WAL coordination across processes is operationally fragile. Current code assumes local file DB.
2. **Audit volume / query pressure**: admin audit grows continuously (`admin_audit_log` append-only) and needs richer filtering/retention/export without maintenance-window trigger drops. SQLite can work for moderate volume, but export/prune/long-range queries become operationally awkward.
3. **Session/device/admin concurrency growth**: many concurrent auth/sync/admin writes cause lock contention.
4. **HA/managed ops requirements**: need point-in-time recovery, managed backups/failover, observability, or centralized multi-node access.
5. **Schema governance**: need transactional migration framework, versioned migrations, and online schema evolution beyond best-effort `ALTER TABLE`.

### Migration considerations (when triggered)

- Keep repository interfaces stable (route handlers already use `AppDb` methods); introduce a DB-port abstraction before adding Postgres.
- Replace SQLite-specific pieces:
  - `sqlite3`/WAL pragmas and file backup scripts.
  - startup DDL/migration strategy (move to explicit migrations with version table).
  - append-only trigger SQL syntax differences.
  - `pruneAdminAuditLogs()` implementation (currently drops/recreates triggers in a transaction).
  - `isReady()` table checks / health probes.
- Data migration: export/import users, sessions, refresh tokens, encryptboxes, key bundles, admin tables, audit log. Preserve IDs/timestamps/hashes/ciphertext bytes exactly; never transform secret material.
- Plan dual-run/verification: row counts, checksums for non-secret metadata, audit continuity, and rollback (feature-flag admin off; keep SQLite snapshot).
- Do not introduce Postgres until there is an operational owner for backups, migrations, credentials, and failover.

## 3. Rate limiting & proxy trust

### Current state (code)

- Middleware: `RateLimiter` fixed-window, pluggable store (`middleware/rate_limit.dart`, `rate_limit_store.dart`).
- Buckets:
  - `admin_mfa`: `/admin/v1/auth/mfa*`, `/admin/v1/auth/passkey*`
  - `admin_auth`: `/admin/v1/auth*` (non-MFA/passkey)
  - `admin`: other `/admin/v1/*`
  - `auth`: `/api/auth*`, `/v1/auth*`
  - `data`: encryptboxes/sync paths
  - `other`: default
- Stores:
  - `memory` (`InMemoryRateLimitStore`): single-process only.
  - `redis` (`RedisRateLimitStore`): fixed-window INCR/EXPIRE over RESP; key is already fully qualified by caller (`RATE_LIMIT_KEY_PREFIX|ip|bucket`) plus window suffix.
- `TRUST_PROXY` default false. Client IP is taken from `X-Forwarded-For` first hop / `X-Real-IP` only when `TRUST_PROXY=true`; otherwise client identity is literal `direct` (`rate_limit.dart`).
- Store errors: `RATE_LIMIT_FAIL_OPEN` default true. On store error, middleware allows request (except it can return 503 when fail-open disabled) and records metric/log (`server.dart` increments `rateLimitStoreErrors`).

### Production decisions

- **Single instance:** memory store is acceptable for basic abuse control, but Redis is preferred for restart consistency and future scale.
- **Multi-instance:** Redis is required (`RATE_LIMIT_STORE=redis`, `REDIS_URL=redis://...` or `rediss://...`). Use managed Redis with auth/TLS (`rediss`) and network restrictions; do not expose Redis publicly.
- **Trust proxy:** set `TRUST_PROXY=true` only when requests pass through a trusted reverse proxy that overwrites forwarded headers. This is required for meaningful per-client limits behind ingress; without it, all traffic collapses to `direct`.
- **Proxy hygiene:** proxy must strip/overwrite inbound `X-Forwarded-For`/`X-Real-IP` from clients; app should see only trusted proxy hops.
- **Fail-open policy:** default `true` favors availability. For admin auth/MFA, consider `RATE_LIMIT_FAIL_OPEN=false` in production after Redis reliability is proven, because fail-open during store outage weakens brute-force protection. If kept true, compensate with proxy/WAF rate limits and alerting on `rateLimitStoreErrors`.
- **Limits:** keep admin buckets stricter than end-user defaults (`ADMIN_RATE_LIMIT_AUTH_MAX`, `ADMIN_RATE_LIMIT_MFA_MAX`, `ADMIN_RATE_LIMIT_MAX` exist; defaults 10/10/60 per 60s). Tune with audit/metrics evidence.

### Operational checklist

- [ ] `TRUST_PROXY` matches real deployment topology.
- [ ] Ingress normalizes forwarded headers.
- [ ] `RATE_LIMIT_STORE=redis` for multi-instance; `REDIS_URL` from secret manager/env.
- [ ] Redis health monitored; app metric `rate_limit_store_errors` alerted.
- [ ] 429/lockout behavior validated for login, MFA, passkey verify/register, and general admin endpoints.

## 4. Audit immutability, export, and SIEM

### Current state (code)

- Audit table: `admin_audit_log` stores metadata only (actor/action/target/reason/requestId/ip/outcome/metadata_json/created_at). Insert path sanitizes metadata (`_sanitizeAdminAuditMetadata`) and never stores bodies/tokens/secrets.
- Append-only enforcement:
  - Application convention: no update/delete helpers.
  - DB triggers `trg_admin_audit_log_no_update` / `trg_admin_audit_log_no_delete` abort updates/deletes.
- Read/export/prune surfaces:
  - `GET /admin/v1/audit` (paged/filter).
  - `GET /admin/v1/audit/export` (NDJSON/CSV; permission + audit of export action).
  - `POST /admin/v1/audit/prune` (owner+manage permission, reason required, disabled when `ADMIN_AUDIT_RETENTION_DAYS=0`).
  - CLI prune: `bin/prune_admin_audit.dart`.
- Prune implementation (`db.pruneAdminAuditLogs`) drops append-only triggers, deletes rows older than cutoff, recreates triggers. This is intentional but means DB trigger immutability is not absolute against privileged maintenance paths.
- Retention config: `ADMIN_AUDIT_RETENTION_DAYS` default `0` (disabled), max 36500.
- No external audit sink/SIEM integration in code. Structured logs are JSON lines to stdout/stderr when `LOG_FORMAT=json`.

### Immutability posture (realistic)

- **Strong against accidental app-path mutation:** yes (no API update/delete, DB triggers).
- **Strong against external tampering:** only with DB access controls/backups/external copies.
- **Not absolute against privileged DB/operator maintenance:** prune path and direct DB access can remove old rows. Treat audit as security-sensitive operational data.

### Production recommendations

1. **Access control:** restrict DB file/volume access, admin API permissions, and host/backup credentials. Owner-only prune.
2. **Export before prune:** always export (NDJSON preferred) and archive off-host before deletion. Prune is irreversible.
3. **Retention:** set `ADMIN_AUDIT_RETENTION_DAYS` explicitly per policy (e.g. 365) once export/archive exists; keep `0` until ops process is ready.
4. **External sink/SIEM (preferred):** ship JSON request/app logs to centralized logging; add periodic audit export delivery to object storage/SIEM. Since in-app SIEM push is not implemented, use external log shipping / scheduled export job.
5. **Tamper evidence (future):** add hash-chain fields (`prev_hash`, `entry_hash`) and export checksum verification if compliance requires stronger evidence.
6. **Do not weaken metadata rules:** audit metadata must remain allowlisted/sanitized and free of secrets/ciphertext.

### Audit ops checklist

- [ ] `ADMIN_AUDIT_RETENTION_DAYS` set intentionally.
- [ ] Prune runbook requires export+checksum+off-host archive before delete.
- [ ] `audit.export` and `audit.prune` actions monitored.
- [ ] DB backups include `admin_audit_log`.
- [ ] Central log/SIEM receives app logs; audit exports stored append-only externally.

## 5. Admin MFA encryption key rotation

### Current state (code)

- TOTP secrets are encrypted at rest when `ADMIN_MFA_ENCRYPTION_KEY` is configured (`AdminSecretCipher`, AES-256-GCM, `v1:` payload).
- Key parsing: base64/base64url, must decode to exactly 32 bytes.
- Rotation support:
  - Current key: `ADMIN_MFA_ENCRYPTION_KEY`.
  - Previous keys: `ADMIN_MFA_ENCRYPTION_KEY_PREVIOUS` (comma-separated, ordered as configured). Requires current key to be set.
  - Decrypt tries current key first, then previous keys. `usedFallbackKey` is reported.
  - `MaybeAdminSecretCipher` fail-safe: encrypted value with missing/wrong key decrypts to empty string (MFA remains enabled state but verification fails closed).
- Re-encrypt tool: `bin/reencrypt_admin_mfa_secrets.dart [--dry-run]`.
  - Scans `admin_users.mfa_secret` and `mfa_pending_secret`.
  - Re-encrypts values decrypted via fallback key or legacy plaintext when encryption is enabled.
  - Skips undecryptable encrypted rows (does not overwrite) and exits non-zero on failures.
  - Prints counts/ids only; no secrets.

### Rotation procedure (operational)

Preconditions:
- Inventory where secrets are stored (GitHub Actions secrets / deploy env / secret manager).
- Confirm DB backup is recent and restorable.
- Maintenance window not strictly required, but avoid concurrent admin MFA changes.

Steps:
1. **Generate new 32-byte key** securely (random, base64-encoded). Never commit to git.
2. **Stage secrets:** set `ADMIN_MFA_ENCRYPTION_KEY` = new key; set `ADMIN_MFA_ENCRYPTION_KEY_PREVIOUS` = old current key (or old,current-1,... if needed).
3. **Deploy/restart** backend with both vars. Startup validates key format.
4. **Verify login/MFA flows** for an admin with existing MFA (decryption via fallback should work).
5. **Run re-encrypt dry run:**
   - `dart run bin/reencrypt_admin_mfa_secrets.dart --dry-run`
6. **Run re-encrypt for real:** same command without `--dry-run`.
7. **Verify**: dry-run reports no pending migrations; sample MFA login works.
8. **Remove old key** from `ADMIN_MFA_ENCRYPTION_KEY_PREVIOUS` after confirmation window.
9. **Record rotation** in ops log/change ticket (date, actor, scope; no key material).

Rollback:
- If new deployment fails before data rewrite: restore previous env (old key as current).
- If undecryptable rows reported: do not remove previous key; investigate key provenance/DB corruption; use admin MFA reset flow only as last resort (security event, audited).

### Key-handling rules

- Store keys only in secret manager / CI-CD secrets / runtime env.
- Never log key values, lengths beyond validation errors, or derived material.
- Rotate on suspected exposure, operator offboarding (if shared), or periodic policy.
- Keep at least one tested backup and a break-glass owner recovery path before rotation.

## 6. WebAuthn RP/origin config per environment

### Current state (code)

- Feature gate: `ADMIN_PASSKEYS_ENABLED` default false.
- Required when enabled: `ADMIN_RP_ID` and `ADMIN_ORIGINS`.
- `ADMIN_RP_ID` must be host-only (no scheme/port/path). Used as RP ID and stored in challenges; verification compares SHA-256(rpId) to authenticatorData rpIdHash.
- `ADMIN_ORIGINS` is comma-separated explicit origins. Validation:
  - must be valid http/https origins, no userinfo, no fragment/query, path empty or `/`.
  - in production (`APP_ENV=production|prod`) every origin must be `https`.
- Registration/auth options use `config.adminPasskeyOrigins.first` as `origin` when creating challenges; verification accepts any configured origin in `allowedOrigins`.
- Passkey service enforces: type (`webauthn.create`/`webauthn.get`), challenge equality, origin allowlist, `crossOrigin` must not be true, RP ID hash, UP+UV required, ES256 (`-7`) only, attestation `none` for registration, credential ownership/revocation, sign-count regression rules.
- `ADMIN_PASSKEY_RP_NAME` default `Cotton Admin`.
- Challenge TTL: `ADMIN_PASSKEY_CHALLENGE_TTL_SECONDS` default 300 (60-600).
- Passwordless flag exists: `ADMIN_PASSKEY_PASSWORDLESS_ENABLED` default false (preview; keep disabled unless full passwordless flow/policy is intentionally enabled and tested).

### Environment matrix

| Environment | `ADMIN_RP_ID` | `ADMIN_ORIGINS` | Notes |
|---|---|---|---|
| Local dev | `localhost` | `http://localhost:<admin-ui-port>` (and optionally `http://127.0.0.1:<port>` only if explicitly needed) | HTTP allowed only for localhost dev. Prefer one origin to avoid challenge/origin ambiguity. |
| Staging | `staging-admin.example.com` | `https://staging-admin.example.com` | Separate RP ID from prod; passkeys are not portable across RP IDs. |
| Production | `admin.example.com` | `https://admin.example.com` | HTTPS required by config. No wildcard, no extra origins by default. |

### Rules / cautions

- Keep `ADMIN_ORIGINS` aligned with actual admin UI origin and CORS allowlist (`CORS_ORIGIN` is separate). Mismatch causes passkey verification failure or browser CORS failure.
- Do not use wildcard origins. Do not include end-user app origins unless intentionally same origin and security-reviewed.
- Changing RP ID invalidates existing passkeys (WebAuthn RP binding). Treat as migration: re-register passkeys under new RP; keep old environment/RP active during transition.
- If multiple origins are configured, understand current code creates challenges with `adminPasskeyOrigins.first`; verification allows the set. Prefer a single canonical origin per environment.
- Ensure reverse proxy serves admin UI on the exact configured origin (scheme/host/port).

## 7. Safe production env defaults / checklist

### Recommended production baseline

- `APP_ENV=production`
- `ADMIN_CONSOLE_ENABLED=true` only when admin UI/ops are ready; otherwise false.
- `CORS_ORIGIN=https://app.example.com[,https://admin.example.com]` explicit allowlist (no `*`).
- `TRUST_PROXY=true` only behind trusted proxy; proxy strips/sets forwarded headers.
- `LOG_FORMAT=json`
- `METRICS_TOKEN=<random secret>` (protect `/metrics`).
- `RATE_LIMIT_STORE=redis`, `RATE_LIMIT_FAIL_OPEN=false` after Redis reliability is proven (or true with compensating WAF+alerts).
- `REDIS_URL=rediss://...` (managed, authenticated, private network).
- `ADMIN_MFA_REQUIRED=true` (config default is false; set true in prod).
- `ADMIN_MFA_ENCRYPTION_KEY=<32-byte base64>` set before MFA/passkey use; keep previous only during rotation.
- `ADMIN_PASSKEYS_ENABLED=true` only with RP/origin/TLS configured.
- `ADMIN_RP_ID=admin.example.com`
- `ADMIN_ORIGINS=https://admin.example.com`
- `ADMIN_PASSKEY_PASSWORDLESS_ENABLED=false` until passwordless flow is fully hardened/tested.
- `ADMIN_AUDIT_RETENTION_DAYS` set per policy (non-zero) after export/archive runbook is in place.

### Operational checklist

- [ ] DB backups run (`sqlite3 .backup` preferred), stored off-host, restore drills tested.
- [ ] Restore process stops server and removes WAL/SHM sidecars (`restore_db.ps1`).
- [ ] Redis (if used) has auth/TLS, persistence/HA per need, and monitoring.
- [ ] Metrics scraped/alerted: 401/403/429 spikes, `rate_limit_store_errors`, `request_timeouts`, admin audit failures/denials.
- [ ] Audit export job/runbook exists; prune disabled or controlled.
- [ ] MFA key rotation runbook tested with dry-run.
- [ ] Admin bootstrap credentials rotated/disabled after initial owner setup; bootstrap secrets not left in long-lived env unless needed.
- [ ] No reverse-proxy path exposes admin endpoints without intended controls.

## 8. Known gaps / follow-ups (infra)

- No Postgres implementation/migration framework despite `DATABASE_URL` placeholder.
- Rate limiter is fixed-window only (no distributed token bucket/sliding window, no per-account limiter in middleware except admin MFA lockout in DB).
- Audit export is on-demand endpoint/CLI-style data pull; no built-in scheduled external delivery or SIEM push.
- Prune requires trigger drop/recreate inside DB method (privileged maintenance); add explicit maintenance audit/guardrails around operator use.
- `isReady()` is a hardcoded table list; must be updated whenever schema grows (currently includes admin tables).
- `.env.example` currently lacks admin/passkey/MFA/audit env vars; config.dart is the source of truth.
- Passwordless passkey flag exists but full passwordless hardening/policy is still phase-2 work (see full backend spec).

## Summary

- Stay on SQLite only for single-node, low-volume admin operations; plan Postgres before multi-instance or heavy audit concurrency.
- Use Redis rate-limit store for multi-instance and set `TRUST_PROXY` only behind trusted header-sanitizing proxies.
- Treat audit as append-only operational evidence: DB triggers help, but exports/backups/access controls are the real immutability boundary; prune is privileged and destructive.
- Rotate `ADMIN_MFA_ENCRYPTION_KEY` with previous-key overlap and `reencrypt_admin_mfa_secrets.dart --dry-run`/real run; never log secrets.
- Configure WebAuthn with exact per-environment RP ID/origin pairs (HTTPS in prod), and keep passwordless disabled until fully hardened.

## Appendix A. Container / CD / Cloudflare Tunnel notes (backend)

This appendix is backend-specific deployment guidance for Docker-based CD behind a Cloudflare Tunnel.

- **Env source:** process environment variables take precedence; `.env` is loaded as a local fallback from the working directory (`loadDotEnv()`). In containers, prefer injected env vars / env file mounted by the deploy platform.
- **Deploy example:** see `deploy/.env.backend.example` (backend container env template). Keep real secrets in GitHub/host secrets, not git.
- **Listen/bind:** server binds `0.0.0.0:$PORT` (`InternetAddress.anyIPv4`). Set `PORT` (default `3000`).
- **Healthchecks (no auth):**
  - Liveness: `GET /health` -> `200` JSON `{"status":"ok","service":"cotton-backend"}` (no DB dependency).
  - Readiness: `GET /ready` -> `200` when DB is open and required schema is present; `503` otherwise. Suitable for container readiness checks.
  - `GET /metrics` is safe counters only but may require `Authorization: Bearer $METRICS_TOKEN` when configured.
- **Cloudflare Tunnel / reverse proxy:** run with `TRUST_PROXY=true` only when tunnel/ingress overwrites forwarded headers; set explicit `CORS_ORIGIN` allowlist (no `*` in production). Cloudflared should target the backend service port (e.g. `http://backend:3000`).
- **SQLite volume:** `DB_PATH` must point to a persistent mounted volume (recommended `/data/cotton_backend.db`). The parent directory must exist before startup; SQLite will not create missing parent dirs. Back up with `sqlite3 .backup` while quiesced (see `scripts/backup_db.ps1`).
- **Runtime image:** the `sqlite3` Dart package requires a compatible native SQLite shared library in the runtime image (Dockerfile concern). Ensure graceful shutdown works (SIGTERM handled).
- **No-key-recovery invariant:** containerization must not add plaintext/ciphertext-key logging or expose DB volumes publicly.
