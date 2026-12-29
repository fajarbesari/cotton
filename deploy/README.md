# Cotton production deploy (Docker + Cloudflare Tunnel)

This folder contains the production runtime (`docker-compose.prod.yml`) and helper scripts. The `CD` workflow deploys it.

## Model

- **GitHub Actions (`.github/workflows/cd.yml`)** runs on every push to `main` and `prod`: it runs all tests, builds the APK, the web app and the images, and pushes the images to GHCR as `sha-<short>`. The backend image knows the version and build number of the APK built with it, so installed apps can offer the update after a deploy.
- **Deploy (`prod` only)**: the workflow connects over SSH through Cloudflare Access, sets `IMAGE_TAG` in `deploy/.env` on the host, starts the new images and checks their health. If that fails, it **restores the previous `deploy/.env`** and starts the previous images.
- **Cloudflare Tunnel** runs on the host with `TUNNEL_TOKEN`. The workflow keeps the public route up to date. No inbound port is open.

## One-time host setup

```bash
# 1) Place repo/deploy bundle on host (example: /opt/cotton)
mkdir -p /opt/cotton && cd /opt/cotton
# copy deploy/ (docker-compose.prod.yml, .env.example, ...)

# 2) Create runtime env (secrets live only here)
cp deploy/.env.example deploy/.env
chmod 600 deploy/.env
# edit deploy/.env: GHCR_NAMESPACE, TUNNEL_TOKEN, CORS_ORIGIN, secrets...
# IMAGE_TAG will be managed by the CD workflow (initial value can be a known sha-*).

# 3) (optional, only for private GHCR)
# echo '<ghcr-read-token>' | docker login ghcr.io -u '<github-user>' --password-stdin

# 4) First deploy (manual)
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env pull
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env up -d --remove-orphans

# 5) Verify
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env ps
```

## GitHub settings

Under Settings > Secrets and variables > Actions:

| Secret | Value |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | The release keystore in base64 |
| `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, `ANDROID_KEY_ALIAS` | Its passwords and alias |
| `CF_ACCESS_CLIENT_ID`, `CF_ACCESS_CLIENT_SCREET` | Cloudflare Access service token (the second name is spelled this way) |
| `CF_ACCESS_SSH_HOST` | Hostname of the SSH application in Cloudflare Access |
| `CF_API_TOKEN_PLUNG`, `CF_ACCOUNT_ID`, `CF_TUNNEL_ID_PLUNG`, `CF_ZONE_ID_PLUNG` | For the public route |
| `DEPLOY_SSH_USER`, `DEPLOY_SSH_PRIVATE_KEY` | SSH sign-in on the host |
| `DEPLOY_SSH_KNOWN_HOSTS` | Recommended: the host's identity, see below |
| `DEPLOY_DIR` | Optional, default `/opt/cotton` |

**Keep a backup of the keystore and its passwords outside GitHub.** Android only installs an update signed with the same key, and GitHub does not show a secret again. The build stops when the APK is signed with another key than `ANDROID_CERT_SHA256` in `cd.yml`.

Without `DEPLOY_SSH_KNOWN_HOSTS` the workflow trusts any host that answers. To pin the host, run this on your own computer in PowerShell, with your SSH sign-in for the server. It reads the server's public host key and stores it as the secret:

```powershell
$k = (ssh USER@SERVER cat /etc/ssh/ssh_host_ed25519_key.pub) -split ' '
"[127.0.0.1]:2222 $($k[0]) $($k[1])" | gh secret set DEPLOY_SSH_KNOWN_HOSTS
```

The address is `[127.0.0.1]:2222` because the workflow reaches the server through a local tunnel. Set the secret again after the server is reinstalled, or the deploy refuses to connect.

## How a deploy works

1. Merge into `prod` (or run the CD workflow on `prod`). The pull request runs the tests, and the workflow runs them again before it builds.
2. The workflow pushes the `sha-<short>` images and deploys that exact tag.
3. It waits for healthy containers and checks `/health`, `/ready` and `/healthz`.
4. If a check fails, it restores the previous `deploy/.env` and starts the previous images.

The workflow does not copy `docker-compose.prod.yml`. After a change to that file, copy it to `deploy/` on the host before you deploy.

## Admin console

The console is at `https://plung.squidward.fly/admin/`. It is off until you turn it on.

### Turn it on

