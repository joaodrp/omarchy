#!/bin/bash
# OpenBot desktop client, installed per user from its pinned GitHub release
# AppImage and verified against SHA-256. Temporary AppImage setup until
# upstream ships native Arch/Linux packaging. `dotfiles-doctor --upstream`
# flags new releases.
set -euo pipefail

VERSION=0.96.5
SHA256=c2818897d3953b3f64c77fbf917a037ed7ffec1730367c530d093fbf6a5e5a9d

arch=$(uname -m)
if [[ $arch != x86_64 ]]; then
  echo "install-openbot: unsupported architecture $arch (upstream ships x86_64)" >&2
  exit 0
fi

root=${XDG_DATA_HOME:-$HOME/.local/share}/openbot
name=OpenBot-$VERSION-$arch.AppImage
target=$root/$name
current=$root/current
mkdir -p "$root"

tmp=""
icon_tmp=""
cleanup() { rm -rf "${tmp:-}" "${icon_tmp:-}"; }
trap cleanup EXIT

if [[ ! -x $target ]] || ! echo "$SHA256  $target" | sha256sum -c --quiet 2>/dev/null; then
  tmp=$(mktemp -d "$root/.tmp.XXXXXX")
  pkg=$tmp/$name
  legacy=$HOME/Applications/$name
  if [[ -f $legacy ]] && echo "$SHA256  $legacy" | sha256sum -c --quiet 2>/dev/null; then
    install -m 755 "$legacy" "$pkg"
  else
    curl -fsSL --proto '=https' --tlsv1.2 --retry 1 --retry-delay 5 -o "$pkg" \
      "https://github.com/openbot-hub/openbot/releases/download/v$VERSION/$name"
    chmod 755 "$pkg"
  fi
  echo "$SHA256  $pkg" | sha256sum -c --quiet
  mv -f "$pkg" "$target"
fi

# Atomic symlink swap so a running launcher never sees `current` missing.
ln -sfn "$name" "$root/.current.new"
mv -T "$root/.current.new" "$current"

bin_dir=$HOME/.local/bin
apps_dir=${XDG_DATA_HOME:-$HOME/.local/share}/applications
icons_dir=${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor
mkdir -p "$bin_dir" "$apps_dir" "$icons_dir"

# Electron AppImage needs explicit Wayland flags on Hyprland so it does not
# fall back to an invisible X11 surface when DISPLAY is set.
cat >"$bin_dir/openbot-desktop" <<'EOF'
#!/bin/bash
exec env -u DISPLAY "${XDG_DATA_HOME:-$HOME/.local/share}/openbot/current" \
  --ozone-platform=wayland \
  --enable-features=UseOzonePlatform,WaylandWindowDecorations \
  "$@"
EOF
chmod 755 "$bin_dir/openbot-desktop"

cat >"$apps_dir/openbot.desktop" <<EOF
[Desktop Entry]
Name=OpenBot
Comment=OpenBot desktop client
Exec=$bin_dir/openbot-desktop %U
Icon=openbot
Type=Application
Categories=Utility;Network;
MimeType=x-scheme-handler/openbot;
StartupWMClass=openbot
EOF

if command -v unsquashfs >/dev/null 2>&1; then
  icon_tmp=$(mktemp -d "$root/.icon.XXXXXX")
  offset=$("$current" --appimage-offset 2>/dev/null || true)
  if [[ -n $offset ]]; then
    unsquashfs -q -f -o "$offset" -d "$icon_tmp" "$current" \
      usr/share/icons/hicolor/1600x1600/apps/openbot.png >/dev/null 2>&1 || true
    if [[ -f $icon_tmp/usr/share/icons/hicolor/1600x1600/apps/openbot.png ]]; then
      install -Dm644 "$icon_tmp/usr/share/icons/hicolor/1600x1600/apps/openbot.png" \
        "$icons_dir/512x512/apps/openbot.png"
    fi
  fi
fi

command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database -q "$apps_dir" || true
command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -q -t -f "$icons_dir" || true
