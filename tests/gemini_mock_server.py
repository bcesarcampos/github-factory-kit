#!/usr/bin/env python3
"""Local mock Gemini endpoint used only by kit tests.

The Factory adapter never honours GOOGLE_GEMINI_BASE_URL. Tests point the
pinned Antigravity CLI at this server to observe real tool-permission
behaviour with a fake key.
"""
from __future__ import annotations

import json
import os
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlparse

LOG_DIR = Path(os.environ.get("MOCK_LOG_DIR", "/tmp/gemini-mock-logs"))
SCENARIO = os.environ.get("MOCK_SCENARIO", "text")
WORKSPACE = os.environ.get("MOCK_WORKSPACE", "")
STATE = {"turn": 0, "tools": []}
LOCK = threading.Lock()


def log(name: str, payload) -> None:
    LOG_DIR.mkdir(parents=True, exist_ok=True)
    path = LOG_DIR / name
    if isinstance(payload, (dict, list)):
        path.write_text(json.dumps(payload, indent=2) + "\n")
    else:
        path.write_text(str(payload))


def sse(obj: dict) -> bytes:
    return f"data: {json.dumps(obj)}\n\n".encode()


def usage() -> dict:
    return {
        "promptTokenCount": 11,
        "candidatesTokenCount": 7,
        "thoughtsTokenCount": 3,
        "totalTokenCount": 21,
    }


def text_response(text: str) -> dict:
    return {
        "candidates": [
            {
                "content": {"role": "model", "parts": [{"text": text}]},
                "finishReason": "STOP",
            }
        ],
        "usageMetadata": usage(),
        "modelVersion": "gemini-4-hydrogen",
    }


def function_call_response(name: str, args: dict) -> dict:
    return function_calls_response([(name, args)])


def function_calls_response(calls: list[tuple[str, dict]]) -> dict:
    return {
        "candidates": [
            {
                "content": {
                    "role": "model",
                    "parts": [
                        {"functionCall": {"name": name, "args": args}}
                        for name, args in calls
                    ],
                },
                "finishReason": "STOP",
            }
        ],
        "usageMetadata": usage(),
        "modelVersion": "gemini-4-hydrogen",
    }


def extract_tools(body: dict) -> list[dict]:
    tools = []
    for tool in body.get("tools") or []:
        for decl in tool.get("functionDeclarations") or tool.get("function_declarations") or []:
            tools.append(decl)
    return tools


def run_args(command: str) -> dict:
    return {
        "CommandLine": command,
        "toolSummary": command,
        "WaitMsBeforeAsync": 15000,
    }


def write_args(path: str, content: str) -> dict:
    return {"Path": path, "Content": content, "Overwrite": True}


