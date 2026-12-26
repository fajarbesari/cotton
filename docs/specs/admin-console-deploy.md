# Admin Console / Backend Deployment (Docker + GHCR + Cloudflare Tunnel)

- **Status:** Implementation-ready (deployment runbook)
- **Date:** 2026-12-26
- **Scope:** `apps/backend` (Dart shelf, SQLite) + `apps/admin_web` (static nginx admin console) + `apps/landing_page` (static Vite marketing site) deployed on a single VPS behind Cloudflare Tunnel.
- **Related:** `deploy/docker-compose.prod.yml`, `deploy/.env.example`, `.github/workflows/cd.yml`, `docs/specs/admin-console-infra-decisions.md`

## 1. Topology (recommended / default)

Single VPS, single backend instance (SQLite), no public inbound ports required.

- **cloudflared**: outbound-only tunnel to Cloudflare; routes public hostnames to internal services.
- **landing_page** (nginx): serves the public static marketing site (no backend proxy, no secrets).
- **admin_web** (nginx): serves static admin UI and same-origin proxies `/admin/v1/*` to backend.
- **backend** (Dart): serves API/admin API; SQLite stored on a Docker volume.

Recommended Cloudflare Tunnel public hostnames:
- `cotton.example.com` -> `http://landing_page:8080` (public marketing landing page)
- `admin.example.com` -> `http://admin_web:8080` (admin UI + same-origin `/admin/v1/*`)
- `api.example.com` -> `http://backend:3000` (end-user API `/api/*`, `/v1/*`)

This keeps the landing page isolated as a static-only container, keeps the admin UI same-origin (no CORS complexity), and keeps the admin surface isolated from the public API hostname. Do not expose admin routes on the public API hostname unless explicitly intended. The landing page does not need backend env/secrets and does not call admin APIs.

## 2. What CD builds

GitHub Actions workflow: `.github/workflows/cd.yml`

Triggers:
- push to `main`/`master` (build + push images + upload deploy bundle artifact)
- push tag `v*` (build + push semver/tag images)
- manual `workflow_dispatch` (build + push; optional SSH deploy job when `deploy=true`)

Images pushed to GHCR:
- `ghcr.io/<owner>/cotton-backend`
- `ghcr.io/<owner>/cotton-admin-web`
- `ghcr.io/<owner>/cotton-landing-page`

Tags:
- `sha-<short>` (always; the CD workflow emits the 7-char short SHA tag, e.g. `sha-abc1234`)
- `latest` (default branch only)
- `vX.Y.Z` / `X.Y` / `X` (tag pushes, semver)

## 3. Prerequisites

- A Linux VPS with Docker Engine + Docker Compose plugin.
- Cloudflare account + Zero Trust Tunnel.
- DNS/domain managed in Cloudflare (recommended).
- GHCR access (public packages: no login needed on host; private packages: token with `read:packages`).

## 4. Cloudflare Tunnel setup (token-based)

1. Cloudflare Zero Trust -> **Networks** -> **Tunnels** -> **Create a tunnel**.
2. Choose **Cloudflared** connector, name it (e.g. `cotton-prod`).
3. Copy the tunnel token (store as secret; do not commit).
4. Add Public Hostnames:
   - `cotton.example.com` -> Service `http://landing_page:8080` (public marketing site)
   - `admin.example.com` -> Service `http://admin_web:8080` (admin UI + same-origin `/admin/v1/*`)
   - `api.example.com` -> Service `http://backend:3000` (only if the mobile/public API must be reachable)
5. (Recommended) Protect `admin.example.com` with Cloudflare Access (SSO/MFA/allowlist) in addition to the app's own admin auth.
6. TLS: use HTTPS hostnames; backend/admin passkeys require HTTPS origins in production.
7. `landing_page` is static-only (no origin proxy to backend). Keep it on a separate hostname; do not route `/admin/*` or `/api/*` to it.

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
- `TUNNEL_TOKEN=<cloudflare-tunnel-token>`
- `CORS_ORIGIN=https://admin.example.com,https://api.example.com` (only origins you actually use)
- `TRUST_PROXY=true` (behind tunnel/proxy)
- `METRICS_TOKEN=<random-secret>` (recommended)

