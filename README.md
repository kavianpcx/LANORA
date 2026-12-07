<p align="center"><img src="https://raw.githubusercontent.com/kavianpcx/LANORA/release/0.2.x/apps/desktop/src-tauri/icons/icon.png" alt="LANORA desktop app icon" width="128"></p>
<p align="center"><a href="README.md">English</a> · <a href="README.fa.md">فارسی</a></p>

# LANORA

**Connect to your friends’ LAN game network, share the host’s virtual IP, and play.**

LANORA is an open-source, self-hosted virtual LAN app for games with LAN support. One person runs the server stack on a Linux VPS with Docker Compose. Players install the native desktop app, enter the server’s address, and enter a password only if the server asks for one. There is no account or hosted LANORA service.

> **Current release: 0.3.0-alpha.3 (experimental pre-release).** The release includes signed Windows and Debian packages, checksums, detached signatures, and a Tauri updater manifest. CI passed frontend/native and isolated Linux networking tests, API/VPS checks, Windows installer build/install/launch, Linux package build/install/launch, and updater signature verification. The v0.2.0-alpha.8 app has no updater, so the first updater-enabled version needs manual installation. Isolated Windows and Linux tests verified the signed upgrade from alpha.2 to alpha.3, including relaunch. Windows-to-Windows public-network play, Windows game traffic, direct P2P/NAT traversal, and game-specific LAN discovery are not verified.
>
> **Access warning:** A public room without a password lets anyone who can reach the server request membership. Only share private-room invite codes with intended players. A modified client may retain EasyTier network data after leaving; treat it as active until that client fully disconnects.

