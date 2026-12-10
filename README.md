<p align="center"><img src="https://raw.githubusercontent.com/kavianpcx/LANORA/release/0.2.x/apps/desktop/src-tauri/icons/icon.png" alt="LANORA desktop app icon" width="128"></p>
<p align="center"><a href="README.md">English</a> · <a href="README.fa.md">فارسی</a></p>

# LANORA

**Connect to your private game network, copy the host’s virtual IP, and play.**

LANORA is an open-source, self-hosted virtual LAN app for friends playing LAN-supported games over the internet. One person runs the server on a Linux VPS. Players install the desktop app, enter the server address, and provide a password only when the server owner requires one. There is no account and no website.

> **Status: experimental alpha.** `v0.3.0-alpha.3` is available for Windows and Linux with signed updater packages. Upgrades from installed `v0.3.0-alpha.2` passed on Windows and Ubuntu 24.04 test runners with the released packages, including relaunch and profile persistence. Public-network Windows multiplayer, direct P2P, and game-specific LAN discovery remain unverified.
>
> **Security limit:** Changing the player-password policy revokes API sessions and rotates the current network identity, but cannot force a modified client already connected to the old EasyTier overlay to disconnect. Ask all players to fully disconnect and rejoin after a policy change.

[![CI](https://github.com/kavianpcx/LANORA/actions/workflows/ci.yml/badge.svg?branch=release/0.2.x)](https://github.com/kavianpcx/LANORA/actions/workflows/ci.yml) [![Desktop builds](https://github.com/kavianpcx/LANORA/actions/workflows/windows.yml/badge.svg?branch=release/0.2.x)](https://github.com/kavianpcx/LANORA/actions/workflows/windows.yml) [![License: MIT](https://img.shields.io/badge/license-MIT-4355DB)](LICENSE) [![Latest alpha](https://img.shields.io/github/v/release/kavianpcx/LANORA?include_prereleases&label=alpha)](https://github.com/kavianpcx/LANORA/releases)

## Desktop preview

![LANORA desktop first-launch screenshot on Linux](docs/screenshots/linux-first-launch.png)

*Real Linux screenshot captured in a desktop CI smoke test. The Windows interface and details in newer alpha builds may differ.*

## Quick setup for the server owner

On the Linux VPS, copy these two commands in order:

**1. Download LANORA:**

```bash
git clone --branch release/0.2.x --depth 1 https://github.com/kavianpcx/LANORA.git
```

**2. Run setup:**

```bash
bash LANORA/scripts/setup-server.sh
```

Setup shows the IPv4 address Linux would use for an outgoing connection, when available. It is only a DNS hint. If it is private, missing, or differs from your hosting panel, use the public IP shown by your provider for DNS. Always enter the **hostname**, not the IP, at the prompt. The supported setup needs a hostname for trusted HTTPS; it does not set up a trusted certificate for a bare IP.

**Before you run it:** Point your domain (for example, `games.example.com`) at the VPS public IP. Install [Docker Engine and the Compose plugin](https://docs.docker.com/engine/install/), Git, OpenSSL and curl. Run as a user who can run `docker info`; if you're already logged in as root, don't add `sudo`. Allow inbound **80/TCP**, **443/TCP**, and **11010/TCP + UDP** in both the VPS and provider firewalls. **443/UDP** is optional for HTTP/3; don't expose the internal API port **8080**.

If Lanowatch or another service already uses **80/443** on this IP, stop here rather than starting a second Caddy. The stock setups cannot both claim those ports. Use a separate VPS or have your administrator configure one reverse proxy for both apps.

1. When prompted, enter just your domain, such as `games.example.com`, with no `https://` or trailing path.
2. Keep the default **Yes** for player-password protection. Enter a password of at least 12 characters twice; it isn't displayed. Share it privately, not the contents of `.env`.
3. Check the URL printed by the script from a different network. Replace the example hostname in this command with yours:

   ```bash
   curl -fsS https://games.example.com/api/v1/health
   ```

4. Once HTTPS works, paste **`https://games.example.com`** (your own domain, without `/api/v1/health`) into LANORA and click **Connect**. Enter the player password when asked.

If HTTPS doesn't work, check the services from the LANORA directory on the VPS:

```bash
bash scripts/server.sh status
bash scripts/server.sh doctor
```

These commands check the local stack; a successful HTTPS check from elsewhere still does not prove that the relay works. For that, connect two players from different networks and test joining a game by the host's **virtual IP**. If the stack was already installed, enter the existing LANORA directory instead of cloning again. For password changes, updates and troubleshooting, see the [VPS guide](docs/SELF_HOSTING.md).

## Download and connect as a player

These links point to the `v0.3.0-alpha.3` prerelease. Both installers are signed, and the release includes SHA-256 checksums and detached signatures. The app’s live updater manifest is published at the [updater manifest](https://raw.githubusercontent.com/kavianpcx/LANORA/release/0.2.x/updates/alpha/latest.json).

- **Windows 10/11 x64:** [Download the installer](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.3/LANORA_0.3.0-alpha.3_x64-setup.exe) · [SHA-256](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.3/LANORA_0.3.0-alpha.3_x64-setup.exe.sha256) · [Signature](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.3/LANORA_0.3.0-alpha.3_x64-setup.exe.sig)
- **Linux x64 (.deb):** [Download the .deb package](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.3/LANORA_0.3.0-alpha.3_amd64.deb) · [SHA-256](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.3/LANORA_0.3.0-alpha.3_amd64.deb.sha256) · [Signature](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.3/LANORA_0.3.0-alpha.3_amd64.deb.sig)
- [View release notes and all assets](https://github.com/kavianpcx/LANORA/releases/tag/v0.3.0-alpha.3)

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
