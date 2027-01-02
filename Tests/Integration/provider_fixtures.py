#!/usr/bin/env python3
"""Exercise the real CLI, transport, and pipeline using loopback-only providers."""

import json
import os
import pty
import subprocess
import sys
import tempfile
import threading
import unittest
from enum import Enum, auto
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

BINARY = Path(sys.argv.pop(1)).resolve()
FAKE_KEY = "fixture-credential-never-log"
PROVIDER_ERROR = "untrusted-provider-error-" + FAKE_KEY
JSON_TYPE = "application/json"
SSE_TYPE = "text/event-stream"
CONTEXT_BUDGET = 110_000
CLI_TIMEOUT = 20


class Scenario(Enum):
    VALID = auto()
    RETRY = auto()
    REJECT = auto()
    EOF = auto()
    MALFORMED = auto()
    INVALID_DELTA = auto()
    STREAM_ERROR = auto()
    WHOLE_RESPONSE = auto()
    ASSESSMENT_FAILURE = auto()
    REDIRECT = auto()


class Fixture:
    def __init__(self):
        self.scenario = Scenario.VALID
        self.requests = []
        self.accepted_json_calls = 0

    @staticmethod
    def json_response(value, status=HTTPStatus.OK):
        return status, JSON_TYPE, json.dumps(value).encode()

    @staticmethod
    def completion(content):
        return {"choices": [{"message": {"content": content}, "finish_reason": "stop"}]}

    def respond(self, path, headers, body):
        self.requests.append((path, dict(headers), body))
        if path == "/mcp":
            return self.mcp(body)

        if self.scenario == Scenario.REDIRECT:
            return HTTPStatus.TEMPORARY_REDIRECT, JSON_TYPE, b""
        if self.scenario == Scenario.REJECT or (
            self.scenario == Scenario.RETRY and "temperature" in body
        ):
            return self.json_response({"error": PROVIDER_ERROR}, HTTPStatus.BAD_REQUEST)
        if body.get("stream"):
            return self.answer()

        self.accepted_json_calls += 1
        if self.accepted_json_calls == 1:
            plan = {"reading": "Check fixture evidence.", "searches": [
                {"purpose": "Verify", "arguments": {"query": "fixture evidence"}}
            ]}
            return self.json_response(self.completion(json.dumps(plan)))
        if self.scenario == Scenario.ASSESSMENT_FAILURE:
            return self.json_response({"error": PROVIDER_ERROR}, HTTPStatus.INTERNAL_SERVER_ERROR)
        assessment = {"findings": [{"claim": "Fixture fact", "verdict": "supported",
                                     "reasoning": "Retrieved evidence", "sources": [1]}],
                      "limitations": "Search summaries only", "followups": []}
        return self.json_response(self.completion(json.dumps(assessment)))

    def mcp(self, body):
        method = body["method"]
        if method == "notifications/initialized":
            return HTTPStatus.ACCEPTED, JSON_TYPE, b""
        if method == "initialize":
            result = {"protocolVersion": "2025-03-26", "capabilities": {"tools": {}},
                      "serverInfo": {"name": "fixture", "version": "1"}}
        elif method == "tools/list":
            result = {"tools": [{"name": "web_search", "inputSchema": {
                "type": "object", "properties": {"query": {"type": "string"}},
                "required": ["query"]}}]}
        else:
            results = {"results": [{"url": "https://retrieved.example/fact", "title": "Fixture source",
                                    "content": "Fixture fact is supported by retrieved evidence."}]}
            result = {"content": [{"type": "text", "text": json.dumps(results)}]}
        return self.json_response({"jsonrpc": "2.0", "id": body["id"], "result": result})

    def answer(self):
        answer = "Fixture fact [1]."
        if self.scenario == Scenario.WHOLE_RESPONSE:
            return self.json_response(self.completion(answer))
        delta = {"choices": [{"delta": {"content": answer}}]}
        payload = "data: " + json.dumps(delta) + "\r\n\r\n"
        if self.scenario == Scenario.EOF:
            return HTTPStatus.OK, SSE_TYPE, payload.encode()
        if self.scenario == Scenario.MALFORMED:
            payload += "data: {broken\r\n\r\n"
        if self.scenario == Scenario.INVALID_DELTA:
            payload += 'data: {"choices":[{"delta":{"content":123}}]}\r\n\r\n'
        if self.scenario == Scenario.STREAM_ERROR:
            payload += "data: " + json.dumps({"error": PROVIDER_ERROR}) + "\r\n\r\n"
        # No blank line before DONE: the assembler must retain this finish reason.
        payload += 'data: {"choices":[{"delta":{},"finish_reason":"stop"}]}\r\ndata: [DONE]\r\n'
        return HTTPStatus.OK, SSE_TYPE, payload.encode()


