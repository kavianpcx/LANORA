FROM caddy:2.11.9-alpine
COPY deploy/docker/Caddyfile /etc/caddy/Caddyfile
COPY deploy/docker/Caddyfile.ip /etc/caddy/Caddyfile.ip
COPY deploy/docker/Caddyfile.custom /etc/caddy/Caddyfile.custom
COPY deploy/docker/Caddyfile.custom-port /etc/caddy/Caddyfile.custom-port
