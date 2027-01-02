# New machine bootstrap

The full sequence from bare metal to a converged machine. Written to be walked
by an agent alongside the human: each step names who acts and how to verify it.
Steps are idempotent: resume from the first one whose check fails.

Agents: confirm each check before moving on, and ask the human only for the
steps marked **human**. `dotfiles-doctor` (installed by step 10) re-checks
everything that chezmoi cannot vendor; loop until it exits 0.

## Before install (human)

1. **Firmware:** Secure Boot off for the install (the Omarchy ISO is
   unsigned). Leave TPM 2.0 and IOMMU (AMD-Vi / VT-d) on: Secure Boot needs
   them later. On always-on desktops, set AC power loss recovery to Power On
   and leave ErP / Deep Sleep disabled so Wake-on-LAN works.
2. **Dual boot only:** in Windows, turn BitLocker / Device encryption off and
   leave unallocated space for Omarchy. The installer refuses an encrypted disk.
3. **Install Omarchy,** letting the installer choose the boot layout.

## First boot (human)

4. **Wi-Fi.**
5. **Fingerprint popup** (machines with a reader): accept and enroll a finger.
   Omarchy owns this; it is not vendored.
6. **Default agent popup:** pick the agent and log in to it. The choice itself
   is vendored (`~/.config/omarchy/defaults/agent`), so on a rebuild the popup
   only appears if it fires before the first apply.
7. **1Password app:** install it (`omarchy install service 1password`), sign in,
   then Settings > Developer:
   - *Integrate with 1Password CLI*
   - *Use the SSH agent* (keys must be in a vault the agent may use)

   App settings are HMAC-signed per device, so none of this can be vendored.

   The apply reads secrets by `op://` reference, so they must already exist:
   the Exa (`Private/Exa.ai`) and Context7 API keys,
   the Readwise access token, the Things Cloud login, the UniFi controller URL
   and API key, the Control D API token that logs `cdctl` in for the bar
   widget, and the Obsidian login (email, password, TOTP, and *Vault encryption
   password* in `Private/Obsidian`) for headless Sync.

   Check: `op account list` lists the account; `SSH_AUTH_SOCK=~/.1password/agent.sock ssh-add -l` lists keys.

Then open the agent and say: *bootstrap this machine from joaodrp/omarchy*.

## Converge (agent leads)

8. **Root for the apply (human).** About a dozen scripts need sudo, and an
   agent's shell has no terminal to type a password into (fingerprint PAM does
   not reach it either). In a real terminal:

   ```bash
   omarchy-sudo-passwordless 60
   ```

   Check: `sudo -n true`. Without this the apply stops part-way; the
   alternative is for the human to run step 10 in their own terminal.

9. **Clone and configure** (public repo, so no GitHub auth yet):

   ```bash
   omarchy pkg add chezmoi
   chezmoi init --source ~/Developer/github.com/joaodrp/omarchy https://github.com/joaodrp/omarchy.git
   ```

   Prompts, asked once and stored in `~/.config/chezmoi/chezmoi.toml`:
   - Tailscale hostname: defaults to the system hostname
   - email for git commits
   - Home Assistant URL for its webapp: blank to skip
   - ControlD resolver ID: blank leaves DNS to Omarchy; add it later and re-apply
   - Thunderbolt dock at LUKS: `auto`
   - ControlD profile to mirror tailnet names into: the profile the phones use,
     so they resolve tailnet hosts; blank to skip
   - TailRemote host: `false` unless this machine should take remote desktop
     sessions from the tailnet
   - Rex server: `true` to reach this machine's terminals from the Rex apps
     over the tailnet
   - Wake-on-LAN: `true` on wired desktops that should wake on a magic packet
   - Hermes gateway: `true` on the single always-on machine hosting the Hermes
     gateway and Webapp
   - OpenBot server: `true` on the always-on machine hosting the OpenBot
     headless server (rootless Podman Quadlet; enable user linger with
     `sudo loginctl enable-linger "$USER"` so it survives logout)

   An agent has no TTY, so it asks the human and passes `--no-tty` with the
   exact prompt strings from `.chezmoi.toml.tmpl`:

   ```bash
   chezmoi init --no-tty --source ~/Developer/github.com/joaodrp/omarchy \
     --promptString "Tailscale hostname for this machine=..." \
     --promptString "Email for git commits=..." \
     --promptString "Home Assistant URL for its webapp (blank to skip)=..." \
     --promptString "ControlD resolver ID for this machine (endpoint's Show Resolvers screen; blank to leave DNS alone)=..." \
     --promptChoice "Authorize the Thunderbolt dock at the LUKS prompt (auto: only when the dock's keyboard needs it)=auto" \
     --promptString "ControlD profile to mirror tailnet names into after omarchy update (blank to skip)=..." \
     --promptBool "Host TailRemote, remote desktop for tailnet devices on tcp:7443=false" \
     --promptBool "Host a Rex server for your tailnet devices on tcp:7297=false" \
     --promptBool "Enable Wake-on-LAN on wired Ethernet=false" \
     --promptBool "Host the Hermes gateway and Webapp on this machine=false" \
     --promptBool "Host the OpenBot headless server on this machine (rootless Podman)=false" \
     joaodrp/omarchy
   ```

