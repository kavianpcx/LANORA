#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ ! -f docker-compose.yml || ! -f .env.example ]]; then echo 'Run this from a LANORA checkout.' >&2; exit 1; fi
if ! command -v docker >/dev/null || ! docker compose version >/dev/null 2>&1; then echo 'Install Docker Engine and the Docker Compose plugin first: https://docs.docker.com/engine/install/' >&2; exit 1; fi
if ! command -v openssl >/dev/null; then echo 'Install openssl first.' >&2; exit 1; fi
if [[ $# -gt 1 || (${1:-} != '' && ${1:-} != --local-images) ]]; then
  echo 'Usage: bash scripts/setup-server.sh [--local-images]' >&2
  exit 1
fi
use_local_images=0
if [[ ${1:-} == --local-images ]]; then
  use_local_images=1
  for component in api caddy; do
    [[ -s ".lanora-local-images/$component/Dockerfile" ]] ||
      { echo 'Run bash scripts/prepare-local-images.sh first.' >&2; exit 1; }
  done
fi
configure_local_images() {
  if ((use_local_images)) && ! grep -q '^LANORA_API_BUILD_CONTEXT=' .env; then
    printf '\nLANORA_API_BUILD_CONTEXT=.lanora-local-images/api\nLANORA_API_DOCKERFILE=Dockerfile\nLANORA_CADDY_BUILD_CONTEXT=.lanora-local-images/caddy\nLANORA_CADDY_DOCKERFILE=Dockerfile\n' >> .env
  fi
}
verify_ip_https() {
  printf '%s\n' 'Waiting for the trusted HTTPS certificate and the LANORA API…'
  local ready=0 attempt
  for ((attempt=0; attempt<12; attempt++)); do
    if curl --noproxy '*' --proto '=https' --connect-to "$1:443:127.0.0.1:443" \
        --connect-timeout 2 --max-time 3 -fsS -o /dev/null "https://$1/api/v1/health"; then
      ready=1
      break
    fi
    sleep 3
  done
  if ((!ready)); then
    printf '%s\n' 'HTTPS was not verified. Check inbound TCP 80/443 and docker compose logs caddy. Do not ignore certificate warnings.' >&2
    return 1
  fi
  printf 'Player address (verified locally; test from another network): https://%s\n' "$1"
}
if [[ -e .env ]]; then
  chmod 600 .env
  configure_local_images
  echo 'Existing .env found. Keeping its settings and starting the current services.'
  docker compose config --quiet >/dev/null
  docker compose up -d --build
  bash scripts/server.sh migrate-legacy-player-code
  public_host="$(sed -n 's/^LANORA_PUBLIC_HOST=//p' .env | head -n 1)"
  printf '\nLANORA services started.\n'
  bash scripts/server.sh status || true
  if [[ "$public_host" =~ ^[A-Za-z0-9.-]+$ ]]; then
    if grep -qx 'LANORA_CADDY_CONFIG=Caddyfile.ip' .env; then
      verify_ip_https "$public_host"
    else
      printf 'Players connect to: https://%s\n' "$public_host"
    fi
  fi
  printf 'Check server status with: bash scripts/server.sh status\n'
  exit 0
fi
# Do not install a second public listener over a running Lanowatch/Caddy.
if command -v ss >/dev/null; then
  listening=$(ss -H -ltn '( sport = :80 or sport = :443 )') || exit 1
  if [[ -n $listening ]]; then
    echo 'TCP 80 or 443 is already in use. Nothing was stopped or changed. Use a separate VPS or free those ports before setup.' >&2
    exit 1
  fi
fi

valid_public_ipv4() {
  [[ $1 =~ ^(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})$ ]] || return 1
  local a=${BASH_REMATCH[1]} b=${BASH_REMATCH[2]} c=${BASH_REMATCH[3]} d=${BASH_REMATCH[4]}
  ((a > 0 && a < 224 && b <= 255 && c <= 255 && d <= 255)) || return 1
  ! ((a == 10 || a == 127 || (a == 100 && b >= 64 && b <= 127) ||
      (a == 169 && b == 254) || (a == 172 && b >= 16 && b <= 31) ||
      (a == 192 && b == 168) || (a == 192 && b == 0 && (c == 0 || c == 2)) ||
      (a == 192 && b == 88 && c == 99) ||
      (a == 198 && (b == 18 || b == 19 || (b == 51 && c == 100))) ||
      (a == 203 && b == 0 && c == 113)))
}

# Kernel routing lookup only: no packets or third-party IP service.
route_source=''
if command -v ip >/dev/null; then
  route_source="$(ip -4 route get 192.0.2.1 2>/dev/null |
    awk 'NR==1 {for (i=1; i<NF; i++) if ($i=="src") {print $(i+1); exit}}' || true)"
