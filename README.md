<p align="center"><img src="https://raw.githubusercontent.com/kavianpcx/LANORA/release/0.2.x/apps/desktop/src-tauri/icons/icon.png" alt="LANORA desktop app icon" width="128"></p>
<p align="center"><a href="README.md">English</a> · <a href="README.fa.md">فارسی</a></p>

# LANORA

![LANORA desktop first-launch screenshot on Linux](docs/screenshots/linux-first-launch.png)

*Real Linux screenshot captured in a desktop CI smoke test. The Windows interface and details in newer alpha builds may differ.*

**Connect to your private game network, copy the host’s virtual IP, and play.**

LANORA is an open-source, self-hosted virtual LAN app for friends playing LAN-supported games over the internet. One person runs the server on a Linux VPS. Players install the desktop app, enter the server address, and provide a password only when the server owner requires one. There is no account and no website.

> **Current release: 0.3.0-alpha.4 (experimental pre-release).** This desktop update fixes how LANORA reads its virtual IP from EasyTier. The exact published Windows installer obtained a virtual IP on a private test network, and Windows confirmed it on the network adapter. Debian installation and the API/VPS command checks passed CI. An existing server does not need to be reinstalled for this fix. The downloads include Tauri updater signatures and checksums. If you have `v0.2.0-alpha.8` or earlier, download the new installer manually. Cross-Internet Windows gameplay, direct P2P/NAT traversal and game-specific LAN discovery remain unverified.
>
> **Security limit:** Changing the player-password policy revokes API sessions and rotates the current network identity, but cannot force a modified client already connected to the old EasyTier overlay to disconnect. Ask all players to fully disconnect and rejoin after a policy change.

