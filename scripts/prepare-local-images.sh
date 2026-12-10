#!/usr/bin/env bash
# Build the API and Caddy image contexts without pulling Docker Hub or GCR images.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $(uname -s) == Linux && $(uname -m) == x86_64 ]] || { echo 'This setup path supports Linux x86-64.' >&2; exit 1; }
[[ $# -le 1 && ( ${1:-} == '' || ${1:-} == --prebuilt ) ]] ||
  { echo 'Usage: bash scripts/prepare-local-images.sh [--prebuilt]' >&2; exit 1; }
for tool in curl tar sha256sum busybox; do
  command -v "$tool" >/dev/null || { echo "Missing $tool. On Ubuntu install busybox-static and ca-certificates." >&2; exit 1; }
done
if [[ ${1:-} != --prebuilt ]] && ! command -v go >/dev/null; then
  echo 'Install golang-go or use --prebuilt.' >&2; exit 1
fi
[[ -s /etc/ssl/certs/ca-certificates.crt ]] || { echo 'Install ca-certificates first.' >&2; exit 1; }
[[ ! -e .lanora-local-images && ! -L .lanora-local-images ]] || { echo 'Local image context already exists; no files were changed.' >&2; exit 1; }
# BusyBox must be static to run with no base image.
if ldd "$(command -v busybox)" 2>&1 | grep -Eq '=>|ld-linux'; then
  echo 'Install busybox-static, not the dynamically linked BusyBox package.' >&2
  exit 1
fi
stage=$(mktemp -d .lanora-images-stage.XXXXXXXX)
trap 'rm -rf -- "$stage"' EXIT
mkdir -p "$stage"/{api/data,caddy}
chmod 755 "$stage/api/data"
caddy_version=2.11.9
caddy_digest=5b8cb7faf8726a2028ad96a66e54e6e81e8f361bc6175e5d22bbd997cc5177fb
curl --proto '=https' --proto-redir '=https' -fLsS --max-time 120 \
  -o "$stage/caddy.tgz" "https://github.com/caddyserver/caddy/releases/download/v$caddy_version/caddy_${caddy_version}_linux_amd64.tar.gz"
printf '%s  %s\n' "$caddy_digest" "$stage/caddy.tgz" | sha256sum --strict -c
tar -xOzf "$stage/caddy.tgz" caddy > "$stage/caddy/caddy"
rm "$stage/caddy.tgz"
chmod 755 "$stage/caddy/caddy"
cp "$(command -v busybox)" "$stage/caddy/wget"
cp deploy/docker/Caddyfile deploy/docker/Caddyfile.ip "$stage/caddy/"
cp /etc/ssl/certs/ca-certificates.crt "$stage"/caddy/
cp /etc/ssl/certs/ca-certificates.crt "$stage"/api/
if [[ ${1:-} == --prebuilt ]]; then
  curl --proto '=https' --proto-redir '=https' -fLsS --max-time 120 \
    -o "$stage/api/lanora-api" https://github.com/kavianpcx/LANORA/releases/download/server-v0.3.0-1/lanora-api-linux-amd64
  printf '%s  %s\n' 5a2e1256a1b3da8ae2f1f0d25f069db19c33d54d231ca06e5535a73e087b8cb5 \
    "$stage/api/lanora-api" | sha256sum --strict -c
  chmod 755 "$stage/api/lanora-api"
else
  printf 'Building LANORA API locally with one worker. This can take a few minutes.\n'
  out="$PWD/$stage/api/lanora-api"
  (
    cd services/api
    GOWORK=off GOPROXY=https://proxy.golang.org GOSUMDB=sum.golang.org GOTOOLCHAIN=go1.27.4 \
      GOMAXPROCS=1 CGO_ENABLED=0 go build -p=1 -mod=readonly -trimpath -ldflags='-s -w' -o "$out" ./cmd/lanora-api
  )
fi
cat > "$stage/api/Dockerfile" <<'DOCKER'
FROM scratch
COPY lanora-api /lanora-api
COPY ca-certificates.crt /etc/ssl/certs/ca-certificates.crt
COPY --chown=65532:65532 data /data
USER 65532:65532
EXPOSE 8080
ENTRYPOINT ["/lanora-api"]
DOCKER
cat > "$stage/caddy/Dockerfile" <<'DOCKER'
FROM scratch
ENV XDG_CONFIG_HOME=/config XDG_DATA_HOME=/data HOME=/root PATH=/bin:/usr/bin
COPY caddy /bin/caddy
COPY wget /bin/wget
COPY ca-certificates.crt /etc/ssl/certs/ca-certificates.crt
COPY Caddyfile Caddyfile.ip /etc/caddy/
DOCKER
mv -T -- "$stage" .lanora-local-images
trap - EXIT
printf 'Local API and Caddy build contexts prepared. Use setup-server.sh --local-images.\n'
