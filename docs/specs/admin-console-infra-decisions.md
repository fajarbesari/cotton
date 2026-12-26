# Admin Console Infra/Deployment Decisions (Full)

- **Status:** Proposed (decision record / ops guide)
- **Date:** 2026-12-26
- **Owner:** DevOps + Backend
- **Branch context:** `feat/admin-console-full` (Dart `shelf` backend, static `apps/admin_web`)
- **Related:** `docs/specs/admin-console-full-roadmap.md`, `docs/specs/admin-console-full-backend.md`, `apps/backend/README.md`, `apps/backend/bin/server.dart`, `apps/backend/lib/src/config.dart`

## 0. Current implementation constraints (ground truth)

These decisions are grounded in the current code/config, not hypothetical infra:

- **Runtime:** single Dart process (`bin/server.dart`) serving API + admin API (`/admin/v1/*` when `ADMIN_CONSOLE_ENABLED=true`) via `shelf`.
- **Stateful storage:** SQLite file (`DB_PATH`, default `cotton_backend.db`) opened in WAL mode (see backend README/tests). Single-node friendly; not a multi-writer HA datastore.
- **Rate limiting:** in-process memory store by default (`RATE_LIMIT_STORE=memory`, single-process only). Redis fixed-window store is optional (`RATE_LIMIT_STORE=redis`, `REDIS_URL`) and the only built-in multi-instance rate-limit option.
- **Admin auth/session state:** stored in SQLite (`admin_users`, `admin_sessions`, audit/MFA/passkey tables). Sessions are bearer tokens stored hashed server-side.
- **Secrets/config:** environment variables / `.env` (process env wins). No secret manager integration in code.
- **Admin web:** static files (`apps/admin_web/index.html|app.js|styles.css`), no build step; talks to backend `.../admin/v1/*`.
- **CORS:** global allowlist from `CORS_ORIGIN` (comma-separated). Production rejects `*`. `TRUST_PROXY` controls whether `X-Forwarded-For`/`X-Real-IP` are trusted for rate-limit IPs.
- **Observability:** `/health` (liveness), `/ready` (DB/schema readiness), `/metrics` (safe counters; optional `METRICS_TOKEN` bearer). JSON/text request logs; no secret/ciphertext/body logging by design.
- **CI:** GitHub Actions (`.github/workflows/ci.yaml`) runs backend `dart analyze` + `dart test`, frontend analyze/test, and live sync E2E on PR/push to main/master. No deploy workflow.

**Non-negotiables (carry forward):** metadata-only admin; no plaintext/ciphertext/key material exposure; no end-user impersonation; deny-by-default authz; audited mutations; least privilege; no secrets in logs/metrics/UI.

## 1. Deployment topology

### Recommended (P0/P1, small team/self-hosted)

**Single VPS, single backend container/process, reverse proxy in front, admin web served as static files.**

| Layer | Decision | Why |
|---|---|---|
| Compute | 1 Linux VPS (or 1 VM) per environment (`staging`, `prod`) | Matches SQLite + in-memory/single-node assumptions; smallest blast radius and ops surface. |
| Backend | Run `dart run bin/server.dart` as a supervised service (systemd) or single container; 1 replica only | SQLite is local file; current rate limiting is memory by default; admin/session state is local DB. |
| Reverse proxy | Caddy (preferred for simple TLS) or Nginx/Traefik | TLS termination, HSTS, request size limits, IP allowlist/VPN gating, path routing, access logs, optional basic auth not needed (app has auth). |
| TLS | ACME/Let's Encrypt via proxy; HTTPS only in prod; HTTP->HTTPS redirect | Protects admin credentials/tokens and passkey/WebAuthn origins. Config already requires HTTPS admin passkey origins in prod. |
| Origins / separation | **Preferred:** same origin for admin UI and API via proxy routing (`https://admin.example.com/` -> static admin web, `https://admin.example.com/admin/v1/*` -> backend). **Alternative:** separate admin web origin (static host) + explicit `CORS_ORIGIN` allowlist. | Same-origin removes CORS complexity and reduces misconfiguration. Separate origin is acceptable but requires strict CORS allowlist and matching passkey/admin origins. |
| Public API origin | End-user API on separate host/path space (e.g. `https://api.example.com`) from admin UI where possible | Reduces accidental exposure and allows independent WAF/rate-limit/allowlist rules. Backend currently serves both; proxy can expose only intended routes. |
| Network | Backend listens on private interface/localhost or private Docker network; only proxy exposes 443/80 | Prevents direct backend bypass of proxy controls. |

