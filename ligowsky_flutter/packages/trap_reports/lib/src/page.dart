// A printed page as a list of drawing steps, in points from the top left. The layouts of this package (scorecard,
// finals scorecard, analysis) write these steps once; `pdf_render.dart` turns them into a vector PDF and
// `canvas_render.dart` draws the same steps on a canvas (the PNG, and the scorecard shown on the Rounds screen). So
// the PDF and the image cannot differ in fields, values or order.
//
// Swift lays the same pages out as SwiftUI views and lets `ImageRenderer` draw them. Text here is measured with
// the font files' own widths, with kerning off, so both outputs place every word alike.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:trap_design/trap_design.dart' show BW, BWFace;

import 'png.dart';
import 'ttf.dart';

/// An opaque colour on paper.
final class PaperColor {
  /// A colour from 0xRRGGBB.
  const PaperColor(this.rgb);

  /// A design token as a paper colour (its opacity is dropped).
  PaperColor.of(Color color) : rgb = color.toARGB32() & 0xFFFFFF;

  /// 0xRRGGBB.
  final int rgb;

  /// Red, 0...255.
  int get r => (rgb >> 16) & 0xFF;

  /// Green, 0...255.
  int get g => (rgb >> 8) & 0xFF;

  /// Blue, 0...255.
  int get b => rgb & 0xFF;

  /// This colour at [opacity] over [background]: paper has no transparency, so it is mixed here.
  PaperColor over(PaperColor background, double opacity) {
    int mix(int a, int b) => (a * opacity + b * (1 - opacity)).round().clamp(0, 255);
    return PaperColor((mix(r, background.r) << 16) | (mix(g, background.g) << 8) | mix(b, background.b));
  }

  @override
  bool operator ==(Object other) => other is PaperColor && other.rgb == rgb;

  @override
  int get hashCode => rgb.hashCode;

  @override
  String toString() => '#${rgb.toRadixString(16).padLeft(6, '0')}';
}

/// The colours of a printed page: white paper whatever the phone's appearance, the brand's deep blue for bands.
abstract final class Paper {
  /// The sheet.
  static const white = PaperColor(0xFFFFFF);

  /// Text.
  static const ink = PaperColor(0x000000);

  /// Alternate rows and the details band (Swift: `Color(hex: 0xF3F3F3)`).
  static const band = PaperColor(0xF3F3F3);

  /// Rules and empty boxes (Swift: `Color(hex: 0xE2E1E1)`).
  static const line = PaperColor(0xE2E1E1);

  /// Secondary text.
  static final muted = PaperColor.of(BW.brandGrey);

  /// Bands and table headers.
  static final brand = PaperColor.of(BW.brandBlueDeep);

  /// The accent (bullets, trend bars).
  static final accent = PaperColor.of(BW.accent);

  /// Broken with the 1st barrel.
  static final first = PaperColor.of(BW.light.hitFirst.dot);

  /// Broken with the 2nd barrel.
  static final second = PaperColor.of(BW.light.hitSecond.dot);

  /// Lost.
  static final lost = PaperColor.of(BW.light.lost.dot);

  /// Text on a lost marker.
  static final lostText = PaperColor.of(BW.light.lost.foreground);

  /// Body text of the report sections.
  static final text = PaperColor.of(BW.light.text);

  /// Secondary text of the report sections.
  static final textSecondary = PaperColor.of(BW.light.textSecondary);

  /// Notes of the report sections.
  static final textMuted = PaperColor.of(BW.light.textMuted);

  /// Chart grid lines.
  static final border = PaperColor.of(BW.light.border);

  /// Tiles inside a card.
  static final surfaceAlt = PaperColor.of(BW.light.surfaceAlt);
}

/// The four bundled faces.
enum Face {
  /// Inter 400.
  regular(BWFace.regular, 400),

  /// Inter 500.
  medium(BWFace.medium, 500),

  /// Inter 600.
  semibold(BWFace.semibold, 600),

  /// Bebas Neue.
  numeric(BWFace.numeric, 400);

  const Face(this.postScriptName, this.weight);

  /// The face's PostScript name.
  final String postScriptName;

  /// Its weight, 400...600.
  final int weight;

  /// True for Bebas Neue.
  bool get isNumeric => this == Face.numeric;
}