10. **Apply:** `chezmoi apply --keep-going`, so one failing installer is
    reported instead of aborting the rest; re-run until clean. Long on a first
    run (TeX Live, Android SDK, toolchains). The **human** finishes these when
    they appear:
    - Tailscale: open the login URL `tailscale up` prints; approve the device
      in the admin console if the tailnet requires it
    - Dropbox: tray icon > sign in
    - ChatGPT and Claude desktop each launch once; close them

11. **GitHub (human):** `gh auth login` (browser, one code). It covers both
    the `gh` CLI and git over HTTPS: `~/.gitconfig` routes GitHub credentials
    through `gh auth git-credential`, so remotes stay HTTPS and nothing
    prompts per push.

    Then `clone-my-repos`: every non-archived source repo of the account and
    its orgs, default branch only, into `~/Developer/github.com/<owner>/<repo>`.
    From then on a daily timer clones new repos and fast-forwards default
    branches that aren't checked out; `clone-my-repos --pull-checked-out` also
    fast-forwards clean checked-out ones. To develop a vendored bar
    widget, symlink its plugin path to the checkout; a checkout alone leaves
    the plugin managed.

12. **Restart the agent, then `chezmoi apply` again.** A running Claude Code
    rewrites `~/.claude.json` on exit, dropping the MCP servers merged while it
    ran.

13. **Verify:** `dotfiles-doctor` exits 0. Optional rows (ControlD, YubiKey) may stay
    `skip`.

## Later, per machine

- ControlD: set `controld_resolver_id` in `~/.config/chezmoi/chezmoi.toml`, then `chezmoi apply`. To remove it, clear the ID and `chezmoi apply` (so setting the same ID later re-runs the installer), then:

  ```bash
  sudo rm -f /etc/systemd/resolved.conf.d/50-controld.conf{,.disabled}
  sudo rm -f /etc/NetworkManager/conf.d/{99-dns-none,20-omarchy-dns}.conf
  sudo systemctl restart systemd-resolved NetworkManager
  ```
- YubiKey: plug it in, `omarchy-yubikey-enroll`, `chezmoi apply`.
- OpenCode Browse (real-browser MCP, human): install the [OpenCode Browse](https://chromewebstore.google.com/detail/mfnicocicmmlkpjnaffgihfjhdgjkdjg) extension in Brave, run `browse update --mode off` (so manual runs stay pinned alongside mise), then run `browse pair` and enter the one-time code under **Extensions -> browse -> Options -> advanced -> Pairing code**. Skip `browse install`: chezmoi wires `browse mcp` into every agent config. Check: `browse pair --list` lists Brave.
- Thunderbolt keyboard at LUKS: `auto` decides on the first apply with the dock attached; see `run_after_thunderbolt-keyboard-at-luks.sh.tmpl`.
- Secure Boot (opt-in): *Setup > Security > Secure Boot* in the Omarchy menu, following Omarchy's Secure Boot guide. A Limine machine first moves to systemd-boot; that move can't be undone and deletes older snapshots. With Windows and BitLocker, save the recovery key off the machine and suspend BitLocker (`manage-bde -protectors -disable C: -RebootCount 0`) before touching firmware keys, and resume it from Windows started through the firmware's boot menu. Check: `sudo omarchy boot secure status` passes every line.
- Hermes gateway (gateway machines only, human):
  1. Run `homelab/hermes/deploy` (writes gateway settings, derives
     `providers.pgx.models` from `homelab/llm/profiles.yml`, syncs
     `PGX_LLM_API_KEY`, enables `llm-metrics`, and starts `hermes-gateway.service`).
  2. Password sign-in: create a long unique password in 1Password, then run
     `op read <ref> | hermes webapp password --username <name> --password-stdin`.
  3. Nous OAuth: run `hermes auth add nous`, then
     `hermes webapp register --public-url https://<host>.<tailnet>.ts.net`
     (derive `<host>.<tailnet>.ts.net` from `tailscale status --json`).
  4. Telemetry prompt: if still pending, run `hermes setup telemetry` and pick
     *No thanks* (sets `offer_version` so Hermes stops asking).
  5. Run `hermes gateway restart --yes`, then `chezmoi apply` (publishes `:443`
     via Tailscale Serve once `/api/status` reports `auth_required: true`).
  6. Confirm the tailnet ACL allows only your own devices to reach `:443`.
  7. On client machines, open the native **Hermes** app (`hermes-desktop`) and
     connect to `https://<host>.<tailnet>.ts.net`.
- Obsidian headless sync: automatic on `chezmoi apply` with 1Password unlocked.
  `run_after_obsidian-sync.sh.tmpl` logs `ob` in and links `~/Obsidian/Personal`
  from `op://Private/Obsidian` (`username`, `password`,
  `Security/one-time password`, and `Security/Vault encryption password`; secrets
  never hit `argv`), reconciles bidirectional merge with full desktop configs
  and attachments, and starts `obsidian-sync.service`. Never run both Obsidian
  Desktop Sync and Headless Sync on the same vault/device. On a fresh machine,
  open `~/Obsidian/Personal` in Obsidian Desktop as a local folder and skip
  signing into Sync in the app; on an existing machine with Desktop Sync
  connected, disconnect it first (*Settings -> Sync -> Remote vault ->
  Disconnect*, keeping the Sync core plugin enabled).
