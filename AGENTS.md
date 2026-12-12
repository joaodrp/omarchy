# omarchy dotfiles (chezmoi)

chezmoi-managed dotfiles for omarchy (Arch + Hyprland). Files here are the
source; `chezmoi apply` renders them into `~`.

## New machine

To set up a new machine, walk the human through `BOOTSTRAP.md` step by step,
verifying each step and finishing with `dotfiles-doctor`. When a manual step
turns out missing or wrong, update `BOOTSTRAP.md` (and the doctor) in the same
change.

## Target

The latest omarchy release, always: no compatibility code for older
releases. It ships as pacman packages, so
`/usr/share/omarchy` is package-owned and `~/.local/share/omarchy` is a symlink
to it. Hyprland is configured in Lua (`~/.config/hypr/*.lua`), and the desktop
is Quickshell — no waybar, walker, mako, hyprlock or hypridle.

## Principles

- Layer on omarchy, do not restate it. Before adding an installer, check
  `omarchy install --help` and `ls /usr/bin/omarchy-install-*` — several
  things that look absent are an `omarchy install <x>` away, and duplicating
  one leaves two definitions to keep in sync. Prefer `omarchy pkg add` /
  `omarchy install` over raw pacman, and omarchy's own extension points
  (`~/.config/omarchy/hooks/<event>.d/`, shell plugins,
  `~/.config/omarchy/backgrounds/<theme>/`) over hand-rolled equivalents.
- Lean to omarchy's defaults, including new ones a release brings. List
  each place this repo differs from a default for the owner to decide;
  don't keep or drop one unasked.
- Never pipe a download into a shell, and never run a user-writable script
  as root. Download to a temp file over `--proto '=https' --tlsv1.2`, verify
  it where a checksum or signature is published, then run.
  Anything run as root is installed root-owned.
- mise holds only language toolchains and tools from language registries
  (`cargo:`, `npm:`, or a `cargo:` git source pinned to a commit); everything
  else is a pacman package.
- Keep it general-purpose: no project dependencies, and hardware-specific
  setup must detect its hardware.
- Do not re-assert configuration pacman already preserves. Files that produce
  a `.pacnew` are protected by that mechanism; vendoring them here just fights
  the package manager.
- Always prefer idempotent and safe solutions. The `run_onchange_*` /
  `run_after_*` scripts and any system or config change must be re-runnable
  without side effects, guard against partial or repeated application, and
  avoid destructive or hard-to-reverse operations.
- Pin third-party shell plugins to a commit (an `archive` external), never a
  branch or a moving tag: they run unsandboxed in the shell. Update them
  periodically, each bump only after a security and compatibility review of
  the upstream diff against the current Omarchy. My own plugins
  (`joaodrp/*`) may track their default branch.
- Pin third-party CLIs that hold credentials for, or control, something
  important (a network, a logged-in browser) to an exact version in mise,
  with the same review before each bump. Other tools may track `latest`.
- Mark a temporary workaround for an upstream bug with a comment
  `REVERT once <owner>/<repo>#<n> is fixed upstream.` `dotfiles-doctor`
  tracks every such issue and says when the fix has reached this machine.
- Keep comments brief and written for a skilled reader: state the what/why
  plus any idempotency note, and skip padding, cross-references to sibling
  scripts by name, and explanations of standard tool behavior (git, chezmoi,
  and pacman defaults). Keep genuinely non-obvious rationale (hardware quirks,
  ordering, security).

## Workflow

- Develop on a feature branch and validate (`chezmoi apply` / test) before
  merging. Every change gets an independent agent review before it is
  committed. Self-merge to `main` once validated; no PR needed (personal
  dotfiles repo).
- After pulling upstream changes, run `chezmoi apply` and then
  `dotfiles-doctor`, so the machine matches the repo.
