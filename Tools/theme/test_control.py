"""Tests for the control page: the value plumbing, the write rules, and the local-only HTTP rules.

    python -m unittest discover -s tools/theme -p "test_*.py"

Every test works on a temporary copy of the spec and a temporary Dart folder; the real files are never touched.
"""

from __future__ import annotations

import http.client
import json
import tempfile
import threading
import unittest
from pathlib import Path

import control
import generate


class Sandbox(unittest.TestCase):
    """A copy of the spec and an empty Dart folder, with the generator pointed at them."""

    def setUp(self) -> None:
        self._dir = tempfile.TemporaryDirectory()
        self.root = Path(self._dir.name)
        self.spec_path = self.root / "tokens.json"
        # a copy of the real spec with no overrides, so the tests do not depend on what the owner has set
        clean = generate.load_spec()
        clean["targets"] = {"mobile": {}, "web": {}}
        generate.save_spec(clean, self.spec_path)
        self.dart = self.root / "src"
        self.dart.mkdir()
        self._saved = (generate.DART_SRC, generate.BACKUP_DIR)
        generate.DART_SRC = self.dart
        generate.BACKUP_DIR = self.root / "backups"

    def tearDown(self) -> None:
        generate.DART_SRC, generate.BACKUP_DIR = self._saved
        self._dir.cleanup()


class PlumbingTests(unittest.TestCase):
    def test_flatten_and_nest_round_trip(self) -> None:
        spec = generate.load_spec()
        flat = control.flatten({k: v for k, v in spec.items() if k != "targets"})
        self.assertIn("themes.light.ink", flat)
        self.assertIn("motion.fast.curve", flat)
        self.assertEqual(control.flatten(control.nest(flat)), flat)

    def test_nest_refuses_a_path_through_a_value(self) -> None:
        with self.assertRaises(ValueError):
            control.nest({"themes.light.ink": "#000000", "themes.light.ink.x": "#FFFFFF"})

    def test_nest_refuses_an_empty_segment(self) -> None:
        with self.assertRaises(ValueError):
            control.nest({"themes..ink": "#000000"})


class PlanTests(Sandbox):
    def test_a_mobile_change_leaves_web_alone(self) -> None:
        spec = generate.load_spec(self.spec_path)
        new_spec, changes = control.plan_change(spec, "mobile", {"themes.light.tint": "#000000"})
        self.assertEqual(new_spec["targets"]["mobile"], {"themes": {"light": {"tint": "#000000"}}})
        self.assertEqual(new_spec["targets"]["web"], {})
        self.assertEqual([c["path"] for c in changes], ["themes.light.tint"])
        self.assertEqual(changes[0]["after"], "#000000")

    def test_an_unchanged_value_is_no_change(self) -> None:
        spec = generate.load_spec(self.spec_path)
        _, changes = control.plan_change(spec, "web", {"themes.light.tint": "#1A6F8E"})
        self.assertEqual(changes, [])

    def test_an_invalid_colour_is_refused_with_its_path(self) -> None:
        spec = generate.load_spec(self.spec_path)
        with self.assertRaises(generate.SpecError) as ctx:
            control.plan_change(spec, "web", {"themes.dark.ink": "white"})
        self.assertIn("themes.dark.ink", str(ctx.exception))

    def test_an_unknown_path_is_refused(self) -> None:
        spec = generate.load_spec(self.spec_path)
        with self.assertRaises(generate.SpecError):
            control.plan_change(spec, "mobile", {"metrics.s99": 3})

    def test_an_unknown_target_is_refused(self) -> None:
        spec = generate.load_spec(self.spec_path)
        with self.assertRaises(generate.SpecError):
            control.plan_change(spec, "desktop", {})


