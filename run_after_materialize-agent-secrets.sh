#!/bin/bash
# Materialize agent API keys from 1Password when the env file is missing or was
# written from other references; key rotations use refresh-agent-secrets.
# Non-fatal when 1Password is locked, so later applies retry automatically.
"$HOME/.local/bin/refresh-agent-secrets" --if-changed || true
