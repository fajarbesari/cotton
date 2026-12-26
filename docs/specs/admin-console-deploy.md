# Admin Console / Backend Deployment (Docker + GHCR + Cloudflare Tunnel)

- **Status:** Implementation-ready (deployment runbook)
- **Date:** 2026-12-26
- **Scope:** `apps/backend` (Dart shelf, SQLite) + `apps/admin_web` (static nginx admin console) + `apps/landing_page` (static Vite marketing site) deployed on a single VPS behind Cloudflare Tunnel.
- **Related:** `deploy/docker-compose.prod.yml`, `deploy/.env.example`, `.github/workflows/cd.yml`, `docs/specs/admin-console-infra-decisions.md`

## 1. Topology (recommended / default)

Single VPS, single backend instance (SQLite), no public inbound ports required. **Single public domain, path-based routing.**

- **cloudflared**: outbound-only tunnel to Cloudflare; routes `plung.squidward.fly` to the landing page edge container.
- **landing_page** (nginx, public edge): serves the static marketing site at `/`, serves APK downloads at `/downloads/*`, and reverse-proxies path-based routes to internal services.
- **admin_web** (nginx): serves static admin UI (proxied behind `/admin/`) and same-origin proxies `/admin/v1/*` to backend.
- **backend** (Dart): serves admin API + public API; SQLite stored on a Docker volume.

Recommended Cloudflare Tunnel public hostname (prod / `plung.squidward.fly`):
- `plung.squidward.fly` -> `http://landing_page:8080` (single entrypoint)

Path-based routing map (handled by `landing_page` nginx):
- `https://plung.squidward.fly/` -> landing page (static)
- `https://plung.squidward.fly/app/` -> Cotton web app (Flutter web build, bundled into the landing page image by CD); the landing page "Log in" buttons open it
- `https://plung.squidward.fly/downloads/cotton.apk` -> Android APK download (static file, when bundled by CD)
- `https://plung.squidward.fly/admin/` -> admin web UI (`admin_web:8080`, prefix stripped)
- `https://plung.squidward.fly/admin/v1/*` -> backend admin API (`backend:3000`, same-origin)
- `https://plung.squidward.fly/api/*` -> backend public API (`backend:3000`)
- `https://plung.squidward.fly/v1/*` -> backend public API (`backend:3000`); required, the Cotton app syncs through `/v1/sync/*`

This keeps a single domain (no admin/api subdomains), keeps admin API same-origin, and keeps landing page downloads/static behavior intact. The landing page container becomes the path router; admin_web/backend remain internal-only on the Docker network.

## 2. What CD builds

GitHub Actions workflow: `.github/workflows/cd.yml`

Triggers:
- push to `main`/`master`/`prod` (build + push images + upload deploy bundle artifact)
- push tag `v*` (build + push semver/tag images + attach Android APK to GitHub Release)
- manual `workflow_dispatch` (build + push; optional SSH deploy job when `deploy=true`)

Images pushed to GHCR:
- `ghcr.io/<owner>/cotton-backend`
- `ghcr.io/<owner>/cotton-admin-web`
- `ghcr.io/<owner>/cotton-landing-page`

Tags:
- `sha-<short>` (always; the CD workflow emits the 7-char short SHA tag, e.g. `sha-abc1234`)
- `latest` (default branch only)
- `vX.Y.Z` / `X.Y` / `X` (tag pushes, semver)

Android APK (release):
- Built in CD (`apps/frontend`, `flutter build apk --release`) on every build-and-push run.
- Uploaded as workflow artifact: `cotton-android-apk-<sha>` (contains `cotton.apk` and `cotton-sha-<sha>.apk`).
- On tag pushes (`v*`), the same APK files are attached to the GitHub Release.
- Copied into `apps/landing_page/public/downloads/cotton.apk` before the landing page Docker image build, so the deployed landing page serves it at `https://<landing-host>/downloads/cotton.apk` (prod: `https://plung.squidward.fly/downloads/cotton.apk`).

## 3. Prerequisites

- A Linux VPS with Docker Engine + Docker Compose plugin.
- Cloudflare account + Zero Trust Tunnel.
- DNS/domain managed in Cloudflare (recommended).
- GHCR access (public packages: no login needed on host; private packages: token with `read:packages`).

## 4. Cloudflare Tunnel setup (token-based)

