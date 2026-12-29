# cotton-backend (Dart)

Ciphertext-only backend for the Cotton monorepo (`apps/backend`).

## Status
Local-first sync scaffold with production-oriented hardening basics. Still single-node by default (SQLite) and not a full production deployment.

Implemented hardening: JSON body size limits, trust-proxy-aware rate limiting with pluggable store (in-memory or Redis), configurable CORS allowlist, basic security headers, request IDs, structured JSON logging option, basic safe metrics endpoint, request timeout, graceful shutdown, and `/ready` readiness check.

## Security: ciphertext-only (E2E encryption constraint)
The backend is **ciphertext-only** and must **not** receive or store:

- plaintext note bodies
- PINs
- raw decryption secret keys (AMK/DEK/password/secretKey)

The client encrypts/decrypts locally. The server stores/syncs only **encrypted payload + metadata** (`cipherText`, `nonce`, `mac`, `algorithm`, timestamps/flags) and encrypted key-bundle metadata (`amk_nonce`, `amk_cipher_text`, `amk_mac`, KDF params).

Forbidden fields (e.g. `secretKey`, `plaintext`/`note`, `pin`, `key`, `amk`, `dek`, `password`) are rejected.

## Stack
- Dart (console server)
- `shelf` + `shelf_router`
- SQLite (`sqlite3` package, WAL mode)

## Auth & session model
- Password KDF: **Argon2id** (PHC-encoded, versioned/self-describing params).
- Legacy login verification is supported for migration from older `pbkdf2-sha256$...` and legacy `sha256(salt:password)` hashes; on successful legacy login the password hash is rehashed to Argon2id.
- Access token: random bearer token, stored server-side as SHA-256 hash, short TTL (15 min).
- Refresh token: random token, stored as SHA-256 hash, long TTL (30 days), **rotated on every refresh** (old token revoked with `replaced_by` link).
- Refresh reuse detection: replay of a revoked+replaced refresh token revokes the session.
- Per-device session records: `sessionId`, optional `deviceId`/`deviceName`, last-seen, revoked state.
- Logout revokes the current session and associated refresh token(s).

## Sync model
- Delta pull: `GET /v1/sync/pull?since=<iso8601>&sinceId=<id>&limit=` (also `cursor=`) 
- Pulls are ordered by server arrival time (`received_at`), so changes uploaded late by an offline device still reach everyone. Treat `nextSince`/`nextCursor` as opaque; do not build them from `updatedAt`.
- Delta push: `POST /v1/sync/push` with `{ "items": [ ... ] }`
- Also available under `/api/sync/*`.
- Conflict resolution: **last-write-wins (LWW)** by `updatedAt` (server authoritative on tie). Server rejects stale/older writes as conflicts and returns the current server record.
- If an ID belongs to another user, the conflict has `reason: ownership_conflict` and no `server` record; the client should retry under a new ID.
- Tombstones (`deletedAt`) are synced.
- Pagination: `limit` (max 500) + `nextSince`/`nextId`/`nextCursor`/`hasMore`.
- ID strategy: client-provided string IDs (UUID recommended); legacy non-UUID string IDs accepted.

## Key bundle lifecycle (ciphertext-only)
- `GET /api/keys/bundle` returns the user's encrypted AMK bundle metadata.
- `PUT /api/keys/bundle` upserts encrypted bundle metadata only.
- `GET /api/settings?after=<revision>` returns the user's profile settings (PIN, name, avatar) that changed since then. The device encrypts them; the server cannot read them.
- `PUT /api/settings/<pin|name|avatar>` stores one of them. Last write wins; an older one gets a 409 with the newer one.
- **Password-change rewrap**: same `version`, new KDF params/salt and newly wrapped `amk_*` ciphertext (client rewraps locally; server stores ciphertext only).
- **AMK rotation**: `version` must increment by exactly 1, `previous_version` must equal current version; server records `rotated_at` (or accepts client-provided ISO timestamp).
- Version downgrades are rejected (`409`).
- Server never accepts/stores raw AMK/DEK/KEK/password.