**Proxy routing (recommended):**
- `admin.example.com/` -> static `apps/admin_web` (read-only files)
- `admin.example.com/admin/v1/*` -> backend `127.0.0.1:3000`
- `api.example.com/` -> backend `127.0.0.1:3000` (only `/api/*`, `/v1/*`, `/health`, `/ready`, `/metrics` as policy allows)
- Do **not** expose admin routes on public API host unless explicitly required.

### Tradeoffs

- **Single VPS:** simple, cheap, easy to reason about; but single point of failure and manual/limited scaling.
- **Same-origin admin web:** simplest security posture; but couples static deploy to proxy config.
- **Separate static host:** easy CDN/static hosting; but adds CORS/passkey origin config surface and must be strictly allowlisted.
- **No k8s now:** k8s adds complexity not justified by SQLite/single-process constraints.

### Scale-up (only when needed)

- Move to managed VM + attached disk snapshots first.
- Add Redis for rate-limit store (already supported) before any multi-instance attempt.
- Move SQLite -> Postgres before horizontal scaling (P2.5). Until then, keep 1 replica.

## 2. Secrets/config management

### Required env vars (by concern)

| Concern | Vars | Decision |
|---|---|---|
| Core | `APP_ENV=production`, `PORT`, `DB_PATH`, `LOG_FORMAT=json`, `REQUEST_TIMEOUT_SECONDS` | Set explicitly in prod. Use JSON logs for ingestion. |
| CORS/proxy | `CORS_ORIGIN` (explicit allowlist, no `*`), `TRUST_PROXY=true` only behind trusted proxy | Prod must fail-safe (config already rejects `*` in prod). |
| Limits | `BODY_LIMIT_BYTES`, rate-limit `RATE_LIMIT_*` | Keep conservative defaults; tune from metrics. |
| Metrics | `METRICS_TOKEN` | Required in prod policy (code warns if unset). Store as secret. |
| Rate-limit store | `RATE_LIMIT_STORE`, `REDIS_URL`, `RATE_LIMIT_KEY_PREFIX`, `RATE_LIMIT_FAIL_OPEN` | Use `memory` for single instance; `redis` + TLS/private network for multi-instance readiness. |
| Admin console | `ADMIN_CONSOLE_ENABLED` | Keep `false` until prod hardening checklist passes; enable per env deliberately. |
| Admin bootstrap (one-time) | `ADMIN_BOOTSTRAP_USERNAME`, `ADMIN_BOOTSTRAP_PASSWORD` | Use only for first owner creation; remove/rotate after bootstrap confirmed. Do not keep long-term. |
| Admin auth/MFA | `ADMIN_ACCESS_TOKEN_TTL_SECONDS`, `ADMIN_MFA_REQUIRED`, `ADMIN_MFA_ISSUER`, `ADMIN_MFA_MAX_ATTEMPTS`, `ADMIN_MFA_LOCK_MINUTES`, `ADMIN_MFA_ENCRYPTION_KEY`, `ADMIN_MFA_ENCRYPTION_KEY_PREVIOUS` | `ADMIN_MFA_REQUIRED=true` after owner MFA enrolled. Encryption key is mandatory for TOTP-at-rest. |
| Passkeys | `ADMIN_PASSKEYS_ENABLED`, `ADMIN_RP_ID`, `ADMIN_RP_NAME`, `ADMIN_ORIGINS`, `ADMIN_PASSKEY_CHALLENGE_TTL_SECONDS`, `ADMIN_PASSKEY_PASSWORDLESS_ENABLED` | Disabled by default; enable only with correct RP/origin/HTTPS config. Passwordless stays off until phase 2 gates pass. |
| Admin rate limits | `ADMIN_RATE_LIMIT_AUTH_*`, `ADMIN_RATE_LIMIT_MFA_*`, `ADMIN_RATE_LIMIT_*` | Keep strict; lower auth/MFA limits for internet-facing admin. |
| Audit | `ADMIN_AUDIT_RETENTION_DAYS` | 0 disables prune by config default; set explicit retention (recommend 365 for P1) once prune/runbook is operational. |