/// The font files and the logo a page is drawn with.
final class ReportAssets {
  /// Assets from the bytes of the four font files and of the logo PNG.
  ReportAssets({
    required Uint8List regular,
    required Uint8List medium,
    required Uint8List semibold,
    required Uint8List numeric,
    required this.logoPng,
  }) : fonts = {
         Face.regular: TtfFont(regular, postScriptName: Face.regular.postScriptName),
         Face.medium: TtfFont(medium, postScriptName: Face.medium.postScriptName),
         Face.semibold: TtfFont(semibold, postScriptName: Face.semibold.postScriptName),
         Face.numeric: TtfFont(numeric, postScriptName: Face.numeric.postScriptName),
       };

  /// The font files, in the order of [Face.values], inside the `trap_design` package.
  static const fontFiles = [
    'Inter_400Regular.ttf',
    'Inter_500Medium.ttf',
    'Inter_600SemiBold.ttf',
    'BebasNeue_400Regular.ttf',
  ];

  /// The logo inside this package (the file of `Packages/TrapReports/Sources/TrapReports/Resources`).
  static const logoFile = 'ligowsky-logo.png';

  /// The parsed fonts.
  final Map<Face, TtfFont> fonts;

  /// The logo file as it is; null when it is missing (the page then shows the name in text, as in Swift).
  final Uint8List? logoPng;

  /// The logo's pixels, read when first asked for.
  late final PngImage? logo = logoPng == null ? null : PngImage.decode(logoPng!);

  /// The font of [face].
  TtfFont font(Face face) => fonts[face]!;
}

/// One step of drawing a page.
sealed class PageOp {
  const PageOp();
}

/// A filled rectangle, with rounded corners when [corner] is above 0.
final class FillRect extends PageOp {
  /// A rectangle.
  const FillRect(this.x, this.y, this.w, this.h, this.color, [this.corner = 0]);

  /// Left, top, width, height.
  final double x, y, w, h;

  /// The fill.
  final PaperColor color;

  /// Corner radius.
  final double corner;
}

/// The outline of a rectangle.
final class StrokeRect extends PageOp {
  /// An outline.
  const StrokeRect(this.x, this.y, this.w, this.h, this.color, this.stroke, [this.corner = 0]);

  /// Left, top, width, height.
  final double x, y, w, h;

  /// The line colour.
  final PaperColor color;

  /// The line's thickness.
  final double stroke;

  /// Corner radius.
  final double corner;
}

/// One command of a path.
final class PathStep {
  /// Starts a new figure at a point.
  const PathStep.move(this.x, this.y) : kind = 0, x1 = 0, y1 = 0, x2 = 0, y2 = 0;

  /// A straight line to a point.
  const PathStep.line(this.x, this.y) : kind = 1, x1 = 0, y1 = 0, x2 = 0, y2 = 0;

  /// A cubic curve to a point through two control points.
  const PathStep.cubic(this.x1, this.y1, this.x2, this.y2, this.x, this.y) : kind = 2;

  /// Closes the figure.
  const PathStep.close() : kind = 3, x = 0, y = 0, x1 = 0, y1 = 0, x2 = 0, y2 = 0;

  /// 0 move, 1 line, 2 cubic, 3 close.
  final int kind;

  /// The end point.
  final double x, y;

  /// The control points of a cubic.
  final double x1, y1, x2, y2;

  /// The step moved by ([dx], [dy]).
  PathStep shifted(double dx, double dy) => switch (kind) {
    0 => PathStep.move(x + dx, y + dy),
    1 => PathStep.line(x + dx, y + dy),
    2 => PathStep.cubic(x1 + dx, y1 + dy, x2 + dx, y2 + dy, x + dx, y + dy),
    _ => this,
  };
}

/// A path, filled or stroked.
final class PathOp extends PageOp {
  /// A path; filled unless [stroke] is given.
  const PathOp(this.steps, this.color, {this.stroke});

  /// The commands.
  final List<PathStep> steps;

  /// Fill or line colour.
  final PaperColor color;

  /// Null to fill, else the line's thickness.
  final double? stroke;
}

/// One line of text in one face. With [figures] its digits are drawn in the font's fixed-width forms.
final class TextOp extends PageOp {
  /// A run of text in one face.
  const TextOp({
    required this.text,
    required this.x,
    required this.baseline,
    required this.face,
    required this.size,
    required this.color,
    required this.tracking,
    required this.figures,
  });

  /// The characters.
  final String text;

