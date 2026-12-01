#!/bin/bash
# Log the readwise CLI in from 1Password, once: it keeps the token in
# ~/.readwise-cli.json. A locked 1Password retries on the next apply.
set -euo pipefail
command -v mise >/dev/null || exit 0
mise which readwise >/dev/null 2>&1 || exit 0
[ -e "$HOME/.readwise-cli.json" ] && exit 0
if token=$(op read "op://Private/Readwise/API Access Token/Readwise" 2>/dev/null); then
    umask 077
    if printf '%s\n' "$token" | mise exec -- readwise login-with-token >/dev/null 2>&1; then
        [ -f "$HOME/.readwise-cli.json" ] && chmod 600 "$HOME/.readwise-cli.json"
    else
        echo "readwise: login failed; run readwise login" >&2
    fi
else
    echo "readwise: not logged in (1Password locked?); retrying next apply" >&2
fi
