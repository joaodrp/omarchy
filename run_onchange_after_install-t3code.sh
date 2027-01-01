#!/bin/bash
# Install T3 Code via Omarchy's AppImage installer (stable channel, SHA-512
# verified, self-updating, Omarchy theme applied), lock telemetry off in
# ~/.t3/service.env, and install/start the background systemd user service.
set -euo pipefail

T3CODE_HOME="${T3CODE_HOME:-$HOME/.t3}"
APPIMAGE="$HOME/.local/share/t3code/T3-Code.AppImage"
T3_BIN="$HOME/.local/bin/t3"
SERVICE_ENV="$T3CODE_HOME/service.env"

if [[ ! -x $APPIMAGE ]]; then
  omarchy-install-ai-t3-code stable --no-launch
fi

# Run the CLI from the mounted AppImage if ~/.local/bin/t3 hasn't been created
# by a first desktop launch yet.
run_t3() {
  if [[ -x $T3_BIN ]]; then
    "$T3_BIN" "$@"
    return
  fi
  (
    work=$(mktemp -d)
    mount=""
    status=0
    : >"$work/mount"
    "$APPIMAGE" --appimage-mount >"$work/mount" 2>/dev/null &
    mounter=$!
    trap 'kill "$mounter" 2>/dev/null || true; wait "$mounter" 2>/dev/null || true; rm -rf "$work"' EXIT
    trap 'exit 130' INT TERM
    while kill -0 "$mounter" 2>/dev/null; do
      mount=$(head -n 1 "$work/mount")
      [[ -d $mount ]] && break
      mount=""
      sleep 0.05
    done
    if [[ -n $mount ]]; then
      ELECTRON_RUN_AS_NODE=1 "$mount/t3code" "$mount/resources/app.asar/apps/server/dist/bin.mjs" "$@" || status=$?
    else
      echo "install-t3code: could not mount $APPIMAGE" >&2
      status=1
    fi
    exit "$status"
  )
}

mkdir -p "$T3CODE_HOME"
env_changed=0
for kv in "DO_NOT_TRACK=1" "T3CODE_TELEMETRY_ENABLED=false"; do
  key=${kv%%=*}
  if [[ -f $SERVICE_ENV ]] && grep -qxF "$kv" "$SERVICE_ENV"; then
    continue
  fi
  tmp=$(mktemp "$T3CODE_HOME/.service.env.XXXXXX")
  if [[ -f $SERVICE_ENV ]]; then
    grep -vE "^${key}=" "$SERVICE_ENV" >"$tmp" || true
  fi
  printf '%s\n' "$kv" >>"$tmp"
  mv -f "$tmp" "$SERVICE_ENV"
  env_changed=1
done

if systemctl --user is-enabled --quiet t3code.service 2>/dev/null &&
  systemctl --user is-active --quiet t3code.service 2>/dev/null; then
  if (( env_changed )); then
    run_t3 service restart
  fi
else
  run_t3 service install
fi
