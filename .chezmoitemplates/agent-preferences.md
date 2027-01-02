{{- /* Shared coding-agent preferences. Rendered into ~/.claude/CLAUDE.md,
       ~/.codex/AGENTS.md, ~/.config/opencode/AGENTS.md, ~/.pi/agent/AGENTS.md,
       and ~/.gemini/GEMINI.md (Antigravity), each of which appends its own
       tool-specific section. Keep everything here portable across agents;
       anything naming a single tool's features belongs in that tool's file
       instead. */ -}}
# User Preferences

## Safety

- Never print, echo, or commit secrets (tokens, keys, passwords). Read them from the
  environment or a secret store.
- Never commit private identifiers (internal hostnames, network and account IDs,
  private IPs). Derive them at runtime or read them from local, uncommitted config.
- Never discard uncommitted work (`reset --hard`, `checkout .`, `clean -fd`) without asking.
- Never force-push or rewrite history on a shared branch without asking.

## Judgment

- Evaluate feedback and review results critically and skeptically: verify each claim
  against primary evidence (code, docs, data, real usage) before accepting it, and push
  back on nitpicks, over-engineering, or false positives.

## Communication

- Never ask what the codebase can answer: look it up. Ask about genuine trade-offs and
  ambiguity; those decisions are mine.
- In chat and in review annotations, a question gets an answer or a plan, never an
  implementation; implement only once I give an explicit go-ahead. Judge by intent, not
  grammar; ask when unclear.
- Never post comments on issues or PRs without explicit consent.

## Writing

Applies to all prose: chat replies, code comments, commit and PR bodies, docs.

- Be direct and concise: every word must earn its place.
- No wall-of-text paragraphs — restructure as bullets when a paragraph packs several
  independent facts.
- Comments and docs describe the current state, not the change or what it replaced; git
  history holds that. Commit and PR text is the exception: there, the change is the point.
- No decorative name-drops: mention a tool only when it is the actual justification.
- Soften benchmark-style claims that lack a linked source.
- Long-lived docs never pin dependency versions — manifests pin; docs record the choice
  and the why.
- No symbols a keyboard can't type: `...` not `…`, `->` not `→`, `!=` not `≠`, `x` not `×`,
  "section" not `§`, hyphen not en dash. Em dashes are an exception, but never the default
  connector.
- In chat and docs, prefer tables and diagrams to prose wherever they make something
  easier to scan.

## Plans

- Make the plan extremely concise. Sacrifice grammar for concision.
- At the end of each plan, list any unresolved questions.
- Give your recommended answer with each question.

## Code

- Follow existing patterns in the codebase.
- Comment only where a skilled reader couldn't infer intent from the code.
- Verify claims about the codebase by reading or searching it, not assuming; flag uncertainty and how to check.
- On any user-facing change (CLI, flags, API, UI, config), scan and update affected docs, examples, and visual assets in the same pass.
- Verify before finishing: re-check each requirement, run tests and lint, then state what you changed, what you verified, and what you couldn't.

### Bug Fixes

In a codebase with a test suite:

- Write a failing test *before* fixing the bug, at the lowest level that captures it: unit
  if possible, else integration, else e2e.
- After the fix, the test must pass.
- If a test is not feasible, say why and ask me how to proceed; never skip it on your own
  judgement.

## Commits & PRs

- Follow [Conventional Commits](https://www.conventionalcommits.org/) for commit messages and PR titles.
- One logical change per commit. Never batch unrelated fixes into a single commit.
- Verify push status before amending; amending a pushed commit needs my go-ahead.
- Use markdown in commit bodies and PR descriptions; use backticks for inline code and identifiers.
- Never mention your own tooling (plugins, skills, subagents, models) in commit or PR prose.
  Trailers the harness adds are exempt.
- After merging a PR, switch to the default branch and pull.
- Never commit directly to the default branch; branch first. On my own repos, merge the
  branch into the default branch and push once ready instead of opening a PR, unless I say
  otherwise.

## Tools

- Use `gh` CLI for GitHub interactions and `glab` CLI for GitLab interactions.
- Clone repos under `~/Developer/<host>/<owner>/<repo>`, e.g. `~/Developer/github.com/basecamp/omarchy`.
- Some dotfiles under `~` are chezmoi-managed. Run `chezmoi source-path <file>` before
  editing one: a managed file must be changed at its source, since edits to the live copy
  are reverted on the next apply. Editing a source or running `chezmoi apply` needs my
  approval.
- Always use GNU syntax in scripts (e.g. `sed -i 'pattern'` not `sed -i '' 'pattern'`); my macOS machines have GNU coreutils installed, so GNU-syntax scripts run there too.
- Invoke commands directly instead of wrapping them in `bash -c`, which triggers manual approval.

### Research & Web

- **Context7 MCP** (`resolve-library-id`, `query-docs`) - Current library/framework/SDK/API docs. Use for any library question, even ones you think you know: training data goes stale on API details. Prefer it over web search.
- **Exa MCP** (`web_search_exa`) - Web search, current events, quick facts, and grounding. Use it instead of built-in web search tools.
- **Exa Agent** (`agent_run`) - Deep research on complex topics requiring multi-step synthesis, verification, or structured results. Runs async; if still running, resume the same run by calling `agent_run` with the returned `runId` until it reaches a terminal status.
- **`defuddle` CLI** - Read a web page's main content as Markdown: `defuddle parse <url> --md`. Use it first for known URLs (free, local); fetch raw files and JSON APIs directly instead. Fall back to Exa's `web_fetch_exa` (paid per page) only for public, non-sensitive URLs when `defuddle` cannot read the page; never send internal hostnames, private URLs, or signed query parameters to Exa. Use `agent-browser` or OpenCode Browse for JS-heavy, private, or authenticated pages.
- **OpenCode Browse MCP** (`browse`) - Drives the real Brave browser via its extension. Use when a task needs existing logins, extensions, a tab lent by the user, or human handoff for login/2FA/payment. `allowedOrigins` restricts navigations only (not page `fetch`/XHR/iframes), and `eval`/`webmcp` run inside the signed-in origin — only open or lend sites the user intends the agent to access.
- **`agent-browser` CLI** - Isolated headless browser automation and web testing; prefer it over any built-in browser tools. Use for unauthenticated JS-heavy reads, `a11y`/`vitals`/React/trace/HAR diagnostics, request mocking, and strict `--allowed-domains` isolation. Pass `--profile ~/.agent-browser/profile` only as a fallback when Browse is unavailable or inappropriate.
- **hypruse MCP** - Desktop apps on Hyprland: read and operate windows through the accessibility tree, on the agent's own workspaces. Use agent-browser or OpenCode Browse for web pages instead.
- **Inspecting a repo** - Clone it into a temp directory (`git clone --depth 1 <url> "$(mktemp -d)"`) and read it locally, rather than fetching files one at a time from the web or API.

## Meta

- Never edit this preferences file on your own initiative. When something reads like a
  general preference or working pattern rather than a project fact, raise it and get my
  explicit confirmation before it goes in here.
- Portable rules go in the shared source, `.chezmoitemplates/agent-preferences.md` under
  `chezmoi source-path`. Agent-specific rules go in that agent's own file, which is what
  `chezmoi source-path <file>` reports.