1. Cloudflare Zero Trust -> **Networks** -> **Tunnels** -> **Create a tunnel**.
2. Choose **Cloudflared** connector, name it (e.g. `cotton-prod`).
3. Copy the tunnel token (store as secret; do not commit). This is the tunnel *run* token used by `cloudflared` on the host (`TUNNEL_TOKEN` / GitHub secret `CF_TUNNEL_TOKEN_ID_PLUNG`).
4. Note the **Tunnel ID** (UUID) and **Account ID** / **Zone ID** for the DNS zone that serves `plung.squidward.fly` (IDs only; no values in git). These are used by CD automation to configure the public hostname route.
5. (Recommended) Protect `https://plung.squidward.fly/admin/*` with Cloudflare Access (SSO/MFA/allowlist) in addition to the app's own admin auth. Keep `/admin/v1/*` access policy compatible with admin UI needs.
6. TLS: use HTTPS hostname; backend/admin passkeys require HTTPS origins in production.

### Automated route/public hostname config (CD, preferred)

The CD workflow (`.github/workflows/cd.yml`, job `configure-tunnel-route`) configures the Cloudflare Tunnel public hostname **idempotently** on prod deploys (push to `prod`) and manual prod deploy dispatch (`workflow_dispatch` with `deploy=true`). No manual Cloudflare dashboard route step is required when the secrets below are configured.

What it does (via Cloudflare API, script: `deploy/cloudflare/configure-tunnel-route.sh`):
- **Tunnel ingress (public hostname):** upserts `plung.squidward.fly` -> `http://landing_page:8080` in the tunnel configuration (keeps unrelated ingress rules; ensures catch-all `http_status:404`).
- **DNS:** upserts proxied CNAME `plung.squidward.fly` -> `<CF_TUNNEL_ID_PLUNG>.cfargotunnel.com` in `CF_ZONE_ID_PLUNG`.
- **Idempotent:** safe to re-run; makes changes only when config differs. Fails fast on missing secrets or conflicting non-CNAME DNS records (no blind overwrite).

Route (single domain, path-based; handled by `landing_page` nginx inside the Docker network):
- `plung.squidward.fly` -> `http://landing_page:8080` (single entrypoint)
  - `/` -> landing page
  - `/downloads/*` -> landing page static download
  - `/app/*` -> Cotton web app (static, calls the API on the same origin)
  - `/admin/*` -> admin web UI (internal)
  - `/admin/v1/*` -> backend admin API (internal, same-origin)
  - `/api/*` and `/v1/*` -> backend public API (internal)

Manual fallback (only if automation is not configured): Cloudflare Zero Trust -> Tunnels -> tunnel -> Public Hostname -> add `plung.squidward.fly` -> `http://landing_page:8080`, and ensure DNS CNAME is proxied to `<tunnel-id>.cfargotunnel.com`.

## 5. Host setup (first deploy)

On the VPS (example path `/opt/cotton`):

```bash
mkdir -p /opt/cotton/deploy
cd /opt/cotton
```

Copy deployment files (from repo or from the CD artifact `cotton-deploy-<sha>`):
- `deploy/docker-compose.prod.yml`
- `deploy/.env.example`
- `docs/specs/admin-console-deploy.md` (optional but recommended)

Create the real env file (secrets live here only):

```bash
cp deploy/.env.example deploy/.env
chmod 600 deploy/.env
# edit deploy/.env with real values
```

Required minimum values before first start:
- `GHCR_NAMESPACE=<your-github-owner-lowercase>`
- `IMAGE_TAG=sha-<commit>` (or a release tag)
- `TUNNEL_TOKEN=<cloudflare-tunnel-token>` (prod CI secret name: `CF_TUNNEL_TOKEN_ID_PLUNG`; value stays secret)
- `CORS_ORIGIN=https://plung.squidward.fly` (single-domain path-based prod origin)
- `TRUST_PROXY=true` (behind tunnel/proxy)
- `METRICS_TOKEN=<random-secret>` (recommended)

Admin console bootstrap (first time only, then remove/rotate):
- `ADMIN_CONSOLE_ENABLED=true`
- `ADMIN_BOOTSTRAP_USERNAME=owner`
- `ADMIN_BOOTSTRAP_PASSWORD=<strong-random-password>`
- `ADMIN_MFA_ENCRYPTION_KEY=<base64-32-bytes>` (generate: `openssl rand -base64 32`)
- `ADMIN_RP_ID=plung.squidward.fly`
- `ADMIN_ORIGINS=https://plung.squidward.fly`
- `ADMIN_PASSKEYS_ENABLED=true` (only when RP/origin/HTTPS are correct)

