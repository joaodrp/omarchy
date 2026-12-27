#!/bin/bash
# Keep greycard, an open-source scene-referred RAW editor, at upstream's latest
# release, installed per user from its GitHub release tarball: the AUR package
# is third-party maintained, so this avoids root and third-party build scripts.
# Each download is verified against the release's SHA256SUMS.
#
# Idempotent: skips when the installed version is current and checked within
# 24h. Being offline, or GitHub failing, leaves the installed version in place.
set -euo pipefail
shopt -s nullglob

root=$HOME/.local/share/greycard
arch=$(uname -m)

latest_version() {
  # /releases/latest redirects to the tag without hitting the API rate limit.
  local url
  url=$(curl -fsSLI --proto '=https' --tlsv1.2 --connect-timeout 10 --max-time 15 --retry 1 --retry-delay 5 -o /dev/null -w '%{url_effective}' "https://github.com/jessolmstead/greycard/releases/latest") || return 1
  [[ $url =~ /releases/tag/v([0-9][0-9A-Za-z.+-]*)$ ]] || return 1
  echo "${BASH_REMATCH[1]}"
}

# Subshell with explicit checks: set -e does not apply inside an `if !`.
install_greycard() (
  version=$1
  name=greycard-$version-$arch-linux
  base=https://github.com/jessolmstead/greycard/releases/download/v$version
  tmp=$(mktemp -d "$root/.tmp.XXXXXX") || exit 1
  trap 'rm -rf "$tmp"' EXIT

  curl -fsSL --proto '=https' --tlsv1.2 --retry 1 --retry-delay 5 -o "$tmp/$name.tar.gz" "$base/$name.tar.gz" || exit 1
  curl -fsSL --proto '=https' --tlsv1.2 --retry 1 --retry-delay 5 -o "$tmp/SHA256SUMS" "$base/SHA256SUMS" || exit 1
  grep -E "^[0-9a-f]{64}  $name\.tar\.gz\$" "$tmp/SHA256SUMS" >"$tmp/sum" || exit 1
  (cd "$tmp" && sha256sum -c --quiet sum) || exit 1

  tar -xzf "$tmp/$name.tar.gz" -C "$tmp" || exit 1
  [[ -x $tmp/$name/bin/greycard && -x $tmp/$name/bin/greycard-ui ]] || exit 1
  rm -rf "${root:?}/greycard-$version"
  mv "$tmp/$name" "$root/greycard-$version" || exit 1
  # Switch the current link in one rename so a launch never sees it missing.
  ln -sfn "greycard-$version" "$root/.current.new" || exit 1
  mv -T "$root/.current.new" "$root/current"
)

integrate_greycard() {
  local current=$root/current
  mkdir -p "$HOME/.local/bin" "$HOME/.local/share/applications" "$HOME/.local/share/mime/packages"
  # Symlinks keep libonnxruntime.so and libwebgpu_dawn.so out of ~/.local/bin;
  # the binaries resolve their symlink to find the shared libraries beside them.
  ln -sfn "$current/bin/greycard" "$HOME/.local/bin/greycard"
  ln -sfn "$current/bin/greycard-ui" "$HOME/.local/bin/greycard-ui"
  # Absolute Exec so the launcher finds it regardless of PATH.
  sed "s|^Exec=greycard-ui |Exec=$HOME/.local/bin/greycard-ui |" \
    "$current/share/applications/greycard.desktop" >"$HOME/.local/share/applications/greycard.desktop"
  for icon in "$current"/share/icons/hicolor/*/*/*; do
    local dest=$HOME/.local/share/icons/hicolor/${icon#"$current"/share/icons/hicolor/}
    mkdir -p "${dest%/*}"
    cp -f "$icon" "$dest"
  done
  cp -f "$current/share/mime/packages/greycard.xml" "$HOME/.local/share/mime/packages/greycard.xml"
  command -v update-desktop-database >/dev/null 2>&1 &&
    update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
  command -v update-mime-database >/dev/null 2>&1 &&
    update-mime-database "$HOME/.local/share/mime" 2>/dev/null || true
}

mkdir -p "$root"
rm -rf "$root"/.tmp.*
installed=$(readlink "$root/current" 2>/dev/null || true)
installed=${installed#greycard-}
stamp=$root/.checked
integrated=0
if [[ -n $installed && -L "$HOME/.local/bin/greycard" && -L "$HOME/.local/bin/greycard-ui" && -f "$HOME/.local/share/applications/greycard.desktop" && -f "$HOME/.local/share/mime/packages/greycard.xml" ]]; then
  integrated=1
fi
if [[ $integrated -eq 1 && -n "$(find "$stamp" -mmin -1440 2>/dev/null)" ]]; then
  exit 0
fi
if ! version=$(latest_version); then
  echo "greycard: cannot reach GitHub; keeping ${installed:-none}" >&2
  exit 0
fi
updated=0
if [[ $installed != "$version" ]]; then
  if ! install_greycard "$version"; then
    echo "greycard: installing $version failed; keeping ${installed:-none}" >&2
    exit 0
  fi
  echo "greycard: ${installed:-none} -> $version"
  updated=1
fi
if [[ $updated -eq 1 || $integrated -eq 0 ]]; then
  integrate_greycard
fi
touch "$stamp"
# Drop superseded versions.
find "$root" -mindepth 1 -maxdepth 1 -type d -name "greycard-*" ! -name "greycard-$version" -exec rm -rf {} +
