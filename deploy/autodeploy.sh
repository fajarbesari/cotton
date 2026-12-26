#!/usr/bin/env bash
set -Eeuo pipefail

# Cotton automatic deploy watcher (token-only / no SSH).
# Polls GHCR channel tag (default: prod), deploys immutable sha-* tag, health-checks, rolls back on failure.
# Intended to run on the prod host via cron or systemd timer.
#
# Requirements: bash, docker (compose plugin), curl, python3 (for JSON parsing), awk, sed.
# Optional: GHCR_USERNAME + GHCR_READ_TOKEN when GHCR packages are private.
#
# Config (env or deploy/autodeploy.env):
#   DEPLOY_DIR                 - repo/deploy root containing deploy/ (default: script's parent/..)
#   COMPOSE_FILE               - compose file path (default: $DEPLOY_DIR/deploy/docker-compose.prod.yml)
#   ENV_FILE                   - env file path (default: $DEPLOY_DIR/deploy/.env)
#   AUTO_DEPLOY_CHANNEL        - moving channel tag to watch (default: prod)
#   AUTO_DEPLOY_STATE_FILE     - state file path (default: $DEPLOY_DIR/deploy/.autodeploy.state)
#   AUTO_DEPLOY_LOCK_FILE      - lock file path (default: $DEPLOY_DIR/deploy/.autodeploy.lock)
#   AUTO_DEPLOY_HEALTH_TIMEOUT - seconds to wait for healthy services (default: 180)
#   AUTO_DEPLOY_HEALTH_INTERVAL- seconds between health checks (default: 5)
#   AUTO_DEPLOY_SERVICES       - space-separated compose services to check (default: "backend admin_web landing_page")
#   GHCR_NAMESPACE             - required (or set in ENV_FILE)
#   GHCR_USERNAME              - optional, for private GHCR
#   GHCR_READ_TOKEN            - optional, for private GHCR
#   AUTO_DEPLOY_DRY_RUN        - "true" to only report (default: false)