class ProviderFixtures(unittest.TestCase):
    def setUp(self):
        self.fixture = Fixture()
        fixture = self.fixture

        class Handler(BaseHTTPRequestHandler):
            def log_message(self, *_):
                pass

            def do_POST(self):
                body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
                status, content_type, payload = fixture.respond(self.path, self.headers, body)
                self.send_response(status)
                self.send_header("Content-Type", content_type)
                self.send_header("Content-Length", str(len(payload)))
                if status == HTTPStatus.TEMPORARY_REDIRECT:
                    self.send_header("Location", "/redirect-target")
                self.end_headers()
                self.wfile.write(payload)

        self.server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.worker = threading.Thread(target=self.server.serve_forever)
        self.worker.start()
        self.directory = tempfile.TemporaryDirectory(prefix="vervellum-providers-")
        root = Path(self.directory.name)
        config = root / "config" / "vervellum"
        config.mkdir(parents=True)
        endpoint = f"http://127.0.0.1:{self.server.server_port}"
        self.settings_path = config / "settings.json"
        self.settings_path.write_text(json.dumps({
            "modelEndpoint": endpoint + "/v1", "modelName": "fixture",
            "searchEndpoint": endpoint + "/mcp", "pageReading": "off",
            "historyEnabled": False,
        }))
        self.environment = dict(os.environ, XDG_CONFIG_HOME=str(root / "config"),
                                XDG_DATA_HOME=str(root / "data"), XDG_CACHE_HOME=str(root / "cache"),
                                VERVELLUM_MODEL_KEY=FAKE_KEY, VERVELLUM_SEARCH_KEY=FAKE_KEY)

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()
        self.worker.join()
        self.directory.cleanup()

    def run_question(self, question="Verify fixture fact"):
        result = subprocess.run([str(BINARY), "--ask", question], env=self.environment,
                                text=True, capture_output=True, timeout=CLI_TIMEOUT)
        self.assertNotIn(FAKE_KEY, result.stdout + result.stderr)
        self.assertNotIn(PROVIDER_ERROR, result.stdout + result.stderr)
        return result

    def run_cli(self, *arguments, environment=None):
        """Runs the binary with `capture_output`, which gives it pipes for both streams."""
        return subprocess.run([str(BINARY), *arguments], env=environment or self.environment,
                              text=True, capture_output=True, timeout=CLI_TIMEOUT)

    def run_question_on_a_terminal(self, question="Verify fixture fact"):
        """As `run_question`, with stderr on a pty: the only thing isatty() believes.

        `terminal` holds what was written there, as text.
        """
        master, slave = pty.openpty()
        terminal = bytearray()

        def drain():
            # The last copy of the slave is closed below, once the child has exited;
            # what it wrote is still read first, and the read then fails with EIO.
            while True:
                try:
                    chunk = os.read(master, 4096)
                except OSError:
                    return
                if not chunk:
                    return
                terminal.extend(chunk)

        # A daemon, so a grandchild that kept the slave open cannot keep the test alive.
        reader = threading.Thread(target=drain, daemon=True)
        reader.start()
        try:
            result = subprocess.run([str(BINARY), "--ask", question], env=self.environment,
                                    text=True, stdout=subprocess.PIPE, stderr=slave,
                                    timeout=CLI_TIMEOUT)
        finally:
            os.close(slave)
            reader.join(timeout=CLI_TIMEOUT)
            os.close(master)
        result.terminal = terminal.decode("utf-8", errors="replace")
        return result

    def model_requests(self):
        return [entry for entry in self.fixture.requests if entry[0] == "/v1/chat/completions"]

    def test_blank_question_is_a_usage_error_before_any_provider_call(self):
        result = self.run_question(" \n\t ")
        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")
        self.assertEqual(result.stderr, 'usage: vervellum --ask "your question"\n')
        self.assertEqual(self.fixture.requests, [])

    def test_help_is_output_on_stdout(self):
        result = self.run_cli("--help")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "")
        self.assertIn("USAGE", result.stdout)
        self.assertIn("vervellum --quit", result.stdout)

    def test_usage_errors_are_diagnosed_on_stderr_before_any_provider_call(self):
        question = "what is a velvet ant"
        for arguments, diagnostic in [
            ([question], f'vervellum: unexpected argument "{question}". '
                         f'To ask a question, use: vervellum --ask "{question}"\n'),
            (["--not-an-option"], "vervellum: unknown option --not-an-option\n"),
            (["--quit", "now"], 'vervellum: unexpected argument "now" after --quit\n'),
        ]:
            with self.subTest(arguments=arguments):
                result = self.run_cli(*arguments)
                self.assertEqual(result.returncode, 2, result.stderr)
                self.assertEqual(result.stdout, "")
                self.assertTrue(result.stderr.startswith(diagnostic), result.stderr)
                self.assertEqual(self.fixture.requests, [])

    def test_a_missing_search_key_is_reported_with_the_settings_file(self):
        environment = dict(self.environment)
        del environment["VERVELLUM_SEARCH_KEY"]
        result = self.run_cli("--ask", "Verify fixture fact", environment=environment)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(result.stdout, "")
        self.assertIn("vervellum: not configured. The web-search key is missing. "
                      f"Edit {self.settings_path} (see vervellum --help).",
                      result.stderr.splitlines(), result.stderr)
        self.assertNotIn(FAKE_KEY, result.stderr)
        self.assertEqual(self.fixture.requests, [])

    def test_fixture_disables_page_reading(self):
        settings = json.loads(self.settings_path.read_text())
        self.assertEqual(settings["pageReading"], "off")

    def test_complete_pipeline_and_per_call_accept(self):
        result = self.run_question()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("Fixture fact [1].", result.stdout)
        self.assertIn("https://retrieved.example/fact", result.stdout)
        self.assertIn("supported", result.stdout.lower())
        # Captured stderr has no live display to update. It stays clear for logs and
        # command substitution; failures are still reported after the run.
        progress = [line for line in result.stderr.splitlines() if line.startswith("… ")]
        self.assertEqual(progress, [], "captured stderr must not contain stage progress")
        other = [line for line in result.stderr.splitlines()
                 if not line.startswith(("vervellum info:", "vervellum warning:"))]
        self.assertEqual(other, [], "unexpected output on stderr")
        requests = self.model_requests()
        self.assertEqual(len(requests), 3)
        for _, headers, body in requests:
            if body["stream"]:
                self.assertIn(SSE_TYPE, headers["Accept"])
            else:
                self.assertEqual(headers["Accept"], JSON_TYPE)
            self.assertEqual(headers["Authorization"], "Bearer " + FAKE_KEY)

    def test_a_terminal_stderr_shows_each_stage_once(self):
        result = self.run_question_on_a_terminal()
        self.assertEqual(result.returncode, 0, result.terminal)
        self.assertIn("Fixture fact [1].", result.stdout)
        self.assertNotIn(FAKE_KEY, result.terminal)
        # Reported on a stage *change*: a streamed answer would otherwise print a line
        # per token.
        stages = [line[len("… "):] for line in result.terminal.splitlines()
                  if line.startswith("… ")]
        self.assertIn("Writing the answer", stages, result.terminal)
        self.assertEqual(len(stages), len(set(stages)), result.terminal)

    def test_optional_parameter_retry_is_once_and_remembered(self):
        self.fixture.scenario = Scenario.RETRY
        result = self.run_question()
        self.assertEqual(result.returncode, 0, result.stderr)
        requests = self.model_requests()
        self.assertEqual(len(requests), 4)
        self.assertIn("temperature", requests[0][2])
        for _, _, body in requests[1:]:
            self.assertNotIn("temperature", body)
            self.assertNotIn("response_format", body)

    def test_second_rejection_is_not_retried(self):
        self.fixture.scenario = Scenario.REJECT
        self.assertEqual(self.run_question().returncode, 1)
        self.assertEqual(len(self.model_requests()), 2)

    def assert_incomplete_stream(self, scenario):
        self.fixture.scenario = scenario
        result = self.run_question()
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn("Fixture fact [1].", result.stdout)
        self.assertEqual(len(self.model_requests()), 2, "An incomplete answer must not be assessed or retried")

    def test_eof_without_finish_is_incomplete(self):
        self.assert_incomplete_stream(Scenario.EOF)

    def test_malformed_frames_cannot_disappear(self):
        self.assert_incomplete_stream(Scenario.MALFORMED)

    def test_invalid_delta_shapes_cannot_disappear(self):
        self.assert_incomplete_stream(Scenario.INVALID_DELTA)

    def test_stream_errors_do_not_duplicate_deltas(self):
        self.assert_incomplete_stream(Scenario.STREAM_ERROR)

    def test_whole_response_fallback_retains_completion(self):
        self.fixture.scenario = Scenario.WHOLE_RESPONSE
        result = self.run_question()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("Fixture fact [1].", result.stdout)

    def test_assessment_failure_keeps_answer_and_warning(self):
        self.fixture.scenario = Scenario.ASSESSMENT_FAILURE
        result = self.run_question()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("Fixture fact [1].", result.stdout)
        self.assertIn("assessment call failed", result.stdout)

    def test_redirect_is_not_followed(self):
        self.fixture.scenario = Scenario.REDIRECT
        self.assertEqual(self.run_question().returncode, 1)
        self.assertNotIn("/redirect-target", [entry[0] for entry in self.fixture.requests])

    def test_oversized_context_never_reaches_model(self):
        result = self.run_question("x" * CONTEXT_BUDGET)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(self.model_requests(), [])


if __name__ == "__main__":
    unittest.main()
