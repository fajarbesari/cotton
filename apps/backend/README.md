# cotton-backend (Dart scaffold)

Minimal Dart backend scaffold for the Cotton monorepo (`apps/backend`).

## Status
Initial scaffold (not production-ready). `GET /health` works; auth and encryptbox endpoints are structured placeholders that return `501 Not Implemented` (with basic request validation).

## Security: ciphertext-only (E2E encryption constraint)
Cotton stores encrypted notes ("encrypt boxes"). The backend is **ciphertext-only** and must **not** receive or store:

- plaintext note bodies
- PINs
- raw decryption secret keys

The client encrypts/decrypts locally. The server stores/syncs only **encrypted payload + metadata** (e.g. `cipherText`, `nonce`, `mac`, `algorithm`, timestamps/flags).

`secretKey` is intentionally **not** part of the sync DTO. The current mobile app stores a `secretKey` locally in its DB row; a sync-safe key design must be decided before any production sync implementation (do not upload raw local secret keys).

The scaffold rejects requests that include forbidden fields such as `secretKey`, `plaintext`/`plainText`, `note`, or `pin` on encryptbox payloads.

## Stack
- Dart (console server)
- [`shelf`](https://pub.dev/packages/shelf) + [`shelf_router`](https://pub.dev/packages/shelf_router)

## Endpoints
- `GET /health` — health check (200)
- `POST /api/auth/register` — placeholder (501)
- `POST /api/auth/login` — placeholder (501)
- `POST /api/auth/logout` — placeholder (501)
- `GET /api/encryptboxes` — placeholder list (200, empty)
- `POST /api/encryptboxes` — placeholder create (validates ciphertext-only DTO, 501)
- `PUT /api/encryptboxes/:id` — placeholder update (501)
- `DELETE /api/encryptboxes/:id` — placeholder delete (501)

## Configuration
Environment variables (process env takes precedence):

- `PORT` (default: `3000`)
- `CORS_ORIGIN` (default: `*`)
- `DATABASE_URL` (optional, reserved)
- `JWT_SECRET` (optional, reserved)

For local dev, copy `.env.example` to `.env`:

```bash
cp .env.example .env
```

The server loads `.env` (simple `KEY=VALUE` parser) as a local fallback; real process environment variables override it.

## Run
From `apps/backend`:

```bash
dart pub get
dart run bin/server.dart
```

The server listens on `http://0.0.0.0:3000` by default.

Quick check:

```bash
curl http://localhost:3000/health
```

## Next implementation steps
1. Choose DB (e.g. Postgres) and add migrations/schema for users + encryptboxes.
2. Implement auth (password hashing, sessions/JWT) with secure defaults; keep note decryption secrets out of auth flows.
3. Add auth middleware and per-user ownership checks.
4. Implement encryptbox CRUD/sync with conflict strategy (ciphertext + metadata only).
5. Align with mobile app encryption/sync model (key handling decision required before syncing secrets).
6. Add integration tests for route validation and the ciphertext-only contract.
