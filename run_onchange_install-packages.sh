#!/bin/bash
# Packages that need no setup beyond installing. Anything with config,
# a service or a cleanup step keeps its own run_onchange_install-* script.
set -e

repo=(
    7zip                  # also unpacks macOS .dmg/.pkg archives
    ansible               # ansible-core plus the community collections
    bind                  # dig; named.service stays disabled
    calibre               # e-book manager, GUI and CLI tools
    caligula              # TUI disk-image writer that verifies the write
    clang                 # also clang-format and clang-tidy for C and C++
    dcraw                 # camera RAW decoder for image previews
    dmidecode             # hardware inventory from the DMI/SMBIOS tables
    ethtool               # link settings and NIC error counters
    git-delta             # syntax-highlighting pager for lazygit and git diff
    gitleaks              # the global pre-commit secret scan
    git-filter-repo       # history rewrites (scrubbing secrets and identifiers)
    xorg-server-xvfb      # Xvfb; off-screen X display for agent browser tests
    glab                  # GitLab CLI
    googleworkspace-cli   # gws; Google Workspace CLI (Calendar, Gmail, Drive, ...)
    herdr-core            # hc; Herdr core runtime
    hermes-desktop        # native desktop app for Hermes Agent
    # Hermes Agent Screen (isolated TigerVNC + Xfce desktop per bot; skips the
    # xfce4 metapackage so screensaver/power/polkit daemons stay out).
    tigervnc xfce4-panel xfwm4 xfdesktop xfce4-settings xfce4-terminal
    xorg-xsetroot xorg-xset xorg-xdpyinfo xorg-xprop xorg-xauth xorg-setxkbmap
    grok-bot              # Grok Bot desktop agent
    go-yq                 # mikefarah/yq; the merge scripts edit TOML with it
    inter-font            # mapped over CSS system-ui / -apple-system
    iperf3                # throughput and UDP-loss tests between hosts
    just                  # command runner for project justfiles
    mosh                  # roaming-resilient shells over Tailscale
    qemu-base edk2-ovmf qemu-hw-usb-host   # headless VMs, UEFI firmware, USB passthrough
    radare2               # disassembler, Windows PE files included
    rawmakase-bin         # RAW photo editor, Lightroom-compatible
    release-plz           # release automation for Rust crates
    ruff                  # Python linter and formatter
    shellcheck            # shell script linter
    squashfs-tools        # unsquashfs reads AppImage icons for thumbnails
    tcpdump               # packet captures for network diagnostics
    telegram-desktop      # native client, better integrated than the webapp
    ttf-dejavu            # fallback monospace and Unicode symbol font family
    usb_modeswitch        # flips the TP-Link TX20U Wi-Fi dongle out of CD-ROM mode
    wayvnc                # VNC over Tailscale; see wayvnc-tailnet.service
    pam-u2f yubikey-manager   # YubiKey Bio unlock via polkit/PAM
    # LaTeX to PDF: pdf/xe/lua-latex, latexmk, latexindent, chktex; skips the
    # multi-GB texlive-meta group.
    texlive-basic texlive-latex texlive-latexrecommended texlive-latexextra
    texlive-fontsrecommended texlive-fontsextra texlive-langenglish texlive-binextra
)
aur=(
    # Moves, clicks and scrolls through the compositor's virtual pointer: no
    # daemon or /dev/uinput, unlike ydotool, and confined to this session.
    wlrctl
    # things3; Things 3 to-dos through Things Cloud, read by the Things widget.
    things3-cloud
    # SolidCraft, parametric 3D CAD; upstream's release binary.
    solidcraft-bin
)

omarchy pkg add "${repo[@]}"
omarchy pkg aur add "${aur[@]}"

# gcloud and bq, from [extra]; its own component manager is disabled. Omarchy's
# pinned mirror may not carry it yet: an existing install (from the AUR, where
# it used to live) then stays, and a system update moves it to [extra] later.
if pacman -Si google-cloud-cli >/dev/null 2>&1; then
    omarchy pkg add google-cloud-cli
fi

# A listed package something else pulled in first stays marked as a dependency,
# and `omarchy update` removes orphaned dependencies. No-op once converged.
mapfile -t deps < <(pacman -Qdq "${repo[@]}" "${aur[@]}" google-cloud-cli 2>/dev/null)
if (( ${#deps[@]} )); then
    sudo pacman -D --asexplicit "${deps[@]}" >/dev/null
fi