## Endpoints
- `GET /health` (liveness)
- `GET /ready` (readiness: DB open + required schema present)
- `GET /metrics` (safe counters only; optional bearer token via `METRICS_TOKEN`)
- `GET /api/app/android/latest` (public; `version`, `build` and `url` of the newest Android app, 404 `no_release` when there is none)
- `POST /api/auth/register` (`email` and `password`; 400 `invalid_email`, 409 `email_taken`; older apps send the email as `username`)
  - With email verification on, it answers 202 with a `verificationId` instead of creating the account. The request must include `"emailVerification": true`, otherwise 403 `verification_required`. Also 429 `code_recently_sent`, 503 `email_unavailable`.
- `POST /api/auth/register/verify` (`verificationId`, `code`; creates the account and signs in; 400 `invalid_code`, 410 `code_expired`)
- `POST /api/auth/register/resend` (`verificationId`; 410 `registration_expired`, 429 `code_recently_sent`)
- `POST /api/auth/login` (`email`, or `username` for accounts from before email sign-in; the answer has `user.email`, null for those accounts)
- `POST /api/auth/refresh`
- `POST /api/auth/logout`
- `GET /api/auth/sessions` (auth)
- `POST /api/auth/sessions/revoke-current` (auth)
- `POST /api/auth/sessions/revoke-all` (auth)
- `POST /api/auth/sessions/<id>/revoke` (auth)
- `GET /api/encryptboxes` (auth)
- `POST /api/encryptboxes` (auth)
- `GET /api/encryptboxes/:id` (auth)
- `PUT /api/encryptboxes/:id` (auth)
- `DELETE /api/encryptboxes/:id` (auth, soft delete)
- `GET /api/keys/bundle` (auth)
- `PUT /api/keys/bundle` (auth)
- `GET /api/settings` (auth)
- `PUT /api/settings/<name>` (auth)
- `GET /v1/sync/pull?since=&sinceId=&limit=&cursor=` (auth)
- `POST /v1/sync/push` (auth)

## Admin console (`/admin/v1`, off by default)
Separate accounts, sessions and roles (`owner`, `ops`, `support_readonly`, `auditor`). It shows metadata only: never note content, keys, hashes, codes or MFA secrets. Every change needs a `reason` and writes an audit entry, except on the admin's own account.

- `ADMIN_BOOTSTRAP_USERNAME` / `ADMIN_BOOTSTRAP_PASSWORD` create the first owner at startup. They do nothing once an owner exists.
- An admin whose password was chosen by somebody else (bootstrap, create, reset) must change it first: other calls answer 403 `password_change_required`. With `ADMIN_MFA_REQUIRED=true` they must then enrol MFA: 403 `mfa_required`.
- `POST /admin/v1/me/password` (`current_password`, `new_password`, `otp` with MFA) keeps the current session and revokes the others.
- `POST /admin/v1/auth/mfa/enroll` needs `code` (from the authenticator or a recovery code) when MFA is already on.
- `GET /admin/v1/overview` holds aggregates; `version` is `IMAGE_TAG`, and the email counters start at zero with every start.
- `GET /admin/v1/registrations/pending` lists sign-ups waiting for their email code under ids that work only in the console; `POST .../<id>/cancel` removes one.

Turning it on in production, the first sign-in and locked-out owners: see `deploy/README.md`.

## Configuration
Environment variables (process env takes precedence, `.env` local fallback):