1. In GitHub, under Settings > Secrets and variables > Actions, set:

   | Kind | Name | Value |
   |---|---|---|
   | Secret | `ADMIN_MFA_ENCRYPTION_KEY` | `openssl rand -base64 32`. Keep a copy: without it nobody can use their authenticator. |
   | Secret | `ADMIN_CONSOLE_USERNAME` | Sign-in name of the first owner: 3 to 64 letters, digits or `. _ @ -` |
   | Secret | `ADMIN_CONSOLE_PASSWORD` | Temporary password: 12 to 128 characters, no spaces, quotes, `$`, `#`, `\` or backticks |
   | Variable | `ADMIN_CONSOLE_ENABLED` | `true` |

2. Deploy: push to `prod`, or run the CD workflow on `prod`.

The deploy checks these values before it changes anything on the host. It then writes them to `deploy/.env` together with `ADMIN_MFA_REQUIRED=true`. If the new version does not become healthy, the whole previous `deploy/.env` is restored. While the variable is not set, a deploy leaves the console as the host has it.

### First sign-in

1. Sign in with the bootstrap name and password.
2. Choose a new password. Nothing else works before that.
3. Set up an authenticator app and store the recovery codes. They are shown once.
4. Delete the secrets `ADMIN_CONSOLE_USERNAME` and `ADMIN_CONSOLE_PASSWORD` in GitHub. The next deploy also removes them from the host. They have no effect once an owner exists.

An authenticator code works once, so the next sign-in needs a newer code than the one used for the setup. Admins that an owner creates, or whose password an owner resets, go through the same steps. Create a second owner early: it is the easiest way back in when one is locked out.

### Turn it off

Set the variable `ADMIN_CONSOLE_ENABLED` to `false` and deploy. `/admin/v1` then answers 404. Admin accounts and the audit log are kept. To do it at once, set `ADMIN_CONSOLE_ENABLED=false` in `deploy/.env` on the host and run `docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env up -d backend`; change the variable too, or the next deploy turns it on again.

### An owner is locked out

- Too many wrong codes: wait 15 minutes (`ADMIN_MFA_LOCK_MINUTES`).
- Authenticator lost: sign in with a recovery code instead of the authenticator code.
- Otherwise another owner can reset the password or MFA under admin users.
- No other owner: use the database on the host. Make a backup first (`deploy/backup-db.sh`), and replace `NAME`.

  ```bash
  DB="docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env exec backend sqlite3 /data/cotton_backend.db"

  # Password known, authenticator lost: the next sign-in sets up MFA again.
  $DB "UPDATE admin_users SET mfa_secret = NULL, mfa_enabled_at = NULL, mfa_last_used_step = NULL, mfa_failed_attempts = 0, mfa_locked_until = NULL WHERE username = 'NAME';"

  # Password lost: remove the only owner, so that the bootstrap owner is created again.
  $DB "PRAGMA foreign_keys = ON; DELETE FROM admin_users WHERE username = 'NAME';"
  ```

  After the second one, set `ADMIN_CONSOLE_USERNAME` and `ADMIN_CONSOLE_PASSWORD` again with a new password and deploy. The audit log stays.

### Rotate the encryption key

Add the old key to `ADMIN_MFA_ENCRYPTION_KEY_PREVIOUS` in `deploy/.env` on the host, then change the `ADMIN_MFA_ENCRYPTION_KEY` secret and deploy. Without the first step the deploy refuses the new key.

## Manual commands

```bash
# Status/logs
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env ps
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env logs --tail=100 backend

# Manual deploy to a specific immutable tag
# edit deploy/.env IMAGE_TAG=sha-xxxxxxx (or vX.Y.Z)
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env pull
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env up -d --remove-orphans
```

## Rollback

- **Automatic:** when a health check fails, the CD workflow restores the previous `deploy/.env` and re-applies it.
- **Manual:** set `IMAGE_TAG=<previous sha-tag>` in `deploy/.env`, then run `docker compose ... pull && docker compose ... up -d --remove-orphans`.

## Notes

- `TUNNEL_TOKEN` stays host-only in `deploy/.env`; cloudflared container receives only that token.
- Deploys use immutable sha tags for a predictable rollback.
- `autodeploy.sh` and `systemd/` are an unused alternative that polls GHCR for a `prod` tag. The CD workflow does not publish that tag, so do not install the timer.
- If GHCR packages are private, configure GHCR credentials on host (docker login).