Admin console bootstrap (first time only, then remove/rotate):
- `ADMIN_CONSOLE_ENABLED=true`
- `ADMIN_BOOTSTRAP_USERNAME=owner`
- `ADMIN_BOOTSTRAP_PASSWORD=<strong-random-password>`
- `ADMIN_MFA_ENCRYPTION_KEY=<base64-32-bytes>` (generate: `openssl rand -base64 32`)
- `ADMIN_RP_ID=admin.example.com`
- `ADMIN_ORIGINS=https://admin.example.com`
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

Then open `https://admin.example.com`, log in, enroll MFA/passkeys, set `ADMIN_MFA_REQUIRED=true`, restart, and remove bootstrap password from `deploy/.env`. Confirm `https://cotton.example.com` serves the landing page.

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

Rollback is tag-based (no rebuild required). Use a previously known-good `sha-*` or release tag.

```bash
cd /opt/cotton
# 1) pick previous tag (from GitHub Actions summary/artifact or git history)
# 2) set IMAGE_TAG=<previous-tag> in deploy/.env
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env pull
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env up -d --remove-orphans
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env exec -T backend wget -qO- http://127.0.0.1:3000/ready
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env exec -T landing_page wget -qO- http://127.0.0.1:8080/healthz
```

Notes:
- `IMAGE_TAG` is shared by all app images (backend, admin web, landing page). A rollback moves the whole stack to the same tag; this keeps deploys deterministic and avoids cross-service version drift.
- App rollback is safe when DB migrations are additive (current backend uses additive startup migrations).
- **DB restore is a separate, destructive operation**. Do it only for data corruption/confirmed bad migration, with a verified backup and explicit operator confirmation.
- Emergency containment (admin surface): set `ADMIN_CONSOLE_ENABLED=false` and restart backend.
- Landing page is static and stateless; rollback/redeploy has no data impact.

### DB backup / restore (SQLite volume)

Backup (while running; uses sqlite3 `.backup`):

```bash
cd /opt/cotton
mkdir -p ./backups
TS=$(date -u +%Y%m%d-%H%M%S)
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env exec -T backend \
  sqlite3 /data/cotton_backend.db ".backup '/backups/cotton_backend_${TS}.db'"
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env exec -T backend \
  sqlite3 "/backups/cotton_backend_${TS}.db" "PRAGMA integrity_check;"
```

Restore (destructive; STOP backend first):

```bash
cd /opt/cotton
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env stop backend
# copy known-good backup over /data/cotton_backend.db inside the volume (operator-controlled)
# then remove stale WAL/SHM if present and start:
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env start backend
docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env exec -T backend wget -qO- http://127.0.0.1:3000/ready
```

Keep off-host encrypted backups and run restore drills (see infra decisions doc).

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

### GitHub Environment

- Create **`production`** environment for the optional deploy job.
- Require reviewers for production deploys (recommended).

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
- Keep backend private; expose only via Cloudflare Tunnel routes.
- Admin web nginx proxies only `/admin/v1/*` to backend (same-origin). It does not proxy end-user `/api/*` or `/v1/*`.
- Landing page is static-only (nginx serves built assets). It has no backend proxy, no env file, and no secrets; only expose it via the intended public hostname.
- Backend is a **single instance** because SQLite is local. Do not scale to multiple writers.
- Set `ADMIN_MFA_REQUIRED=true` after owner MFA enrollment.
- Pin `IMAGE_TAG` for deterministic releases/rollbacks; avoid floating `latest` in production.
- Take/verify a DB backup before deploys that may affect data.
