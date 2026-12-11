#!/usr/bin/env python3
"""Local control page for the Flutter Mobile and Flutter Web themes.

    python tools/theme/control.py            serve http://127.0.0.1:8790/ and open nothing; press Ctrl+C to stop
    python tools/theme/control.py --port 8791

One page: pick the target (Mobile or Web), change its values, Preview the change, then Apply. Apply writes the
target's overrides into spec/tokens.json (after a backup) and regenerates that target's Dart file only.

Local only: binds to 127.0.0.1, refuses any Host or Origin that is not localhost, accepts only JSON POSTs, and sends
nothing over the network. Stdlib only.
"""

from __future__ import annotations

import argparse
import json
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit

sys.path.insert(0, str(Path(__file__).resolve().parent))

import generate  # noqa: E402  (same folder)

HTML_PATH = Path(__file__).resolve().parent / "control.html"
MAX_BODY = 256 * 1024
SKIP_PATHS = {"schema", "_about"}


# ---- pure functions (tested without a server) -----------------------------------------------------------------------


def flatten(obj: object, prefix: str = "") -> dict[str, object]:
    """Leaves of a nested dict as dotted paths. Lists are leaves (a curve is one value)."""
    out: dict[str, object] = {}
    if isinstance(obj, dict):
        for key, value in obj.items():
            if key.startswith("_") or (not prefix and key in SKIP_PATHS):
                continue
            out.update(flatten(value, f"{prefix}.{key}" if prefix else key))
    else:
        out[prefix] = obj
    return out


def nest(flat: dict[str, object]) -> dict:
    """Dotted paths back to a nested dict."""
    out: dict = {}
    for path, value in flat.items():
        if not isinstance(path, str) or not path or any(part == "" for part in path.split(".")):
            raise ValueError(f"bad path {path!r}")
        node = out
        parts = path.split(".")
        for part in parts[:-1]:
            node = node.setdefault(part, {})
            if not isinstance(node, dict):
                raise ValueError(f"path {path!r} runs into a value")
        node[parts[-1]] = value
    return out


def state(spec: dict) -> dict:
    """What the page needs: the shared values, each target's overrides, and each target's effective values."""
    effective = {}
    for target in generate.TARGET_NAMES:
        effective[target] = flatten(generate.resolve(spec, target))
    return {
        "targets": generate.TARGET_NAMES,
        "overrides": {t: flatten((spec.get("targets") or {}).get(t, {})) for t in generate.TARGET_NAMES},
        "effective": effective,
        "shared": flatten({k: v for k, v in spec.items() if k != "targets"}),
    }


def plan_change(spec: dict, target: str, overrides: dict[str, object]) -> tuple[dict, list[dict]]:
    """The spec with this target's overrides replaced, and the list of values that change for it.

    Raises generate.SpecError when the new spec is not valid for the target or the other target."""
    if target not in generate.TARGET_NAMES:
        raise generate.SpecError(f"unknown target {target!r}")
    new_spec = json.loads(json.dumps(spec))
    targets = new_spec.setdefault("targets", {})
    targets[target] = nest(overrides)
    before = flatten(generate.resolve(spec, target))
    after = flatten(generate.resolve(new_spec, target))  # raises when invalid
    other = [t for t in generate.TARGET_NAMES if t != target]
    for name in other:
        generate.resolve(new_spec, name)
    changes = [
        {"path": path, "before": before.get(path), "after": after.get(path)}
        for path in sorted(set(before) | set(after))
        if before.get(path) != after.get(path)
    ]
    return new_spec, changes


NEXT_STEP = {
    "mobile": "Mobile: hot reload in a debug run, or rebuild the app. The Dart file is "
    "packages/trap_design/lib/src/tokens_mobile.g.dart.",
    "web": "Web: run flutter build web -t lib/demo_main.dart (in ligowsky_flutter/app), then serve it again. The Dart "
    "file is packages/trap_design/lib/src/tokens_web.g.dart.",
}


def apply_change(spec_path: Path, target: str, overrides: dict[str, object]) -> dict:
    """Validates, saves the spec after a backup, and regenerates this target's file only."""
    spec = generate.load_spec(spec_path)
    new_spec, changes = plan_change(spec, target, overrides)
    backup = generate.save_spec(new_spec, spec_path)
    written = generate.generate(new_spec, [target])
    return {
        "changes": changes,
        "written": written,
        "backup": backup.name if backup else None,
        "next": NEXT_STEP[target],
    }


