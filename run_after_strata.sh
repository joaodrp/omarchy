#!/bin/bash
# Make Strata the file manager: folders, the portal file chooser, unlocking
# encrypted drives through udiskie and, via the vendored FileManager1 service,
# "Show in folder". Each step runs only when its check fails, so a reset such
# as `omarchy refresh config` rewriting the portal file is repaired on the next
# apply, and a converged apply changes nothing.
set -euo pipefail

bin="$HOME/.local/bin/strata"
desktop=io.github.lgse.Strata.desktop

# Pin the installer script to the v1.1.1 commit rather than a mutable tag, and
# download to a file before executing so a truncated transfer cannot run.
if [ ! -x "$bin" ]; then
    installer=$(mktemp)
    trap 'rm -f "$installer"' EXIT
    curl -fsSL --max-time 30 \
        https://raw.githubusercontent.com/lgse/strata/be3343a5992a2a5497b1a2ee7faa525be18e988f/install.sh \
        -o "$installer"
    bash "$installer" \
        --non-interactive --with-desktop-entry --with-raw \
        --without-folder-association --without-file-manager --without-file-chooser \
        --without-smb --without-omarchy-keybinds --without-udiskie-unlock
fi

if [ "$(xdg-mime query default inode/directory)" != "$desktop" ]; then
    xdg-mime default "$desktop" inode/directory
fi

if ! grep -qs '^org\.freedesktop\.impl\.portal\.FileChooser=strata;' \
    "$HOME/.config/xdg-desktop-portal/hyprland-portals.conf"; then
    "$bin" --install-portal
fi

if ! grep -qs -- "- $bin" "$HOME/.config/udiskie/config.yml"; then
    "$bin" --install-udiskie-unlock
fi
