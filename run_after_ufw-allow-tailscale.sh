#!/bin/bash
# Allow Mosh (UDP 60000:61000) and wayvnc (TCP 5900) inbound on tailscale0.
# These limit nothing while tailscaled manages netfilter (its default): its
# ts-input chain runs before ufw and accepts all of tailscale0, so tailnet ACLs
# are what restrict peers. The rules keep both reachable if it stops doing so.
# Reconciled on every apply: ufw can be inactive at first apply, and enabling it
# later changes no script's hash.
set -euo pipefail

systemctl is-active --quiet ufw || exit 0

rules_files=()
for f in /etc/ufw/user.rules /etc/ufw/user6.rules; do
    [ -r "$f" ] && rules_files+=("$f")
done
[ ${#rules_files[@]} -gt 0 ] || exit 0

has_rule() {
    local pattern="^### tuple ### allow $1 $2 .* in_tailscale0( |$)"
    local f
    for f in "${rules_files[@]}"; do
        grep -qE "$pattern" "$f" || return 1
    done
}

# Add explicit port rules before removing any legacy blanket tailscale0 rule.
if ! has_rule udp 60000:61000; then
    sudo ufw allow in on tailscale0 to any port 60000:61000 proto udp comment 'mosh'
fi
if ! has_rule tcp 5900; then
    sudo ufw allow in on tailscale0 to any port 5900 proto tcp comment 'wayvnc'
fi

if grep -qE '^### tuple ### allow any any .* in_tailscale0( |$)' "${rules_files[@]}"; then
    sudo ufw delete allow in on tailscale0
fi