Login to GHCR if images are private:

```bash
echo '<ghcr-read-token>' | docker login ghcr.io -u '<github-username>' --password-stdin
```

Start:

```bash
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env pull
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env up -d
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env ps
```

Verify:

```bash
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env exec -T backend wget -qO- http://127.0.0.1:3000/health
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env exec -T backend wget -qO- http://127.0.0.1:3000/ready
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env exec -T landing_page wget -qO- http://127.0.0.1:8080/healthz
```

Then open `https://plung.squidward.fly/admin/`, log in, enroll MFA/passkeys, set `ADMIN_MFA_REQUIRED=true`, restart, and remove bootstrap password from `deploy/.env`. Confirm `https://plung.squidward.fly/` serves the landing page and `https://plung.squidward.fly/downloads/cotton.apk` downloads the Android APK (after a CD build that bundled the APK).

## 6. Update / deploy commands

Deploy a specific immutable tag (recommended):

```bash
cd /opt/cotton
# edit deploy/.env: IMAGE_TAG=sha-<newsha> (or vX.Y.Z)
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env pull
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env up -d --remove-orphans
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env ps
```

Post-deploy checks:

```bash
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env exec -T backend wget -qO- http://127.0.0.1:3000/health
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env exec -T backend wget -qO- http://127.0.0.1:3000/ready
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env logs --tail=100 backend
```

## 7. Rollback

### Automatic rollback (GitHub Actions direct deploy)

The `deploy` workflow job ("Deploy to production (Cloudflare Access)") deploys an immutable `sha-*` tag and performs health checks over SSH (through Cloudflare Access). If compose up or health checks fail, it automatically:
1. restores previous `IMAGE_TAG` in `deploy/.env` on the host
2. runs `docker compose pull && docker compose up -d --remove-orphans`
3. re-checks health (`backend /health`, `/ready`, `landing_page /healthz`)
4. fails the workflow job if rollback cannot be proven healthy (manual intervention required)

The previous tag is read from host `deploy/.env` before the deploy mutates it.

### Automatic rollback (host autodeploy watcher, optional)

`deploy/autodeploy.sh` captures the previous `IMAGE_TAG` before applying a new one. If post-deploy health checks fail, it automatically restores the previous tag, re-runs compose, re-checks health, and records status in `deploy/.autodeploy.state`. If rollback also fails, it exits non-zero for manual intervention.

### Manual rollback

Rollback is tag-based (no rebuild required). Use a previously known-good `sha-*` or release tag.

```bash
cd /opt/cotton
# If autodeploy watcher is enabled, pause it first to prevent redeploy of the channel tag:
sudo systemctl stop cotton-autodeploy.timer

# 1) pick previous tag (from deploy/.autodeploy.state, GitHub Actions deploy logs/summary, or git history)
# 2) set IMAGE_TAG=<previous-tag> in deploy/.env
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env pull
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env up -d --remove-orphans
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env exec -T backend wget -qO- http://127.0.0.1:3000/ready
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env exec -T landing_page wget -qO- http://127.0.0.1:8080/healthz

# Re-enable autodeploy watcher only after the issue is resolved / a fixed prod image is published.
# sudo systemctl start cotton-autodeploy.timer
```

Notes:
- `IMAGE_TAG` is shared by all app images (backend, admin web, landing page). A rollback moves the whole stack to the same tag; this keeps deploys deterministic and avoids cross-service version drift.
- App rollback is safe when DB migrations are additive (current backend uses additive startup migrations).
- **DB restore is a separate, destructive operation**. Do it only for data corruption/confirmed bad migration, with a verified backup and explicit operator confirmation.
- Emergency containment (admin surface): set `ADMIN_CONSOLE_ENABLED=false` and restart backend.
- Landing page is static and stateless; rollback/redeploy has no data impact.

### DB backup / restore (SQLite volume)

`deploy/backup-db.sh` takes a WAL-safe snapshot while the backend runs, checks its integrity, and writes `cotton_backend_<UTC time>.db.gz` to `/var/backups/cotton`. The systemd timer runs it every 6 hours. Backups older than 30 days are deleted, but the newest 10 always stay.

Install once on the host. The service runs as `fujitsu`; change `User=` if the host has another Docker user:

```bash
cd /opt/cotton
sudo install -d -m 700 -o fujitsu -g fujitsu /var/backups/cotton
sudo cp deploy/systemd/cotton-db-backup.{service,timer} /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now cotton-db-backup.timer
```

Back up now, and check the result:

