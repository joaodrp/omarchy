#!/bin/bash
# RapidRAW (tethering build, dynamically linked against libgphoto2), installed
# per user from its pinned GitHub release AppImage and verified against SHA-256.
# `dotfiles-doctor --upstream` flags new releases.
set -euo pipefail

VERSION=1.7.5
SHA256=3ab56f02a073133fc3119e4cc71999f0a325984bf1518031fa8843d9b2f74cee

arch=$(uname -m)
if [[ $arch != x86_64 ]]; then
  echo "install-rapidraw: unsupported architecture $arch (pinned checksum is x86_64)" >&2
  exit 0
fi

root=${XDG_DATA_HOME:-$HOME/.local/share}/rapidraw
name=03_tethering_RapidRAW_v${VERSION}_ubuntu-24.04_amd64.AppImage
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
  curl -fsSL --proto '=https' --tlsv1.2 --connect-timeout 10 --retry 1 --retry-delay 5 -o "$pkg" \
    "https://github.com/CyberTimon/RapidRAW/releases/download/v$VERSION/$name"
  chmod 755 "$pkg"
  echo "$SHA256  $pkg" | sha256sum -c --quiet
  mv -f "$pkg" "$target"
fi

# Atomic symlink swap so a running launcher never sees `current` missing.
ln -sfn "$name" "$root/.current.new"
mv -T "$root/.current.new" "$current"

# Drop superseded AppImages.
find "$root" -mindepth 1 -maxdepth 1 -type f -name '*.AppImage' ! -name "$name" -delete

bin_dir=$HOME/.local/bin
apps_dir=${XDG_DATA_HOME:-$HOME/.local/share}/applications
icons_dir=${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor
mkdir -p "$bin_dir" "$apps_dir" "$icons_dir"

ln -sfn "$current" "$bin_dir/rapidraw"

cat >"$apps_dir/rapidraw.desktop" <<EOF
[Desktop Entry]
Name=RapidRAW
Comment=Non-destructive, GPU-accelerated RAW image editor
Exec=$bin_dir/rapidraw %U
Icon=RapidRAW
Type=Application
Categories=Graphics;2DGraphics;RasterGraphics;Photography;
MimeType=image/x-canon-cr3;image/x-canon-cr2;image/x-fuji-raf;image/x-nikon-nef;image/x-sony-arw;image/x-panasonic-rw2;image/x-olympus-orf;image/x-pentax-pef;image/x-adobe-dng;image/jpeg;image/png;image/tiff;
StartupWMClass=RapidRAW
EOF

if command -v unsquashfs >/dev/null 2>&1; then
  icon_tmp=$(mktemp -d "$root/.icon.XXXXXX")
  offset=$("$current" --appimage-offset 2>/dev/null || true)
  if [[ -n $offset ]]; then
    unsquashfs -q -f -o "$offset" -d "$icon_tmp" "$current" \
      usr/share/icons/hicolor/256x256@2/apps/RapidRAW.png \
      usr/share/icons/hicolor/128x128/apps/RapidRAW.png >/dev/null 2>&1 || true
    if [[ -f $icon_tmp/usr/share/icons/hicolor/256x256@2/apps/RapidRAW.png ]]; then
      install -Dm644 "$icon_tmp/usr/share/icons/hicolor/256x256@2/apps/RapidRAW.png" \
        "$icons_dir/256x256/apps/RapidRAW.png"
    fi
    if [[ -f $icon_tmp/usr/share/icons/hicolor/128x128/apps/RapidRAW.png ]]; then
      install -Dm644 "$icon_tmp/usr/share/icons/hicolor/128x128/apps/RapidRAW.png" \
        "$icons_dir/128x128/apps/RapidRAW.png"
    fi
  fi
fi

command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database -q "$apps_dir" || true
command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -q -t -f "$icons_dir" || true
