<div align="center">

# Loxone Config in Docker

**Run the Loxone Config Windows app in your browser — on Apple Silicon, Intel, Linux, Raspberry Pi or NAS.**

[![Docker build](https://github.com/sudo-Oliver/docker-loxone-config/actions/workflows/docker-publish.yml/badge.svg)](https://github.com/sudo-Oliver/docker-loxone-config/actions/workflows/docker-publish.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
![Platforms](https://img.shields.io/badge/platforms-arm64%20%7C%20amd64%20%7C%20386-informational)
![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-FEX--Emu-black?logo=apple)
![Wine](https://img.shields.io/badge/Wine-11%20stable-8b0000)
![KasmVNC](https://img.shields.io/badge/display-KasmVNC-2b6cb0)
![MCP](https://img.shields.io/badge/MCP-beta-orange)

[Quick Start](#-quick-start) ·
[Platforms](#-platforms) ·
[Configuration](#%EF%B8%8F-configuration) ·
[Keyboard](#%EF%B8%8F-keyboard) ·
[Performance](#-performance) ·
[AI / MCP](#-ai-assistants-mcp--beta) ·
[Troubleshooting](#%EF%B8%8F-troubleshooting)

</div>

---

Runs the [Loxone Config](https://www.loxone.com/dede/produkte/loxone-config/) Windows GUI through
[Wine](https://www.winehq.org/), streamed to any browser — no client installation needed.

> **Based on [lian/docker-loxone-config](https://github.com/lian/docker-loxone-config).** The original idea of running
> Loxone Config via Wine + noVNC in Docker belongs to [lian](https://github.com/lian). This fork adds Apple Silicon
> support via FEX-Emu, a guided setup script, KasmVNC streaming, performance tuning and cross-platform CI.

## Contents

- [🚀 Quick Start](#-quick-start)
- [💻 Platforms](#-platforms)
  - [Platform matrix](#platform-matrix)
  - [Apple Silicon](#apple-silicon-m1--m4)
  - [Intel / AMD64](#intel-mac--linux-x86-64)
  - [Linux ARM64](#linux-arm64-raspberry-pi-arm-server)
  - [Display backend: KasmVNC vs Classic](#display-backend-kasmvnc-vs-classic-novnc)
- [⚙️ Configuration](#%EF%B8%8F-configuration)
  - [What setup.sh does](#what-setupsh-does)
  - [Data paths](#data-paths)
  - [Environment variables](#environment-variables)
  - [Ports](#ports)
- [⌨️ Keyboard](#%EF%B8%8F-keyboard)
- [⚡ Performance](#-performance)
  - [Tuning](#tuning)
  - [GPU acceleration (Linux hosts)](#gpu-acceleration-linux-hosts)
  - [HiDPI / Retina](#hidpi--retina)
- [🗂️ Daily use](#%EF%B8%8F-daily-use)
- [🔒 Security](#-security)
- [🤖 AI Assistants (MCP) — Beta](#-ai-assistants-mcp--beta)
- [🛠️ Troubleshooting](#%EF%B8%8F-troubleshooting)
- [🙏 Credits](#-credits)

---

## 🚀 Quick Start

**1. Download the Loxone Config installer**

Go to **https://www.loxone.com/enen/support/downloads/**, download **Loxone Config** (Windows `.exe`)
and save it to your **Downloads** folder. `setup.sh` finds it there.

**2. Run setup**

```shell
git clone https://github.com/sudo-Oliver/docker-loxone-config
cd docker-loxone-config
chmod +x setup.sh && ./setup.sh
```

`setup.sh` detects your hardware, asks a few questions (password, port, keyboard layout),
copies the installer and offers to build and start right away.

**3. Start and open**

```shell
./loxone.sh start      # or: loxone start (if you added the shell shortcut)
```

Open **http://localhost:6901** and log in:

| | |
|---|---|
| Username | `kasm_user` |
| Password | the one you set during setup (default `changeme`) |

> **First launch:** the Loxone Config installer opens in your browser. Click through it (about 10 minutes).
> After that, Loxone Config starts directly every time.

---

## 💻 Platforms

### Platform matrix

| Host | Display | Dockerfile | Platform | Translation |
|------|---------|------------|----------|-------------|
| Apple Silicon (M1–M4) | KasmVNC ★ | `Dockerfile.arm64-fex` | `linux/arm64` | FEX-Emu JIT |
| Intel Mac / Linux amd64 | KasmVNC ★ | `Dockerfile.kasmvnc` | `linux/amd64` | Native |
| Intel Mac / Linux amd64 | Classic | `Dockerfile.amd64` | `linux/amd64` | Native |
| Linux ARM64 (RPi, ARM server) | KasmVNC ★ | `Dockerfile.arm64-fex` | `linux/arm64` | FEX-Emu JIT |
| Legacy 32-bit x86 | Classic | `Dockerfile` | `linux/386` | Native |

★ = recommended

> [!NOTE]
> **Loxone Config 17+ is 64-bit only.** The legacy 32-bit image (`Dockerfile`, `linux/386`) supports Loxone Config 16 and older.

### Apple Silicon (M1 – M4)

Fully supported with a native ARM64 container. No Rosetta checkbox, no QEMU. `setup.sh` configures everything.

<details>
<summary><b>Why FEX-Emu and not Rosetta 2?</b></summary>

Loxone Config embeds Qt6WebEngine (Chromium). Chromium installs a signal handler that checks AVX register state.
Rosetta 2 leaves AVX state to the hardware, which fills signal frames incorrectly under Docker, and the app crashes.
[FEX-Emu](https://fex-emu.com/) manages the whole x86-64 CPU state in software, including the AVX xsave headers,
so the crash does not happen.

| Layer | What runs |
|-------|-----------|
| Apple Silicon Mac | ARM64 hardware |
| Colima / Docker Desktop | Native ARM64 Linux VM |
| Container | `linux/arm64` (native) |
| FEX-Emu | JIT x86-64 → ARM64 translator |
| Wine 11 (WineHQ stable) | x86-64 user space inside FEX |
| Mesa llvmpipe | x86-64 inside FEX |
| KasmVNC, openbox | ARM64 native |
| LoxoneConfig.exe | Windows AMD64 app |

</details>

<details>
<summary><b>Manual setup without setup.sh</b></summary>

```shell
# .env
COMPOSE_FILE=docker-compose.yml:docker-compose.kasmvnc.yml
PLATFORM=linux/arm64
DOCKERFILE=Dockerfile.arm64-fex
VNC_PASSWORD=yourpassword
WINE_PREFIX_VOLUME=wine-prefix
XKB_OPTIONS=altwin:ctrl_win
```

```shell
docker compose up -d --build
# open http://localhost:6901  (username: kasm_user)
```

</details>

### Intel Mac / Linux x86-64

Runs natively — no translation layer.

<details>
<summary><b>Manual setup without setup.sh</b></summary>

```shell
# .env
COMPOSE_FILE=docker-compose.yml:docker-compose.kasmvnc.yml
PLATFORM=linux/amd64
DOCKERFILE=Dockerfile.kasmvnc
VNC_PASSWORD=yourpassword
```

```shell
docker compose up -d --build
```

</details>

### Linux ARM64 (Raspberry Pi, ARM server)

Same FEX-Emu stack as Apple Silicon (`Dockerfile.arm64-fex`).

<details>
<summary><b>Manual setup without setup.sh</b></summary>

```shell
# .env
COMPOSE_FILE=docker-compose.yml:docker-compose.kasmvnc.yml
PLATFORM=linux/arm64
DOCKERFILE=Dockerfile.arm64-fex
VNC_PASSWORD=yourpassword
```

```shell
docker compose up -d --build
```

</details>

### Display backend: KasmVNC vs Classic noVNC

`setup.sh` recommends KasmVNC. Use Classic only if KasmVNC causes problems.

| Feature | KasmVNC (recommended) | Classic noVNC (legacy) |
|---------|----------------------|------------------------|
| Streaming | WebP/JPEG adaptive, low bandwidth | Raw VNC, laggy on updates |
| Clipboard | Full, both directions | Limited |
| Resolution | Follows the browser window | Fixed, set before start |
| Password | Any length | Max 8 characters (RFC 6143) |
| File transfer | Upload/download in browser | Not available |
| Kiosk mode | Main window fills the tab | No |
| Port | 6901 | 5800 |

---

## ⚙️ Configuration

### What setup.sh does

1. **Detects hardware** — Apple Silicon, Intel, ARM, 32-bit
2. **Display backend** — recommends KasmVNC, Classic as fallback
3. **Password** — explains network exposure, enforces a minimum length
4. **Data folder** — where Loxone projects are stored (survives container updates)
5. **Installer** — finds `LoxoneConfigSetup.exe` in Downloads
6. **Port** — default `6901` (KasmVNC) or `5800` (Classic)
7. **Keyboard layout** — plus Cmd-as-Ctrl on macOS
8. **macOS tuning** — Wine prefix in a Docker volume (new installs only)
9. Writes `.env`, generates `loxone.sh`, offers to build immediately

### Data paths

| Container path | Description |
|----------------|-------------|
| `/config` | Persistent data: logs, installer (`CONFIG_PATH`) |
| `/config/wine` | Wine prefix — host folder `${CONFIG_PATH}/wine`, or the Docker volume `loxone-config-wine-prefix` with `WINE_PREFIX_VOLUME=wine-prefix` |
| `…/Documents/Loxone` | Loxone Config projects — always on the host (`LOXONE_PATH`) |
| `/config/LoxoneConfigSetup.exe` | Installer — place it here before the first start |
| `/tmp` | RAM (tmpfs), cleared on every container start |

Custom paths in `.env`:

```shell
CONFIG_PATH=/mnt/nas/loxone-data
LOXONE_PATH=/mnt/nas/loxone-data/Loxone
```

### Environment variables

Set them in `.env`. All have defaults.

<details open>
<summary><b>General</b></summary>

| Variable | Description | Default |
|----------|-------------|---------|
| `VNC_PASSWORD` | Web/VNC password | `changeme` |
| `KEEP_APP_RUNNING` | Restart Loxone Config when it exits or crashes | `1` |
| `CONFIG_PATH` | Host folder for `/config` | `./config` |
| `LOXONE_PATH` | Host folder for Loxone projects | `./config/Loxone` |
| `WINE_PREFIX_VOLUME` | Empty: prefix in `${CONFIG_PATH}/wine`. `wine-prefix`: Docker volume (faster on macOS) | empty |
| `MCP_PORT` | Port of the Loxone Config MCP Server (must match Config) | `57707` |
| `USER_ID` / `GROUP_ID` | UID/GID (Classic images) | `1000` |

</details>

<details>
<summary><b>Display and keyboard</b></summary>

| Variable | Description | Default |
|----------|-------------|---------|
| `VNC_RESOLUTION` | Start resolution (KasmVNC follows the browser window) | `1920x1080` |
| `DISPLAY_WIDTH` / `DISPLAY_HEIGHT` | Fixed resolution (Classic) | `1920` / `1080` |
| `LOXONE_DPI` | Wine DPI: `144` (150 %), `192` (200 %) | empty (96) |
| `KIOSK` | `1`: main window maximized, no title bar | `1` |
| `XLANG` | Keyboard layout (`de`, `at`, `ch`, `us`, `fr`, …) | `de` |
| `XKB_LAYOUT` | Overrides `XLANG` | empty |
| `XKB_VARIANT` | XKB variant, e.g. `mac`, `nodeadkeys` | empty |
| `XKB_OPTIONS` | XKB options, e.g. `altwin:ctrl_win` | empty (`altwin:ctrl_win` on macOS via setup.sh) |

</details>

<details>
<summary><b>Performance and resources</b></summary>

| Variable | Description | Default |
|----------|-------------|---------|
| `MEM_LIMIT` | Container memory limit | `6g` |
| `SHM_SIZE` | `/dev/shm` size (Chromium, llvmpipe) | `1gb` |
| `TMP_SIZE` | Size of `/tmp` in RAM | `1g` |
| `KASMVNC_MAX_FPS` | Stream frame-rate cap | `60` |
| `LP_NUM_THREADS` | llvmpipe render threads | all cores |
| `FEX_THUNKS` | `1`: FEX forwards OpenGL to native ARM64 Mesa (experimental, ARM64 only) | `0` |
| `LOXONE_GPU` / `DRINODE` | GPU rendering, set by `docker-compose.gpu.yml` | `0` / first render node |
| `QTWEBENGINE_CHROMIUM_FLAGS` | Flags for Loxone's embedded Chromium | `--no-sandbox` |

</details>

### Ports

| Port | Description |
|------|-------------|
| 6901 | KasmVNC web UI |
| 5901 | KasmVNC raw VNC |
| 5800 | Classic noVNC web UI |
| 5900 | Classic raw VNC |
| 57707 | Loxone Config MCP Server (KasmVNC, bound to `127.0.0.1`) |

---

## ⌨️ Keyboard

The browser sends the **character** your own keyboard layout produces, and KasmVNC types it inside the container.
Most characters therefore arrive correctly with any layout. Shortcuts and special keys need the right settings:

**All users:** set `XLANG` (or `XKB_LAYOUT`) to the layout you type on. Wine derives the Windows layout from it,
which decides for example whether Ctrl+Z or Ctrl+Y is Undo.

**Mac users:**

| Problem | Fix |
|---------|-----|
| Cmd+C / Cmd+V / Cmd+Z do nothing | `XKB_OPTIONS=altwin:ctrl_win` — Cmd acts as Ctrl (set by `setup.sh` on macOS) |
| Mac-specific key positions | optional `XKB_VARIANT=mac` |
| Dead keys (`^`, `´`) get in the way | optional `XKB_VARIANT=nodeadkeys` |

> [!IMPORTANT]
> The browser and the OS handle some shortcuts before the page sees them: **Cmd+Q, Cmd+W, Cmd+T** on macOS,
> **Ctrl+W, Ctrl+T** on Linux/Windows. Nothing inside the container can change this.
> Use the browser's full-screen mode to free more keys.

After changing a keyboard setting: `docker compose up -d`.

---

## ⚡ Performance

| | FEX-Emu (Apple Silicon) | Native (Intel/AMD64) |
|---|---|---|
| RAM | ~400 MB idle | ~350 MB idle |
| Startup | seconds (after first build) | seconds |
| CPU speed | ~50–70 % of native x86 | 100 % |
| Rendering | CPU (llvmpipe under FEX) | CPU, or GPU with `docker-compose.gpu.yml` |

### Tuning

**Apple Silicon:**

- Give the VM more resources:
  ```shell
  colima start --cpu 8 --memory 16 --vm-type vz --mount-type virtiofs
  ```
- Keep the Wine prefix on the VM's disk: `WINE_PREFIX_VOLUME=wine-prefix` (default for new installs via `setup.sh`).
  Wine reads thousands of small files; the shared Mac folder is slow for that. Your projects stay in `LOXONE_PATH`.
  > [!WARNING]
  > Switching an existing install to the volume starts with an empty prefix: Loxone Config installs again.
  > The old prefix in `${CONFIG_PATH}/wine` is kept.

**All platforms:** `/dev/shm` (1 GB), `/tmp` in RAM and the memory limit are set by default.
Details, measurements and open experiments: [docs/apple-silicon-performance.md](docs/apple-silicon-performance.md).

### GPU acceleration (Linux hosts)

Linux hosts with an Intel or AMD GPU can render on the GPU instead of the CPU:

```shell
# .env
COMPOSE_FILE=docker-compose.yml:docker-compose.kasmvnc.yml:docker-compose.gpu.yml
# optional, if you have more than one GPU:
DRINODE=/dev/dri/renderD129
```

> [!NOTE]
> Not available on macOS: Colima and Docker Desktop have no `/dev/dri`.

### HiDPI / Retina

Everything tiny on a Retina or 4K screen? Let Wine scale instead of zooming the browser — text stays sharp:

```shell
LOXONE_DPI=192            # 200 %  (144 = 150 %)
VNC_RESOLUTION=2880x1800
```

In the KasmVNC side panel, keep scaling off (1:1) for the sharpest lines.

---

## 🗂️ Daily use

```shell
loxone start    # start (or resume after stop)
loxone stop     # stop, frees RAM
loxone restart  # fixes most stuck states
loxone open     # open the browser
loxone logs     # follow the logs
loxone report   # collect system info and open a GitHub issue
```

These work as `./loxone.sh <cmd>`, or as `loxone <cmd>` with the shell shortcut from setup.

Closing the browser tab is fine — the container keeps running. Projects live on your computer (`LOXONE_PATH`),
never only inside the container. You can delete and rebuild the container without losing data.

Shell inside the container:

```shell
docker exec -it loxone-config bash
```

---

## 🔒 Security

> [!CAUTION]
> **Do not expose this service to the internet without authentication.**

- **Password:** set `VNC_PASSWORD` in `.env`. KasmVNC accepts any length; Classic noVNC max 8 characters.
- **Remote access:** use an SSH tunnel and keep the port local — no open ports, no certificates:
  ```shell
  ssh -L 6901:localhost:6901 user@your-server
  # open http://localhost:6901
  ```
- **Localhost-only binding** in the compose override:
  ```yaml
  ports:
    - "127.0.0.1:6901:6901"
  ```

---

## 🤖 AI Assistants (MCP) — Beta

> [!WARNING]
> **Beta:** tested only with Loxone Config 17.3 Beta. Expect rough edges and please
> [report issues](https://github.com/sudo-Oliver/docker-loxone-config/issues).

Loxone Config 17.3+ includes an **MCP Server**: an AI assistant (Claude Code, Claude Desktop, ChatGPT/Codex or any
other MCP client) can read the open project, place and wire function blocks, change their settings and run the
simulation. Every change goes through Config and can be undone step by step; nothing reaches your Miniserver until you save.

The container forwards the server to `http://localhost:57707/mcp` on your computer.
Currently available on Apple Silicon / ARM64 (`Dockerfile.arm64-fex`); Intel/amd64 follows.

1. **Enable it in Config** — click the sparkles button in the title bar, tick *Enable the MCP Server*,
   keep port `57707`, confirm the one-time download.
2. **Connect your assistant** on your computer (Config's own "connect" checkboxes look inside the container):
   ```bash
   claude mcp add --transport http loxone http://localhost:57707/mcp
   claude mcp list        # loxone: ... ✔ Connected
   ```
   Other clients: add `http://localhost:57707/mcp` as a *Streamable HTTP* MCP server.
3. **Open a project in Config** — the assistant works on the project that is currently open.

If you change the port in Config, set the same `MCP_PORT` in `.env` and run `docker compose up -d`.

> [!CAUTION]
> The MCP Server has no password. It is published on `127.0.0.1` only. Do not change this binding to `0.0.0.0`.
> For remote access use the [SSH tunnel](#-security). Switch the MCP Server off when you don't need it.

<details>
<summary><b>Working on project files with lox-cli (optional)</b></summary>

[lox-cli](https://github.com/eisber/lox-cli) by Markus Cozowicz is an independent command-line tool. AI agents use it
to edit `.Loxone` project files directly, test them in an offline simulator and deploy them to the Miniserver.
It is a separate project with its own license (AGPL-3.0) and is **not** bundled with this repository or image.

Your projects are on your computer under `LOXONE_PATH`, so you can combine the two:

```bash
# Install: download the binary for your platform from
# https://github.com/eisber/lox-cli/releases and put it on your PATH as `lox`
export LOX_TELEMETRY=0         # lox-cli sends anonymous usage telemetry by default
lox telemetry disable          # …and turn it off permanently
lox config describe "./config/Loxone/Loxone Config/Projects/<Project>.Loxone"
```

Then open the same project in Config to review the result visually.

> **Compatibility:** lox-cli 0.12.0 could not read a project saved by Loxone Config 17.3 in our test
> (`Malformed XML … Unexpected token inside opening tag`). Config 17.3 writes an attribute named `12hTF`, which starts
> with a digit, and lox-cli's strict XML parser rejects that. Check the lox-cli releases for a fix.

> **Back up your project first.** lox-cli writes to the file directly, not through Config, so Config's Undo does not
> cover those changes. Close the project in Config before editing the file with lox-cli.

</details>

---

## 🛠️ Troubleshooting

**Try in this order:**

```shell
./loxone.sh restart            # fixes most issues
./loxone.sh logs               # see what's wrong
```

<details>
<summary><b>Black or blank screen in the browser</b></summary>

```shell
./loxone.sh restart
```

</details>

<details>
<summary><b>Loxone Config does not install on first launch</b></summary>

```shell
ls ./config/LoxoneConfigSetup.exe                                  # is the installer there?
cp ~/Downloads/LoxoneConfigSetup*.exe ./config/LoxoneConfigSetup.exe
./loxone.sh restart
```

</details>

<details>
<summary><b>Keys produce wrong characters / shortcuts don't work</b></summary>

See [Keyboard](#%EF%B8%8F-keyboard). Check `XLANG`, and on macOS `XKB_OPTIONS=altwin:ctrl_win`.

</details>

<details>
<summary><b>Miniserver search finds nothing</b></summary>

The search uses broadcasts, which do not leave Docker's bridge network. Connect to the Miniserver by IP address.
On Linux hosts you can also run the container with `network_mode: host` (not on macOS: the container runs inside a VM).

</details>

<details>
<summary><b>Full reinstall (project files stay safe)</b></summary>

```shell
./loxone.sh stop
rm -rf ./config/wine                         # prefix in the host folder
docker volume rm loxone-config-wine-prefix   # or: prefix in the Docker volume (WINE_PREFIX_VOLUME=wine-prefix)
./loxone.sh start                            # installs Loxone Config again (~10 min)
```

Your projects in `LOXONE_PATH` are not touched.

</details>

<details>
<summary><b>Report a bug</b></summary>

```shell
./loxone.sh report
```

Collects logs and system info and opens a GitHub issue with them pre-filled.
Or [create an issue](https://github.com/sudo-Oliver/docker-loxone-config/issues) directly.

</details>

---

## 🙏 Credits

- **[lian](https://github.com/lian)** — original [docker-loxone-config](https://github.com/lian/docker-loxone-config), the core idea and implementation
- **[FEX-Emu](https://fex-emu.com/)** — x86-64 JIT translator enabling Apple Silicon support without Rosetta 2
- **[KasmTech](https://www.kasmweb.com/)** — [KasmVNC](https://github.com/kasmtech/KasmVNC) browser VNC
- **[WineHQ](https://www.winehq.org/)** — Wine compatibility layer
- [timboettiger](https://github.com/timboettiger) for keyboard maps
- **[lox-cli](https://github.com/eisber/lox-cli)** by [Markus Cozowicz](https://github.com/eisber), based on [lox](https://github.com/discostu105/lox) by [Christoph Neumüller](https://github.com/discostu105) — AI agent tooling for Loxone projects (separate project, AGPL-3.0)

<div align="center">

[↑ Back to top](#loxone-config-in-docker)

</div>
