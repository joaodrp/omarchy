#!/usr/bin/env python3
"""Unit tests for executable_scout_swarm.py."""

from __future__ import annotations

import http.server
import importlib.util
import json
import os
import pathlib
import tempfile
import threading
import unittest
from unittest import mock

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
    def test_repo_mode_end_to_end_and_manifest(self):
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
                (repo / ".env").write_text("SECRET=123\n", encoding="utf-8")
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
                self.assertIn("Verified Opened Sources (1)", r1)
                self.assertIn("- notes.txt", r1)
                manifest = json.loads((out_dir / "manifest.json").read_text(encoding="utf-8"))
                self.assertEqual([s["slug"] for s in manifest["succeeded"]], ["01-alpha", "02-beta"])
        finally:
            server.shutdown()
            server.server_close()

    def test_security_guards(self):
        # H2: public IP check blocks loopback, private, link-local, IPv4-mapped loopback
        self.assertFalse(scout_swarm._is_public_ip("127.0.0.1"))
        self.assertFalse(scout_swarm._is_public_ip("10.0.0.5"))
        self.assertFalse(scout_swarm._is_public_ip("169.254.169.254"))
        self.assertFalse(scout_swarm._is_public_ip("::ffff:127.0.0.1"))
        self.assertTrue(scout_swarm._is_public_ip("1.1.1.1"))

        # H4: sensitive files excluded from approved repo set
        with tempfile.TemporaryDirectory() as td:
            root = pathlib.Path(td)
            (root / "app.py").write_text("print(1)\n", encoding="utf-8")
            (root / ".env").write_text("KEY=abc\n", encoding="utf-8")
            (root / "tls.key").write_text("PRIVATE\n", encoding="utf-8")
            approved = scout_swarm.build_approved_repo_files(root)
            self.assertEqual(approved, {"app.py"})
            ok, msg = scout_swarm.execute_tool("read_file", {"path": ".env"}, [], 5, root, approved, 30.0)
            self.assertFalse(ok)
            self.assertIn("not in approved", msg)

        # H1: no fallback to OPENAI_API_KEY and blocks plaintext HTTP with key to remote host
        with mock.patch.dict(os.environ, {"OPENAI_API_KEY": "sk-leaked", "SCOUT_API_KEY": "sk-real"}, clear=True):
            ns = type("NS", (), {"base_url": "http://example.com", "model": "m", "api_key_env": None, "repo": None, "allow_external_repo": False})()
            with self.assertRaises(SystemExit):
                scout_swarm.resolve_endpoint(ns)
            ns2 = type("NS", (), {"base_url": "https://example.com", "model": "m", "api_key_env": "MISSING_VAR", "repo": None, "allow_external_repo": False})()
            with self.assertRaises(SystemExit):
                scout_swarm.resolve_endpoint(ns2)

        # Duplicate / reserved slugs rejected
        with self.assertRaises(SystemExit):
            scout_swarm.validate_angles([{"slug": "synthesis", "question": "x"}])
        with self.assertRaises(SystemExit):
            scout_swarm.validate_angles([{"slug": "01-a", "question": "x"}, {"slug": "01-a", "question": "y"}])

    def test_word_cap_preserves_markdown_and_respects_budget(self):
        src = "# Heading\n\n" + " ".join([f"w{i}" for i in range(30)])
        capped = scout_swarm._enforce_word_cap(src, 12)
        self.assertTrue(capped.startswith("# Heading\n\n"))
        self.assertLessEqual(len(capped.split()), 12)


if __name__ == "__main__":
    unittest.main()