### Secret classification

- **Secrets (never commit, never log):** `ADMIN_BOOTSTRAP_PASSWORD`, `ADMIN_MFA_ENCRYPTION_KEY`, `ADMIN_MFA_ENCRYPTION_KEY_PREVIOUS`, `METRICS_TOKEN`, `REDIS_URL` credentials, any future SMTP/webhook secrets.
- **Sensitive config (restricted):** `CORS_ORIGIN`, `ADMIN_ORIGINS`, `ADMIN_RP_ID`, internal hostnames, backup bucket names.
- **Non-secret config:** rate limits, timeouts, feature flags, issuer/name.

### Management mechanism

**Recommended now:** GitHub Actions Secrets/Environment secrets for CI/CD + host-local env file managed by ops (root-owned, `0600`) or container runtime secrets. No `.env` in git.

- **CI/CD:** use GitHub Environments (`staging`, `production`) with required reviewers for production. Store deploy SSH key, host, and app secrets in environment secrets.
- **Host runtime:** `/etc/cotton-backend/prod.env` (or equivalent) owned by root/deploy user; systemd `EnvironmentFile=` or Docker `--env-file` / secrets mount.
- **Do not** store real secrets in `apps/backend/.env` on developer machines except local dev values; `.env.example` is non-secret template only.
- **Future (P2/self-hosted maturity):** SOPS/age-encrypted secrets in repo, or cloud secret manager (AWS SSM/Secrets Manager, GCP Secret Manager, Vault) with runtime injection.

### Rotation

| Secret | Rotation procedure | Notes |
|---|---|---|
| `ADMIN_MFA_ENCRYPTION_KEY` | 1) Generate new base64 32-byte key offline. 2) Set `ADMIN_MFA_ENCRYPTION_KEY=<new>`, `ADMIN_MFA_ENCRYPTION_KEY_PREVIOUS=<old[,older...]>`. 3) Deploy/restart. 4) Verify admin MFA flows (decrypt works via fallback). 5) Opportunistic re-encrypt is supported by cipher (`decryptWithReencryptSignal` exists); confirm/implement a controlled re-encrypt pass for all admin TOTP secrets before removing old key. 6) Remove old key from `PREVIOUS` after verification window. | Never drop old key before confirming all stored TOTP secrets decrypt/re-encrypt. Keep key material out of logs/tickets. |
| `ADMIN_BOOTSTRAP_PASSWORD` | Use once for initial owner; after owner login/MFA setup, remove env var and rotate owner password via admin flow/DB procedure per runbook. | Do not leave bootstrap creds in steady state. |
| `METRICS_TOKEN` | Issue new token, deploy, update scraper, then revoke old. | Short overlap window acceptable. |
| Redis credentials | Rotate in Redis/managed service; update `REDIS_URL` secret; restart backend. | Prefer TLS (`rediss://`) and private network. |
| Admin passkey config | `RP_ID`/origin changes invalidate passkeys (WebAuthn bound to RP). Treat as migration with comms/runbook, not routine rotation. | Do not silently change RP ID in prod. |

## 3. DB / backup / restore

### Current (recommended for P0-P1): SQLite

**Decision:** keep SQLite for single-instance production P0/P1, with disciplined backups and restore drills.

- **DB file:** `DB_PATH` on persistent disk (not container ephemeral layer).
- **Mode:** WAL (current implementation). Ensure backup captures consistent snapshot.
- **Safety:** backup before deploy/migration; one writer process only.

