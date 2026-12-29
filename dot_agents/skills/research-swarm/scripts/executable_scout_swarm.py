#!/usr/bin/env python3
"""Fan out parallel research scouts against any OpenAI-compatible /v1 API.

Pure Python stdlib (no pip dependencies). Each scout runs a bounded read-only
tool loop using `bx` + `defuddle` (web mode) or `rg` + file reads (--repo mode)
and writes a capped markdown report atomically to `<out-dir>/<slug>.md`.
"""

from __future__ import annotations

import argparse
import concurrent.futures
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

MAX_TOOL_OUTPUT_CHARS = 12_000
SLUG_RE = re.compile(r"^[a-z0-9][a-z0-9_-]{0,63}$")


def resolve_endpoint(args: argparse.Namespace) -> tuple[str, str, str]:
    base_url = (
        args.base_url
        or os.environ.get("SCOUT_BASE_URL", "")
        or os.environ.get("OPENAI_BASE_URL", "")
    ).strip().rstrip("/")
    if not base_url:
        sys.exit("scout_swarm: pass --base-url or set SCOUT_BASE_URL / OPENAI_BASE_URL")
    if not base_url.endswith("/v1"):
        base_url = f"{base_url}/v1"

    model = (args.model or os.environ.get("SCOUT_MODEL", "")).strip()
    if not model:
        sys.exit("scout_swarm: pass --model or set SCOUT_MODEL")

    api_key = (
        os.environ.get(args.api_key_env, "")
        or os.environ.get("OPENAI_API_KEY", "")
    ).strip()
    return base_url, model, api_key


def _truncate(text: str, limit: int = MAX_TOOL_OUTPUT_CHARS) -> str:
    if len(text) <= limit:
        return text
    return text[:limit] + f"\n... [truncated {len(text) - limit} chars]"


