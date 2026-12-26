# Cotton Admin Web (MVP)

Separate static admin console for Cotton backend (`/admin/v1/*`).

## What it is
- Desktop-first static web app (no build step, no dependencies).
- Metadata-only operator console: overview/health, user lookup/detail, disable/enable/revoke sessions, audit log, admin-user MFA reset (owner), and self MFA management.
- **Never shows note plaintext/ciphertext or key material.** Backend also does not expose them.

## Run locally
1. Start backend with admin enabled:
   ```powershell
   cd apps/backend
   $env:ADMIN_CONSOLE_ENABLED='true'
   $env:ADMIN_BOOTSTRAP_USERNAME='owner'
   $env:ADMIN_BOOTSTRAP_PASSWORD='change-this-password-123'
   $env:ADMIN_MFA_ENCRYPTION_KEY='...' # base64 32-byte key (store in GitHub Secrets for deploy)
   dart run bin/server.dart
   ```
2. Serve this folder (any static server), e.g.:
   ```powershell
   cd apps/admin_web
   python -m http.server 8787
   ```
3. Open `http://127.0.0.1:8787` and set API base URL to `http://127.0.0.1:8080`.

## CORS
Because this is a separate origin, configure backend `CORS_ALLOWED_ORIGINS` to include the admin web origin (e.g. `http://127.0.0.1:8787`).

## Security notes
- Keep `ADMIN_CONSOLE_ENABLED=false` in production until MFA/policy/hardening are in place.
- Use HTTPS, strong bootstrap password, enable MFA (`ADMIN_MFA_REQUIRED=true` after enrollment), and keep `ADMIN_MFA_ENCRYPTION_KEY` in GitHub Secrets / secret manager.
- Admin API is metadata-only by design; do not add endpoints that return note content or key material.