**Backup policy (recommended):**
- **Frequency:** hourly incremental/point-in-time not native to plain SQLite; do hourly filesystem snapshot + nightly full `.backup` copy. Minimum: nightly full + before every deploy.
- **Method:** `sqlite3 <db> ".backup '<target>'"` while service is running (safe WAL snapshot) or stop service/quiesce writes for filesystem copy. Existing scripts: `apps/backend/scripts/backup_db.ps1`.
- **Retention:** 7 daily, 4 weekly, 3 monthly (adjust to compliance). Encrypt backups at rest; store off-host (S3/B2/rsync target) with least-privilege credentials.
- **Integrity:** verify backup file with `sqlite3 backup.db "PRAGMA integrity_check;"` and record checksum.
- **Restore drills:** monthly staging restore test; quarterly production-like drill. Measure RTO/RPO.
- **Runbook:** restore requires stop backend, replace DB atomically, remove stale `-wal/-shm` if restoring file copy, start backend, verify `/ready` and admin login.

**RPO/RTO targets (suggested):** RPO <= 1 hour, RTO <= 30 minutes for single-VPS. Document actuals.

### Audit retention/prune ops

- `admin_audit_log` is append-only at app/trigger level (DB trigger blocks update/delete). `pruneOldAuditRows` exists but is a controlled maintenance operation that temporarily drops triggers in a transaction.
- **Decision:** do not prune automatically in request path. Run prune only as an audited maintenance job.
- **Procedure:** 1) ensure recent backup/restore point exists; 2) export audit range to off-host immutable storage (JSONL/CSV, metadata-only) if required; 3) run controlled prune command/job with explicit cutoff (`ADMIN_AUDIT_RETENTION_DAYS` policy); 4) record deleted row count and time range in admin audit/ops log; 5) verify triggers restored and `/ready` passes.
- **Default retention:** keep 365 days online for small-team self-hosted (tunable). Legal/compliance may require longer.
- **Never** manually delete audit rows outside the controlled procedure.

### When to move to Postgres

Move to Postgres when any of these become true:
- need >1 backend writer/instance (HA or horizontal scale);
- DB size/write contention causes SQLite lock pain;
- need managed PITR, replication, or stronger operational tooling;
- multi-region/managed backup/RPO requirements exceed SQLite+snapshot ergonomics;
- P2.5 multi-instance roadmap is scheduled.

**Migration prerequisites:** schema migration plan for admin/audit/session/rate-limit state; concurrency-safe challenge/rate-limit stores; preserve audit immutability semantics; load test; rollback snapshot. Keep API contract unchanged.

## 4. Network/security controls

### Recommended controls

| Control | Recommendation | Notes |
|---|---|---|
| Edge TLS | HTTPS only; TLS 1.2+ (prefer 1.3); HSTS on admin/web hosts | Required for passkeys and credential protection. |
| Origin separation | Admin UI/API on dedicated admin host; end-user API on separate host. Expose only needed routes per host. | Proxy-level path allow/deny. |
| Admin access restriction | **Preferred:** VPN/private network/Tailscale/WireGuard + IP allowlist at proxy/firewall. **Fallback:** IP allowlist + strong MFA/passkeys + strict rate limits. | Admin console has high privilege; do not expose broadly if avoidable. |
| CORS | `CORS_ORIGIN` explicit allowlist only; no `*` in prod (already enforced). Include only real admin web origin(s). | Same-origin setup can minimize CORS surface. |
| Rate limiting | Keep app rate limits enabled (`admin_auth`, `admin_mfa`, `admin`, auth, sync). Proxy can add coarse IP limits too. | App limits are fixed-window; Redis for shared counters across instances. `TRUST_PROXY=true` only when proxy sets trusted forwarded headers. |
| WAF/CDN | Optional CDN for static admin web only (no sensitive dynamic caching). WAF/managed bot protection in front of public API if exposed. Do not put WAF in front of private admin path unless it preserves client IP/TLS correctly. | CDN must not cache `/admin/v1/*` authenticated responses. |
| Request/body limits | Keep `BODY_LIMIT_BYTES` (256 KiB default). Proxy also enforces max body size. | Prevents abuse/large payloads. |
| Security headers | Keep app security headers; proxy adds HSTS/CSP where appropriate. | CSP for static admin web should be strict (`default-src 'self'`, no inline unless required by current static app). |
| SSH/admin host access | SSH key-only, bastion/VPN, MFA on host provider, minimal sudo users. | No password SSH. |
| DB/network | SQLite local file; no DB port exposed. Redis (if used) private network only, auth/TLS, no public exposure. | Redis port 6379 must not be internet-accessible. |
| Backups | Encrypted off-host; separate credentials; least privilege. | Backup compromise must not equal prod admin compromise. |