```bash
sudo systemctl start cotton-db-backup.service
journalctl -u cotton-db-backup.service -n 20 --no-pager
systemctl list-timers cotton-db-backup.timer
```

Restore (destructive: replaces every change made since the backup):

```bash
cd /opt/cotton
BACKUP=/var/backups/cotton/cotton_backend_<UTC time>.db.gz
COMPOSE="docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env"
gzip -t "$BACKUP"
sudo systemctl start cotton-db-backup.service   # keep the current state, if it is still readable
$COMPOSE stop backend
gzip -dc "$BACKUP" | $COMPOSE run --rm -T --no-deps --entrypoint sh backend -c \
  'cat > /data/restore.db && sqlite3 /data/restore.db "PRAGMA integrity_check;" | grep -qx ok &&
   rm -f /data/cotton_backend.db-wal /data/cotton_backend.db-shm && mv /data/restore.db /data/cotton_backend.db'
$COMPOSE start backend
$COMPOSE exec -T backend wget -qO- http://127.0.0.1:3000/ready
```

These backups are on the same disk as the database. Keep off-host encrypted backups and run restore drills (see infra decisions doc).

## 8. GitHub Secrets / Variables (CD)

### Repository / Environment secrets

| Name | Used by | Required | Purpose |
|---|---|---:|---|
| `GITHUB_TOKEN` | build job | auto | GHCR login/push (built-in; no manual secret needed). |
| `DEPLOY_SSH_HOST` | manual deploy job | only for SSH deploy | Production VPS host/IP. |
| `DEPLOY_SSH_USER` | manual deploy job | only for SSH deploy | SSH user. |
| `DEPLOY_SSH_KEY` | manual deploy job | only for SSH deploy | Private SSH key (secret). |
| `DEPLOY_SSH_PORT` | manual deploy job | no | SSH port if not 22 (workflow currently uses default 22). |
| `DEPLOY_DIR` | manual deploy job | only for SSH deploy | Absolute path on host (e.g. `/opt/cotton`). |
| `GHCR_NAMESPACE` | manual deploy job | only for SSH deploy | GHCR owner/org (lowercase). |
| `GHCR_USERNAME` | manual deploy job | only for private GHCR pull | Username for GHCR login on host. |
| `GHCR_READ_TOKEN` | manual deploy job | only for private GHCR pull | PAT with `read:packages` (secret). |
| `CF_TUNNEL_TOKEN_ID_PLUNG` | manual deploy job (prod) | yes for prod tunnel deploy | Cloudflare Tunnel *run* token for `plung.squidward.fly` (secret value; mapped by CD to host `TUNNEL_TOKEN` during deploy). **Not** the API token. |
| `RESEND_API_KEY` | prod deploy job | for email verification | Resend API key with sending access only. CD copies it to the host `.env`, together with the repository **variable** `EMAIL_FROM` (e.g. `Cotton <noreply@example.com>`, on a domain verified in Resend). Without both, new accounts are not asked to verify their email. |
| `CF_API_TOKEN_PLUNG` | configure-tunnel-route job (prod) | yes for automated route config | Cloudflare API token (permissions: Account `Cloudflare Tunnel:Edit`, Zone `DNS:Edit` for the plung zone). Used only to configure tunnel ingress/DNS; never printed. |
| `CF_ACCOUNT_ID` | configure-tunnel-route job (prod) | yes for automated route config | Cloudflare Account ID that owns the tunnel. |
| `CF_TUNNEL_ID_PLUNG` | configure-tunnel-route job (prod) | yes for automated route config | Cloudflare Tunnel UUID for `plung.squidward.fly` (the tunnel whose run token is `CF_TUNNEL_TOKEN_ID_PLUNG`). |
| `CF_ZONE_ID_PLUNG` | configure-tunnel-route job (prod) | yes for automated route config | Cloudflare Zone ID for the DNS zone containing `plung.squidward.fly` (used to upsert proxied CNAME). |

### GitHub Environment

- Create **`production`** environment for the optional deploy job.
- Require reviewers for production deploys (recommended).
- Store production Cloudflare secrets in the `production` environment (preferred) or as repo secrets. Never commit secret values.
- Required for tunnel runtime (cloudflared on host): `CF_TUNNEL_TOKEN_ID_PLUNG`.
- Required for automated route/public-hostname config (CD API job): `CF_API_TOKEN_PLUNG`, `CF_ACCOUNT_ID`, `CF_TUNNEL_ID_PLUNG`, `CF_ZONE_ID_PLUNG`.