def preview_change(spec_path: Path, target: str, overrides: dict[str, object]) -> dict:
    spec = generate.load_spec(spec_path)
    _, changes = plan_change(spec, target, overrides)
    return {"changes": changes}


# ---- HTTP -----------------------------------------------------------------------------------------------------------


def make_handler(spec_path: Path, port: int) -> type[BaseHTTPRequestHandler]:
    allowed_hosts = {f"127.0.0.1:{port}", f"localhost:{port}"}
    allowed_origins = {f"http://127.0.0.1:{port}", f"http://localhost:{port}"}

    class Handler(BaseHTTPRequestHandler):
        server_version = "LigowskyThemeControl"

        def log_message(self, format: str, *args: object) -> None:  # keep the console quiet
            return

        def _send(self, status: int, body: bytes, content_type: str) -> None:
            self.send_response(status)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.end_headers()
            self.wfile.write(body)

        def _json(self, status: int, data: object) -> None:
            self._send(status, json.dumps(data, ensure_ascii=False).encode("utf-8"), "application/json; charset=utf-8")

        def _local(self) -> bool:
            if self.headers.get("Host") not in allowed_hosts:
                self._json(403, {"error": "only http://localhost is served"})
                return False
            origin = self.headers.get("Origin")
            if origin is not None and origin not in allowed_origins:
                self._json(403, {"error": "request from another site refused"})
                return False
            return True

        def do_GET(self) -> None:  # noqa: N802 (http.server name)
            if not self._local():
                return
            path = urlsplit(self.path).path
            if path == "/":
                self._send(200, HTML_PATH.read_bytes(), "text/html; charset=utf-8")
            elif path == "/api/state":
                try:
                    self._json(200, state(generate.load_spec(spec_path)))
                except (generate.SpecError, json.JSONDecodeError, OSError) as exc:
                    self._json(500, {"error": str(exc)})
            else:
                self._json(404, {"error": "not found"})

        def do_POST(self) -> None:  # noqa: N802
            if not self._local():
                return
            path = urlsplit(self.path).path
            if path not in ("/api/preview", "/api/apply"):
                self._json(404, {"error": "not found"})
                return
            if self.headers.get("Content-Type", "").split(";")[0].strip() != "application/json":
                self._json(415, {"error": "send JSON"})
                return
            length = int(self.headers.get("Content-Length") or 0)
            if length <= 0 or length > MAX_BODY:
                self._json(413, {"error": "request body missing or too large"})
                return
            try:
                body = json.loads(self.rfile.read(length).decode("utf-8"))
                target = body["target"]
                overrides = body["overrides"]
                if not isinstance(overrides, dict):
                    raise ValueError("overrides must be an object")
                if path == "/api/preview":
                    result = preview_change(spec_path, target, overrides)
                else:
                    result = apply_change(spec_path, target, overrides)
            except generate.SpecError as exc:
                self._json(422, {"error": "the values are not valid", "details": [line.strip() for line in str(exc).splitlines()[1:]]})
                return
            except (KeyError, ValueError, TypeError, json.JSONDecodeError) as exc:
                self._json(400, {"error": f"bad request: {exc}"})
                return
            except OSError as exc:
                self._json(500, {"error": f"could not write: {exc}"})
                return
            self._json(200, result)

    return Handler


def make_server(spec_path: Path, port: int = 8790, host: str = "127.0.0.1") -> ThreadingHTTPServer:
    """Binds to 127.0.0.1. Port 0 picks a free port; the handler then accepts that port's localhost names."""
    if host != "127.0.0.1":
        raise ValueError("the control page binds to 127.0.0.1 only")
    server = ThreadingHTTPServer((host, port), BaseHTTPRequestHandler)
    server.RequestHandlerClass = make_handler(spec_path, server.server_address[1])
    return server


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--port", type=int, default=8790)
    args = parser.parse_args(argv)
    server = make_server(generate.SPEC_PATH, args.port)
    print(f"Theme control page: http://127.0.0.1:{args.port}/   (Ctrl+C to stop)")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
