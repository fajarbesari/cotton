#!/usr/bin/env bash
set -euo pipefail

# Idempotently configure a Cloudflare Tunnel public hostname (ingress) + DNS CNAME.
# No secret values are printed. Required env vars (names only; values come from CI secrets):
#   CF_API_TOKEN_PLUNG      - Cloudflare API token (Account: Cloudflare Tunnel Edit; Zone: DNS Edit)
#   CF_ACCOUNT_ID     - Cloudflare account ID
#   CF_TUNNEL_ID      - Cloudflare Tunnel UUID
#   CF_ZONE_ID        - Cloudflare Zone ID for the public hostname
# Optional env vars:
#   TUNNEL_PUBLIC_HOSTNAME - default: plung.squidward.fly
#   TUNNEL_SERVICE         - default: http://landing_page:8080

HOSTNAME="${TUNNEL_PUBLIC_HOSTNAME:-plung.squidward.fly}"
SERVICE="${TUNNEL_SERVICE:-http://landing_page:8080}"

require() {
  local name="$1"
  if [ -z "${!name:-}" ]; then
    echo "Missing required env var: ${name}" >&2
    exit 1
  fi
}

require CF_API_TOKEN_PLUNG
require CF_ACCOUNT_ID
require CF_TUNNEL_ID
require CF_ZONE_ID

for bin in curl jq; do
  if ! command -v "$bin" >/dev/null 2>&1; then
    echo "Missing required command: $bin" >&2
    exit 1
  fi
done

api() {
  local method="$1"
  local path="$2"
  local data="${3:-}"
  local url="https://api.cloudflare.com/client/v4${path}"
  local args=(
    -sS
    -X "$method"
    "$url"
    -H "Authorization: Bearer ${CF_API_TOKEN_PLUNG}"
    -H "Content-Type: application/json"
  )
  if [ -n "$data" ]; then
    args+=(--data "$data")
  fi
  local resp
  resp="$(curl "${args[@]}")"
  local ok
  ok="$(echo "$resp" | jq -r '.success // false')"
  if [ "$ok" != "true" ]; then
    echo "Cloudflare API ${method} request failed (path redacted)." >&2
    echo "$resp" | jq -r '.errors[]? | "- \(.code): \(.message)"' >&2 || true
    exit 1
  fi
  echo "$resp"
}

echo "Configuring Cloudflare Tunnel public hostname (idempotent)..."
echo "  hostname: ${HOSTNAME}"
echo "  service:  ${SERVICE}"
echo "  tunnel:   (from CF_TUNNEL_ID)"
echo "  zone:     (from CF_ZONE_ID)"

# --- 1) Upsert tunnel ingress (public hostname route) ---
cfg_resp="$(api GET "/accounts/${CF_ACCOUNT_ID}/cfd_tunnel/${CF_TUNNEL_ID}/configurations")"

desired_ingress="$(echo "$cfg_resp" | jq -c \
  --arg host "$HOSTNAME" \
  --arg svc "$SERVICE" '
  ((.result.config.ingress // []) | map(select((.hostname // "") != $host and .service != "http_status:404")))
  + [{"hostname": $host, "service": $svc}]
  + [{"service": "http_status:404"}]
')"

current_ingress="$(echo "$cfg_resp" | jq -c '(.result.config.ingress // [])')"

if [ "$current_ingress" = "$desired_ingress" ]; then
  echo "Tunnel ingress already up to date."
else
  # Preserve existing config keys (e.g. warp-routing) and only upsert ingress.
  payload="$(echo "$cfg_resp" | jq -c --argjson ingress "$desired_ingress" '{config: ((.result.config // {}) | .ingress = $ingress)}')"
  api PUT "/accounts/${CF_ACCOUNT_ID}/cfd_tunnel/${CF_TUNNEL_ID}/configurations" "$payload" >/dev/null
  echo "Tunnel ingress updated."
fi

# --- 2) Upsert DNS CNAME <hostname> -> <tunnel_id>.cfargotunnel.com (proxied) ---
target="${CF_TUNNEL_ID}.cfargotunnel.com"
records_resp="$(api GET "/zones/${CF_ZONE_ID}/dns_records?type=CNAME&name=${HOSTNAME}&per_page=100")"
record_count="$(echo "$records_resp" | jq -r '.result | length')"

if [ "$record_count" = "0" ]; then
  # Check for conflicting non-CNAME record with same name (A/AAAA/etc.) to avoid blind failure.
  any_resp="$(api GET "/zones/${CF_ZONE_ID}/dns_records?name=${HOSTNAME}&per_page=100")"
  conflict_count="$(echo "$any_resp" | jq -r '[.result[] | select(.type != "CNAME")] | length')"
  if [ "$conflict_count" != "0" ]; then
    echo "DNS record for ${HOSTNAME} exists with a non-CNAME type; refusing to overwrite automatically." >&2
    echo "$any_resp" | jq -r '.result[] | select(.type != "CNAME") | "- \(.type) \(.name) -> \(.content)"' >&2 || true
    exit 1
  fi
  create_payload="$(jq -nc \
    --arg type "CNAME" \
    --arg name "$HOSTNAME" \
    --arg content "$target" \
    '{"type":$type,"name":$name,"content":$content,"proxied":true,"ttl":1,"comment":"Managed by cotton CD (Cloudflare Tunnel route)"}')"
  api POST "/zones/${CF_ZONE_ID}/dns_records" "$create_payload" >/dev/null
  echo "DNS CNAME created: ${HOSTNAME} -> <tunnel-id>.cfargotunnel.com (proxied)."
else
  record_id="$(echo "$records_resp" | jq -r '.result[0].id')"
  current_content="$(echo "$records_resp" | jq -r '.result[0].content' | sed 's/\.$//' | tr '[:upper:]' '[:lower:]')"
  current_proxied="$(echo "$records_resp" | jq -r '.result[0].proxied')"
  target_norm="$(echo "$target" | sed 's/\.$//' | tr '[:upper:]' '[:lower:]')"
  if [ "$current_content" = "$target_norm" ] && [ "$current_proxied" = "true" ]; then
    echo "DNS CNAME already up to date."
  else
    update_payload="$(jq -nc \
      --arg type "CNAME" \
      --arg name "$HOSTNAME" \
      --arg content "$target" \
      '{"type":$type,"name":$name,"content":$content,"proxied":true,"ttl":1,"comment":"Managed by cotton CD (Cloudflare Tunnel route)"}')"
    api PUT "/zones/${CF_ZONE_ID}/dns_records/${record_id}" "$update_payload" >/dev/null
    echo "DNS CNAME updated: ${HOSTNAME} -> <tunnel-id>.cfargotunnel.com (proxied)."
  fi
fi

echo "Cloudflare Tunnel route is configured."