  /// Left edge and baseline.
  final double x, baseline;

  /// The face.
  final Face face;

  /// Size in points.
  final double size;

  /// The colour.
  final PaperColor color;

  /// Extra space after each character.
  final double tracking;

  /// Digits that line up in columns.
  final bool figures;
}

/// The logo.
final class LogoOp extends PageOp {
  /// The logo in a box.
  const LogoOp(this.x, this.y, this.w, this.h);

  /// Left, top, width, height.
  final double x, y, w, h;
}

/// Everything until the matching [ClipEnd] is cut to a rounded rectangle.
final class ClipBegin extends PageOp {
  /// A clip.
  const ClipBegin(this.x, this.y, this.w, this.h, this.corner);

  /// Left, top, width, height.
  final double x, y, w, h;

  /// Corner radius.
  final double corner;
}

/// Ends the last [ClipBegin].
final class ClipEnd extends PageOp {
  /// The end of a clip.
  const ClipEnd();
}

/// One page.
final class ReportPage {
  /// A page of [width] by [height] points with its drawing steps.
  const ReportPage(this.width, this.height, this.ops);

  /// A4 in points.
  static const double a4Width = 595, a4Height = 842;

  /// Size in points.
  final double width, height;

  /// The steps, in drawing order.
  final List<PageOp> ops;

  /// The page's text, one line per run, in drawing order (tests and the check list of gate A6 row 6).
  List<String> get textRuns => [
    for (final op in ops)
      if (op is TextOp) op.text,
  ];
}

/// How a line of text sits in its box.
enum TextAlignment {
  /// At the left edge.
  leading,

  /// In the middle.
  center,

  /// At the right edge.
  trailing,
}

/// Writes drawing steps, with the measuring a layout needs. Coordinates are relative to the current origin
/// ([shifted]).
final class Painter {
  /// A painter on [assets]; with [measureOnly] nothing is kept (a layout run to find a height).
  Painter(this.assets, {this.measureOnly = false});

  /// Fonts and logo.
  final ReportAssets assets;

  /// True when the steps are thrown away.
  final bool measureOnly;

  /// The steps so far.
  final List<PageOp> ops = [];

  double _ox = 0, _oy = 0;

  void _add(PageOp op) {
    if (!measureOnly) ops.add(op);
  }

  /// Runs [draw] with the origin moved by ([dx], [dy]).
  T shifted<T>(double dx, double dy, T Function() draw) {
    _ox += dx;
    _oy += dy;
    try {
      return draw();
    } finally {
      _ox -= dx;
      _oy -= dy;
    }
  }

  /// The face that draws [rune]: [face], or Inter when [face] has no such glyph (Bebas Neue has few signs).
  Face _faceFor(Face face, int rune) {
    if (assets.font(face).has(rune)) return face;
    return assets.font(Face.regular).has(rune) ? Face.regular : face;
  }

  static bool _isDigit(int rune) => rune >= 0x30 && rune <= 0x39;

  /// Width of one character; with [figures] a digit has the width of its fixed-width form.
  double _advance(Face face, int rune, double size, bool figures) {
    final font = assets.font(_faceFor(face, rune));
    final glyph = font.glyph(rune);
    return font.advance(figures && _isDigit(rune) ? font.tabular(glyph) : glyph) * size / font.unitsPerEm;
  }

  /// Width of [text] on one line.
  double width(String text, Face face, double size, {double tracking = 0, bool figures = false}) {
    var w = 0.0;
    var n = 0;
    for (final rune in text.runes) {
      w += _advance(face, rune, size, figures);
      n++;
    }
    return n == 0 ? 0 : w + tracking * (n - 1);
  }

  /// Height of a line of [face] at [size].
  double lineHeight(Face face, double size) => assets.font(face).lineHeightAt(size);

  /// [text] broken into lines no wider than [maxWidth], at spaces; a single long word stays whole.
  List<String> wrap(String text, Face face, double size, double maxWidth, {int? maxLines, double tracking = 0}) {
    final lines = <String>[];
    for (final paragraph in text.split('\n')) {
      var line = '';
      for (final word in paragraph.split(' ')) {
        final candidate = line.isEmpty ? word : '$line $word';
        if (line.isNotEmpty && width(candidate, face, size, tracking: tracking) > maxWidth) {
          lines.add(line);
          line = word;
        } else {
          line = candidate;
        }
      }
      lines.add(line);
    }
    if (maxLines != null && lines.length > maxLines) {
      final kept = lines.sublist(0, maxLines);
      var last = '${kept.last}…';
      while (last.length > 1 && width(last, face, size) > maxWidth) {
        last = '${last.substring(0, last.length - 2)}…';
      }
      kept[maxLines - 1] = last;
      return kept;
    }
    return lines;
  }

