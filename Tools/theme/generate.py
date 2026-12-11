#!/usr/bin/env python3
"""Writes the Dart token files of every target from spec/tokens.json.

    python tools/theme/generate.py            write tokens_mobile.g.dart and tokens_web.g.dart
    python tools/theme/generate.py --check    write nothing; exit 1 when a file is missing or out of date (CI)

The spec is the only place design values are typed. Each target is one subclass of `TokenEmitter`: the base class
does the work (validation, overrides, formatting); a subclass only names its target and its output file. Both files
define the same names, so the rest of the app reads them through one selector (`src/tokens.dart`).

Stdlib only: runs on any Python 3.9+ without installing anything.
"""

from __future__ import annotations

import argparse
import copy
import json
import re
import shutil
import subprocess
import sys
import tempfile
from abc import ABC, abstractmethod
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SPEC_PATH = ROOT / "spec" / "tokens.json"
DART_SRC = ROOT / "ligowsky_flutter" / "packages" / "trap_design" / "lib" / "src"
BACKUP_DIR = ROOT / "spec" / "backups"

THEME_COLOURS = [
    "ink", "paper", "surface", "surfaceAlt", "border", "borderStrong", "glassFill", "glassBorder", "text",
    "textSecondary", "textMuted", "onInk", "accentSoft", "tint", "navFill", "panelBorder", "targetNumber",
    "stationNumber", "destructive",
]
THEME_STATUSES = ["success", "warning", "danger"]
STATUS_PARTS = ["foreground", "background", "border", "dot"]
BRAND_KEYS = ["black", "white", "brandBlue", "brandBlueDeep", "brandGrey", "brandLight", "shadowTint"]
METRIC_KEYS = [
    "s1", "s2", "s3", "s4", "s5", "s6", "s8", "s12", "gutter", "radiusXS", "radiusSM", "radiusMD", "radiusItem",
    "radiusLG", "radiusXL", "hairline", "stroke", "rule", "controlHeight", "actionHeight", "iconButton", "statusDot",
    "featureBullet", "minTapTarget", "navBlurSigma", "borderHairline", "borderStroke", "borderRule",
]
SHADOW_KEYS = ["control", "card", "raised", "sheet", "none"]
MOTION_TIMED = ["fast", "standard", "layout"]
MOTION_SCALARS = ["appearResponse", "appearDampingFraction", "pressedScale", "pressedOpacity"]
TYPE_SIZE_KEYS = [
    "largeTitle", "title", "title2", "title3", "headline", "body", "callout", "subheadline", "footnote", "caption",
    "caption2",
]
TRACKING_KEYS = ["display", "brand", "label", "section", "heading"]
TARGET_NAMES = ["mobile", "web"]

COLOUR = re.compile(r"^#([0-9A-Fa-f]{6})(?:@(\d(?:\.\d+)?))?$")
OPAQUE = re.compile(r"^#[0-9A-Fa-f]{6}$")


class SpecError(ValueError):
    """The spec is not valid; the message lists every problem."""


def parse_colour(value: str) -> tuple[int, float]:
    """`#RRGGBB` or `#RRGGBB@opacity` to (rgb, opacity). Raises ValueError when it is not a colour."""
    m = COLOUR.match(value)
    if not m:
        raise ValueError(f"not a colour: {value!r}")
    opacity = float(m.group(2)) if m.group(2) is not None else 1.0
    if not 0 <= opacity <= 1:
        raise ValueError(f"opacity out of 0..1 in {value!r}")
    return int(m.group(1), 16), opacity


# ---- validation -----------------------------------------------------------------------------------------------------


def _number(errors: list[str], where: str, value: object, low: float, high: float) -> None:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        errors.append(f"{where}: must be a number, got {value!r}")
    elif not low <= value <= high:
        errors.append(f"{where}: {value} is outside {low}..{high}")