[![CI](https://github.com/kavianpcx/LANORA/actions/workflows/ci.yml/badge.svg?branch=release/0.2.x)](https://github.com/kavianpcx/LANORA/actions/workflows/ci.yml) [![Desktop builds](https://github.com/kavianpcx/LANORA/actions/workflows/windows.yml/badge.svg?branch=release/0.2.x)](https://github.com/kavianpcx/LANORA/actions/workflows/windows.yml) [![License: MIT](https://img.shields.io/badge/license-MIT-4355DB)](LICENSE) [![Latest alpha](https://img.shields.io/github/v/release/kavianpcx/LANORA?include_prereleases&label=alpha)](https://github.com/kavianpcx/LANORA/releases)

## Start the LANORA server

On the Linux VPS, use the same user for both commands. Install Git, OpenSSL, curl, Docker Engine, and the Docker Compose and Buildx plugins; make sure your user can run Docker. See [VPS prerequisites](docs/SELF_HOSTING.md#1-prepare-the-vps).

**1. Download or safely update**

```bash
dir="${LANORA_DIR:-$HOME/LANORA}"; url=https://github.com/kavianpcx/LANORA.git
if [ ! -e "$dir" ] && [ ! -L "$dir" ]; then
  git clone --branch release/0.2.x --depth 1 "$url" "$dir"
elif [ ! -L "$dir" ] && [ -d "$dir/.git" ] &&
  [ "$(git -C "$dir" config --local --get remote.origin.url)" = "$url" ] &&
  [ "$(git -C "$dir" branch --show-current)" = release/0.2.x ] &&
  git -C "$dir" diff --quiet HEAD --; then
  git -C "$dir" fetch --no-tags "$url" refs/heads/release/0.2.x &&
  git -C "$dir" merge-base --is-ancestor HEAD FETCH_HEAD &&
  git -C "$dir" merge --ff-only FETCH_HEAD
else
  printf '%s\n' 'LANORA: existing folder left unchanged. Check its location, origin, branch and local edits.' >&2
  false
fi
```

This uses `$HOME/LANORA` from any working directory. It only fast-forwards the clean, matching GitHub checkout. It does not replace another folder or reset local work. Already installed elsewhere? Set `export LANORA_DIR=/absolute/path/to/your/LANORA` to that existing folder before running both steps; do not make a second copy or move your data. See [updating an existing installation](docs/SELF_HOSTING.md#updating-an-existing-installation).

**2. Start the server**

```bash
LANORA_SHOW_PLAYER_PASSWORD=1 bash "${LANORA_DIR:-$HOME/LANORA}/scripts/setup-server.sh"
```

Enter the public IP or DNS name without `https://`. On a new installation, type **yes** to choose your own password (at least 12 characters). The first entry is visible so you can copy it; confirmation is hidden. Use a private, unrecorded terminal, or omit `LANORA_SHOW_PLAYER_PASSWORD=1` to hide both entries. Type **no** to allow anyone who can reach the server to join without a password. Enter alone does not choose for you. An existing installation keeps its access settings and data.

- **Default HTTPS:** TCP 80/443 must be free on the VPS and reachable from outside for the normal HTTPS setup. If you see `TCP 80 or 443 is already in use`, the installer has not changed either service.
- **Custom HTTPS:** [Start on a free TCP port you choose](docs/SELF_HOSTING.md#custom-https-port) with Compose 2.24.4+ and a trusted certificate for the exact IP/DNS name. Use the same script path as in step 2 with the guide's options; 8443 is only an example. This mode does not require 80/443.
- **Playing online:** The EasyTier relay still needs TCP and UDP 11010. When setup finishes, copy the complete **Player address** (or **Players connect to** line) into LANORA, including any port shown. A local start does not prove that the firewall, TLS, or relay works from another network.

**If startup reports an error:** For Docker/Compose/Buildx or permission errors, fix the prerequisite for the same VPS user. If `HTTPS was not verified` follows `LANORA containers started`, check the certificate, chosen port and Caddy logs: the containers may already be running. Do not delete `.env` or the Docker volumes.

[Server setup and troubleshooting](docs/SELF_HOSTING.md)

## Download and connect as a player

These links point to the `v0.3.0-alpha.4` prerelease. Both installers are signed, and the release includes SHA-256 checksums and detached signatures. The app’s live updater manifest is published at the [updater manifest](https://raw.githubusercontent.com/kavianpcx/LANORA/release/0.2.x/updates/alpha/latest.json).

- **Windows 10/11 x64:** [Download the installer](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.4/LANORA_0.3.0-alpha.4_x64-setup.exe) · [SHA-256](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.4/LANORA_0.3.0-alpha.4_x64-setup.exe.sha256) · [Signature](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.4/LANORA_0.3.0-alpha.4_x64-setup.exe.sig)
- **Linux x64 (.deb):** [Download the .deb package](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.4/LANORA_0.3.0-alpha.4_amd64.deb) · [SHA-256](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.4/LANORA_0.3.0-alpha.4_amd64.deb.sha256) · [Signature](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.4/LANORA_0.3.0-alpha.4_amd64.deb.sig)
- [View release notes and all assets](https://github.com/kavianpcx/LANORA/releases/tag/v0.3.0-alpha.4)

The Linux amd64 package was tested on Ubuntu 24.04 and requires glibc 2.39 or newer.

1. Install and open LANORA. Choose a display name; no signup is needed.
2. Enter the server address and press **Connect**. LANORA asks for a password only when that server requires one.
3. When LANORA reports your virtual IP, share it with the friend hosting the game.
4. Other players enter the host’s **virtual IP** in the game’s Direct IP / Join by address option. The VPS address is only for connecting LANORA.

LAN discovery is not guaranteed for every game. Games that rely on broadcast or multicast may require Direct IP.

The Settings panel groups avatar, language, and appearance. Edit your display name from the titlebar profile menu. To upgrade from `v0.3.0-alpha.2`, open the version menu and choose **Check for Updates**, then explicitly confirm installation. `v0.2.0-alpha.8` has no updater; install the new package manually.

## What has been tested

The release workflow exercises API authorization and race tests, frontend and Rust tests, Docker deployment checks, Windows installer build/install/launch, and Linux package build/install/launch. In an isolated Linux test, two clients join the shared network, receive distinct EasyTier IPs, exchange real TCP and UDP traffic through the relay, and keep their default routes unchanged. Avatar-sync API tests cover two independently authorized memberships, updates, validation, and persistence after reconnect; they are not two separate desktop PCs.

This does **not** verify two separate internet connections, a Windows tunnel carrying game traffic, direct P2P/NAT traversal, an external VPS relay, or any specific game. See the [network test limits](https://github.com/kavianpcx/LANORA/blob/release/0.2.x/docs/ROADMAP.md).

## How LANORA works

The self-hosted Go API publishes whether player passwords are required, then authorizes each player and coordinates membership. Passwords are stored as PBKDF2-SHA256 hashes. A passwordless server still creates authenticated player sessions, but anyone who can reach it can request membership. Administrator authentication and internal EasyTier relay credentials remain separate and protected. Authenticated profile updates synchronize each player's selected avatar and display name to other members. Server latency measures an actual API request round-trip; peer latency and Direct/Relay labels come separately from EasyTier status. Server RTT is not game ping. EasyTier carries game traffic on a separate virtual network; LANORA does not change the system default gateway or global proxy. Peer reachability is shown only when the native engine provides fresh evidence.

## Project layout

| Path | Purpose |
|---|---|
| `apps/desktop` | Tauri 2, React, TypeScript, and Rust desktop client |
| `services/api` | Go API and SQLite storage |
| `docker-compose.yml`, `deploy/docker` | Self-hosted API, TLS proxy, and EasyTier relay |
| `docs` | [Getting started](https://github.com/kavianpcx/LANORA/blob/release/0.2.x/docs/GETTING_STARTED.md), [networking](https://github.com/kavianpcx/LANORA/blob/release/0.2.x/docs/NETWORKING.md), [security](https://github.com/kavianpcx/LANORA/blob/release/0.2.x/docs/SECURITY.md), and [troubleshooting](https://github.com/kavianpcx/LANORA/blob/release/0.2.x/docs/TROUBLESHOOTING.md) |

To build from source, see the [build guide](https://github.com/kavianpcx/LANORA/blob/release/0.2.x/docs/BUILDING.md). Contributions are welcome; start with [CONTRIBUTING.md](https://github.com/kavianpcx/LANORA/blob/release/0.2.x/CONTRIBUTING.md). LANORA code is MIT-licensed. EasyTier is separately licensed; see [third-party notices](https://github.com/kavianpcx/LANORA/blob/release/0.2.x/THIRD_PARTY_LICENSES.md).
