# Troubleshooting

## The app cannot reach the server

Check that the server URL is the printed HTTPS address, including its port when shown. Check internet access, DNS, TLS certificate validity, and that the VPS allows inbound TCP 80 and the selected HTTPS port for automatic certificates. Do not add -k to curl and do not disable certificate checks in the app.

For a backend running on the same computer as the desktop app, use `http://localhost:8080`, `http://127.0.0.1:8080`, or `http://[::1]:8080`. Bare loopback input such as `localhost:8080` also uses HTTP. Port 8080 is the backend API default in the Compose setup; the Tauri/Vite development UI uses port 1420 and is not the API. `localhost` always means the computer running the LANORA client. Public hosts default to HTTPS, and LANORA does not fall back to public HTTP. Plain HTTP to a private-LAN host is rejected by the current client.

On the VPS, run:

~~~sh
bash scripts/server.sh status
bash scripts/server.sh doctor
bash scripts/server.sh logs
~~~

`doctor` checks services from the VPS and reports whether the password policy and database summary are available. Its public HTTPS and relay checks are deliberately marked not checked; use another internet connection to confirm those paths.

To verify from outside the VPS, run `curl -f https://YOUR_DOMAIN:PORT/api/v1/health` from another computer. Omit `:PORT` if the server uses 443.

## The server password is rejected

Check the spelling and try again. The password is case-sensitive. The server owner can check the current policy with `bash scripts/server.sh player-auth status`, or set a new password with `bash scripts/server.sh player-auth change`. Passwords are not displayed or recoverable. Older alpha servers may still request their existing shared access code; the same dialog accepts that code.

After the owner changes or disables the password, the app's existing player sessions are revoked and players must reconnect. A modified client may retain the old EasyTier overlay until it exits; see [Security](SECURITY.md#changing-player-access).

## The app says the server's password policy is unavailable

The client fails closed if the server cannot provide authentication discovery. Update the server using `bash scripts/server.sh update`. If an older alpha server returns 404 for the discovery endpoint, the client falls back to the previous access-code prompt; other discovery failures are shown as errors and never treated as passwordless access.

## The app says relay is not configured

The server owner should check LANORA_RELAY_PEER_URL in .env and ensure TCP/UDP port 11010 is reachable. The API must be restarted after changing the variable:

~~~sh
docker compose up -d --build
bash scripts/server.sh status
~~~

## No virtual IP appears

If you are on `v0.3.0-alpha.3`, [update the desktop app to `v0.3.0-alpha.4`](https://github.com/kavianpcx/LANORA/releases/tag/v0.3.0-alpha.4). This release fixes a mismatch between the local control port EasyTier opens and the one the app reads. There is no need to reinstall the server for this fix.

The control API being reachable only proves that the server can authorize the client. The Windows/Linux adapter still needs to start. Retry from the app, check that LANORA is allowed to create its virtual adapter, and ask the operator to confirm the relay container is running. Do not disable the firewall globally.

On Linux, the packaged EasyTier binary needs the network capability configured by package installation. On Windows, allow the adapter/driver prompt if one is shown. The exact alpha.4 Windows installer obtained an OS-verified virtual IP in a private Windows test network. Windows gameplay through a public VPS or across different ISPs was not tested end to end.

## The connected screen says server interrupted

The API stopped receiving a fresh heartbeat. LANORA keeps a still-running EasyTier tunnel visible while server presence is stale, so this status does not by itself mean that game traffic stopped. Restore access to the server and reconnect if the status does not recover. Peer route and latency data are reported separately and may become unknown when their reading gets stale.

## A friend is listed as app-online, but the game cannot reach them

App online means their client sent an API heartbeat recently. Check whether an EasyTier route is shown beside their virtual IP. Unknown route means EasyTier did not report the peer. A route still does not prove that the game accepts traffic.

Both computers should join the same server and share the host player's virtual IP through the game's Direct IP feature. LAN discovery via broadcast or multicast varies by game and has not been verified.

## The network works but regular internet is affected

LANORA starts EasyTier with exit nodes disabled and does not set the system proxy or default gateway. If your machine's normal route changes, disconnect LANORA and collect [diagnostic information](SECURITY.md#diagnostic-data) without sharing tokens or network secrets. Report the OS, LANORA version, server setup and output of route-print or ip route; redact public IPs if desired.
