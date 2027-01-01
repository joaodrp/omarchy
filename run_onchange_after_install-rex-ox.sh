#!/bin/bash
# Rex Ox desktop client (`rex-gui`), installed per user from its pinned GitHub
# release tarball and verified against SHA-256 (plus GitHub release attestation
# when `gh` is authenticated). Only `rex-gui` is linked into ~/.local/bin so
# `rex-tui` stays free for an alternate terminal client. `dotfiles-doctor
# --upstream` flags new releases.
set -euo pipefail

VERSION=1.16.1
SHA256=18b55f4eeb8d9936561adec61ceb530c4c3decf3454dc9f3f3bed154b1cd6916

arch=$(uname -m)
if [[ $arch != x86_64 ]]; then
  echo "install-rex-ox: unsupported architecture $arch (upstream ships x86_64)" >&2
  exit 0
fi

root=${XDG_DATA_HOME:-$HOME/.local/share}/rex-ox
name=rex-ox-$VERSION-linux-$arch
target=$root/$name
current=$root/current
mkdir -p "$root"

if [[ ! -x $target/bin/rex-gui ]] || ! "$target/bin/rex-gui" --version 2>/dev/null | grep -Fq "rex-gui $VERSION "; then
  tmp=$(mktemp -d "$root/.tmp.XXXXXX")
  trap 'rm -rf "$tmp"' EXIT
  pkg=$tmp/$name.tar.gz
  curl -fsSL --proto '=https' --tlsv1.2 --retry 1 --retry-delay 5 -o "$pkg" \
    "https://github.com/zzwong/rex-ox/releases/download/v$VERSION/$name.tar.gz"
  echo "$SHA256  $pkg" | sha256sum -c --quiet
  if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
    gh release verify-asset "v$VERSION" "$pkg" --repo zzwong/rex-ox >/dev/null
  fi
  tar -xzf "$pkg" -C "$tmp"
  [[ -x $tmp/$name/bin/rex-gui ]]
  rm -rf "$target"
  mv "$tmp/$name" "$target"
fi

# Atomic symlink swap so a running launcher never sees `current` missing.
ln -sfn "$name" "$root/.current.new"
mv -T "$root/.current.new" "$current"

bin_dir=$HOME/.local/bin
apps_dir=${XDG_DATA_HOME:-$HOME/.local/share}/applications
icons_dir=${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor
mkdir -p "$bin_dir" "$apps_dir" "$icons_dir"

ln -sfn "$current/bin/rex-gui" "$bin_dir/rex-gui"
sed "s|^Exec=rex-gui$|Exec=$bin_dir/rex-gui|" \
  "$current/share/applications/io.github.zzwong.RexOx.desktop" \
  >"$apps_dir/io.github.zzwong.RexOx.desktop"

for icon in "$current"/share/icons/hicolor/*/apps/io.github.zzwong.RexOx.*; do
  [[ -f $icon ]] || continue
  rel=${icon#"$current/share/icons/hicolor/"}
  install -Dm644 "$icon" "$icons_dir/$rel"
done

command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database -q "$apps_dir" || true
command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -q -t -f "$icons_dir" || true