  /// One line of text whose line box starts at [top]. With [boxWidth] the line is placed in a box of that width by
  /// [align]; a line wider than its box shrinks to fit (Swift's `minimumScaleFactor`) when [shrink] is set.
  /// Returns the height of the line box.
  double text(
    String text,
    double x,
    double top,
    Face face,
    double size,
    PaperColor color, {
    double tracking = 0,
    bool figures = false,
    TextAlignment align = TextAlignment.leading,
    double? boxWidth,
    bool shrink = false,
  }) {
    var s = size;
    var w = width(text, face, s, tracking: tracking, figures: figures);
    if (shrink && boxWidth != null && w > boxWidth && w > 0) {
      s = size * boxWidth / w;
      w = width(text, face, s, tracking: tracking, figures: figures);
    }
    final height = lineHeight(face, size);
    if (text.isEmpty) return height;
    var left = x;
    if (boxWidth != null) {
      left += switch (align) {
        TextAlignment.leading => 0,
        TextAlignment.center => (boxWidth - w) / 2,
        TextAlignment.trailing => boxWidth - w,
      };
    }
    // a line shrunk to fit stays on the baseline of its full-size line box
    final baseline = top + (height - lineHeight(face, s)) / 2 + assets.font(face).ascentAt(s);
    if (measureOnly) return height;
    // one run per face: a sign Bebas Neue lacks is drawn in Inter
    var runFace = _faceFor(face, text.runes.first);
    var runStart = left, pen = left;
    var buffer = StringBuffer();
    void flush() {
      if (buffer.isEmpty) return;
      _add(
        TextOp(
          text: buffer.toString(),
          x: _ox + runStart,
          baseline: _oy + baseline,
          face: runFace,
          size: s,
          color: color,
          tracking: tracking,
          figures: figures,
        ),
      );
      buffer = StringBuffer();
    }

    for (final rune in text.runes) {
      final f = _faceFor(face, rune);
      if (f != runFace) {
        flush();
        runFace = f;
        runStart = pen;
      }
      buffer.writeCharCode(rune);
      pen += _advance(face, rune, s, figures) + tracking;
    }
    flush();
    return height;
  }

  /// [text] wrapped to [maxWidth], lines one under the other from [top]. Returns the height used.
  double paragraph(
    String text,
    double x,
    double top,
    Face face,
    double size,
    PaperColor color,
    double maxWidth, {
    TextAlignment align = TextAlignment.leading,
    int? maxLines,
    double tracking = 0,
  }) {
    var y = top;
    for (final line in wrap(text, face, size, maxWidth, maxLines: maxLines, tracking: tracking)) {
      y += this.text(line, x, y, face, size, color, align: align, boxWidth: maxWidth, tracking: tracking);
    }
    return y - top;
  }

  /// A filled rectangle.
  void rect(double x, double y, double w, double h, PaperColor color, {double corner = 0}) {
    if (w <= 0 || h <= 0) return;
    _add(FillRect(_ox + x, _oy + y, w, h, color, corner));
  }

  /// The outline of a rectangle, drawn on its edge.
  void outline(double x, double y, double w, double h, PaperColor color, double stroke, {double corner = 0}) =>
      _add(StrokeRect(_ox + x, _oy + y, w, h, color, stroke, corner));

  /// A straight line.
  void line(double x1, double y1, double x2, double y2, PaperColor color, double stroke) =>
      path([PathStep.move(x1, y1), PathStep.line(x2, y2)], color, stroke: stroke);

  /// A path; filled unless [stroke] is given.
  void path(List<PathStep> steps, PaperColor color, {double? stroke}) =>
      _add(PathOp([for (final s in steps) s.shifted(_ox, _oy)], color, stroke: stroke));

  /// A filled circle around ([cx], [cy]).
  void dot(double cx, double cy, double r, PaperColor color, {PaperColor? edge, double edgeStroke = 0}) {
    final steps = arc(cx, cy, r, 0, 2 * math.pi)..add(const PathStep.close());
    path(steps, color);
    if (edge != null) path(steps, edge, stroke: edgeStroke);
  }