### Prod branch / routing

- Branch `prod` is the production branch (CD also supports `main`/`master` and manual dispatch).
- Cloudflare Tunnel route (prod, single domain, path-based):
  - `plung.squidward.fly` -> `http://landing_page:8080` (single entrypoint)
- Path routing (handled by landing_page nginx inside compose network):
  - `/` -> landing page
  - `/downloads/cotton.apk` -> Android APK download (static)
  - `/admin/` -> admin web UI (`admin_web:8080`)
  - `/admin/v1/*` -> backend admin API (`backend:3000`, same-origin)
  - `/api/*` -> backend public API (`backend:3000`)
  - `/v1/*` -> backend public API (`backend:3000`, optional)
- CD automation (preferred, no manual dashboard step): `configure-tunnel-route` job runs `deploy/cloudflare/configure-tunnel-route.sh` to idempotently upsert the tunnel ingress + DNS CNAME for `plung.squidward.fly`. Requires `CF_API_TOKEN_PLUNG`, `CF_ACCOUNT_ID`, `CF_TUNNEL_ID_PLUNG`, `CF_ZONE_ID_PLUNG`.
- Manual fallback: configure the single hostname route in Cloudflare Zero Trust for the tunnel whose run token is stored as `CF_TUNNEL_TOKEN_ID_PLUNG`.

## 9. Runtime env vars (host `deploy/.env`, NOT GitHub secrets)

See `deploy/.env.example` for the full list. Key ones:

| Name | Required | Notes |
|---|---:|---|
| `GHCR_NAMESPACE` | yes | Image namespace/owner (lowercase). |
| `IMAGE_TAG` | yes | Immutable deploy tag (`sha-...` or `vX.Y.Z`). Shared by backend, admin web, and landing page. Rollback by changing this. |
| `TUNNEL_TOKEN` | yes | Cloudflare Tunnel token (secret). |
| `CORS_ORIGIN` | yes (prod) | Explicit allowlist; no `*` in production. |
| `TRUST_PROXY` | yes | `true` behind Cloudflare/nginx proxy. |
| `METRICS_TOKEN` | recommended | Protects `/metrics`. |
| `ADMIN_CONSOLE_ENABLED` | controlled | Keep `false` until hardening/MFA is ready. |
| `ADMIN_MFA_ENCRYPTION_KEY` | when MFA used | Base64 32-byte key (secret). Supports rotation via `ADMIN_MFA_ENCRYPTION_KEY_PREVIOUS`. |
| `ADMIN_BOOTSTRAP_USERNAME/PASSWORD` | one-time | Use only for initial owner bootstrap; remove after setup. |
| `ADMIN_RP_ID` / `ADMIN_ORIGINS` | when passkeys enabled | Must match public admin origin (HTTPS in prod). |
| `RATE_LIMIT_STORE` / `REDIS_URL` | optional | Use Redis only when needed; keep Redis private/TLS. |

## 10. Security / ops notes

- No secrets in git. `deploy/.env` is host-only (`chmod 600`).
- Keep backend/admin_web private on the Docker network; only `landing_page` is the Cloudflare Tunnel entrypoint.
- `landing_page` nginx is the single-domain path router: serves `/` + `/downloads/*`, proxies `/admin/` to admin_web, proxies `/admin/v1/*` + `/api/*` + `/v1/*` to backend.
- Admin web nginx still proxies `/admin/v1/*` to backend (same-origin) for direct/local container access; the public path is same-origin on `https://plung.squidward.fly`.
- Backend is a **single instance** because SQLite is local. Do not scale to multiple writers.
- Set `ADMIN_MFA_REQUIRED=true` after owner MFA enrollment.
- Pin `IMAGE_TAG` for deterministic releases/rollbacks; avoid floating `latest` in production. Actions direct deploy and autodeploy both resolve/deploy immutable `sha-*` tags.
- Direct Actions deploy uses Cloudflare Access service token + SSH over `cloudflared access tcp`; no public SSH port exposure is required. Protect the SSH Access app with a Service Auth policy scoped to the CI service token only.
- Store `CF_ACCESS_CLIENT_SCREET` (exact name as provided) and other deploy secrets in GitHub Environment `production` secrets; never print them in logs.
- Autodeploy watcher (optional fallback) runs on-host (systemd timer) and requires no SSH/GitHub inbound access. It only pulls from GHCR and runs local Docker Compose commands.
- Take/verify a DB backup before deploys that may affect data.
