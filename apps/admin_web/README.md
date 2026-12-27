# Cotton admin web

The console for the people who run a Cotton server: is the service healthy, did
a verification email fail, find a user, stop a compromised account, see who did
what. It talks to the backend's `/admin/v1/*` API.

It shows account details only. Notes and keys are encrypted on the users'
devices; the API does not return them, and nothing here may ask for them.

A static site without a build step or dependencies: plain HTML, CSS and ES
modules. In production it is at `https://<host>/admin/`: the landing page's nginx
strips `/admin/` and passes the rest to this container, and sends `/admin/v1/` to
the backend. Everything in `index.html` is therefore a relative address.

## Files

| Path | What it is |
|---|---|
| `index.html` | The only page. Places in the console come after the `#`. |
| `assets/app.js` | Frame, navigation, session start and end |
| `assets/api.js` | API calls, error texts, the session token |
| `assets/ui.js` | Shared parts: fields, tables, states, the confirmation dialog |
| `assets/views/` | One file per screen |
| `assets/mfa.js`, `password.js`, `webauthn.js`, `qr.js` | Two-step sign-in, password form, passkeys, QR codes drawn locally |
| `assets/audit-text.js` | Turns audit entries into sentences. Add new audit actions here. |
| `docker/fingerprint.sh` | Puts a content hash in the asset addresses |
| `test/` | Tests for the parts without a DOM |

## Run locally

```powershell
cd apps/backend
$env:ADMIN_CONSOLE_ENABLED='true'
$env:ADMIN_BOOTSTRAP_USERNAME='owner'
$env:ADMIN_BOOTSTRAP_PASSWORD='change-this-password-123'
$env:ADMIN_MFA_ENCRYPTION_KEY='...'   # openssl rand -base64 32
$env:CORS_ORIGIN='http://127.0.0.1:8787'
dart run bin/server.dart
```

```powershell
cd apps/admin_web
python -m http.server 8787 --bind 127.0.0.1
```

Open `http://127.0.0.1:8787`, and under "Developer settings" set the API address
to `http://127.0.0.1:3000`. That field only exists on localhost.

Tests: `node --test test/`

## Rules

- **Server data is never markup.** Build elements with `h()` from `ui.js`; do not
  use `innerHTML`.
- **The CSP stays `'self'` only.** No inline script or style, no fonts or scripts
  from elsewhere. Set a computed size with `element.style`, not a `style` attribute.
- **The token stays in `sessionStorage`.** Never log it, or codes, or passwords.
  The QR code for two-step sign-in is drawn here so that its secret never leaves
  the browser.
- **The server decides what is allowed.** The console hides what the admin's
  `permissions` do not include, and still handles a refusal.
- **Sign-in never says which part was wrong**, or whether an account exists.

## Caching

Cloudflare lets browsers keep `.js` files for hours, whatever nginx says. The
Docker build therefore renames `assets/` to `assets.<hash>/`, where the hash
covers every file in it, and updates `index.html`. Modules import each other by
relative path, so nothing else changes. The build fails when a referenced file is
missing. `index.html` is never stored; the hashed folder may be kept forever.
