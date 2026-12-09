#!/bin/bash
set -e

VNC_PW="${VNC_PW:-changeme}"
VNC_USER="${VNC_USER:-kasm_user}"
VNC_RESOLUTION="${VNC_RESOLUTION:-1920x1080}"
XLANG="${XLANG:-de}"
KEEP_APP_RUNNING="${KEEP_APP_RUNNING:-1}"
DISPLAY_NUM=":1"

# ── VNC auth ──────────────────────────────────────────────────────────────────
# KasmVNC uses username-based auth — vncpasswd -u <user> -w -r, password via stdin
# Format: "password\npassword\n" (set password; empty 3rd line = no view-only password)
mkdir -p ~/.vnc
printf '%s\n%s\n\n' "$VNC_PW" "$VNC_PW" | vncpasswd -u "$VNC_USER" -w -r
# KasmVNC writes to /etc/kasmvnc/kasmvnc_users.cfg, not ~/.vnc/passwd
[ -f ~/.vnc/passwd ] && chmod 600 ~/.vnc/passwd || true

# ── KasmVNC config ────────────────────────────────────────────────────────────
RES_W="${VNC_RESOLUTION%%x*}"
RES_H="${VNC_RESOLUTION##*x}"

cat > ~/.vnc/kasmvnc.yaml << EOF
desktop:
  resolution:
    width: ${RES_W}
    height: ${RES_H}
  allow_resize: true
encoding:
  max_frame_rate: ${KASMVNC_MAX_FPS:-60}
network:
  websocket_port: 6901
  ssl:
    require_ssl: false
logging:
  log_writer_name: all
  log_dest: logfile
  level: 30
EOF

# ── Stale X11 locks ───────────────────────────────────────────────────────────
# `docker stop` kills Xvnc without cleanup, and /tmp lives in the container's
# writable layer — so after `docker start` the old /tmp/.X1-lock is still there
# and kasmvncserver refuses to start ("A VNC server is already running as :1").
# Only remove the lock if the PID it names is not a live Xvnc process.
DISPLAY_N="${DISPLAY_NUM#:}"
X_LOCK="/tmp/.X${DISPLAY_N}-lock"
X_PID=""
[ -f "$X_LOCK" ] && X_PID="$(tr -dc '0-9' < "$X_LOCK" 2>/dev/null || true)"
if [ -n "$X_PID" ] && grep -qx 'Xvnc' "/proc/$X_PID/comm" 2>/dev/null; then
  echo "ERROR: Xvnc (PID $X_PID) is already running on $DISPLAY_NUM — not removing its lock"
  exit 1
fi
if [ -e "$X_LOCK" ] || [ -e "/tmp/.X11-unix/X${DISPLAY_N}" ]; then
  echo "KasmVNC: removing stale X11 lock for display $DISPLAY_NUM"
