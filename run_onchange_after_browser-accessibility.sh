#!/bin/bash
# Make Chromium and Brave Origin build an accessibility tree for every page,
# so desktop-control agents (hypruse) can read and press web controls instead
# of guessing from screenshots. Chromium only builds one when asked. Runs in
# the `after` phase so browser installs do not overwrite the flags file.
set -euo pipefail
for f in chromium-flags.conf brave-origin-flags.conf; do
    f=$HOME/.config/$f
    mkdir -p "${f%/*}" && touch "$f"
    if ! grep -qxF -- --force-renderer-accessibility "$f"; then
        # Ensure a trailing newline before appending so we never glue onto the last flag.
        [ ! -s "$f" ] || [ -z "$(tail -c 1 "$f")" ] || printf '\n' >>"$f"
        printf '%s\n' --force-renderer-accessibility >>"$f"
    fi
done