def _run_cmd(argv: list[str], timeout: int = 45, cwd: Path | None = None) -> str:
    try:
        proc = subprocess.run(
            argv,
            cwd=str(cwd) if cwd else None,
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
    except FileNotFoundError:
        return f"ERROR: command not found: {argv[0]}"
    except subprocess.TimeoutExpired:
        return f"ERROR: command timed out after {timeout}s"
    out = proc.stdout.strip()
    err = proc.stderr.strip()
    if proc.returncode != 0 and not out:
        return f"ERROR (rc={proc.returncode}): {_truncate(err, 2000)}"
    return _truncate(out or err or "(empty output)")


def _safe_repo_path(repo_root: Path, rel_path: str) -> Path | None:
    root = repo_root.resolve()
    cand = (root / rel_path).resolve()
    try:
        cand.relative_to(root)
    except ValueError:
        return None
    return cand


def web_tool_schemas() -> list[dict]:
    return [
        {
            "type": "function",
            "function": {
                "name": "web_search",
                "description": "Search the web via Brave Search (bx). Returns ranked results with URLs and snippets.",
                "parameters": {
                    "type": "object",
                    "properties": {"query": {"type": "string"}},
                    "required": ["query"],
                },
            },
        },
        {
            "type": "function",
            "function": {
                "name": "read_page",
                "description": "Fetch and extract the main content of a web page as Markdown via defuddle.",
                "parameters": {
                    "type": "object",
                    "properties": {"url": {"type": "string"}},
                    "required": ["url"],
                },
            },
        },
    ]


def repo_tool_schemas() -> list[dict]:
    return [
        {
            "type": "function",
            "function": {
                "name": "repo_search",
                "description": "Search the repository with ripgrep (rg -n).",
                "parameters": {
                    "type": "object",
                    "properties": {
                        "pattern": {"type": "string"},
                        "glob": {"type": "string", "description": "Optional file glob filter"},
                    },
                    "required": ["pattern"],
                },
            },
        },
        {
            "type": "function",
            "function": {
                "name": "read_file",
                "description": "Read a line range from a file inside the repository.",
                "parameters": {
                    "type": "object",
                    "properties": {
                        "path": {"type": "string"},
                        "start_line": {"type": "integer", "default": 1},
                        "end_line": {"type": "integer", "default": 200},
                    },
                    "required": ["path"],
                },
            },
        },
    ]


def execute_tool(
    name: str,
    arguments: dict,
    opened_sources: list[str],
    max_sources: int,
    repo_root: Path | None,
) -> str:
    if repo_root is None:
        if name == "web_search":
            q = str(arguments.get("query", "")).strip()
            if not q:
                return "ERROR: empty query"
            return _run_cmd(["bx", q], timeout=35)
        if name == "read_page":
            url = str(arguments.get("url", "")).strip()
            if not (url.startswith("http://") or url.startswith("https://")):
                return "ERROR: url must start with http:// or https://"
            if url not in opened_sources and len(opened_sources) >= max_sources:
                return f"ERROR: source cap reached ({max_sources}); write your final report now."
            res = _run_cmd(["defuddle", "parse", url, "--md"], timeout=45)
            if not res.startswith("ERROR") and url not in opened_sources:
                opened_sources.append(url)
            return res
        return f"ERROR: unknown tool {name}"

    if name == "repo_search":
        pat = str(arguments.get("pattern", "")).strip()
        if not pat:
            return "ERROR: empty pattern"
        cmd = ["rg", "-n", "--max-count", "40", pat]
        glob = str(arguments.get("glob", "")).strip()
        if glob:
            cmd.extend(["-g", glob])
        return _run_cmd(cmd, timeout=30, cwd=repo_root)
    if name == "read_file":
        rel = str(arguments.get("path", "")).strip()
        target = _safe_repo_path(repo_root, rel)
        if target is None or not target.is_file():
            return "ERROR: file not found inside repository"
        if rel not in opened_sources and len(opened_sources) >= max_sources:
            return f"ERROR: source cap reached ({max_sources}); write your final report now."
        start = max(1, int(arguments.get("start_line", 1)))
        end = max(start, min(start + 250, int(arguments.get("end_line", start + 199))))
        lines = target.read_text(encoding="utf-8", errors="replace").splitlines()
        snippet = "\n".join(f"{i}: {line}" for i, line in enumerate(lines[start - 1 : end], start=start))
        if rel not in opened_sources:
            opened_sources.append(rel)
        return _truncate(snippet or "(empty range)")
    return f"ERROR: unknown tool {name}"


def chat_completion(
    base_url: str,
    api_key: str,
    model: str,
    messages: list[dict],
    tools: list[dict],
    timeout: int,
) -> dict:
    payload = {
        "model": model,
        "messages": messages,
        "tools": tools,
        "tool_choice": "auto",
        "temperature": 0.3,
    }
    headers = {"Content-Type": "application/json"}
    if api_key:
        headers["Authorization"] = f"Bearer {api_key}"
    req = urllib.request.Request(
        f"{base_url}/chat/completions",
        data=json.dumps(payload).encode("utf-8"),
        headers=headers,
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8"))


def _enforce_word_cap(text: str, max_words: int) -> str:
    words = text.split()
    if len(words) <= max_words:
        return text.strip()
    return " ".join(words[:max_words]).rstrip() + "\n\n[truncated to word cap]"


def run_scout(
    angle: dict,
    task_text: str,
    base_url: str,
    api_key: str,
    model: str,
    out_dir: Path,
    max_sources: int,
    max_words: int,
    max_rounds: int,
    timeout: int,
    repo_root: Path | None,
) -> dict:
    slug = str(angle["slug"]).strip().lower()
    if not SLUG_RE.match(slug):
        raise ValueError(f"invalid angle slug: {slug!r}")
    question = str(angle["question"]).strip()
    tools = repo_tool_schemas() if repo_root else web_tool_schemas()
    opened: list[str] = []
    t0 = time.monotonic()
    total_tokens = 0

    system_prompt = (
        "You are an independent research scout. Investigate ONLY your assigned angle.\n"
        f"- Open and read up to {max_sources} primary sources using the provided read-only tools.\n"
        f"- Reply with a concise Markdown report of AT MOST {max_words} words.\n"
        "- Sections required: (1) Ranked ideas (how it works, why it fits, measured gain), "
        "(2) Sources (ONLY URLs/files you actually opened), (3) Dead ends.\n"
        "- Never fabricate citations or link sources you did not open."
    )
    messages: list[dict] = [
        {"role": "system", "content": system_prompt},
        {"role": "user", "content": f"## Task\n{task_text}\n\n## Assigned Angle ({slug})\n{question}"},
    ]

    final_text = ""
    for _ in range(max_rounds):
        remaining = max(10, int(timeout - (time.monotonic() - t0)))
        if remaining <= 10:
            break
        resp = chat_completion(base_url, api_key, model, messages, tools, timeout=min(120, remaining))
        total_tokens += int(resp.get("usage", {}).get("total_tokens", 0))
        msg = resp["choices"][0]["message"]
        tool_calls = msg.get("tool_calls") or []
        if not tool_calls:
            final_text = str(msg.get("content") or "").strip()
            break
        messages.append(msg)
        for tc in tool_calls:
            fn = tc.get("function", {})
            fname = fn.get("name", "")
            raw_args = fn.get("arguments", "{}")
            try:
                parsed_args = json.loads(raw_args) if isinstance(raw_args, str) else dict(raw_args)
            except json.JSONDecodeError:
                parsed_args = {}
            result = execute_tool(fname, parsed_args, opened, max_sources, repo_root)
            messages.append(
                {
                    "role": "tool",
                    "tool_call_id": tc.get("id", ""),
                    "name": fname,
                    "content": result,
                }
            )

    if not final_text:
        messages.append(
            {
                "role": "user",
                "content": f"Stop researching and write your final <= {max_words}-word Markdown report now.",
            }
        )
        resp = chat_completion(base_url, api_key, model, messages, [], timeout=90)
        total_tokens += int(resp.get("usage", {}).get("total_tokens", 0))
        final_text = str(resp["choices"][0]["message"].get("content") or "").strip()

    report_body = _enforce_word_cap(final_text or "(no report produced)", max_words)
    opened_block = "\n".join(f"- {s}" for s in opened) if opened else "- (none)"
    full_doc = f"# Scout Report: {slug}\n\n{report_body}\n\n## Verified Opened Sources ({len(opened)})\n{opened_block}\n"

    out_dir.mkdir(parents=True, exist_ok=True)
    out_path = out_dir / f"{slug}.md"
    tmp_path = out_dir / f".{slug}.md.tmp"
    tmp_path.write_text(full_doc, encoding="utf-8")
    tmp_path.replace(out_path)

    return {
        "slug": slug,
        "path": str(out_path),
        "sources": len(opened),
        "tokens": total_tokens,
        "seconds": round(time.monotonic() - t0, 1),
    }


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--base-url", default=None, help="OpenAI-compatible base URL (or SCOUT_BASE_URL / OPENAI_BASE_URL)")
    ap.add_argument("--model", default=None, help="Model ID (or SCOUT_MODEL)")
    ap.add_argument("--api-key-env", default="SCOUT_API_KEY", help="Env var holding API key (fallback: OPENAI_API_KEY)")
    ap.add_argument("--task", type=Path, required=True, help="Path to TASK.md")
    ap.add_argument("--angles", type=Path, required=True, help='JSON file: [{"slug": "...", "question": "..."}]')
    ap.add_argument("--out-dir", type=Path, default=Path("research"), help="Directory for scout reports")
    ap.add_argument("--repo", type=Path, default=None, help="Optional local repo root (switches from web to rg/read_file)")
    ap.add_argument("--concurrency", type=int, default=8, help="Parallel scouts (default: 8)")
    ap.add_argument("--max-sources", type=int, default=10, help="Max opened pages/files per scout (default: 10)")
    ap.add_argument("--max-words", type=int, default=800, help="Max words per report (default: 800)")
    ap.add_argument("--max-rounds", type=int, default=20, help="Max tool-call rounds per scout (default: 20)")
    ap.add_argument("--timeout", type=int, default=600, help="Per-scout timeout in seconds (default: 600)")
    args = ap.parse_args(argv)

    if args.concurrency < 1 or args.max_sources < 1 or args.max_words < 50 or args.timeout < 30:
        sys.exit("scout_swarm: invalid numeric limit")

    base_url, model, api_key = resolve_endpoint(args)
    task_text = args.task.read_text(encoding="utf-8").strip()
    angles = json.loads(args.angles.read_text(encoding="utf-8"))
    if not isinstance(angles, list) or not angles:
        sys.exit("scout_swarm: --angles must be a non-empty JSON array")

    repo_root = args.repo.resolve() if args.repo else None
    results: list[dict] = []
    errors: list[tuple[str, str]] = []

    with concurrent.futures.ThreadPoolExecutor(max_workers=args.concurrency) as pool:
        futs = {
            pool.submit(
                run_scout,
                angle,
                task_text,
                base_url,
                api_key,
                model,
                args.out_dir,
                args.max_sources,
                args.max_words,
                args.max_rounds,
                args.timeout,
                repo_root,
            ): str(angle.get("slug", "?"))
            for angle in angles
        }
        for fut in concurrent.futures.as_completed(futs):
            slug = futs[fut]
            try:
                res = fut.result()
                results.append(res)
                print(f"[ok] {res['slug']} -> {res['path']} ({res['sources']} sources, {res['seconds']}s)")
            except Exception as exc:
                errors.append((slug, str(exc)))
                print(f"[err] {slug}: {exc}", file=sys.stderr)

    print(
        f"Done: {len(results)}/{len(angles)} reports in {args.out_dir} "
        f"(total_sources={sum(r['sources'] for r in results)}, total_tokens={sum(r['tokens'] for r in results)})"
    )
    return 1 if errors else 0


if __name__ == "__main__":
    raise SystemExit(main())
