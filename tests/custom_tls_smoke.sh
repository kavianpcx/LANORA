#!/usr/bin/env bash
# Disposable CI only: generate a private CA, deploy in its own Compose project.
set -euo pipefail
fixture="$(mktemp -d)"
export COMPOSE_PROJECT_NAME="lanora-custom-tls-smoke-$$"
export COMPOSE_FILE=docker-compose.yml:docker-compose.custom-tls.yml
export LANORA_PUBLIC_HOST=games.example.test
export LANORA_CADDY_CONFIG=Caddyfile.custom
export LANORA_HTTPS_PORT=18443
export LANORA_TLS_CERT="$fixture/fullchain.pem"
export LANORA_TLS_KEY="$fixture/private.pem"
export LANORA_RELAY_SECRET="$(openssl rand -hex 32)"
export LANORA_ADMIN_TOKEN="$(openssl rand -hex 32)"
export LANORA_RELAY_PEER_URL=tcp://games.example.test:11010
cleanup() {
  docker compose down -v --remove-orphans || true
  rm -rf -- "$fixture"
}
trap cleanup EXIT
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj '/CN=LANORA test CA' \
  -addext 'basicConstraints=critical,CA:TRUE' -keyout "$fixture/ca.key" -out "$fixture/ca.pem" 2>/dev/null
openssl req -newkey rsa:2048 -nodes -subj '/CN=games.example.test' -keyout "$LANORA_TLS_KEY" -out "$fixture/leaf.csr" 2>/dev/null
printf '%s\n' 'subjectAltName=DNS:games.example.test' 'extendedKeyUsage=serverAuth' > "$fixture/leaf.ext"
openssl x509 -req -in "$fixture/leaf.csr" -CA "$fixture/ca.pem" -CAkey "$fixture/ca.key" \
  -CAcreateserial -days 1 -extfile "$fixture/leaf.ext" -out "$LANORA_TLS_CERT"
docker compose config --format json | python3 -c '
import json, os, sys
services = json.load(sys.stdin)["services"]
ports = services["caddy"]["ports"]
assert len(ports) == 1, ports
p = ports[0]
assert (str(p["published"]), p["target"], p["protocol"]) == (os.environ["LANORA_HTTPS_PORT"], 443, "tcp"), p
assert all(str(r["published"]) == "11010" for r in services["easytier"]["ports"])
'
docker compose up -d --build api caddy
for _ in $(seq 1 60); do
  if curl --noproxy '*' --proto '=https' --cacert "$fixture/ca.pem" \
    --connect-to "$LANORA_PUBLIC_HOST:$LANORA_HTTPS_PORT:127.0.0.1:$LANORA_HTTPS_PORT" \
    --max-time 3 -fsS -o /dev/null "https://$LANORA_PUBLIC_HOST:$LANORA_HTTPS_PORT/api/v1/health"; then
    echo 'PASS: verified real LANORA health via Caddy on the custom port without publishing 80/443.'
    exit 0
  fi
  sleep 1
done
docker compose logs api caddy >&2
exit 1
