#!/bin/bash
# Make Chromium and Brave Origin build an accessibility tree for every page,
# so desktop-control agents (hypruse) can read and press web controls instead
# of guessing from screenshots. Chromium only builds one when asked. Takes
# effect on the browser's next start; skips a line already present.
set -e
for f in chromium-flags.conf brave-origin-flags.conf; do
    f=$HOME/.config/$f
    mkdir -p "${f%/*}" && touch "$f"
    grep -qxF -- --force-renderer-accessibility "$f" ||
        echo --force-renderer-accessibility >>"$f"
done
