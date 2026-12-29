#!/usr/bin/env python3
"""Unit tests for executable_scout_swarm.py using a local mock OpenAI-compatible HTTP server."""

from __future__ import annotations

import http.server
import importlib.util
import json
import pathlib
import tempfile
import threading
import unittest

SCRIPT = pathlib.Path(__file__).resolve().parent / "executable_scout_swarm.py"
_spec = importlib.util.spec_from_file_location("scout_swarm", SCRIPT)
assert _spec and _spec.loader
scout_swarm = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(scout_swarm)


class _MockHandler(http.server.BaseHTTPRequestHandler):
    def log_message(self, format, *args):  # noqa: A002
        pass

    def do_POST(self):
        length = int(self.headers.get("Content-Length", "0"))
        body = json.loads(self.rfile.read(length))
        msgs = body["messages"]
        if any(m.get("role") == "tool" for m in msgs):
            resp = {
                "choices": [
                    {
                        "message": {
                            "role": "assistant",
                            "content": "## Ranked Ideas\n1. Use read_file cleanly.\n\n## Sources\n- notes.txt\n\n## Dead Ends\n- None",
                        }
                    }
                ],
                "usage": {"total_tokens": 120},
            }
        else:
            resp = {
                "choices": [
                    {
                        "message": {
                            "role": "assistant",
                            "content": None,
                            "tool_calls": [
                                {
                                    "id": "call_1",
                                    "type": "function",
                                    "function": {
                                        "name": "read_file",
                                        "arguments": json.dumps({"path": "notes.txt", "start_line": 1, "end_line": 20}),
                                    },
                                }
                            ],
                        }
                    }
                ],
                "usage": {"total_tokens": 80},
            }
        data = json.dumps(resp).encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


class ScoutSwarmTests(unittest.TestCase):
    def test_repo_mode_end_to_end_with_mock_api(self):
        server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), _MockHandler)
        port = server.server_address[1]
        t = threading.Thread(target=server.serve_forever, daemon=True)
        t.start()
        try:
            with tempfile.TemporaryDirectory() as td:
                td_p = pathlib.Path(td)
                repo = td_p / "repo"
                repo.mkdir()
                (repo / "notes.txt").write_text("measured gain: 2.5x speedup\n", encoding="utf-8")
                task = td_p / "TASK.md"
                task.write_text("Optimize foo.", encoding="utf-8")
                angles = td_p / "angles.json"
                angles.write_text(
                    json.dumps(
                        [
                            {"slug": "01-alpha", "question": "Check notes.txt"},
                            {"slug": "02-beta", "question": "Check notes.txt again"},
                        ]
                    ),
                    encoding="utf-8",
                )
                out_dir = td_p / "research"
                rc = scout_swarm.main(
                    [
                        "--base-url",
                        f"http://127.0.0.1:{port}",
                        "--model",
                        "mock-model",
                        "--task",
                        str(task),
                        "--angles",
                        str(angles),
                        "--out-dir",
                        str(out_dir),
                        "--repo",
                        str(repo),
                        "--concurrency",
                        "2",
                    ]
                )
                self.assertEqual(rc, 0)
                r1 = (out_dir / "01-alpha.md").read_text(encoding="utf-8")
                r2 = (out_dir / "02-beta.md").read_text(encoding="utf-8")
                self.assertIn("Verified Opened Sources (1)", r1)
                self.assertIn("- notes.txt", r1)
                self.assertIn("Ranked Ideas", r2)
        finally:
            server.shutdown()
            server.server_close()

    def test_safe_repo_path_blocks_traversal(self):
        with tempfile.TemporaryDirectory() as td:
            root = pathlib.Path(td)
            self.assertIsNone(scout_swarm._safe_repo_path(root, "../etc/passwd"))

    def test_word_cap(self):
        capped = scout_swarm._enforce_word_cap(" ".join(["word"] * 20), 10)
        self.assertIn("[truncated to word cap]", capped)


if __name__ == "__main__":
    unittest.main()