### Abuse/threat considerations

- Protect `/admin/v1/auth/*` and MFA/passkey verify endpoints with strict rate limits + lockouts + alerting.
- Monitor 401/403/429 spikes and repeated admin login failures.
- Keep `ADMIN_CONSOLE_ENABLED=false` by default in prod until hardening complete.
- Use `ADMIN_MFA_REQUIRED=true` after bootstrap.

## 5. Observability/alerting

### Signals (current + required)

| Signal | Source | Decision |
|---|---|---|
| Liveness | `GET /health` | Proxy/orchestrator health check. Expect 200. |
| Readiness/DB | `GET /ready` | Load balancer/deploy gate. Expect 200 with DB ready/schema ok. |
| Metrics | `GET /metrics` (bearer `METRICS_TOKEN`) | Scrape every 15-60s. Restrict by token + network allowlist. |
| Request logs | stdout/stderr JSON (`LOG_FORMAT=json`) | Ship to centralized logs (Loki/ELK/CloudWatch) with retention. Redaction is app-side; verify no secrets. |
| Admin audit | SQLite `admin_audit_log` + admin API | Operational/security investigations; export/prune per policy. |
| Host/container | CPU/RAM/disk/inode/process restart count | Node exporter / cloud metrics. |

### Minimum dashboards

- Availability: `/health`/`/ready` uptime, 5xx rate, request latency.
- Auth/admin: admin login successes/failures, MFA/passkey failures, 401/403/429 counts, lockouts (when instrumented).
- Sync/API: request volume, 4xx/5xx, 409 conflicts, 429 rate-limit hits, timeouts.
- Resources: disk used/free (SQLite volume critical), memory, CPU, file descriptors.
- Backup: last successful backup timestamp, backup size/checksum, last restore drill date.

### Alert thresholds (initial)

| Alert | Threshold | Severity |
|---|---:|---|
| `/ready` failing | >2 min | critical |
| 5xx rate | >1% for 5 min (or any sustained spike) | high |
| 429 rate | >3x baseline for 10 min | medium/high |
| Admin auth/MFA failures | >10 failures/5 min or lockout spike | high |
| Request timeouts | any sustained increase / >0.5% | medium |
| Disk free on DB volume | <20% warn, <10% critical | high/critical |
| Backup stale | no successful backup in 24h | critical |
| DB integrity check failed | any | critical |
| Unexpected restart/crash loop | >2 restarts/10 min | high |

**Alert routing:** on-call/chat webhook/email (ops-managed). Alerts must be metadata-only (no tokens, no payloads, no secrets).

## 6. CI/CD and release gates

### Current CI (existing)

- Backend: `dart pub get`, `dart analyze`, `dart test`.
- Frontend: `flutter pub get`, `flutter analyze`, `flutter test`.
- E2E: live sync tests (`flutter test e2e`).

### Required release gates for admin-console full

**Pre-merge (CI, required):**
- Backend analyze + tests green.
- Frontend analyze + tests green.
- Live sync E2E green.
- No secret scanning findings (add gitleaks/secret scan workflow recommended).
- Dependency review/vulnerability scan (recommended; Dart/Flutter ecosystem-aware).

**Pre-deploy (staging, required):**
- Migration/startup smoke on copy of sanitized staging DB snapshot.
- `/health` and `/ready` pass.
- Admin login + MFA/passkey flow smoke (as enabled).
- CORS/origin/passkey RP check for target env.
- Backup completed and integrity-checked before deploy.
- Confirm `APP_ENV=production|staging` config, no `CORS_ORIGIN=*`, `METRICS_TOKEN` set.

**Prod deploy gate (manual approval):**
- GitHub Environment reviewer approval.
- Change includes rollback plan (previous binary/image + DB backup).
- Deploy window announced for small team.

**Post-deploy verification:**
- `/health` 200, `/ready` 200.
- Admin login works; existing admin session behavior sane.
- Metrics scrape resumes; no 5xx/429 spike.
- Spot-check audit write occurs for admin action.
- Confirm no new errors in logs.