fi
rm -f "$X_LOCK" "/tmp/.X11-unix/X${DISPLAY_N}"
rm -f "$HOME"/.vnc/*":${DISPLAY_N}.pid" 2>/dev/null || true

# ── GPU (optional, Linux hosts with Intel/AMD GPU) ───────────────────────────
# LOXONE_GPU=1 + /dev/dri passed in (docker-compose.gpu.yml): Xvnc gets DRI3 on the
# render node, so Mesa renders on the GPU instead of llvmpipe on the CPU.
GPU_ARGS=""
if [ "${LOXONE_GPU:-0}" = "1" ]; then
  RENDER_NODE="${DRINODE:-$(ls /dev/dri/renderD* 2>/dev/null | head -1)}"
  if [ -n "$RENDER_NODE" ] && [ -e "$RENDER_NODE" ]; then
    GPU_ARGS="-hw3d -drinode $RENDER_NODE"
    echo "GPU: using $RENDER_NODE"
  else
    echo "GPU: LOXONE_GPU=1 but no /dev/dri render node found — using software rendering"
  fi
fi

# ── Start KasmVNC ─────────────────────────────────────────────────────────────
# -noxstartup skips select-de.sh entirely — we start openbox ourselves below.
# kasmvncserver daemonizes by default; web UI on port 6901 via kasmvnc.yaml.
kasmvncserver "$DISPLAY_NUM" \
  -geometry "$VNC_RESOLUTION" \
  -depth 24 \
  -noxstartup \
  $GPU_ARGS

export DISPLAY="$DISPLAY_NUM"

# ── Wait for X display ────────────────────────────────────────────────────────
TIMEOUT=30
for i in $(seq 1 $((TIMEOUT * 2))); do
  xdpyinfo -display "$DISPLAY" >/dev/null 2>&1 && break
  sleep 0.5
done

if ! xdpyinfo -display "$DISPLAY" >/dev/null 2>&1; then
  echo "ERROR: KasmVNC display $DISPLAY did not come up within ${TIMEOUT}s"
  exit 1
fi

echo "KasmVNC ready on display $DISPLAY — web UI at http://localhost:6901"

# Keyboard: XKB_LAYOUT (falls back to XLANG), optional XKB_VARIANT and XKB_OPTIONS.
# Example for Mac users: XKB_OPTIONS=altwin:ctrl_win makes Cmd act as Ctrl (Cmd+C/V/Z).
apply_keyboard() {
  set -- -layout "${XKB_LAYOUT:-${XLANG:-de}}"
  [ -n "$XKB_VARIANT" ] && set -- "$@" -variant "$XKB_VARIANT"
  # -option "" clears old options first, so a removed option does not stay active.
  [ -n "$XKB_OPTIONS" ] && set -- "$@" -option "" -option "$XKB_OPTIONS"
  setxkbmap "$@" 2>/dev/null || echo "keyboard: setxkbmap $* failed"
}

# ── Window manager + keyboard ─────────────────────────────────────────────────
# Kiosk (default): Loxone Config's main window opens maximized and without a title bar,
# so it fills the browser tab. Dialogs keep their frame. KIOSK=0 turns it off.
OB_DIR="$HOME/.config/openbox"
mkdir -p "$OB_DIR"
if [ "${KIOSK:-1}" = "1" ] && [ -f /etc/xdg/openbox/rc.xml ]; then
  sed 's|</applications>|  <application class="loxoneconfig.exe" type="normal">\
    <decor>no</decor>\
    <maximized>yes</maximized>\
  </application>\
</applications>|' /etc/xdg/openbox/rc.xml > "$OB_DIR/rc.xml"
  echo "openbox: kiosk mode on"
else
  rm -f "$OB_DIR/rc.xml"
fi
openbox &
apply_keyboard

# ── FEX-Emu rootfs config (ARM64 containers only) ────────────────────────────
# HOME=/config is set at runtime by KasmVNC — build-time /root/.fex-emu is wrong dir.
# FEX needs: $HOME/.fex-emu/Config.json with {"Config":{"RootFS":"wine"}}
#            $HOME/.fex-emu/RootFS/wine  →  /opt/fex-rootfs (symlink)
if [ -d /opt/fex-rootfs ] && command -v FEX >/dev/null 2>&1; then
  mkdir -p "$HOME/.fex-emu/RootFS"
  ln -sfn /opt/fex-rootfs "$HOME/.fex-emu/RootFS/wine"
  # GL thunk (experimental, off by default): x86-64 calls into libGL go to the native
  # ARM64 libGL. Measured with FEX 2612 under KasmVNC: glxinfo crashed (GLXBadFBConfig)
  # and glxgears was ~12 % slower than without the thunk. FEX_THUNKS=1 turns it on.
  if [ "${FEX_THUNKS:-0}" = "1" ] && [ -d /usr/share/fex-emu/GuestThunks ]; then
    printf '{"ThunksDB":{"GL":1}}\n' > "$HOME/.fex-emu/ThunksConfig.json"
    printf '{"Config":{"RootFS":"wine","ThunkConfig":"%s"}}\n' "$HOME/.fex-emu/ThunksConfig.json" \
      > "$HOME/.fex-emu/Config.json"
    echo "FEX: configured rootfs → /opt/fex-rootfs, GL thunk on"
  else
    printf '{"Config":{"RootFS":"wine"}}\n' > "$HOME/.fex-emu/Config.json"
    echo "FEX: configured rootfs → /opt/fex-rootfs, thunks off"
  fi
fi

# ── Loxone project folder (LOXONE_PATH) ──────────────────────────────────────
# docker-compose.yml mounts LOXONE_PATH at users/app/Documents/Loxone (the jlesage
# user), but KasmVNC images run Wine as root, so Config saves to
# users/root/Documents/Loxone instead. Point that folder at the mount so projects
# land in LOXONE_PATH on the host. Existing data is copied over (no overwrite) and
# the old folder is kept as Loxone.pre-mount for manual cleanup.
WINE_USERS="${WINEPREFIX:-/config/wine}/drive_c/users"
LOX_MOUNT="$WINE_USERS/app/Documents/Loxone"
LOX_WINE="$WINE_USERS/$(whoami)/Documents/Loxone"
if [ "$LOX_MOUNT" != "$LOX_WINE" ] && mountpoint -q "$LOX_MOUNT" 2>/dev/null \
   && [ ! -L "$LOX_WINE" ]; then
  mkdir -p "$(dirname "$LOX_WINE")"
  if [ -d "$LOX_WINE" ]; then
    cp -an "$LOX_WINE/." "$LOX_MOUNT/" \
      && mv "$LOX_WINE" "$LOX_WINE.pre-mount" \
      && echo "Loxone: copied existing projects into LOXONE_PATH (old folder: Documents/Loxone.pre-mount)"
  fi
  [ -e "$LOX_WINE" ] || ln -s "$LOX_MOUNT" "$LOX_WINE"
fi

# ── Loxone Config MCP Server forwarder ───────────────────────────────────────
# Config 17.3+ serves its MCP Server on 127.0.0.1:${MCP_PORT} inside the container
# only. socat re-exposes it on 0.0.0.0:57708 so Docker can publish it to the host
# (docker-compose.kasmvnc.yml binds it to the host's 127.0.0.1 by default).
MCP_PORT="${MCP_PORT:-57707}"
if command -v socat >/dev/null 2>&1; then
  socat TCP-LISTEN:57708,fork,reuseaddr "TCP:127.0.0.1:${MCP_PORT}" &
  echo "MCP: forwarding container port 57708 → 127.0.0.1:${MCP_PORT}"
fi

# ── Application loop ──────────────────────────────────────────────────────────
# startapp.sh handles first-run installation and Wine startup.
# 'exec wine' inside startapp.sh replaces the subshell — when wine exits,
# the loop iteration ends and we either restart (KEEP_APP_RUNNING=1) or exit.
while true; do
  /startapp.sh || true
  if [ -f /tmp/install_failed ]; then
    echo "Installation failed — container idle. Fix errors and run: docker compose restart"
    sleep infinity
  fi
  if [ "$KEEP_APP_RUNNING" != "1" ]; then
    break
  fi
  echo "Loxone Config exited — restarting in 2s (set KEEP_APP_RUNNING=0 to disable)"
  sleep 2
done

# ── Cleanup ───────────────────────────────────────────────────────────────────
kasmvncserver -kill "$DISPLAY_NUM" 2>/dev/null || true