[![CI tests](https://github.com/kavianpcx/LANORA/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/kavianpcx/LANORA/actions/workflows/ci.yml) [![Tagged releases](https://github.com/kavianpcx/LANORA/actions/workflows/release.yml/badge.svg)](https://github.com/kavianpcx/LANORA/actions/workflows/release.yml) [![License: MIT](https://img.shields.io/badge/license-MIT-4355DB)](LICENSE) [![Latest alpha](https://img.shields.io/github/v/release/kavianpcx/LANORA?include_prereleases&label=alpha)](https://github.com/kavianpcx/LANORA/releases)

> **Release source:** Use [`release/0.2.x`](https://github.com/kavianpcx/LANORA/tree/release/0.2.x) when deploying a server for the published alpha. The default `main` branch is a separate development line and does not expose the published app’s shared-network endpoints.

## Desktop preview

![LANORA Linux desktop first-launch screenshot](docs/screenshots/linux-first-launch.png)

*Actual desktop screenshot from a Linux CI smoke test of an earlier alpha. The current Windows UI may differ.*

## Download LANORA

- **Windows 10/11, x64:** [Download the installer](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.3/LANORA_0.3.0-alpha.3_x64-setup.exe) · [SHA-256](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.3/LANORA_0.3.0-alpha.3_x64-setup.exe.sha256) · [Signature](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.3/LANORA_0.3.0-alpha.3_x64-setup.exe.sig)
- **Linux x64, glibc 2.39 or newer:** [Download the .deb package](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.3/LANORA_0.3.0-alpha.3_amd64.deb) · [SHA-256](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.3/LANORA_0.3.0-alpha.3_amd64.deb.sha256) · [Signature](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.3/LANORA_0.3.0-alpha.3_amd64.deb.sig)
- [Release notes and all release assets](https://github.com/kavianpcx/LANORA/releases/tag/v0.3.0-alpha.3) · [Live updater manifest](https://raw.githubusercontent.com/kavianpcx/LANORA/release/0.2.x/updates/alpha/latest.json)

Verify the downloaded file against its SHA-256 sidecar before installing it.

## Set up the desktop clients

LANORA's client is a native Tauri desktop app for Windows and Linux. Install the Windows installer or Linux Debian package from [GitHub Releases](https://github.com/kavianpcx/LANORA/releases). Docker is used for the server; a Dockerized desktop client is not supported because the client needs a graphical desktop and creates a local EasyTier virtual network adapter.

1. Install and open LANORA on each player's computer.
2. Set a display name in **Settings**; no account is needed.
3. Enter the server's HTTPS address and select **Connect to server**.
4. Enter the server’s player password only if requested; otherwise the published app joins the shared network directly.
5. After the app shows your virtual IP, give it to the player hosting the game. Other players use that IP in the game's Direct IP or Join by address option.

On Windows, run the downloaded `.exe` installer. On Debian or Ubuntu, install the downloaded package with `sudo apt install ./LANORA_<version>_amd64.deb`. Verify the downloaded package with its SHA-256 sidecar first.

The VPS address connects the app to the LANORA API. Game traffic uses EasyTier's virtual network, not the API. Automatic LAN discovery depends on the game; some games require Direct IP and may not support broadcast or multicast discovery.

For local development on the same computer, the API can be reached at `http://localhost:8080` or `http://127.0.0.1:8080`. Public servers must use HTTPS. `localhost` always means the computer running the desktop app; it cannot reach a VPS. Port 1420 is the frontend development server, not the API.

## Run your own server with Docker Compose

The supported self-hosted server runs on a Linux VPS using Docker Compose. Compose builds the Go API and Caddy containers from this repository and runs the pinned EasyTier relay image. Use the Compose file from the release branch to build the matching API from source.

You need a Linux VPS with a public IP, a domain whose DNS points to that IP, Docker Engine with the Compose plugin, Git, and OpenSSL. Allow inbound **TCP 80 and 443**, **UDP 443**, and **TCP/UDP 11010** through both the VPS firewall and your hosting provider firewall. Port 8080 is internal; do not expose it publicly.

On the VPS, run:

~~~sh
git clone --branch release/0.2.x https://github.com/kavianpcx/LANORA.git
cd LANORA
bash scripts/setup-server.sh
~~~

The setup script asks for the domain, creates a private `.env` file, generates an administrator token and a separate relay secret, validates the Compose configuration, and starts the services with `docker compose up -d --build`. It prints the HTTPS server address when it finishes. Keep `.env` private and never send it to players or commit it to Git.

After DNS points to the VPS and Caddy has obtained its TLS certificate, verify the API health check over HTTPS:

~~~sh
curl --fail https://games.example.com/api/v1/health
~~~

Replace `games.example.com` with your domain. To inspect or update the stack from the repository directory, use:

~~~sh
docker compose ps
docker compose logs --tail=100
~~~

To update the checkout and rebuild the services:

~~~sh
git pull --ff-only
docker compose up -d --build
~~~

Compose keeps the SQLite database and Caddy certificates in named Docker volumes. Do not use `docker compose down --volumes` for a routine update; it deletes persistent data. Back up `.env` and the `lanora_data`, `caddy_data`, and `caddy_config` volumes before server maintenance.

## How LANORA works

The published Go API authorizes players on a shared network. The desktop app starts EasyTier on each computer, which carries game traffic over the virtual network. The API handles control and authorization; game traffic uses EasyTier and does not pass through the API. LANORA does not change the system default gateway or global proxy.

## What has been tested

Development CI runs Go API, desktop unit, and Compose checks. The published alpha passed native installer smoke tests, isolated signed update and relaunch, and local API/Compose tests. These checks do not prove gameplay over independent networks.

This does **not** verify two PCs on separate internet connections, Windows game traffic, an external VPS relay, direct P2P, or a specific game. Read the [network test limits](docs/ROADMAP.md) before treating the alpha as ready for public gaming.

## Guides

- [First steps](docs/GETTING_STARTED.md)
- [Desktop installation](docs/INSTALLATION.md)
- [How networking works](docs/NETWORKING.md)
- [Security notes](docs/SECURITY.md)
- [Configuration](docs/CONFIGURATION.md)
- [Troubleshooting](docs/TROUBLESHOOTING.md)
- [Building from source](docs/BUILDING.md)

## Project layout

| Path | Purpose |
|---|---|
| apps/desktop | Tauri 2, React, TypeScript, and Rust desktop client |
| services/api | Go API and SQLite storage |
| docker-compose.yml and deploy/docker | Self-hosted API, HTTPS proxy, and EasyTier relay |
| docs | Setup, networking, security, and release guides |

LANORA is MIT-licensed. EasyTier has its own license; see [third-party notices](THIRD_PARTY_LICENSES.md).