**Rollback:**
- Revert to previous release artifact/container.
- Restore DB only if migration/data corruption occurred (destructive; requires explicit confirmation and known-good backup).
- Feature rollback by config: `ADMIN_CONSOLE_ENABLED=false` or disable passkey/passwordless flags as emergency containment (with audit/ops note).

## 7. Multi-instance / HA constraints

### Current constraints (blocking HA)

| Constraint | Current state | Impact |
|---|---|---|
| SQLite storage | Local file, single-writer WAL | Cannot safely share across instances; write contention/corruption risk if naively shared. |
| In-memory rate limit default | `InMemoryRateLimitStore` (single process) | Limits reset per instance; ineffective/uneven in multi-instance. |
| Admin sessions/challenges/pending logins | Stored in SQLite | Tied to DB; safe only with single shared DB that supports concurrency semantics. |
| No distributed locks/leader election | Not implemented | Background prune/maintenance jobs unsafe across multiple active instances. |
| Local deploy assumptions | `DB_PATH` local disk, scripts, no container orchestration | No rolling multi-replica deployment model. |

### Recommended stance

- **Now:** 1 active backend instance per environment. No active-active. Use cold/warm standby at VM/image level only.
- **If temporary horizontal scaling is attempted (not recommended):** Redis rate-limit store is required (`RATE_LIMIT_STORE=redis`), but SQLite still blocks safe multi-writer API scaling. This is insufficient for true HA.
- **True HA path (P2.5):** migrate to Postgres; use Redis for shared rate limits/ephemeral challenge throttling as appropriate; make audit/prune jobs leader-safe; externalize session state to DB (already) with HA DB; run >=2 stateless app instances behind LB; health-based rollout.

### Disaster recovery

- Warm standby VM with latest backup restore procedure documented.
- DNS/proxy cutover runbook.
- Restore verification checklist: `/ready`, admin login/MFA, sync pull/push smoke, audit write.

## 8. Recommended decisions (summary)

1. **Deploy as single-instance on one VPS per env** behind Caddy/Nginx with TLS; keep backend private.
2. **Serve admin web same-origin via reverse proxy** (`/` static, `/admin/v1` proxied) to minimize CORS/passkey origin risk.
3. **Keep SQLite for P0-P1**; enforce scheduled off-host encrypted backups + monthly restore drills.
4. **Use env/secret manager injection; no secrets in git.** Store deploy/runtime secrets in GitHub Environment secrets + host root-only env file.
5. **Rotate `ADMIN_MFA_ENCRYPTION_KEY` with previous-key overlap** and verify re-encryption before retiring old key.
6. **Restrict admin surface** by VPN/IP allowlist where possible; keep strict app rate limits and MFA required.
7. **Observability minimum:** JSON logs, `/ready` probes, `/metrics` token-protected scrape, disk/backup/admin-auth alerts.
8. **CI/CD gates:** existing CI green + staging smoke + backup-before-deploy + manual prod approval + post-deploy verification.
9. **No multi-instance until Postgres + Redis + job safety** are in place; document this as an explicit constraint.

## 9. Open decisions / follow-ups

- Confirm hosting provider and secret delivery mechanism (systemd env file vs Docker secrets vs SOPS/Vault).
- Add Dockerfile and production compose/systemd unit for reproducible deploys.
- Add secret-scanning and dependency-scan CI jobs.
- Implement/confirm opportunistic TOTP-secret re-encrypt command/path for key rotation completion.
- Add backup freshness metric/signal (file timestamp/job heartbeat) for alerting.
- Define production domains and CORS/RP/origin matrix (`api.example.com`, `admin.example.com`).
- Decide VPN/IP allowlist policy for admin access.
- Document break-glass DB procedure for owner lockout (out-of-band, audited). 

## 10. Safety note

This document recommends non-destructive, reversible operations. Any destructive action (DB restore overwrite, audit prune, key rotation cleanup, disabling controls) must have an explicit operator confirmation, a recent verified backup, and a rollback/verification plan. Never expose secrets, tokens, OTPs, recovery codes, or key material in tickets, logs, or chat.