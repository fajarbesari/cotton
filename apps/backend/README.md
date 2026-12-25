# cotton-backend (Dart)

Ciphertext-only backend for the Cotton monorepo (`apps/backend`).

## Status
Local-first sync scaffold with production-oriented hardening basics. Still single-node (SQLite) and not a full production deployment.

Production-hardening baseline (this step): JSON body size limits, trust-proxy-aware rate limiting with separate auth/data policies, configurable CORS allowlist, basic security headers, request IDs, and `/ready` readiness check.

## Security: ciphertext-only (E2E encryption constraint)
The backend is **ciphertext-only** and must **not** receive or store:

- plaintext note bodies
- PINs
- raw decryption secret keys

The client encrypts/decrypts locally. The server stores/syncs only **encrypted payload + metadata** (`cipherText`, `nonce`, `mac`, `algorithm`, timestamps/flags).

`secretKey` is intentionally **not** part of any sync DTO. The backend rejects requests containing forbidden fields such as `secretKey`/`secret_key`, `plaintext`/`plainText`, `note`, `message`, `pin`, or `key`.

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
- Revocation endpoints:
  - `POST /api/auth/sessions/revoke-current` (auth)
  - `POST /api/auth/sessions/revoke-all` (auth)
  - `POST /api/auth/sessions/<id>/revoke` (auth)
  - `GET /api/auth/sessions` (auth, device/session list)

## Sync model
- Delta pull: `GET /v1/sync/pull?since=<iso8601>&limit=`
- Delta push: `POST /v1/sync/push` with `{ "items": [ ... ] }`
- Also available under `/api/sync/*`.
- Conflict resolution: **last-write-wins (LWW)** by `updatedAt` (server authoritative on tie/ownership). Server rejects stale/older writes as conflicts and returns the current server record.
- Tombstones (`deletedAt`) are synced.
- Pagination: `limit` (max 500) + `nextSince`/`hasMore`.
- ID strategy: client-provided string IDs (UUID recommended) for sync-friendly stable identity; legacy non-UUID string IDs are accepted for compatibility.

## Endpoints
- `GET /health` (liveness)
- `GET /ready` (readiness: DB open + required schema present)
- `POST /api/auth/register`
- `POST /api/auth/login`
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
- `GET /v1/sync/pull?since=&limit=` (auth)
- `POST /v1/sync/push` (auth)

## Configuration
Environment variables (process env takes precedence, `.env` local fallback):

- `PORT` (default `3000`)
- `CORS_ORIGIN` (default `*`; comma-separated allowlist supported, e.g. `https://app.example.com,https://admin.example.com`)
- `DB_PATH` (default `cotton_backend.db`)
- `BODY_LIMIT_BYTES` (default `262144` / 256 KiB; max JSON request body bytes; oversized requests return 413)
- `TRUST_PROXY` (default `false`; only when `true` are `X-Forwarded-For` / `X-Real-IP` trusted for rate-limit client IP)
- `RATE_LIMIT_MAX` (default `120`, default/other bucket)
- `RATE_LIMIT_WINDOW_SECONDS` (default `60`)
- `RATE_LIMIT_AUTH_MAX` (default `30`, auth bucket)
- `RATE_LIMIT_AUTH_WINDOW_SECONDS` (default `RATE_LIMIT_WINDOW_SECONDS`)
- `RATE_LIMIT_SYNC_MAX` (default `RATE_LIMIT_MAX`, sync/data bucket: `/api/sync*`, `/v1/sync*`, `/api/encryptboxes*`)
- `RATE_LIMIT_SYNC_WINDOW_SECONDS` (default `RATE_LIMIT_WINDOW_SECONDS`)
- `DATABASE_URL` (reserved)

## Run
```bash
dart pub get
dart run bin/server.dart
```

## Backup / migration notes
- SQLite DB is a single file (`DB_PATH`); for backup, stop writes or use SQLite backup API / `.backup` while server is quiesced.
- Schema migrations are lightweight and additive at startup (new columns/indexes, null `updated_at` normalization).
- Password hash format is versioned (PHC string for Argon2id); legacy hashes remain verifiable and are upgraded on successful login.
- For production, move to managed Postgres, external secret/config management, structured audit logging, distributed rate limiting, and TLS/reverse-proxy deployment.
