#!/bin/bash
# Log cdctl in from 1Password, once. Non-fatal when 1Password is locked so
# later applies retry automatically.
set -euo pipefail

command -v mise >/dev/null || exit 0
mise which cdctl >/dev/null 2>&1 || exit 0
mise exec -- cdctl auth status >/dev/null 2>&1 && exit 0

if token=$(op read "op://Private/Control D/rw_api_key" 2>/dev/null); then
    umask 077
    printf '%s\n' "$token" | mise exec -- cdctl auth login --token-stdin >/dev/null 2>&1 ||
        echo "cdctl: login failed; run cdctl auth login" >&2
else
    echo "cdctl: not logged in (1Password locked?); retrying next apply" >&2
fi
