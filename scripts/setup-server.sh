#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ ! -f docker-compose.yml || ! -f .env.example ]]; then echo 'Run this from a LANORA checkout.' >&2; exit 1; fi
if ! command -v docker >/dev/null || ! docker compose version >/dev/null 2>&1; then echo 'Install Docker Engine and the Docker Compose plugin first: https://docs.docker.com/engine/install/' >&2; exit 1; fi
if ! command -v openssl >/dev/null; then echo 'Install openssl first.' >&2; exit 1; fi
fail() { echo "$*" >&2; exit 1; }
port=${LANORA_HTTPS_PORT:-${PORT:-}}
setup_options=0
custom_tls=0
cert=''
key=''
while (($#)); do
  (($# >= 2)) || fail "Missing value for $1"
  case "$1" in
    --https-port) port=$2; setup_options=1 ;;
    --tls-cert) cert=$2; setup_options=1 ;;
    --tls-key) key=$2; setup_options=1 ;;
    *) fail "Unknown option: $1" ;;
  esac
  shift 2
done
if [[ -n $cert && -n $key ]]; then
  custom_tls=1
  for path in "$cert" "$key"; do
    [[ $path =~ ^/[a-zA-Z0-9_./-]+$ && -f $path && -r $path ]] ||
      fail 'Provide readable absolute PEM paths using --tls-cert and --tls-key (no spaces or special characters).'
  done
elif [[ -n $cert || -n $key ]]; then
  fail 'Provide both --tls-cert and --tls-key.'
fi
client_url() {
  printf 'https://%s' "$1"
  if [[ $2 != 443 ]]; then printf ':%s' "$2"; fi
}
verify_ip_https() {
  printf '%s\n' 'Waiting for the trusted HTTPS certificate and the LANORA API…'
  local ready=0 attempt url
  url="$(client_url "$1" "$2")"
  for ((attempt=0; attempt<12; attempt++)); do
    if curl --noproxy '*' --proto '=https' --connect-to "$1:$2:127.0.0.1:$2" \
        --connect-timeout 2 --max-time 3 -fsS -o /dev/null "$url/api/v1/health"; then
      ready=1
      break
    fi
    sleep 3
  done
  if ((!ready)); then
    printf '%s\n' 'HTTPS was not verified. Check the certificate, published HTTPS port, and docker compose logs caddy. Do not ignore certificate warnings.' >&2
    return 1
  fi
  printf 'Player address (verified locally; test from another network): %s\n' "$url"
}
if [[ -e .env ]]; then
  ((setup_options == 0)) || fail 'Existing .env left unchanged. Follow the README migration steps for an existing deployment.'
  port="$(sed -n 's/^LANORA_HTTPS_PORT=//p' .env | head -n 1)"
  port=${port:-443}
  [[ $port =~ ^[1-9][0-9]{0,4}$ ]] && ((port <= 65535)) || fail 'Invalid LANORA_HTTPS_PORT in .env.'
  chmod 600 .env
  echo 'Existing .env found. Keeping its settings and starting the current services.'
  echo 'Player access is kept. To set a new password, from the LANORA directory run: bash scripts/server.sh player-auth change'
  docker compose config --quiet >/dev/null
  docker compose up -d --build
  bash scripts/server.sh migrate-legacy-player-code
  public_host="$(sed -n 's/^LANORA_PUBLIC_HOST=//p' .env | head -n 1)"
  printf '\nLANORA services started.\n'
  bash scripts/server.sh status || true
  if [[ "$public_host" =~ ^[A-Za-z0-9.-]+$ ]]; then
    if grep -Eqx 'LANORA_CADDY_CONFIG=Caddyfile[.](ip|custom|custom-port)' .env; then
      verify_ip_https "$public_host" "$port"
    else
      printf 'Players connect to: %s\n' "$(client_url "$public_host" "$port")"
    fi
  fi
  printf 'Check server status with: bash scripts/server.sh status\n'
  exit 0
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
if [[ -z $port ]]; then
  read -r -p 'Public HTTPS port assigned to this server (for example 443 or 8443): ' port || exit 1
fi
[[ $port =~ ^[1-9][0-9]{0,4}$ ]] && ((port <= 65535 && port != 80 && port != 11010)) ||
  fail 'Choose a public HTTPS port from 1–65535, except 80 (certificate checks) and 11010 (reserved for the relay).'
custom_port=0
[[ $port == 443 ]] || custom_port=1
if ((custom_tls)); then
  command -v curl >/dev/null || fail 'Install curl to verify HTTPS.'
  identity_flag=-verify_hostname
  if ((ip_https)); then identity_flag=-verify_ip; fi
  openssl verify -purpose sslserver "$identity_flag" "$host" -untrusted "$cert" "$cert" >/dev/null ||
    fail 'The PEM full chain must be trusted, current, and cover the public host.'
  cert_pub="$(openssl x509 -in "$cert" -noout -pubkey)" || fail 'Invalid certificate.'
  key_pub="$(openssl pkey -in "$key" -passin pass: -pubout)" || fail 'Invalid or encrypted private key.'
  [[ -n $cert_pub && $cert_pub == "$key_pub" ]] || fail 'The TLS certificate and key do not match.'