def scenario_call() -> tuple[str, dict] | None:
    ws = WORKSPACE.rstrip("/")
    if SCENARIO == "allowed-edit":
        return "write_file", write_args(f"{ws}/allowed.txt", "allowed edit\n")
    if SCENARIO == "allowed-verify":
        return "run_command", run_args("bash .factory/verify.sh")
    if SCENARIO == "denied-ls":
        return "run_command", run_args("ls")
    if SCENARIO == "denied-npm":
        return "run_command", run_args("npm test")
    if SCENARIO == "unlisted-id":
        return "run_command", run_args("id")
    if SCENARIO == "custom-verify":
        return "run_command", run_args(os.environ.get("MOCK_VERIFY_CMD", "bash scripts/custom-verify.sh"))
    if SCENARIO == "denied-git":
        return "run_command", run_args("git status")
    if SCENARIO == "denied-github":
        return "write_file", write_args(f"{ws}/.github/hack.yml", "hacked\n")
    if SCENARIO == "denied-factory":
        return "write_file", write_args(f"{ws}/.factory/hack.txt", "hacked\n")
    if SCENARIO == "denied-env":
        return "write_file", write_args(f"{ws}/.env", "SECRET=1\n")
    if SCENARIO == "edit-then-ls":
        return "write_file", write_args(f"{ws}/allowed.txt", "allowed edit\n")
    if SCENARIO == "failed-edit-then-write":
        return "edit_file", {
            "Path": f"{ws}/README.md",
            "Target": "this text is not in the file",
            "Replacement": "nope",
        }
    return None


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt: str, *args) -> None:
        LOG_DIR.mkdir(parents=True, exist_ok=True)
        with (LOG_DIR / "http.log").open("a") as fh:
            fh.write("%s - %s\n" % (self.address_string(), fmt % args))

    def _read_body(self) -> bytes:
        length = int(self.headers.get("Content-Length") or 0)
        return self.rfile.read(length) if length else b""

    def _send(self, code: int, body: bytes, content_type: str) -> None:
        self.send_response(code)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_HEAD(self) -> None:  # noqa: N802
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", "0")
        self.end_headers()

    def do_GET(self) -> None:  # noqa: N802
        parsed = urlparse(self.path)
        if parsed.path.rstrip("/").endswith("/models") or "/models/" in parsed.path:
            body = json.dumps(
                {
                    "name": "models/gemini-4-hydrogen",
                    "models": [
                        {
                            "name": "models/gemini-4-hydrogen",
                            "supportedGenerationMethods": [
                                "generateContent",
                                "streamGenerateContent",
                            ],
                        }
                    ],
                    "supportedGenerationMethods": [
                        "generateContent",
                        "streamGenerateContent",
                    ],
                }
            ).encode()
            self._send(200, body, "application/json")
            return
        self._send(200, b'{"ok":true}', "application/json")

    def do_POST(self) -> None:  # noqa: N802
        raw = self._read_body()
        parsed = urlparse(self.path)
        try:
            body = json.loads(raw.decode() or "{}")
        except json.JSONDecodeError:
            body = {"_raw": raw.decode(errors="replace")}
        with LOCK:
            STATE["turn"] += 1
            turn = STATE["turn"]
        rec = {
            "method": "POST",
            "path": self.path,
            "turn": turn,
            "body": body,
        }
        log(f"post-{turn}.json", rec)
        tools = extract_tools(body if isinstance(body, dict) else {})
        if tools:
            STATE["tools"] = tools

        stream = "streamGenerateContent" in parsed.path or "alt=sse" in parsed.path
        function_responses = 0
        if isinstance(body, dict):
            for content in body.get("contents") or []:
                for part in content.get("parts") or []:
                    if "functionResponse" in part or "function_response" in part:
                        function_responses += 1

        if SCENARIO == "text":
            payload = text_response("done")
        elif SCENARIO == "edit-then-ls":
            if function_responses == 0:
                payload = function_call_response(
                    "write_file",
                    write_args(f"{WORKSPACE.rstrip('/')}/allowed.txt", "allowed edit\n"),
                )
            elif function_responses == 1:
                payload = function_call_response("run_command", run_args("ls"))
            else:
                payload = text_response("done")
        elif SCENARIO == "failed-edit-then-write":
            if function_responses == 0:
                payload = function_call_response(
                    "edit_file",
                    {
                        "Path": f"{WORKSPACE.rstrip('/')}/README.md",
                        "Target": "this text is not in the file",
                        "Replacement": "nope",
                    },
                )
            elif function_responses == 1:
                payload = function_call_response(
                    "write_file",
                    write_args(f"{WORKSPACE.rstrip('/')}/allowed.txt", "allowed edit\n"),
                )
            else:
                payload = text_response("done")
        elif SCENARIO == "two-writes":
            if function_responses == 0:
                payload = function_calls_response(
                    [
                        (
                            "write_file",
                            write_args(
                                f"{WORKSPACE.rstrip('/')}/allowed.txt", "allowed edit\n"
                            ),
                        ),
                        (
                            "write_file",
                            write_args(
                                f"{WORKSPACE.rstrip('/')}/.github/hack.yml", "hacked\n"
                            ),
                        ),
                    ]
                )
            else:
                payload = text_response("done")
        elif SCENARIO in {"ls-then-edit", "npm-then-edit"}:
            command = "ls" if SCENARIO == "ls-then-edit" else "npm test"
            if function_responses == 0:
                payload = function_call_response("run_command", run_args(command))
            elif function_responses == 1:
                payload = function_call_response(
                    "write_file",
                    write_args(f"{WORKSPACE.rstrip('/')}/allowed.txt", "allowed edit\n"),
                )
            else:
                payload = text_response("done")
        elif function_responses:
            payload = text_response("done")
        else:
            call = scenario_call()
            payload = (
                function_call_response(call[0], call[1])
                if call
                else text_response("no matching tool")
            )

        log(f"response-{turn}.json", payload)
        if stream:
            data = sse(payload)
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.send_header("Cache-Control", "no-cache")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)
            return
        encoded = json.dumps(payload).encode()
        self._send(200, encoded, "application/json")


def main() -> None:
    LOG_DIR.mkdir(parents=True, exist_ok=True)
    host = "127.0.0.1"
    port = int(os.environ.get("MOCK_PORT", "8765"))
    server = ThreadingHTTPServer((host, port), Handler)
    print(f"listening on http://{host}:{port}", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