class ApplyTests(Sandbox):
    def test_apply_writes_only_the_selected_target(self) -> None:
        result = control.apply_change(self.spec_path, "web", {"brand.brandBlue": "#2596BF"})
        self.assertEqual(result["written"], ["wrote tokens_web.g.dart"])
        self.assertTrue((self.dart / "tokens_web.g.dart").exists())
        self.assertFalse((self.dart / "tokens_mobile.g.dart").exists())
        web = (self.dart / "tokens_web.g.dart").read_text(encoding="utf-8")
        self.assertIn("const Color tBrandBlue = Color(0xFF2596BF);", web)
        self.assertIn("web", result["next"].lower())

    def test_apply_saves_the_spec_and_keeps_a_backup(self) -> None:
        result = control.apply_change(self.spec_path, "mobile", {"metrics.s4": 18})
        saved = json.loads(self.spec_path.read_text(encoding="utf-8"))
        self.assertEqual(saved["targets"]["mobile"], {"metrics": {"s4": 18}})
        self.assertIsNotNone(result["backup"])
        self.assertTrue((generate.BACKUP_DIR / result["backup"]).exists())
        backup = json.loads((generate.BACKUP_DIR / result["backup"]).read_text(encoding="utf-8"))
        self.assertEqual(backup["targets"]["mobile"], {})

    def test_an_invalid_change_writes_nothing(self) -> None:
        before = self.spec_path.read_text(encoding="utf-8")
        with self.assertRaises(generate.SpecError):
            control.apply_change(self.spec_path, "mobile", {"themes.light.ink": "nope"})
        self.assertEqual(self.spec_path.read_text(encoding="utf-8"), before)
        self.assertFalse((self.dart / "tokens_mobile.g.dart").exists())

    def test_preview_writes_nothing(self) -> None:
        before = self.spec_path.read_text(encoding="utf-8")
        result = control.preview_change(self.spec_path, "mobile", {"metrics.s4": 18})
        self.assertEqual(len(result["changes"]), 1)
        self.assertEqual(self.spec_path.read_text(encoding="utf-8"), before)


class HttpTests(Sandbox):
    def setUp(self) -> None:
        super().setUp()
        self.server = control.make_server(self.spec_path, port=0)
        self.port = self.server.server_address[1]
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()

    def tearDown(self) -> None:
        self.server.shutdown()
        self.server.server_close()
        super().tearDown()

    def request(self, method: str, path: str, body: bytes | None = None, headers: dict | None = None):
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=10)
        base = {"Host": f"127.0.0.1:{self.port}"}
        base.update(headers or {})
        if body is not None:
            base.setdefault("Content-Type", "application/json")
            base["Content-Length"] = str(len(body))
        conn.request(method, path, body=body, headers=base)
        res = conn.getresponse()
        data = res.read()
        conn.close()
        return res.status, data

    def test_the_page_is_served_to_localhost(self) -> None:
        status, data = self.request("GET", "/")
        self.assertEqual(status, 200)
        self.assertIn(b"Theme control", data)

    def test_localhost_by_name_is_served_too(self) -> None:
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=10)
        conn.request("GET", "/api/state", headers={"Host": f"localhost:{self.port}"})
        self.assertEqual(conn.getresponse().status, 200)
        conn.close()

    def test_another_host_is_refused(self) -> None:
        status, _ = self.request("GET", "/", headers={"Host": "example.com"})
        self.assertEqual(status, 403)

    def test_a_request_from_another_site_is_refused(self) -> None:
        body = json.dumps({"target": "mobile", "overrides": {}}).encode()
        status, _ = self.request("POST", "/api/apply", body, {"Origin": "https://example.com"})
        self.assertEqual(status, 403)

    def test_state_lists_both_targets(self) -> None:
        status, data = self.request("GET", "/api/state")
        self.assertEqual(status, 200)
        state = json.loads(data)
        self.assertEqual(state["targets"], ["mobile", "web"])
        self.assertIn("themes.dark.ink", state["shared"])

    def test_post_needs_json(self) -> None:
        status, _ = self.request("POST", "/api/apply", b"{}", {"Content-Type": "text/plain"})
        self.assertEqual(status, 415)

    def test_post_with_a_bad_colour_is_422_and_writes_nothing(self) -> None:
        before = self.spec_path.read_text(encoding="utf-8")
        body = json.dumps({"target": "mobile", "overrides": {"themes.light.ink": "nope"}}).encode()
        status, data = self.request("POST", "/api/apply", body)
        self.assertEqual(status, 422)
        self.assertIn("themes.light.ink", json.loads(data)["details"][0])
        self.assertEqual(self.spec_path.read_text(encoding="utf-8"), before)

    def test_preview_over_http(self) -> None:
        body = json.dumps({"target": "web", "overrides": {"metrics.s4": 18}}).encode()
        status, data = self.request("POST", "/api/preview", body)
        self.assertEqual(status, 200)
        self.assertEqual(json.loads(data)["changes"][0]["path"], "metrics.s4")

    def test_a_missing_field_is_400(self) -> None:
        status, _ = self.request("POST", "/api/preview", b'{"target": "mobile"}')
        self.assertEqual(status, 400)

    def test_an_unknown_post_path_is_404(self) -> None:
        status, _ = self.request("POST", "/api/nothing", b"{}")
        self.assertEqual(status, 404)

    def test_the_server_refuses_a_non_local_bind(self) -> None:
        with self.assertRaises(ValueError):
            control.make_server(self.spec_path, port=0, host="0.0.0.0")


if __name__ == "__main__":
    unittest.main()
