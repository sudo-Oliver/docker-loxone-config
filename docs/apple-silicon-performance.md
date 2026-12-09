# Apple Silicon performance: findings and next steps

These are notes from performance testing on an Apple M4 (10 cores, 32 GB) with Colima.
It records what we measured, what is implemented, and which approaches look promising.

## Implemented (not yet measured)

Each item can be switched off, so it can be measured against the old behavior.

| Change | Where | Switch |
|--------|-------|--------|
| Wine prefix in a Docker named volume instead of the shared host folder | `docker-compose.yml`, `setup.sh` | `WINE_PREFIX_VOLUME=wine-prefix` / empty |
| `/dev/shm` 1 GB for Chromium and llvmpipe (Docker default: 64 MB) | `docker-compose.kasmvnc.yml` | `SHM_SIZE` |
| Windows 10 registry check runs once per prefix, not on every launch (each `wine reg` starts wineserver under FEX) | `startapp.sh` | delete `$WINEPREFIX/.loxone-win10-ok` |
| llvmpipe uses all cores | `startapp.sh` | `LP_NUM_THREADS` |
| HiDPI via Wine `LogPixels` | `startapp.sh` | `LOXONE_DPI` (144/192) |
| KasmVNC frame-rate cap | `entrypoint-kasmvnc.sh` | `KASMVNC_MAX_FPS` |
| `/tmp` in RAM (tmpfs) | `docker-compose.yml` | `TMP_SIZE` |
| Memory limit | `docker-compose.yml` | `MEM_LIMIT` |
| Kiosk: main window maximized, no title bar | `entrypoint-kasmvnc.sh` | `KIOSK` |
| GPU rendering on Linux hosts | `docker-compose.gpu.yml` | `LOXONE_GPU` |

To measure: cold start until the main window appears, time to open a reference project,
KasmVNC FPS while scrolling the programming page, and `docker stats` CPU while idle and scrolling.

## Why the current arm64-fex image feels slow

- **No GPU.** The Linux VM has no GPU acceleration, so Mesa llvmpipe renders OpenGL 4.5 on the CPU.
  The llvmpipe library is x86-64 code from the FEX RootFS, so FEX also has to translate the renderer.
- **Everything is emulated.** Wine, its DLLs and all Unix libraries run as x86-64 code under FEX,
  not only Loxone Config itself.
- **Streaming.** Every frame is encoded by KasmVNC, sent to the browser and decoded there.
- **Small window on Retina displays.** The desktop renders at 1920×1080 without HiDPI scaling.
- **VM resources.** A default `colima start` gives the VM only part of the Mac (for example 4 CPUs / 8 GB).

## Promising approaches

1. **More VM resources (quick win).** For example `colima start --cpu 8 --memory 16`.
2. **HiDPI.** Set Wine's `LogPixels` (144/192) and a matching KasmVNC resolution.
3. **Hangover instead of Wine-under-FEX.** [Hangover](https://github.com/AndreRH/hangover) runs Wine natively
   on ARM64 and emulates only the x86-64 application code through FEX (ARM64EC, similar to Windows' Prism).
   Packages for Debian 13 / Ubuntu exist (`hangover_11.16_debian13_trixie_arm64`).
   This should remove most of the emulation overhead. Not tested yet with Loxone Config.
4. **GPU via krunkit.** `colima start --vm-type krunkit --mount-type virtiofs` exposes a virtio-gpu device
   (`/dev/dri/renderD128`) with Venus (Vulkan → MoltenVK → Metal).
   - Needs krunkit ≥ 1.2.1. The Homebrew tap `slp/krunkit` only had 1.1.1 at the time of testing.
   - Test result: with Debian 13's Mesa 25.0, the Venus driver loads but `vkCreateInstance` fails with
     `ERROR_OUT_OF_HOST_MEMORY`. A newer Mesa is needed; that test was not finished.
   - Goal: OpenGL ≥ 4.5 through Zink on Venus, or Direct3D 11 through DXVK.

5. **FEX GL thunk — tested, not useful yet (off by default, `FEX_THUNKS=1`).** FEX 2612 ships thunks for
   GL, EGL, Vulkan, drm and asound (`/usr/share/fex-emu/ThunksDB.json`). The image has native ARM64 Mesa and
   the entrypoint writes `ThunkConfig` when enabled. Measured on M4, Colima vz 8 CPU / 16 GB, KasmVNC,
   x86-64 `glxgears` 1200×900 with llvmpipe under FEX:

   | GL thunk | glxgears | glxinfo |
   |----------|----------|---------|
   | off | ~935 FPS | OK (llvmpipe, Mesa 22.3.6) |
   | on | ~825 FPS | segfault, `GLXBadFBConfig` |

   glxgears is a small workload, so llvmpipe is not the bottleneck there. Retest with Loxone Config and a large
   project before dropping the idea; the crash has to be fixed first.
6. **FEX per-app options.** `$HOME/.fex-emu/AppConfig/<binary>.json`: try `Multiblock` and
   `X87ReducedPrecision` one at a time. Do not disable TSO emulation globally: Chromium is
   heavily multithreaded and may crash.
7. **ntsync.** Wine 10+ can use `/dev/ntsync` (Linux ≥ 6.14) instead of wineserver round trips for
   synchronization. Under FEX the wineserver itself is emulated, so this should help more than on x86-64.
   Check the Colima / Docker Desktop VM kernel for the module, then pass `/dev/ntsync` into the container.
   Colima 2026-12 (vz) runs kernel 6.8: no ntsync yet.

## Not useful for us

- **unkernel** (Linux kernel compiled to a single WebAssembly module, emulating aarch64 user programs).
  It targets running Linux inside a WASM host such as a browser. Our bottleneck is user-space emulation
  of x86-64 code and CPU rendering, not the kernel. unkernel would add one more emulation layer under
  FEX and Wine and make everything slower.

## Other open issues

- "Failed to load the Icon Library" dialog in Config 17.3 under Wine. `IconLibrary.zip` and its XML files
  are valid and the icons are extracted. The root cause is still unknown and needs a `WINEDEBUG=+file` trace.
- MCP: `initialize` and `tools/list` work. Project queries (`code_query`) timed out once a project was open
  in our test; this needs more investigation.
