#!/bin/bash
# Install the Herdr desktop app, which updates itself from then on.
# The guard avoids re-running omarchy's installer, which launches the app.
set -e

if [ ! -x "$HOME/.local/bin/herdr-app" ]; then
    omarchy install ai herdr
fi