def _colour(errors: list[str], where: str, value: object, opaque_only: bool = False) -> None:
    if not isinstance(value, str):
        errors.append(f"{where}: must be a colour string, got {value!r}")
        return
    if opaque_only and not OPAQUE.match(value):
        errors.append(f"{where}: must be #RRGGBB with no opacity, got {value!r}")
        return
    try:
        parse_colour(value)
    except ValueError as exc:
        errors.append(f"{where}: {exc}")


def _keys(errors: list[str], where: str, obj: object, required: list[str]) -> dict:
    if not isinstance(obj, dict):
        errors.append(f"{where}: must be an object")
        return {}
    for key in required:
        if key not in obj:
            errors.append(f"{where}: missing '{key}'")
    for key in obj:
        if key not in required and not key.startswith("_"):
            errors.append(f"{where}: unknown key '{key}'")
    return obj


def validate(spec: dict) -> list[str]:
    """Every problem in a resolved spec (no targets section), as readable lines. Empty when valid."""
    errors: list[str] = []
    if spec.get("schema") != 1:
        errors.append("schema: must be 1")

    brand = _keys(errors, "brand", spec.get("brand"), BRAND_KEYS)
    for key in BRAND_KEYS:
        if key in brand:
            _colour(errors, f"brand.{key}", brand[key], opaque_only=True)

    themes = _keys(errors, "themes", spec.get("themes"), ["light", "dark"])
    for name in ["light", "dark"]:
        theme = _keys(errors, f"themes.{name}", themes.get(name), THEME_COLOURS + THEME_STATUSES)
        for key in THEME_COLOURS:
            if key in theme:
                _colour(errors, f"themes.{name}.{key}", theme[key])
        for status in THEME_STATUSES:
            part = _keys(errors, f"themes.{name}.{status}", theme.get(status), STATUS_PARTS)
            for p in STATUS_PARTS:
                if p in part:
                    _colour(errors, f"themes.{name}.{status}.{p}", part[p])

    metrics = _keys(errors, "metrics", spec.get("metrics"), METRIC_KEYS)
    for key in METRIC_KEYS:
        if key in metrics:
            _number(errors, f"metrics.{key}", metrics[key], 0, 1000)

    shadows = _keys(errors, "shadows", spec.get("shadows"), SHADOW_KEYS)
    for key in SHADOW_KEYS:
        s = _keys(errors, f"shadows.{key}", shadows.get(key), ["opacity", "radius", "y"])
        if "opacity" in s:
            _number(errors, f"shadows.{key}.opacity", s["opacity"], 0, 1)
        if "radius" in s:
            _number(errors, f"shadows.{key}.radius", s["radius"], 0, 200)
        if "y" in s:
            _number(errors, f"shadows.{key}.y", s["y"], -200, 200)

    motion = _keys(errors, "motion", spec.get("motion"), MOTION_TIMED + MOTION_SCALARS)
    for key in MOTION_TIMED:
        m = _keys(errors, f"motion.{key}", motion.get(key), ["ms", "curve"])
        if "ms" in m:
            _number(errors, f"motion.{key}.ms", m["ms"], 0, 2000)
        curve = m.get("curve")
        if key == "standard":
            if curve != "easeInOut":
                errors.append(f"motion.{key}.curve: must be \"easeInOut\"")
        elif not (isinstance(curve, list) and len(curve) == 4):
            errors.append(f"motion.{key}.curve: must be a list of four numbers")
        else:
            for i, v in enumerate(curve):
                _number(errors, f"motion.{key}.curve[{i}]", v, -2, 2)
    for key in MOTION_SCALARS:
        if key in motion:
            _number(errors, f"motion.{key}", motion[key], 0, 10)

    type_ = _keys(errors, "type", spec.get("type"), ["sizes", "bebasScale", "readoutSize", "valueLargeExtra", "tracking"])
    sizes = _keys(errors, "type.sizes", type_.get("sizes"), TYPE_SIZE_KEYS)
    for key in TYPE_SIZE_KEYS:
        if key in sizes:
            _number(errors, f"type.sizes.{key}", sizes[key], 1, 200)
    if "bebasScale" in type_:
        _number(errors, "type.bebasScale", type_["bebasScale"], 0.5, 2)
    if "readoutSize" in type_:
        _number(errors, "type.readoutSize", type_["readoutSize"], 1, 300)
    if "valueLargeExtra" in type_:
        _number(errors, "type.valueLargeExtra", type_["valueLargeExtra"], -50, 50)
    tracking = _keys(errors, "type.tracking", type_.get("tracking"), TRACKING_KEYS)
    for key in TRACKING_KEYS:
        if key in tracking:
            _number(errors, f"type.tracking.{key}", tracking[key], -5, 5)
    return errors


