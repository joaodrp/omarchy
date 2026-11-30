#!/bin/bash
# Point unifly's default `home` profile at the UniFi controller and put its API
# key in the keyring, both from 1Password, once each. `config init` needs a
# terminal, so set the profile value by value, the controller last: it marks
# the profile complete. The key goes where unifly reads it: service `unifly`,
# user `<profile>/api-key`. `insecure` accepts the CloudKey's self-signed cert.
# A locked 1Password retries on the next apply.
command -v unifly >/dev/null || exit 0
conf=${XDG_CONFIG_HOME:-$HOME/.config}/unifly/config.toml
if ! sed -n '/^\[profiles\.home\]/,/^$/p' "$conf" 2>/dev/null | grep -q '^controller = "..*"'; then
    if url=$(op read op://Private/Unifi/unifly_controller_url 2>/dev/null) && [ -n "$url" ]; then
        unifly config set profiles.home.auth_mode integration >/dev/null &&
            unifly config set profiles.home.insecure true >/dev/null &&
            unifly config use home >/dev/null &&
            unifly config set profiles.home.controller "$url" >/dev/null ||
            echo "unifly: could not write the home profile" >&2
    else echo "unifly: no controller URL (1Password locked?); retrying next apply" >&2; fi
fi
secret-tool lookup service unifly username home/api-key >/dev/null 2>&1 && exit 0
if key=$(op read op://Private/Unifi/unifly_local_api_key 2>/dev/null) && [ -n "$key" ]; then
    printf '%s' "$key" | secret-tool store --label='unifly home API key' \
        service unifly username home/api-key ||
        echo "unifly: could not store the API key in the keyring" >&2
else echo "unifly: no API key (1Password locked?); retrying next apply" >&2; fi