  /// The logo in a box.
  void logo(double x, double y, double w, double h) => _add(LogoOp(_ox + x, _oy + y, w, h));

  /// The logo [h] high on a white tile whose top left is ([x], [y]), as every report's header band shows it: straight
  /// on the blue band the logo's blue would disappear. Returns the tile's width, or null when there is no logo (the
  /// caller then writes the name in text, as in Swift).
  double? logoTile(double x, double y, double h) {
    final image = assets.logo;
    if (image == null) return null;
    const pad = 6.0;
    final w = h * image.width / image.height;
    rect(x, y, w + 2 * pad, h, Paper.white, corner: 6);
    logo(x + pad, y, w, h);
    return w + 2 * pad;
  }

  /// Cuts what [draw] draws to a rounded rectangle.
  void clipped(double x, double y, double w, double h, double corner, void Function() draw) {
    _add(ClipBegin(_ox + x, _oy + y, w, h, corner));
    draw();
    _add(const ClipEnd());
  }

  /// A slice of a ring (a donut chart's sector) from angle [from] to [to], in radians clockwise from 12 o'clock.
  void sector(double cx, double cy, double outer, double inner, double from, double to, PaperColor color) {
    if (to - from <= 0) return;
    // a full ring is two halves: a single arc of 360° has no direction
    if (to - from >= 2 * math.pi - 1e-9) {
      sector(cx, cy, outer, inner, from, from + math.pi, color);
      sector(cx, cy, outer, inner, from + math.pi, from + 2 * math.pi, color);
      return;
    }
    const top = -math.pi / 2;
    final out = arc(cx, cy, outer, top + from, top + to);
    final back = arc(cx, cy, inner, top + to, top + from);
    path([...out, PathStep.line(back.first.x, back.first.y), ...back.skip(1), const PathStep.close()], color);
  }

  /// A circular arc as cubic curves, starting with a move. Angles in radians, 0 at 3 o'clock, growing clockwise on
  /// the page (y points down).
  static List<PathStep> arc(double cx, double cy, double r, double from, double to) {
    final pieces = math.max(1, ((to - from).abs() / (math.pi / 2)).ceil());
    final step = (to - from) / pieces;
    final k = 4 / 3 * math.tan(step / 4);
    final steps = <PathStep>[PathStep.move(cx + r * math.cos(from), cy + r * math.sin(from))];
    for (var i = 0; i < pieces; i++) {
      final a = from + step * i, b = a + step;
      final x0 = cx + r * math.cos(a), y0 = cy + r * math.sin(a);
      final x3 = cx + r * math.cos(b), y3 = cy + r * math.sin(b);
      steps.add(
        PathStep.cubic(
          x0 - k * r * math.sin(a),
          y0 + k * r * math.cos(a),
          x3 + k * r * math.sin(b),
          y3 - k * r * math.cos(b),
          x3,
          y3,
        ),
      );
    }
    return steps;
  }

  /// An arrow for a target's direction, drawn as lines so it needs no font: up-left, up, up-right.
  void arrow(double cx, double cy, double size, int towards, PaperColor color) {
    // towards: -1 left, 0 straight, 1 right
    final h = size / 2;
    final (double tx, double ty) = switch (towards) {
      < 0 => (cx - h, cy - h),
      > 0 => (cx + h, cy - h),
      _ => (cx, cy - h),
    };
    final (double bx, double by) = switch (towards) {
      < 0 => (cx + h, cy + h),
      > 0 => (cx - h, cy + h),
      _ => (cx, cy + h),
    };
    final t = size * 0.17;
    path([PathStep.move(bx, by), PathStep.line(tx, ty)], color, stroke: t);
    final head = size * 0.55;
    final wings = switch (towards) {
      < 0 => [PathStep.move(tx, ty + head), PathStep.line(tx, ty), PathStep.line(tx + head, ty)],
      > 0 => [PathStep.move(tx - head, ty), PathStep.line(tx, ty), PathStep.line(tx, ty + head)],
      _ => [
        PathStep.move(tx - head * 0.7, ty + head * 0.7),
        PathStep.line(tx, ty),
        PathStep.line(tx + head * 0.7, ty + head * 0.7),
      ],
    };
    path(wings, color, stroke: t);
  }
}