# ---- targets --------------------------------------------------------------------------------------------------------


def _merge(base: object, patch: object, path: str, errors: list[str]) -> object:
    """Deep-merges an override into a copy of `base`. Only keys that exist in `base` may be overridden."""
    if isinstance(base, dict) and isinstance(patch, dict):
        out = copy.deepcopy(base)
        for key, value in patch.items():
            if key.startswith("_"):
                continue
            if key not in base:
                errors.append(f"targets: '{path}.{key}' is not a value in the shared section" if path else f"targets: '{key}' is not a value in the shared section")
                continue
            out[key] = _merge(base[key], value, f"{path}.{key}" if path else key, errors)
        return out
    if isinstance(base, dict) or isinstance(patch, dict):
        errors.append(f"targets: '{path}' must be overridden with a value of the same kind")
        return base
    return patch


def problems(spec: dict, target: str) -> list[str]:
    """Every problem of the spec for one target, as lines. Empty when valid."""
    try:
        resolve(spec, target)
    except SpecError as exc:
        return [line.strip() for line in str(exc).splitlines()[1:]]
    return []


def resolve(spec: dict, target: str) -> dict:
    """The spec as one target sees it: the shared section with that target's overrides applied. Raises SpecError."""
    shared = {k: v for k, v in spec.items() if k != "targets" and not k.startswith("_")}
    errors: list[str] = []
    resolved = shared
    overrides = (spec.get("targets") or {}).get(target, {})
    if isinstance(overrides, dict):
        resolved = _merge(shared, overrides, "", errors)
    else:
        errors.append(f"targets.{target}: must be an object")
    for name in (spec.get("targets") or {}):
        if name not in TARGET_NAMES:
            errors.append(f"targets: unknown target '{name}'")
    errors += validate(resolved)
    if errors:
        raise SpecError(f"{target}:\n  " + "\n  ".join(errors))
    return resolved


# ---- Dart text ------------------------------------------------------------------------------------------------------


def _cap(key: str) -> str:
    return key[:1].upper() + key[1:]


def _num(v: float | int) -> str:
    if isinstance(v, bool):
        raise TypeError("bool is not a number here")
    if float(v).is_integer():
        return str(int(v))
    return f"{float(v):.4f}".rstrip("0").rstrip(".")


def _colour_expr(value: str, const_word: bool = False) -> str:
    """Dart for one colour. Opaque colours are `Color(0xFF…)`, with `const` when `const_word` is set (a value
    inside a const object: the analyzer asks for it). A translucent colour is `withValues` on a const colour: the
    method call runs at run time, its receiver is const."""
    rgb, opacity = parse_colour(value)
    if opacity == 1:
        return f"{'const ' if const_word else ''}Color(0xFF{rgb:06X})"
    return f"{'const ' if const_word else ''}Color(0xFF{rgb:06X}).withValues(alpha: {_num(opacity)})"


def _is_opaque(value: str) -> bool:
    return parse_colour(value)[1] == 1


def _write_lf(path: Path, text: str) -> None:
    """Writes UTF-8 with LF line ends on every system. `Path.write_text(newline=...)` needs Python 3.10, and macOS
    ships 3.9 as /usr/bin/python3, so the file is opened directly."""
    with open(path, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(text)


def _dart_format(text: str) -> str:
    """Formats generated Dart the way `dart format` does at the project's 120-column width, so `--check` and the
    CI format step agree. Needs `dart` on PATH (the Flutter SDK, which the Dart packages need anyway)."""
    dart = shutil.which("dart")
    if dart is None:
        raise SpecError("dart is not on PATH: the generated Dart must be formatted with `dart format`")
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder) / "generated.dart"
        _write_lf(path, text)
        subprocess.run([dart, "format", "--line-length", "120", str(path)], check=True, capture_output=True)
        return path.read_text(encoding="utf-8")


