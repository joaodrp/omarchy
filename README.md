# dotfiles

Personal config managed with [chezmoi](https://chezmoi.io), targeting
[Omarchy](https://omarchy.org/), always the latest release — Arch + Hyprland, with Hyprland
configured in Lua and the desktop provided by Quickshell.

## Bootstrap on a new machine

Full sequence, including the manual steps nothing can vendor (firmware,
1Password toggles, logins), is in [BOOTSTRAP.md](BOOTSTRAP.md), written so an
agent can walk it with you. The core is:

```bash
omarchy pkg add chezmoi
chezmoi init --source ~/Developer/github.com/joaodrp/omarchy https://github.com/joaodrp/omarchy.git
chezmoi apply
```

`init` prompts for the Tailscale hostname, the email for git commits, the Home
Assistant URL for its webapp, this machine's ControlD resolver ID, and whether
to authorize the Thunderbolt dock at the LUKS prompt (`auto` installs that hook
only where the dock's keyboard needs it). The URL and resolver ID can be left
blank to skip them. The clone lives under `~/Developer/<host>/<org>/<repo>` like
any other project; `sourceDir` is persisted so later commands find it.

`chezmoi apply` is idempotent — re-run after any drift. `dotfiles-doctor`
reports what is still missing; `dotfiles-doctor --upstream` checks only the
pinned plugins and the upstream issues behind temporary workarounds, and an
apply runs it quietly once a day, speaking only when something needs action.

## Layout

Source-state prefixes encode behaviour:

| Prefix | Behaviour |
| --- | --- |
| `run_onchange_*` | Re-runs only when its rendered content changes (installers). |
| `run_after_*` | Runs on *every* apply (config merges that must re-assert after an app rewrites its own file). |
| `modify_*` | Filters the existing target through the script (idempotent in-place edits). |
| `*.tmpl` | Rendered via chezmoi's template engine (per-machine data, shared snippets). Secrets never pass through templates: `refresh-agent-secrets` reads them from 1Password at runtime. |

Notable files:

| Path | Purpose |
| --- | --- |
| `dot_config/hypr/modify_bindings.lua.tmpl` | Fenced block of personal bindings inside Omarchy's `bindings.lua`: mail/calendar keys to the Google webapps, a PiP placement fix, Shift+Mute output switch. |
| `dot_config/hypr/modify_input.lua.tmpl` | Fenced block inside Omarchy's `input.lua`: slower touchpad scrolling in Chromium-based browsers and their webapps. |
| `dot_config/herdr/modify_config.toml` | Sets my herdr keys in the config Omarchy seeds and migrates (onboarding off, agent panel by priority, symbol status indicators); the rest stays Omarchy's. A running server reloads when they change. |
| `dot_config/herdr-app/modify_keys.json`, `modify_settings.json` | Adds the terminal herdr keys Omarchy's Herdr app keymap leaves out (resize panes on `ctrl+alt+shift+arrows`, move tabs on `alt+shift+left/right`) and hides pane scrollbars, on top of what Omarchy and the app write. `prefix` chords have no app equivalent. |
| `dot_config/systemd/user/wayvnc-tailnet.service` | Supervised wayvnc on the Tailscale address with PAM authentication and TLS/RSA-AES encryption, started with the graphical session. |
| `dot_config/systemd/user/obsidian-sync.service`, `run_after_obsidian-sync.sh.tmpl` | Continuous headless Obsidian Sync for `~/Obsidian/Personal` via pinned `obsidian-headless` (`ob`), logging in and linking the vault automatically from 1Password (`op://Private/Obsidian`) and reconciling full desktop configs/attachments with bidirectional merge. Leave Obsidian Desktop's built-in Remote vault disconnected on these machines. |
| `run_onchange_after_install-tailremote.sh.tmpl` | TailRemote, browser remote desktop over Tailscale Serve, from upstream's pinned Arch package, started with the graphical session. No login of its own: the tailnet policy decides who reaches it (tcp:7443, plus WebRTC UDP for the stream). `run_after_tailnet-serve.sh.tmpl` publishes `:7443` as root, since tailscaled refuses Serve changes from non-root callers once Rex's Unix-socket rule exists. Only where enabled at `chezmoi init`; turning it off stops the host and withdraws its Serve rule. |
| `run_onchange_after_install-rex.sh.tmpl` | Rex server from Superlogical's signed pacman repo, pinned, for the Rex apps; only your own account gets in. `run_after_tailnet-serve.sh.tmpl` publishes it with Tailscale Serve on `:7297`. Add the host in the apps by its full address, `https://<host>.<tailnet>.ts.net:7297`: Serve's certificate covers only that name. Only where enabled at `chezmoi init`; turning it off stops the server and withdraws its Serve rule. |
| `run_onchange_install-hermes.sh.tmpl`, `run_onchange_install-hermes-screen.sh.tmpl` | Hermes host layer: installs the Hermes runtime and desktop app on all Omarchy machines; on `.hermes_gateway` hosts, builds the Webapp bundle and installs Bot Screen (TigerVNC + Xfce + `XDG_MENU_PREFIX=xfce-`). `run_after_tailnet-serve.sh.tmpl` publishes `:443` only once Hermes owns `:9120` and `/api/status` enforces sign-in. Gateway settings (`providers.pgx.models`, API key, plugins) live in `homelab/hermes/`. |
| `run_onchange_after_install-openbot.sh`, `dot_config/containers/systemd/openbot.container.tmpl`, `run_onchange_after_start-openbot.sh.tmpl` | OpenBot desktop client (pinned AppImage with SHA-256 verification and Wayland wrapper) on all machines, plus an opt-in rootless Podman Quadlet (`openbot.service`, `UserNS=keep-id:uid=1000,gid=1000` for read/write `~/Obsidian/Personal` vault access) on `.openbot_server` hosts. Temporary AppImage + container setup until upstream ships native Arch/Linux packaging. |
| `run_onchange_after_install-t3code.sh`, `run_after_merge-t3code-config.sh.tmpl`, `dot_config/environment.d/10-t3code-privacy.conf` | T3 Code via Omarchy's AppImage installer (stable, SHA-512 verified, self-updating), `agentFeedback.mode: "off"` merged into `~/.t3/userdata/settings.json`, `limits.telemetry: false` enforced in `/etc/t3code/policy.json`, `DO_NOT_TRACK=1` and `T3CODE_TELEMETRY_ENABLED=false` locked in both `environment.d` and `~/.t3/service.env`, plus the `t3code.service` background user unit. |
| `dot_local/bin/executable_clone-my-repos` | Clones every non-archived source repo of the account and its orgs under `~/Developer`, and fast-forwards default branches that aren't checked out. Run daily by `clone-my-repos.timer`. |
| `dot_local/bin/executable_dotfiles-doctor` | Read-only check of the state chezmoi cannot vendor (1Password toggles, logins, per-machine answers), plus pinned-repo, pinned-tool, and tracked-issue status. |
| `dot_local/bin/executable_reboot-windows` | Reboots once into Limine's Windows entry, the boot path BitLocker is sealed to. Installed only where Limine has a Windows entry. |
| `dot_local/bin/executable_controld-tailnet` | `controld-tailnet <profile> [-n]`: mirrors tailnet names into a ControlD profile as spoof rules and drops rules for nodes that left; `-n` previews. |
| `dot_config/omarchy/hooks/post-update.d/executable_chezmoi-apply` | Re-runs `chezmoi apply` after every `omarchy update` so migrations can't clobber overrides. |
| `dot_config/omarchy/hooks/post-update.d/executable_controld-tailnet.tmpl` | After every `omarchy update`, runs `controld-tailnet` to mirror tailnet names into a ControlD profile, so phones on ControlD DNS resolve tailnet hosts. Only where a profile was given at `chezmoi init`. |
| `dot_config/mise/config.toml` | The mise-managed toolchains and CLIs, realized by `run_onchange_after_00-mise-install.sh.tmpl`. |
| `.chezmoitemplates/install-webapp.sh` | Shared webapp install logic; `run_onchange_install-webapps.sh.tmpl` lists the webapps. |
| `run_after_merge-*.sh.tmpl` | Merge personal keys into agent/CLI configs (Claude, Codex, OpenCode, Antigravity) and the vendored bar widgets into Omarchy's shell config, without touching each tool's runtime state. |
| `run_after_yubikey-harden-pam.sh.tmpl` | Adds the options Omarchy's FIDO2 setup omits, so the key verifies a fingerprint rather than mere presence. |
| `run_remove-omarchy-apps.sh` | Strips unwanted webapp `.desktop` entries on every apply. Package orphans are left to `omarchy update`. |

## What's managed

| Area | Details |
| --- | --- |
| Hyprland | Personal bindings block; PiP right-edge placement fix; slower touchpad scrolling in Chromium-based browsers. |
| Desktop | Default agent (Claude Code, set only if unset); Starship theme set once per machine, so a later switch sticks. |
| Dictation | Superwhisper through Omarchy's own installer and keys, pinned to its local offline model; automatic language detection, balanced tone, vocabulary learned from corrections, clipboard restored after inserting text. |
| Security | YubiKey Bio for `sudo` and polkit: Omarchy's `omarchy setup security fido2` owns the packages, authfile and PAM lines; this repo adds a fixed `pam://omarchy` origin and `userverification=1`, so a fingerprint match is required, not just a touch. |
| Removed defaults | Basecamp, HEY, Claude, Hermes Web and Perplexity webapps. HEY's mail/calendar keys are rebound to Gmail/Google Calendar. |
| Webapps | Gmail (`mailto:` default), Google Calendar, Google Sheets, Claude Design, YNAB, Home Assistant, GitHub -- with explicit Dashboard Icons glyphs. |
| Networking | Tailscale (SSH enabled); per-machine ControlD over DoT in systemd-resolved, with NetworkManager kept out of DNS so no uplink falls back to DHCP; `dns-controld --pause` to switch resolver temporarily; USB Wi-Fi dongle preferred via a route-metric dispatcher; opt-in Wake-on-LAN on wired Ethernet via NetworkManager conf; tailnet ACLs, not ufw, restrict peers (Tailscale's own netfilter chain accepts all tailnet traffic before ufw). |
| Git | `~/.gitconfig` over Omarchy's defaults; GitHub `includeIf` `noreply` email; delta pager; `gitleaks` pre-commit scan; global hooks then run each repository's own hook. |
| Dev environments | Ruby, Go, Zig, Node (LTS), Java (LTS) and pnpm via mise; Rust via rustup. |
| CLI tooling | Highlights: `agent-browser`, `defuddle`, `td` (Todoist), `glab`, `x-stitch` (rejoins split X carousels), `unifly` (UniFi network CLI), `qemu` (headless VMs, UEFI), `gitleaks`. Main declarations in `run_onchange_install-packages.sh` and `dot_config/mise/config.toml`. |
| AI agents | `.chezmoitemplates/agent-preferences.md` is the single source of global prefs, rendered into `~/.claude/CLAUDE.md`, the Codex/OpenCode/Pi `AGENTS.md`, and Antigravity's `~/.gemini/GEMINI.md`. MCP servers load only their own declared keys from a `chmod 600` env file materialized from 1Password (`refresh-agent-secrets`), so they start without an `op` prompt over SSH. Desktop control through the hypruse MCP server, in background mode (agents act only on their own workspaces; Super+Alt+Backspace stops it), with Chromium and Brave Origin building accessibility trees for it; real-browser control through the pinned OpenCode Browse MCP server (`browse`, auto-update disabled), paired with the Brave extension alongside isolated `agent-browser` sessions. ChatGPT and Claude desktop via `omarchy install`, Hermes Desktop and Grok Bot as packages; Claude desktop's keyring flag in `claude-desktop-flags.conf`. Pinned agent skills (`.chezmoidata/agent-skills.toml`) and the Todoist CLI skill for every agent. |
| Fonts | Inter and JetBrains Mono mapped over the CSS `system-ui`/`-apple-system`/`ui-monospace` stack, so macOS-styled pages (GitHub, etc.) get open-source look-alikes; Apple's SF fonts are licensed for Apple platforms only. |
| Apps | Dropbox (run from the package only, never a self-downloaded copy), Telegram, Calibre, LaTeX (TeX Live), PhotoCraft, LightCraft and greycard (latest upstream release, checksum-verified), RapidRAW (pinned AppImage, checksum-verified); Brave Origin as the default browser (set once, so a later switch sticks), Firefox alongside it. Obsidian (with headless sync via `obsidian-headless`) and 1Password (at login) run with `--force-device-scale-factor=1` until omacom/omarchy#8574 is fixed. |
| Audio | HDA codec power save disabled on AC machines (by chassis) to stop idle pops; AirPlay receivers as PipeWire outputs via `pipewire-zeroconf`. |
| Speaker tuning | Laptop 13 Pro only: Framework's Windows (Dolby) tuning as a PipeWire filter-chain, rebuilt from the latest driver bundle and a pinned converter (an apply flags newer releases). Until omacom/omarchy discussion 19263 lands, the filter is hidden from the audio panel via platform hints, and Shift+Mute runs an `audio-output-switch` wrapper that steps past it. |
| Hardware | `hid_apple` fnmode override; `usb_modeswitch` for the Wi-Fi dongle; the Framework light sensor rebound after resume, where it reads 0 until then; the Framework power button blinks while the fingerprint reader waits for a touch, pausing while every display is off. |
