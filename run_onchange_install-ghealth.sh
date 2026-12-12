#!/bin/bash
# Google Health CLI, the successor to the Fitbit Web API.
#
# Built from a pinned commit, fetched with git, which verifies the content
# against the commit hash. go.mod declares the bare module path `ghealth`, so
# `go install <repo>@<rev>` cannot resolve it and no mise backend applies;
# upstream publishes no tag or release either.
#
# REVERT once Google-Health-API/google-health-cli#16 is fixed upstream.
set -eo pipefail

COMMIT=9cf02743d9ca051500b7c1c181eb88a9ae8988a5

# Holds the OAuth client secret and refresh tokens. The CLI writes those 0600
# but creates the directory at the process umask.
install -d -m700 "${XDG_CONFIG_HOME:-$HOME/.config}/ghealth"

src=$(mktemp -d)
trap 'rm -rf "$src"' EXIT
git -C "$src" init -q
git -C "$src" fetch -q --depth 1 https://github.com/Google-Health-API/google-health-cli.git "$COMMIT"
git -C "$src" -c advice.detachedHead=false checkout -q "$COMMIT"

install -d "$HOME/.local/bin"
# mise exec rather than a bare `go`: this can run before the mise tools install.
(cd "$src" && mise exec go@latest -- go build -o "$HOME/.local/bin/ghealth" .)
