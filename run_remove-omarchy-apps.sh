#!/bin/bash
# Remove webapps I don't use: Omarchy's defaults and ones superseded by a
# desktop app. Idempotent; runs on every apply, so re-created ones go again.
set -e

# Basecamp and HEY are omarchy's, re-copied on every
# `omarchy refresh applications`; Claude and Hermes Web are superseded by their
# desktop apps; Perplexity is replaced by Exa.
REMOVE_DESKTOP_FILES=(
    "Basecamp.desktop"
    "HEY.desktop"
    "Claude.desktop"
    "Hermes Web.desktop"
    "Perplexity.desktop"
)

apps_dir="$HOME/.local/share/applications"
for f in "${REMOVE_DESKTOP_FILES[@]}"; do
    [ -e "$apps_dir/$f" ] || continue
    OMARCHY_REMOVE_NOTIFY=false omarchy webapp remove "${f%.desktop}" >/dev/null 2>&1 || true
done