- `APP_ENV` (default `development`; `production`/`prod` enables tighter validation)
- `PORT` (default `3000`)
- `CORS_ORIGIN` (default `*`; comma-separated allowlist supported; **must be explicit in production**)
- `DB_PATH` (default `cotton_backend.db`)
- `BODY_LIMIT_BYTES` (default `262144` / 256 KiB; max JSON request body bytes; oversized requests return 413)
- `TRUST_PROXY` (default `false`; only when `true` are `CF-Connecting-IP` / `X-Forwarded-For` / `X-Real-IP` trusted for rate-limit client IP)
- `REQUEST_TIMEOUT_SECONDS` (default `30`, `0` disables; timeout returns 504)
- `LOG_FORMAT` (`text` default, or `json` for structured JSON lines to stdout/stderr; no secrets/bodies/tokens/ciphertext)
- `METRICS_TOKEN` (optional bearer token for `GET /metrics`; if unset, endpoint returns safe counters only)
- `RATE_LIMIT_STORE` (`memory` default, or `redis` for multi-instance-safe fixed-window counters)
- `REDIS_URL` (required when `RATE_LIMIT_STORE=redis`, e.g. `redis://:password@127.0.0.1:6379/0`)
- `RATE_LIMIT_KEY_PREFIX` (default `cotton:rl`)
- `RATE_LIMIT_FAIL_OPEN` (default `true`; when Redis/store errors, allow requests but log/error-count)
- `RATE_LIMIT_MAX` / `RATE_LIMIT_WINDOW_SECONDS` (default bucket)
- `RATE_LIMIT_AUTH_MAX` / `RATE_LIMIT_AUTH_WINDOW_SECONDS` (auth bucket)
- `RATE_LIMIT_SYNC_MAX` / `RATE_LIMIT_SYNC_WINDOW_SECONDS` (sync/data bucket)
- `RESEND_API_KEY` / `EMAIL_FROM` (set both to verify the email of new accounts through [Resend](https://resend.com); `EMAIL_FROM` looks like `Cotton <noreply@example.com>` and must use a domain verified there; each send logs `verification_email_accepted` with the `resend_id` to look up under Emails in Resend, or `verification_email_failed` with the reason)
- `EMAIL_LOG_CODES` (default `false`; verifies emails but prints the codes instead of sending them; refused in production)
- `RATE_LIMIT_EMAIL_MAX` / `RATE_LIMIT_EMAIL_WINDOW_SECONDS` (default `20` / `3600`; requests per client that send an email)
- `ADMIN_CONSOLE_ENABLED` (default `false`; in production the server refuses to start with it on unless the next two are set)
- `ADMIN_MFA_REQUIRED` (default `false`) and `ADMIN_MFA_ENCRYPTION_KEY` (32 bytes in base64; encrypts authenticator secrets; `ADMIN_MFA_ENCRYPTION_KEY_PREVIOUS` holds older keys during a rotation)
- Other `ADMIN_*` settings: see `.env.example`
- `ANDROID_APP_VERSION` / `ANDROID_APP_BUILD` (set in the image by CD: the Android app released with it, offered to older apps as an update)
- `IMAGE_TAG` (optional; shown as the version in the admin console)
- `DATABASE_URL` (reserved)

## Run
```bash
dart pub get
dart run bin/server.dart
```

## Backup / restore (SQLite)
Use the scripts (stop server / quiesce writes first for safest restore):

```powershell
# Backup (uses sqlite3 .backup when available; falls back to file copy with warning)
powershell -ExecutionPolicy Bypass -File scripts/backup_db.ps1 -DbPath cotton_backend.db -OutDir backups

# Restore (STOP server first)
powershell -ExecutionPolicy Bypass -File scripts/restore_db.ps1 -BackupPath backups\cotton-backend-YYYYMMDD-HHMMSS.db -DbPath cotton_backend.db -Force
```

Manual sqlite3 command (consistent snapshot):
```bash
sqlite3 cotton_backend.db ".backup 'backups/cotton_backend_backup.db'"
```

Notes: prefer `sqlite3 .backup` for WAL-safe snapshots. The restore script removes `-wal`/`-shm` sidecars after copy. For production, store backups off-host and run periodic restore drills (external ops).

## Local Redis (optional, for rate-limit store testing)
For multi-instance-style rate limit behavior, the code supports a Redis-backed fixed-window store. A local Redis helper compose is provided (dev/testing only):

```bash
docker compose -f docker-compose.redis.yml up -d
```

Then set `RATE_LIMIT_STORE=redis` and `REDIS_URL=redis://127.0.0.1:6379/0`. Managed Redis/HA/TLS/auth is an external infra concern.

## Migration / startup notes
- Schema migrations are **additive** at startup (new tables/columns/indexes; legacy `updated_at` normalization).
- `encryptboxes.received_at` is added and backfilled on first start; each device then re-pulls its notes once.
- Existing local DBs are safe to keep; startup applies best-effort `ALTER TABLE ... ADD COLUMN` guards.
- Password hash format is versioned (PHC string for Argon2id); legacy hashes remain verifiable and are upgraded on successful login.
- For production: run behind TLS reverse proxy, set `APP_ENV=production`, set explicit `CORS_ORIGIN`, set `TRUST_PROXY=true` only when behind trusted proxy, configure managed backups, and prefer Redis rate-limit store for multi-instance.

## Tests
```bash
dart pub get
dart analyze
dart test
```