fi

is_dns_hostname() {
  local name=$1 label
  local -a labels
  [[ ${#name} -le 253 && "$name" == *.* && "$name" != .* && "$name" != *. ]] || return 1
  IFS=. read -r -a labels <<< "$name"
  for label in "${labels[@]}"; do
    [[ "$label" =~ ^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$ ]] || return 1
  done
  # The supported Caddy setup uses DNS names, not certificates for bare IPs.
  [[ "${labels[${#labels[@]}-1]}" =~ [A-Za-z] ]]
}
if valid_public_ipv4 "$route_source"; then
  printf 'Detected public IPv4: %s\n' "$route_source"
  read -r -p "Server address [$route_source; Enter to use it]: " host || exit 1
  host=${host:-$route_source}
else
  printf '%s\n' 'No public IPv4 detected. Find it in your hosting panel (not the private IP).'
  read -r -p 'Public IPv4 or DNS hostname pointed at this VPS: ' host || exit 1
fi
ip_https=0
if valid_public_ipv4 "$host"; then
  ip_https=1
  command -v curl >/dev/null || { echo 'Install curl to verify the HTTPS certificate.' >&2; exit 1; }
elif ! is_dns_hostname "$host"; then
  echo 'Enter a public IPv4 or DNS hostname, not a private IP, URL, or path.' >&2
  exit 1
fi
printf 'Planned client URL: https://%s\n' "$host"
while true; do
  read -r -p 'Require a password for players? [Y/n]: ' password_choice
  case "${password_choice,,}" in
    ''|y|yes) require_player_password=1; break ;;
    n|no) require_player_password=0; break ;;
    *) echo 'Choose Yes or No.' ;;
  esac
done
if [[ "$require_player_password" == 0 ]]; then
  echo 'WARNING: anyone who can reach this server may join its shared gaming network.'
  echo 'Passwordless player access does not change administrator or EasyTier relay security.'
fi
admin_secret="$(openssl rand -hex 32)"
relay_secret="$(openssl rand -hex 32)"
umask 077
sed -e "s/^LANORA_PUBLIC_HOST=.*/LANORA_PUBLIC_HOST=$host/" \
    -e "s/^LANORA_ADMIN_TOKEN=.*/LANORA_ADMIN_TOKEN=$admin_secret/" \
    -e "s/^LANORA_RELAY_SECRET=.*/LANORA_RELAY_SECRET=$relay_secret/" \
    -e "s|^LANORA_RELAY_PEER_URL=.*|LANORA_RELAY_PEER_URL=tcp://$host:11010|" \
    .env.example > .env
if ((ip_https)); then printf '\nLANORA_CADDY_CONFIG=Caddyfile.ip\n' >> .env; fi
unset admin_secret relay_secret
configure_local_images
if ! docker compose config --quiet >/dev/null 2>&1; then echo 'Compose configuration failed. Check .env.' >&2; exit 1; fi
docker compose up -d --build
if [[ "$require_player_password" == 1 ]]; then
  bash scripts/server.sh player-auth enable
else
  bash scripts/server.sh player-auth disable
fi
printf '\nLANORA containers started. Current local service status:\n'
bash scripts/server.sh status || true
if ((ip_https)); then
  verify_ip_https "$host"
else
  printf 'Player address (verify HTTPS from another network): https://%s\n' "$host"
fi
if [[ "$require_player_password" == 0 ]]; then
  printf 'Player password protection is disabled. Anyone who can reach this server may join.\n'
else
  printf 'Player password protection is enabled. Share your chosen password privately.\n'
fi
printf 'Open inbound TCP 80/443 and TCP/UDP 11010. Check health with:\n  curl -f https://%s/api/v1/health\n' "$host"

printf "Inspect local status with: bash scripts/server.sh status\n"