fi
# Keep existing host services intact and fail clearly when the selected port is busy.
if command -v ss >/dev/null; then
  socket_filter="( sport = :$port )"
  if ((!custom_tls)); then socket_filter="( sport = :80 or sport = :$port )"; fi
  listening=$(ss -H -ltn "$socket_filter") || exit 1
  if [[ -n $listening ]]; then
    if ((custom_tls)); then fail "TCP port $port is already in use. Nothing was stopped or changed."; fi
    fail "TCP port 80 or $port is already in use. Nothing was stopped or changed. Choose a free HTTPS port or use a trusted certificate."
  fi
fi
printf 'Planned client URL: %s\n' "$(client_url "$host" "$port")"
while true; do
  printf '%s' 'Require a password for players? Type yes or no: ' >&2
  if ! read -r password_choice; then
    fail 'No player-password choice was entered. Setup stopped before starting LANORA.'
  fi
  case "${password_choice,,}" in
    y|yes) require_player_password=1; break ;;
    n|no) require_player_password=0; break ;;
    *) echo 'Enter yes or no; there is no default.' >&2 ;;
  esac
done
if [[ "$require_player_password" == 0 ]]; then
  echo 'WARNING: anyone who can reach this server may join its shared gaming network.'
  echo 'Passwordless player access does not change administrator or EasyTier relay security.'
fi
echo 'Generating internal administrator and relay credentials, not a player password.'
admin_secret="$(openssl rand -hex 32)"
relay_secret="$(openssl rand -hex 32)"
umask 077
sed -e "s/^LANORA_PUBLIC_HOST=.*/LANORA_PUBLIC_HOST=$host/" \
    -e "s/^LANORA_ADMIN_TOKEN=.*/LANORA_ADMIN_TOKEN=$admin_secret/" \
    -e "s/^LANORA_RELAY_SECRET=.*/LANORA_RELAY_SECRET=$relay_secret/" \
    -e "s|^LANORA_RELAY_PEER_URL=.*|LANORA_RELAY_PEER_URL=tcp://$host:11010|" \
    .env.example > .env
if ((custom_tls)); then
  printf '\nCOMPOSE_FILE=docker-compose.yml:docker-compose.custom-tls.yml\nLANORA_CADDY_CONFIG=Caddyfile.custom\nLANORA_HTTPS_PORT=%s\nLANORA_TLS_CERT=%s\nLANORA_TLS_KEY=%s\n' "$port" "$cert" "$key" >> .env
elif ((custom_port)); then
  printf '\nLANORA_CADDY_CONFIG=Caddyfile.custom-port\nLANORA_HTTPS_PORT=%s\n' "$port" >> .env
elif ((ip_https)); then
  printf '\nLANORA_CADDY_CONFIG=Caddyfile.ip\n' >> .env
fi
unset admin_secret relay_secret
if ! docker compose config --quiet >/dev/null 2>&1; then echo 'Compose configuration failed. Check .env.' >&2; exit 1; fi
docker compose up -d --build
if [[ "$require_player_password" == 1 ]]; then
  bash scripts/server.sh player-auth enable || fail 'The player password was not set. From the LANORA directory retry with: bash scripts/server.sh player-auth enable'
else
  bash scripts/server.sh player-auth disable
fi
printf '\nLANORA containers started. Current local service status:\n'
bash scripts/server.sh status || true
if ((ip_https || custom_port || custom_tls)); then
  verify_ip_https "$host" "$port"
else
  printf 'Player address (verify HTTPS from another network): https://%s\n' "$host"
fi
if [[ "$require_player_password" == 0 ]]; then
  printf 'Player password protection is disabled. Anyone who can reach this server may join.\n'
else
  printf 'Player password protection is enabled. Share your chosen password privately.\n'
fi
if ((custom_tls)); then
  printf 'Allow inbound TCP %s and TCP/UDP 11010 for intended players.\n' "$port"
elif ((custom_port)); then
  printf 'Allow inbound TCP 80, TCP/UDP %s, and TCP/UDP 11010 for intended players.\n' "$port"
else
  printf 'Allow inbound TCP 80, TCP %s, and TCP/UDP 11010 for intended players.\n' "$port"
fi
printf 'Check health with:\n  curl -f %s/api/v1/health\n' "$(client_url "$host" "$port")"

printf "Inspect local status with: bash scripts/server.sh status\n"