class TokenEmitter(ABC):
    """One target's Dart file. Subclasses name the target and the file; the rest is shared."""

    target: str = ""
    file_name: str = ""

    def __init__(self, spec: dict) -> None:
        self.spec = spec
        self.values = resolve(spec, self.target)

    @property
    def path(self) -> Path:
        return DART_SRC / self.file_name

    def emit(self) -> str:
        v = self.values
        out = [self._header().rstrip("\n"), ""]

        def decl(spec_path: str, line: str) -> None:
            out.append(f"/// Spec `{spec_path}`.")
            out.append(line)

        out.append("// Brand colours, opaque.")
        for key in BRAND_KEYS:
            decl(f"brand.{key}", f"const Color t{_cap(key)} = {_colour_expr(v['brand'][key])};")
        out.append("")
        out.append("// Appearances: colour roles per theme, with the status sets.")
        out.append(self._theme("tokenLight", "themes.light", v["themes"]["light"]))
        out.append("")
        out.append(self._theme("tokenDark", "themes.dark", v["themes"]["dark"]))
        out.append("")
        out.append("// Spacing, radii, strokes and control sizes, in dp.")
        for key in METRIC_KEYS:
            decl(f"metrics.{key}", f"const double t{_cap(key)} = {_num(v['metrics'][key])};")
        out.append("")
        out.append("// Shadows: opacity, blur (as SwiftUI counts it) and downward offset.")
        for name in SHADOW_KEYS:
            s = v["shadows"][name]
            decl(f"shadows.{name}.opacity", f"const double tShadow{_cap(name)}Opacity = {_num(s['opacity'])};")
            decl(f"shadows.{name}.radius", f"const double tShadow{_cap(name)}Radius = {_num(s['radius'])};")
            decl(f"shadows.{name}.y", f"const double tShadow{_cap(name)}Y = {_num(s['y'])};")
        out.append("")
        out.append("// Motion.")
        for name in MOTION_TIMED:
            m = v["motion"][name]
            decl(f"motion.{name}.ms", f"const int tMotion{_cap(name)}Ms = {_num(m['ms'])};")
            if name != "standard":
                args = ", ".join(_num(x) for x in m["curve"])
                decl(f"motion.{name}.curve", f"const Cubic tMotion{_cap(name)}Curve = Cubic({args});")
        for name in MOTION_SCALARS:
            decl(f"motion.{name}", f"const double tMotion{_cap(name)} = {_num(v['motion'][name])};")
        out.append("")
        out.append("// Type scale, in dp before the system text scale (the sizes of BWTextSize).")
        for name in TYPE_SIZE_KEYS:
            decl(f"type.sizes.{name}", f"const double tType{_cap(name)} = {_num(v['type']['sizes'][name])};")
        decl("type.bebasScale", f"const double tTypeBebasScale = {_num(v['type']['bebasScale'])};")
        decl("type.readoutSize", f"const double tTypeReadoutSize = {_num(v['type']['readoutSize'])};")
        decl("type.valueLargeExtra", f"const double tTypeValueLargeExtra = {_num(v['type']['valueLargeExtra'])};")
        out.append("")
        out.append("// Letter spacing, in dp.")
        for name in TRACKING_KEYS:
            decl(f"type.tracking.{name}", f"const double tTracking{_cap(name)} = {_num(v['type']['tracking'][name])};")
        return _dart_format("\n".join(out) + "\n")

    def _header(self) -> str:
        return (
            "// GENERATED by tools/theme/generate.py from spec/tokens.json. Do not edit this file.\n"
            f"// Target: {self.target}. Change the spec, then run: python tools/theme/generate.py\n"
            "\n"
            "import 'package:flutter/widgets.dart';\n"
            "\n"
            "import 'token_values.dart';\n"
            "\n"
        )

    def _theme(self, name: str, spec_path: str, theme: dict) -> str:
        # A const object needs every value const; a value inside a const object must not repeat `const` (the analyzer
        # flags it). So: an object is const only when all its colours are opaque, and its children take `const` only
        # when their parent is not const.
        statuses = {s: [theme[s][p] for p in STATUS_PARTS] for s in THEME_STATUSES}
        everything = [theme[k] for k in THEME_COLOURS] + [c for cs in statuses.values() for c in cs]
        theme_const = all(_is_opaque(c) for c in everything)
        lines = [
            f"/// Spec `{spec_path}`: one appearance; every field is a role of the theme.",
            f"{'const' if theme_const else 'final'} ThemeTokenValues {name} = ThemeTokenValues(",
        ]
        for key in THEME_COLOURS:
            lines.append(f"  {key}: {_colour_expr(theme[key], not theme_const)},")
        for status in THEME_STATUSES:
            s = theme[status]
            status_const = all(_is_opaque(c) for c in statuses[status])
            lines.append(f"  {status}: {'const ' if status_const else ''}TokenStatus(")
            for part in STATUS_PARTS:
                lines.append(f"    {part}: {_colour_expr(s[part], not status_const)},")
            lines.append("  ),")
        lines.append(");")
        return "\n".join(lines)


