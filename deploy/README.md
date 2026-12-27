# Cotton production deploy (Docker + Cloudflare Tunnel)

This folder contains the production runtime (`docker-compose.prod.yml`) and the **automatic CD watcher**.

## Model (token-only, no SSH)

- **GitHub Actions (`.github/workflows/cd.yml`)** builds and pushes GHCR images on push to `prod` (and other configured refs).
  - Immutable tag: `sha-<short>` (used for deterministic deploy/rollback)
  - Moving channel tag (prod branch): `prod` (watched by the host)
- **Host autodeploy watcher (`deploy/autodeploy.sh`)** polls GHCR for a new `prod` channel image, resolves it to the immutable `sha-*` tag, updates `deploy/.env` `IMAGE_TAG`, runs `docker compose pull/up`, health-checks, and **auto-rolls back** to the previous `IMAGE_TAG` on failure.
- **Cloudflare Tunnel** runs on-host with `TUNNEL_TOKEN` (no SSH, no inbound admin port).

## One-time host setup

```bash
# 1) Place repo/deploy bundle on host (example: /opt/cotton)
mkdir -p /opt/cotton && cd /opt/cotton
# copy deploy/ (docker-compose.prod.yml, .env.example, autodeploy.sh, systemd/*, ...)

# 2) Create runtime env (secrets live only here)
cp deploy/.env.example deploy/.env
chmod 600 deploy/.env
# edit deploy/.env: GHCR_NAMESPACE, TUNNEL_TOKEN, CORS_ORIGIN, secrets...
# IMAGE_TAG will be managed by autodeploy (initial value can be a known sha-*).

# 3) (optional, only for private GHCR) login or set GHCR_USERNAME/GHCR_READ_TOKEN in deploy/autodeploy.env
# echo '<ghcr-read-token>' | docker login ghcr.io -u '<github-user>' --password-stdin

# 4) First deploy (manual)
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env pull
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env up -d --remove-orphans

# 5) Install automatic deploy watcher (systemd timer)
sudo cp deploy/systemd/cotton-autodeploy.service /etc/systemd/system/
sudo cp deploy/systemd/cotton-autodeploy.timer /etc/systemd/system/
# if your path is not /opt/cotton, edit WorkingDirectory/ExecStart/EnvironmentFile in the service
sudo systemctl daemon-reload
sudo systemctl enable --now cotton-autodeploy.timer

# 6) Verify
systemctl status cotton-autodeploy.timer --no-pager
systemctl list-timers --all | grep cotton
journalctl -u cotton-autodeploy.service -n 100 --no-pager
```

## How automatic CD works (end-to-end)

1. Push/merge to `prod` -> GitHub Actions builds APK + images, pushes `sha-<short>` and moving `prod` tags to GHCR.
2. Host `cotton-autodeploy.timer` runs `deploy/autodeploy.sh` every 5 minutes (configurable).
3. Script pulls the `prod` channel images, resolves the immutable `sha-*` tag from the image label.
4. If tag differs from current `IMAGE_TAG` in `deploy/.env`, script:
   - records previous tag
   - updates `IMAGE_TAG=<new-sha>` in `deploy/.env`
   - runs `docker compose pull` + `docker compose up -d --remove-orphans`
   - waits for container health + endpoint checks (`/health`, `/ready`, `/healthz`)
5. If health checks fail, script restores previous `IMAGE_TAG` in `deploy/.env` and rolls back with `compose up -d`.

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
journalctl -u cotton-autodeploy.service -n 200 --no-pager

# Force a deploy check now
sudo systemctl start cotton-autodeploy.service

# Manual deploy to a specific immutable tag
# edit deploy/.env IMAGE_TAG=sha-xxxxxxx (or vX.Y.Z)
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env pull
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env up -d --remove-orphans
```

## Rollback

- **Automatic:** on failed health checks, autodeploy restores previous `IMAGE_TAG` and re-applies it.
- **Manual:** set `IMAGE_TAG=<previous sha-tag>` in `deploy/.env`, then run `docker compose ... pull && docker compose ... up -d --remove-orphans`.
- State/history: `deploy/.autodeploy.state` (last/previous tag, status, timestamp).

## Notes

- No `DEPLOY_SSH_*` secrets are used.
- `TUNNEL_TOKEN` stays host-only in `deploy/.env`; cloudflared container receives only that token.
- The watcher deploys immutable sha tags (not floating `prod`) for deterministic rollback.
- If GHCR packages are private, configure GHCR credentials on host (docker login or `deploy/autodeploy.env`).