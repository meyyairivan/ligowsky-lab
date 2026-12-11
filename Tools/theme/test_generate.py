"""Tests for the token generator: validation, per-target overrides, and the generated files being up to date.

    python -m unittest discover -s tools/theme -p "test_*.py"
"""

from __future__ import annotations

import copy
import unittest

import generate


def valid_spec() -> dict:
    return generate.load_spec()


class ValidationTests(unittest.TestCase):
    def test_the_committed_spec_is_valid_for_both_targets(self) -> None:
        spec = valid_spec()
        for target in generate.TARGET_NAMES:
            self.assertEqual(generate.problems(spec, target), [])

    def test_a_bad_colour_is_named_with_its_path(self) -> None:
        spec = valid_spec()
        spec["themes"]["light"]["ink"] = "black"
        with self.assertRaises(generate.SpecError) as ctx:
            generate.resolve(spec, "mobile")
        self.assertIn("themes.light.ink", str(ctx.exception))

    def test_brand_colours_take_no_opacity(self) -> None:
        spec = valid_spec()
        spec["brand"]["brandBlue"] = "#2596BE@0.5"
        errors = generate.problems(spec, "web")
        self.assertTrue(any("brand.brandBlue" in e for e in errors))

    def test_a_missing_role_is_reported(self) -> None:
        spec = valid_spec()
        del spec["themes"]["dark"]["tint"]
        errors = generate.problems(spec, "mobile")
        self.assertTrue(any("themes.dark" in e and "tint" in e for e in errors))

    def test_out_of_range_values_are_refused(self) -> None:
        spec = valid_spec()
        spec["metrics"]["s4"] = 5000
        spec["shadows"]["card"]["opacity"] = 1.5
        errors = generate.problems(spec, "mobile")
        self.assertTrue(any("metrics.s4" in e for e in errors))
        self.assertTrue(any("shadows.card.opacity" in e for e in errors))

    def test_an_unknown_key_is_refused(self) -> None:
        spec = valid_spec()
        spec["metrics"]["s99"] = 3
        errors = generate.problems(spec, "mobile")
        self.assertTrue(any("unknown key 's99'" in e for e in errors))

    def test_motion_standard_must_stay_easeInOut(self) -> None:
        spec = valid_spec()
        spec["motion"]["standard"]["curve"] = [0.1, 0.2, 0.3, 0.4]
        errors = generate.problems(spec, "mobile")
        self.assertTrue(any("motion.standard.curve" in e for e in errors))

    def test_colour_parse(self) -> None:
        self.assertEqual(generate.parse_colour("#2596BE"), (0x2596BE, 1.0))
        self.assertEqual(generate.parse_colour("#2596BE@0.14"), (0x2596BE, 0.14))
        with self.assertRaises(ValueError):
            generate.parse_colour("#2596B")


class OverrideTests(unittest.TestCase):
    def test_an_override_changes_only_its_target(self) -> None:
        spec = valid_spec()
        spec["targets"]["web"] = {"themes": {"light": {"tint": "#000000"}}}
        web = generate.resolve(spec, "web")
        mobile = generate.resolve(spec, "mobile")
        self.assertEqual(web["themes"]["light"]["tint"], "#000000")
        self.assertEqual(mobile["themes"]["light"]["tint"], "#1A6F8E")

    def test_an_override_of_a_missing_key_is_refused(self) -> None:
        spec = valid_spec()
        spec["targets"]["mobile"] = {"metrics": {"s77": 3}}
        with self.assertRaises(generate.SpecError) as ctx:
            generate.resolve(spec, "mobile")
        self.assertIn("'metrics.s77'", str(ctx.exception))

    def test_an_unknown_target_is_refused(self) -> None:
        spec = valid_spec()
        spec["targets"]["desktop"] = {}
        with self.assertRaises(generate.SpecError):
            generate.resolve(spec, "mobile")

    def test_an_override_of_the_wrong_kind_is_refused(self) -> None:
        spec = valid_spec()
        spec["targets"]["web"] = {"metrics": "big"}
        with self.assertRaises(generate.SpecError):
            generate.resolve(spec, "web")


class EmitterTests(unittest.TestCase):
    def test_both_targets_define_the_same_names(self) -> None:
        import re

        pattern = re.compile(r"^(?:const|final) (?:[\w<>]+ )?(\w+) = ", re.M)
        spec = valid_spec()
        names = [
            {m.group(1) for m in pattern.finditer(cls(spec).emit())} for cls in generate.EMITTERS
        ]
        self.assertEqual(names[0], names[1])
        self.assertIn("tBrandBlue", names[0])
        self.assertIn("tokenLight", names[0])

    def test_translucent_colour_is_built_with_withValues(self) -> None:
        self.assertEqual(generate._colour_expr("#2596BE@0.14"), "Color(0xFF2596BE).withValues(alpha: 0.14)")
        self.assertEqual(generate._colour_expr("#2596BE"), "Color(0xFF2596BE)")
        self.assertEqual(generate._colour_expr("#2596BE", True), "const Color(0xFF2596BE)")

    def test_a_changed_value_changes_the_output(self) -> None:
        spec = valid_spec()
        before = generate.MobileDartEmitter(spec).emit()
        changed = copy.deepcopy(spec)
        changed["brand"]["brandBlue"] = "#2596BF"
        after = generate.MobileDartEmitter(changed).emit()
        self.assertNotEqual(before, after)
        self.assertIn("const Color tBrandBlue = Color(0xFF2596BF);", after)

    def test_the_committed_files_are_up_to_date(self) -> None:
        spec = valid_spec()
        for cls in generate.EMITTERS:
            emitter = cls(spec)
            self.assertTrue(emitter.path.exists(), emitter.path)
            self.assertEqual(emitter.path.read_text(encoding="utf-8"), emitter.emit(), emitter.path.name)


if __name__ == "__main__":
    unittest.main()
