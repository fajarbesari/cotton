#!/usr/bin/env bash
set -euo pipefail

# Optional Cloudflare Tunnel route helper (API). Non-blocking when config missing.
# Required env vars (names only; values from GitHub secrets):
#   CF_API_TOKEN_PLUNG, CF_ACCOUNT_ID, CF_TUNNEL_ID, CF_ZONE_ID
# Optional:
#   TUNNEL_PUBLIC_HOSTNAME (default plung.squidward.fly)
#   TUNNEL_SERVICE (default http://landing_page:8080)

HOSTNAME="${TUNNEL_PUBLIC_HOSTNAME:-plung.squidward.fly}"
SERVICE="${TUNNEL_SERVICE:-http://landing_page:8080}"

for v in CF_API_TOKEN_PLUNG CF_ACCOUNT_ID CF_TUNNEL_ID CF_ZONE_ID; do
  if [ -z "${!v:-}" ]; then
    echo "Missing $v; skipping Cloudflare API route config (non-blocking)."
    exit 0
  fi
done

api() {
  local method="$1"; shift
  local path="$1"; shift
  curl -sS -X "$method" "https://api.cloudflare.com/client/v4${path}" \
    -H "Authorization: Bearer ${CF_API_TOKEN_PLUNG}" \
    -H "Content-Type: application/json" \
    "$@"
}

echo "Configuring tunnel route (idempotent): ${HOSTNAME} -> ${SERVICE}"
cfg_resp="$(api GET "/accounts/${CF_ACCOUNT_ID}/cfd_tunnel/${CF_TUNNEL_ID}/configurations")"
echo "$cfg_resp" | grep -q '"success":true' || { echo "Failed to read tunnel configuration (API)."; exit 1; }

export HOSTNAME SERVICE CFG="$cfg_resp"
payload="$(python3 - <<'PY'
import json,os
hostname=os.environ['HOSTNAME']
service=os.environ['SERVICE']
cfg=json.loads(os.environ['CFG'])
config=(cfg.get('result') or {}).get('config') or {}
ingress=config.get('ingress') or []
new=[r for r in ingress if r.get('hostname') != hostname and not (r.get('hostname') in (None,'') and r.get('service')=='http_status:404')]
new.append({'hostname':hostname,'service':service})
new.append({'service':'http_status:404'})
config['ingress']=new
print(json.dumps({'config':config}))
PY
)"

put_resp="$(api PUT "/accounts/${CF_ACCOUNT_ID}/cfd_tunnel/${CF_TUNNEL_ID}/configurations" --data "$payload")"
echo "$put_resp" | grep -q '"success":true' || { echo "Failed to update tunnel configuration (API)."; exit 1; }

target="${CF_TUNNEL_ID}.cfargotunnel.com"
records_resp="$(api GET "/zones/${CF_ZONE_ID}/dns_records?type=CNAME&name=${HOSTNAME}&per_page=100")"
echo "$records_resp" | grep -q '"success":true' || { echo "Failed to read DNS records."; exit 1; }
export R="$records_resp" H="$HOSTNAME"
rec_id="$(python3 - <<'PY'
import json,os
r=json.loads(os.environ['R'])
for it in (r.get('result') or []):
    if it.get('name')==os.environ['H'] and it.get('type')=='CNAME':
        print(it.get('id','')); break
PY
)"

if [ -z "$rec_id" ]; then
  create_payload="{"type":"CNAME","name":"${HOSTNAME}","content":"${target}","proxied":true,"ttl":1}"
  create_resp="$(api POST "/zones/${CF_ZONE_ID}/dns_records" --data "$create_payload")"
  echo "$create_resp" | grep -q '"success":true' || { echo "Failed to create DNS CNAME."; exit 1; }
  echo "DNS CNAME created."
else
  update_payload="{"type":"CNAME","name":"${HOSTNAME}","content":"${target}","proxied":true,"ttl":1}"
  update_resp="$(api PUT "/zones/${CF_ZONE_ID}/dns_records/${rec_id}" --data "$update_payload")"
  echo "$update_resp" | grep -q '"success":true' || { echo "Failed to update DNS CNAME."; exit 1; }
  echo "DNS CNAME updated."
fi

echo "Cloudflare tunnel route configured."
