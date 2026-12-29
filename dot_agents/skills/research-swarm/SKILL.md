---
name: research-swarm
description: Run a parallel multi-scout research sweep before designing or building on a hard, ambiguous, or literature-heavy problem. Fans out N independent scouts on distinct angles, caps each report to <= 800 cited words, synthesizes all reports into one plan, and gates implementation until synthesis finishes.
---

# Parallel Research Swarm

Use this pattern for hard, open-ended, or high-leverage problems where broad parallel scouring (papers, source code, obscure blog posts, forums, or large private repos) beats sequential guessing. Skip it for routine or well-scoped tasks.

## Phase Gate (Strict)

1. **Scout:** Fan out `N` independent scouts (default `8-10`; up to `20-50` for deep literature sweeps), each assigned a **distinct, non-overlapping angle**. Save each report to `research/NN-<slug>.md` as it lands.
2. **Synthesize:** Once all scouts finish, read every report in `research/` and write `research/synthesis.md` (ranked recommendations, trade-offs, open questions, and ruled-out dead ends). Do not re-search during synthesis.
3. **Build / Prototype:** Only after synthesis is complete, run experiments, prototypes, or implementation.

## Scout Contract (Every Scout Must Follow)

- Search broadly (`bx`), then **open and read 8-12 primary sources** (`defuddle parse <url> --md`, or local repo reads for private codebases).
- Keep the final report **<= 800 words** (strict cap so synthesis never drowns in verbose dumps).
- Structure every report as:
  1. **Ranked ideas** (best first): how it works, why it fits this problem, and measured gains/evidence.
  2. **Sources:** links **only** to pages/files you actually opened and read.
  3. **Dead ends:** what you checked and ruled out (prevents other passes from repeating wasted work).

## Execution Options

Pick whichever fits the task:

1. **Native parallel delegation (default):** Fan out `N` parallel scout agents using your harness's native parallel subagent/workflow capability (prefer a fast, low-cost model for scouts and a top reasoning model for synthesis).
2. **External OpenAI-compatible scouts (`scripts/scout_swarm.py`):** When you want to run scouts against an external OpenAI-compatible endpoint (cloud cheap/high-concurrency API or local LLM server) from any agent:

```bash
# Write TASK.md and angles.json ([{"slug": "01-angle", "question": "..."}, ...])
scripts/scout_swarm.py \
  --base-url "$SCOUT_BASE_URL" \
  --model "$SCOUT_MODEL" \
  --task TASK.md \
  --angles angles.json \
  --out-dir research/ \
  --concurrency 10 \
  --max-sources 10 \
  --max-words 800
```

Options:
- `--base-url` (or `SCOUT_BASE_URL` / `OPENAI_BASE_URL`): OpenAI-compatible `/v1` base URL.
- `--model` (or `SCOUT_MODEL`): model ID served by that endpoint.
- `--api-key-env` (default `SCOUT_API_KEY`, fallback `OPENAI_API_KEY`): environment variable holding the bearer token (never pass secrets on the command line).
- `--repo <dir>`: switch tools from web (`bx` + `defuddle`) to read-only local repo inspection (`rg` + `read_file`) for private codebases.
- `--concurrency` (default `8`), `--max-rounds` (default `20`), `--timeout` (default `600` seconds per scout).