log() { printf '[autodeploy] %s %s\n' "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DEFAULT_DEPLOY_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"
DEPLOY_DIR="${DEPLOY_DIR:-$DEFAULT_DEPLOY_DIR}"

# Optional side config (loaded first; explicit env vars already set take precedence)
AUTODEPLOY_ENV_FILE="${AUTODEPLOY_ENV_FILE:-$DEPLOY_DIR/deploy/autodeploy.env}"
if [ -f "$AUTODEPLOY_ENV_FILE" ]; then
  log() { printf '[autodeploy] %s %s\n' "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" "$*" >&2; }
  log "Loading $AUTODEPLOY_ENV_FILE"
  while IFS= read -r _line || [ -n "$_line" ]; do
    _line="${_line%$'\r'}"
    [[ "$_line" =~ ^[[:space:]]*# ]] && continue
    [[ "$_line" =~ ^[[:space:]]*$ ]] && continue
    [[ "$_line" =~ ^[[:space:]]*([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]] || continue
    _k="${BASH_REMATCH[1]}"
    _v="${BASH_REMATCH[2]}"
    # strip surrounding quotes
    if [[ "$_v" =~ ^\"(.*)\"$ ]]; then _v="${BASH_REMATCH[1]}"; fi
    if [[ "$_v" =~ ^\'(.*)\'$ ]]; then _v="${BASH_REMATCH[1]}"; fi
    if [ -z "${!_k+x}" ]; then export "$_k=$_v"; fi
  done < "$AUTODEPLOY_ENV_FILE"
  unset _line _k _v
fi

COMPOSE_FILE="${COMPOSE_FILE:-$DEPLOY_DIR/deploy/docker-compose.prod.yml}"
ENV_FILE="${ENV_FILE:-$DEPLOY_DIR/deploy/.env}"
AUTO_DEPLOY_CHANNEL="${AUTO_DEPLOY_CHANNEL:-prod}"
AUTO_DEPLOY_STATE_FILE="${AUTO_DEPLOY_STATE_FILE:-$DEPLOY_DIR/deploy/.autodeploy.state}"
AUTO_DEPLOY_LOCK_FILE="${AUTO_DEPLOY_LOCK_FILE:-$DEPLOY_DIR/deploy/.autodeploy.lock}"
AUTO_DEPLOY_HEALTH_TIMEOUT="${AUTO_DEPLOY_HEALTH_TIMEOUT:-180}"
AUTO_DEPLOY_HEALTH_INTERVAL="${AUTO_DEPLOY_HEALTH_INTERVAL:-5}"
AUTO_DEPLOY_SERVICES="${AUTO_DEPLOY_SERVICES:-backend admin_web landing_page}"
AUTO_DEPLOY_DRY_RUN="${AUTO_DEPLOY_DRY_RUN:-false}"

[ -f "$ENV_FILE" ] || die "Missing env file: $ENV_FILE (copy deploy/.env.example to deploy/.env)"
[ -f "$COMPOSE_FILE" ] || die "Missing compose file: $COMPOSE_FILE"

# Read needed values from ENV_FILE without exporting secrets to logs.
read_env() {
  local key="$1"
  python3 - "$ENV_FILE" "$key" <<'PY'
import sys
path, key = sys.argv[1], sys.argv[2]
val = ''
with open(path, encoding='utf-8') as f:
    for raw in f:
        line = raw.strip()
        if not line or line.startswith('#') or '=' not in line:
            continue
        k, v = line.split('=', 1)
        if k.strip() == key:
            v = v.strip()
            if len(v) >= 2 and ((v[0] == '"' and v[-1] == '"') or (v[0] == "'" and v[-1] == "'")):
                v = v[1:-1]
            val = v
print(val)
PY
}

# Update/set KEY=VALUE in env file atomically.
set_env() {
  local key="$1" value="$2" tmp
  tmp="$(mktemp "${ENV_FILE}.tmp.XXXXXX")"
  python3 - "$ENV_FILE" "$key" "$value" > "$tmp" <<'PY'
import sys
path, key, value = sys.argv[1], sys.argv[2], sys.argv[3]
lines = []
found = False
with open(path, encoding='utf-8') as f:
    for raw in f:
        line = raw.rstrip('\n').rstrip('\r')
        if line.startswith(key + '='):
            lines.append(f'{key}={value}')
            found = True
        else:
            lines.append(line)
if not found:
    lines.append(f'{key}={value}')
sys.stdout.write('\n'.join(lines) + '\n')
PY
  mv "$tmp" "$ENV_FILE"
}

GHCR_NAMESPACE="${GHCR_NAMESPACE:-$(read_env GHCR_NAMESPACE)}"
[ -n "$GHCR_NAMESPACE" ] || die "GHCR_NAMESPACE is required (set in $ENV_FILE or environment)"

CURRENT_TAG="$(read_env IMAGE_TAG)"
[ -n "$CURRENT_TAG" ] || CURRENT_TAG="latest"

GHCR_USERNAME="${GHCR_USERNAME:-$(read_env GHCR_USERNAME)}"
GHCR_READ_TOKEN="${GHCR_READ_TOKEN:-$(read_env GHCR_READ_TOKEN)}"

COMPOSE=(docker compose -f "$COMPOSE_FILE" --env-file "$ENV_FILE")

require_cmd() { command -v "$1" >/dev/null 2>&1 || die "Missing required command: $1"; }
require_cmd docker
require_cmd curl
require_cmd python3

# Ensure docker compose is available
docker compose version >/dev/null 2>&1 || die "docker compose plugin is required"

mkdir -p "$(dirname -- "$AUTO_DEPLOY_STATE_FILE")" "$(dirname -- "$AUTO_DEPLOY_LOCK_FILE")"

# Non-blocking lock to avoid overlapping runs.
exec 9>"$AUTO_DEPLOY_LOCK_FILE"
if ! flock -n 9; then
  log "Another autodeploy run is in progress; exiting."
  exit 0
fi

STATE_LAST_TAG=""
STATE_LAST_SHA=""
STATE_PREV_TAG=""
STATE_LAST_STATUS=""
if [ -f "$AUTO_DEPLOY_STATE_FILE" ]; then
  # shellcheck disable=SC1090
  . "$AUTO_DEPLOY_STATE_FILE" || true
  STATE_LAST_TAG="${LAST_DEPLOYED_TAG:-}"
  STATE_LAST_SHA="${LAST_DEPLOYED_SHA:-}"
  STATE_PREV_TAG="${PREVIOUS_TAG:-}"
  STATE_LAST_STATUS="${LAST_STATUS:-}"
fi

save_state() {
  local deployed_tag="$1" deployed_sha="$2" prev_tag="$3" status="$4"
  local tmp
  tmp="$(mktemp "${AUTO_DEPLOY_STATE_FILE}.tmp.XXXXXX")"
  cat > "$tmp" <<EOF
LAST_DEPLOYED_TAG=$deployed_tag
LAST_DEPLOYED_SHA=$deployed_sha
PREVIOUS_TAG=$prev_tag
LAST_DEPLOYED_AT=$(date -u +'%Y-%m-%dT%H:%M:%SZ')
LAST_STATUS=$status
CHANNEL=$AUTO_DEPLOY_CHANNEL
EOF
  mv "$tmp" "$AUTO_DEPLOY_STATE_FILE"
}

# Login to GHCR only when private credentials are provided.
ghcr_login() {
  if [ -n "$GHCR_READ_TOKEN" ] && [ -n "$GHCR_USERNAME" ]; then
    log "Logging in to GHCR (private package mode)"
    printf '%s' "$GHCR_READ_TOKEN" | docker login ghcr.io -u "$GHCR_USERNAME" --password-stdin >/dev/null
  fi
}

image_ref() {
  local name="$1" tag="$2"
  printf 'ghcr.io/%s/cotton-%s:%s' "$GHCR_NAMESPACE" "$name" "$tag"
}

resolve_sha_tag_from_image() {
  local image="$1" rev short
  rev="$(docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.revision"}}' "$image" 2>/dev/null || true)"
  if [ -n "$rev" ] && [ "$rev" != "<no value>" ]; then
    short="$(printf '%s' "$rev" | cut -c1-7)"
    if printf '%s' "$short" | grep -Eq '^[0-9a-f]{7}$'; then
      printf 'sha-%s' "$short"
      return 0
    fi
  fi
  return 1
}

service_container_id() {
  local svc="$1"
  "${COMPOSE[@]}" ps -q "$svc" 2>/dev/null | head -n1
}

wait_healthy() {
  local deadline elapsed cid status health
  deadline=$(( $(date +%s) + AUTO_DEPLOY_HEALTH_TIMEOUT ))
  while [ "$(date +%s)" -lt "$deadline" ]; do
    local all_ok=true
    for svc in $AUTO_DEPLOY_SERVICES; do
      cid="$(service_container_id "$svc")"
      if [ -z "$cid" ]; then
        all_ok=false
        log "health: $svc container not running yet"
        continue
      fi
      status="$(docker inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "$cid" 2>/dev/null || true)"
      if [ "$status" != "healthy" ] && [ "$status" != "running" ]; then
        all_ok=false
        log "health: $svc status=$status"
      fi
      # For services without healthcheck, require running.
      if [ "$status" = "running" ]; then
        health="$(docker inspect --format '{{if .State.Health}}yes{{else}}no{{end}}' "$cid" 2>/dev/null || true)"
        if [ "$health" = "yes" ]; then
          all_ok=false
          log "health: $svc has healthcheck but status=running (not healthy yet)"
        fi
      fi
    done

    # Extra explicit endpoint checks for critical services.
    if $all_ok; then
      if "${COMPOSE[@]}" exec -T backend wget -qO- http://127.0.0.1:3000/health >/dev/null 2>&1 \
        && "${COMPOSE[@]}" exec -T backend wget -qO- http://127.0.0.1:3000/ready >/dev/null 2>&1 \
        && "${COMPOSE[@]}" exec -T landing_page wget -qO- http://127.0.0.1:8080/healthz >/dev/null 2>&1; then
        log "Health checks passed."
        return 0
      fi
      all_ok=false
      log "health: endpoint checks not ready yet"
    fi

    sleep "$AUTO_DEPLOY_HEALTH_INTERVAL"
  done
  return 1
}

compose_up() {
  "${COMPOSE[@]}" up -d --remove-orphans
}

rollback() {
  local prev_tag="$1" reason="$2"
  if [ -z "$prev_tag" ] || [ "$prev_tag" = "unknown" ]; then
    log "ROLLBACK SKIPPED: no previous tag known. Manual intervention required. Reason: $reason"
    save_state "${CURRENT_TAG:-unknown}" "" "${STATE_PREV_TAG:-}" "rollback-skipped"
    return 1
  fi
  log "ROLLBACK: restoring IMAGE_TAG=$prev_tag (reason: $reason)"
  set_env IMAGE_TAG "$prev_tag"
  export IMAGE_TAG="$prev_tag"
  if "${COMPOSE[@]}" pull backend admin_web landing_page && compose_up; then
    if wait_healthy; then
      log "Rollback to $prev_tag succeeded."
      save_state "$prev_tag" "" "${STATE_PREV_TAG:-}" "rolled-back"
      return 0
    fi
  fi
  log "ROLLBACK FAILED for $prev_tag. Manual intervention required."
  save_state "$prev_tag" "" "${STATE_PREV_TAG:-}" "rollback-failed"
  return 1
}

main() {
  log "Starting autodeploy check (channel=$AUTO_DEPLOY_CHANNEL current_tag=$CURRENT_TAG)"
  ghcr_login

  local backend_channel_ref admin_channel_ref landing_channel_ref
  backend_channel_ref="$(image_ref backend "$AUTO_DEPLOY_CHANNEL")"
  admin_channel_ref="$(image_ref admin_web "$AUTO_DEPLOY_CHANNEL")"
  landing_channel_ref="$(image_ref landing_page "$AUTO_DEPLOY_CHANNEL")"

  log "Pulling channel images to detect updates"
  docker pull "$backend_channel_ref"
  docker pull "$admin_channel_ref"
  docker pull "$landing_channel_ref"

  local target_tag
  target_tag="$(resolve_sha_tag_from_image "$backend_channel_ref" || true)"
  if [ -z "$target_tag" ]; then
    log "WARNING: could not resolve immutable sha tag from image label; falling back to channel tag '$AUTO_DEPLOY_CHANNEL'"
    target_tag="$AUTO_DEPLOY_CHANNEL"
  fi

  log "Resolved channel '$AUTO_DEPLOY_CHANNEL' -> target tag '$target_tag' (current IMAGE_TAG='$CURRENT_TAG')"

  if [ "$target_tag" = "$CURRENT_TAG" ]; then
    if [ "$STATE_LAST_STATUS" = "deploying" ] || [ "$STATE_LAST_STATUS" = "rollback-failed" ]; then
      log "Tag unchanged ($target_tag) but previous status was '$STATE_LAST_STATUS'; verifying health."
      if wait_healthy; then
        save_state "$target_tag" "" "${STATE_PREV_TAG:-$CURRENT_TAG}" "deployed"
        log "Health OK after interrupted state."
        exit 0
      fi
      log "Health check failed for interrupted state; attempting rollback."
      rollback "${STATE_PREV_TAG:-}" "interrupted-deploy-unhealthy" || true
      exit 1
    fi
    log "No change (already on $target_tag)."
    save_state "$target_tag" "" "${STATE_PREV_TAG:-$CURRENT_TAG}" "no-change"
    exit 0
  fi

  if [ "$AUTO_DEPLOY_DRY_RUN" = "true" ]; then
    log "DRY RUN: would deploy $target_tag (previous $CURRENT_TAG)"
    exit 0
  fi

  local previous_tag="$CURRENT_TAG"
  [ -n "$previous_tag" ] || previous_tag="${STATE_LAST_TAG:-unknown}"

  log "Deploying new tag $target_tag (previous $previous_tag)"
  save_state "$target_tag" "" "$previous_tag" "deploying"

  # Ensure immutable sha-tag images exist (they should, but fail before mutating env if missing).
  if [ "$target_tag" != "$AUTO_DEPLOY_CHANNEL" ]; then
    docker pull "$(image_ref backend "$target_tag")"
    docker pull "$(image_ref admin_web "$target_tag")"
    docker pull "$(image_ref landing_page "$target_tag")"
  fi

  # Persist the target tag so manual compose commands and restarts use the same version.
  set_env IMAGE_TAG "$target_tag"
  export IMAGE_TAG="$target_tag"

  if ! compose_up; then
    log "compose up failed"
    rollback "$previous_tag" "compose-up-failed" || true
    exit 1
  fi

  if ! wait_healthy; then
    log "health checks failed after deploy"
    rollback "$previous_tag" "healthcheck-failed" || true
    exit 1
  fi

  save_state "$target_tag" "$(docker image inspect --format '{{.Id}}' "$backend_channel_ref" 2>/dev/null || true)" "$previous_tag" "deployed"
  log "Deploy succeeded: $previous_tag -> $target_tag"
}

main "$@"