class MobileDartEmitter(TokenEmitter):
    """Flutter on Android and the desktop app: the `tokens_mobile.g.dart` file."""

    target = "mobile"
    file_name = "tokens_mobile.g.dart"


class WebDartEmitter(TokenEmitter):
    """Flutter web (the web demo): the `tokens_web.g.dart` file."""

    target = "web"
    file_name = "tokens_web.g.dart"


EMITTERS: list[type[TokenEmitter]] = [MobileDartEmitter, WebDartEmitter]


# ---- files ----------------------------------------------------------------------------------------------------------


def load_spec(path: Path = SPEC_PATH) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def save_spec(spec: dict, path: Path = SPEC_PATH) -> Path | None:
    """Writes the spec after a backup of the old one. Returns the backup path (None when there was no old file)."""
    backup = None
    if path.exists():
        BACKUP_DIR.mkdir(parents=True, exist_ok=True)
        backup = BACKUP_DIR / f"tokens-{datetime.now():%Y%m%d-%H%M%S}.json"
        shutil.copyfile(path, backup)
    tmp = path.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(spec, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    tmp.replace(path)
    return backup


def generate(spec: dict, targets: list[str] | None = None, check: bool = False) -> list[str]:
    """Writes (or, with check, compares) the files. Returns one status line per file; a line starting with
    'OUT OF DATE' or 'MISSING' means the check failed."""
    lines = []
    for cls in EMITTERS:
        if targets and cls.target not in targets:
            continue
        emitter = cls(spec)
        text = emitter.emit()
        if check:
            if not emitter.path.exists():
                lines.append(f"MISSING {emitter.path.name}")
            elif emitter.path.read_text(encoding="utf-8") != text:
                lines.append(f"OUT OF DATE {emitter.path.name}")
            else:
                lines.append(f"ok {emitter.path.name}")
        else:
            emitter.path.parent.mkdir(parents=True, exist_ok=True)
            _write_lf(emitter.path, text)
            lines.append(f"wrote {emitter.path.name}")
    return lines


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--check", action="store_true", help="compare only; exit 1 when a file is out of date")
    parser.add_argument("--target", choices=TARGET_NAMES, action="append", help="one target (default: all)")
    args = parser.parse_args(argv)
    try:
        spec = load_spec()
        for target in TARGET_NAMES:
            resolve(spec, target)
    except (SpecError, json.JSONDecodeError, OSError) as exc:
        print(f"spec/tokens.json is not valid:\n  {exc}", file=sys.stderr)
        return 1
    lines = generate(spec, args.target, check=args.check)
    print("\n".join(lines))
    return 1 if any(line.startswith(("OUT OF DATE", "MISSING")) for line in lines) else 0


if __name__ == "__main__":
    sys.exit(main())
