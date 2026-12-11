// The pieces every report section is drawn from: section heads, legends, split bars, tiles, tables and the charts.
// Port of the shared views of Packages/TrapReports/Sources/TrapReports/AnalysisSections.swift (`SectionHead`,
// `Legend`, `SplitBar`, `SplitRowView`, `ResultsRing`, `StackedColumns` …). Swift draws the charts with Swift
// Charts; here they are drawn by hand (phase A6, owner's decision of 20 Nov 2026).
//
// Sizes that are design tokens in Swift are the same tokens here; sizes Swift writes as numbers (a chart is 200
// high, a ring is 130 across) are the same numbers.

import 'dart:math' as math;

import 'package:trap_core/trap_core.dart';
import 'package:trap_design/trap_design.dart' show BWMetrics, BWTextSize, BWTracking;

import 'page.dart';
import 'report_style.dart';

/// A painter with the style and the width a section is drawn in.
final class BlockCanvas {
  /// A canvas of [w] points.
  BlockCanvas(this.p, this.st, this.w);

  /// Where the steps go.
  final Painter p;

  /// Colours and text scale.
  final ReportStyle st;

  /// The width to fill.
  final double w;

  /// The text scale.
  double get k => st.textScale;

  /// A text style's size at the text scale.
  double fs(BWTextSize style) => st.size(style);

  /// The same canvas, [width] wide.
  BlockCanvas narrowed(double width) => BlockCanvas(p, st, width);
}

/// Draws a piece from the top left of its canvas and returns its height.
typedef BlockDraw = double Function(BlockCanvas c);

/// One figure tile: a label, a big value, a line under it.
final class ReportTile {
  /// A tile.
  const ReportTile(this.label, this.value, [this.sub]);

  /// The label above.
  final String label;

  /// The figure.
  final String value;

  /// The line below.
  final String? sub;

  @override
  bool operator ==(Object other) =>
      other is ReportTile && other.label == label && other.value == value && other.sub == sub;

  @override
  int get hashCode => Object.hash(label, value, sub);

  @override
  String toString() => 'ReportTile($label, $value, $sub)';
}

/// A card made of [count] rows, and what draws rows `from` to `to` (not included) under the card's head. A paged
/// report cuts such a card between rows when it is taller than a page; a screen draws it whole.
typedef BlockRows = ({int count, BlockDraw Function(int from, int to) part});

/// One piece of a report: a card drawn by [draw], a row of [tiles], or a group heading ([band], PDF only).
final class ReportBlock {
  /// A card; with [rows] it can be cut between rows on paper.
  const ReportBlock.card(BlockDraw this.draw, {this.rows}) : tiles = null, band = null;

  /// A grid of tiles.
  const ReportBlock.tiles(List<ReportTile> this.tiles) : draw = null, band = null, rows = null;

  /// A group heading.
  const ReportBlock.band(String this.band) : draw = null, tiles = null, rows = null;

  /// How the card is cut between rows, when it can be.
  final BlockRows? rows;

  /// Draws the card's content.
  final BlockDraw? draw;

  /// The tiles.
  final List<ReportTile>? tiles;

  /// The heading.
  final String? band;
}

/// The drawing pieces.
abstract final class Blocks {
  /// "1 target", "12 targets".
  static String targets(int n) => n == 1 ? '1 target' : '$n targets';

  /// "0.613 s".
  static String seconds(double v) => '${JSText.fixed(v, 3)} s';

  /// "32.4 m", or "–".
  static String metres(double? v) => v == null ? '–' : '${JSText.fixed(v, 1)} m';

  /// A section's title: small capitals, centred.
  static double sectionLabel(BlockCanvas c, double y, String title) => c.p.paragraph(
    title.toUpperCase(),
    0,
    y,
    Face.semibold,
    c.fs(BWTextSize.caption),
    c.st.textSecondary,
    c.w,
    align: TextAlignment.center,
    tracking: BWTracking.section,
  );

  /// A small label in capitals at the left edge (`bwLabel`).
  static double label(BlockCanvas c, double y, String text, {PaperColor? color}) => c.p.paragraph(
    text.toUpperCase(),
    0,
    y,
    Face.semibold,
    c.fs(BWTextSize.caption2),
    color ?? c.st.textSecondary,
    c.w,
    tracking: BWTracking.label,
  );

  /// A centred note under a title.
  static double note(BlockCanvas c, double y, String text, {TextAlignment align = TextAlignment.center}) =>
      c.p.paragraph(text, 0, y, Face.regular, c.fs(BWTextSize.footnote), c.st.textMuted, c.w, align: align);

  /// Colour squares with their names, centred; a second line when one is too narrow.
  static double legend(BlockCanvas c, double y, List<String> labels, List<PaperColor> colors) {
    final size = c.fs(BWTextSize.caption);
    const square = 10.0;
    final widths = [for (final l in labels) square + BWMetrics.s1 + c.p.width(l, Face.medium, size)];
    final lines = <List<int>>[[]];
    var used = 0.0;
    for (var i = 0; i < labels.length; i++) {
      final need = widths[i] + (lines.last.isEmpty ? 0 : BWMetrics.s3);
      if (lines.last.isNotEmpty && used + need > c.w) {
        lines.add([]);
        used = 0;
      }
      used += widths[i] + (lines.last.isEmpty ? 0 : BWMetrics.s3);
      lines.last.add(i);
    }
    final rowH = math.max(square, c.p.lineHeight(Face.medium, size));
    var top = y;
    for (final line in lines) {
      final total = line.fold(0.0, (sum, i) => sum + widths[i]) + BWMetrics.s3 * (line.length - 1);
      var x = (c.w - total) / 2;
      for (final i in line) {
        c.p
          ..rect(x, top + (rowH - square) / 2, square, square, colors[i], corner: 2)
          ..text(
            labels[i],
            x + square + BWMetrics.s1,
            top + (rowH - c.p.lineHeight(Face.medium, size)) / 2,
            Face.medium,
            size,
            c.st.textSecondary,
          );
        x += widths[i] + BWMetrics.s3;
      }
      top += rowH + BWMetrics.s1;
    }
    return top - BWMetrics.s1 - y;
  }

  /// The three results of a round.
  static List<String> get resultNames => const ['1st barrel', '2nd barrel', 'Lost'];

  /// Title, note and the three-result legend of a section.
  static double head(
    BlockCanvas c,
    double y,
    String title, {
    String? note,
    bool legend = true,
    List<String>? legendLabels,
    List<PaperColor>? legendColors,
  }) {
    var top = y + sectionLabel(c, y, title);
    if (note != null) top += BWMetrics.s1 + Blocks.note(c, top + BWMetrics.s1, note);
    if (legend || legendLabels != null) {
      top +=
          BWMetrics.s1 +
          Blocks.legend(
            c,
            top + BWMetrics.s1,
            legendLabels ?? resultNames,
            legendColors ?? [c.st.first, c.st.second, c.st.lost],
          );
    }
    return top - y;
  }

  /// Horizontal bar split 1st / 2nd / lost.
  static void splitBar(BlockCanvas c, double x, double y, double w, double h, ResultSplit split) {
    final total = math.max(1, split.targets).toDouble();
    final parts = [(split.first, c.st.first), (split.second, c.st.second), (split.lost, c.st.lost)];
    c.p.clipped(x, y, w, h, h / 2, () {
      var px = x;
      for (final (n, color) in parts) {
        if (n <= 0) continue;
        final pw = w * n / total;
        c.p
          ..rect(px, y, pw, h, color)
          ..rect(px + pw - 1.5, y, 1.5, h, c.st.surface);
        px += pw;
      }
    });
  }

  /// Label, target count, bar, hit rate. The bar goes under the label when the row is too narrow for both.
  static double splitRow(
    BlockCanvas c,
    double y,
    String label,
    String sub,
    ResultSplit split, {
    double labelWidth = 110,
  }) {
    final p = c.p, st = c.st;
    final labelSize = c.fs(BWTextSize.subheadline), subSize = c.fs(BWTextSize.caption);
    const barH = 14.0;
    final valueW = 52 * c.k;
    final textH = p.lineHeight(Face.semibold, labelSize) + p.lineHeight(Face.regular, subSize);
    var labelW = labelWidth * c.k;
    final inline = c.w - labelW - valueW - 2 * BWMetrics.s3 >= 64;
    if (!inline) labelW = c.w - valueW - BWMetrics.s3;
    p.text(label, 0, y, Face.semibold, labelSize, st.text, boxWidth: labelW, shrink: true);
    p.text(
      sub,
      0,
      y + p.lineHeight(Face.semibold, labelSize),
      Face.regular,
      subSize,
      st.textMuted,
      boxWidth: labelW,
      shrink: true,
    );
    p.text(
      split.hitText,
      c.w - valueW,
      y + (textH - p.lineHeight(Face.semibold, labelSize)) / 2,
      Face.semibold,
      labelSize,
      st.text,
      figures: true,
      align: TextAlignment.trailing,
      boxWidth: valueW,
    );
    if (inline) {
      splitBar(c, labelW + BWMetrics.s3, y + (textH - barH) / 2, c.w - labelW - valueW - 2 * BWMetrics.s3, barH, split);
      return textH;
    }
    splitBar(c, 0, y + textH + BWMetrics.s1, c.w, barH, split);
    return textH + BWMetrics.s1 + barH;
  }

  /// Bars split 1st / 2nd / lost under a title (`SplitBars`). [from] and [to] draw only those rows, under the same
  /// head (a card cut across pages).
  static double splitBars(
    BlockCanvas c,
    String title,
    String? note,
    List<SplitRow> rows, {
    double labelWidth = 110,
    String Function(ResultSplit split)? sub,
    List<String>? legendLabels,
    List<PaperColor>? legendColors,
    int from = 0,
    int? to,
  }) {
    var y = head(c, 0, title, note: note, legendLabels: legendLabels, legendColors: legendColors);
    for (final r in rows.sublist(from, to ?? rows.length)) {
      y += BWMetrics.s3;
      y += splitRow(c, y, r.label, sub?.call(r.split) ?? targets(r.split.targets), r.split, labelWidth: labelWidth);
    }
    return y;
  }

  /// A ring split by result with the hit rate in the middle and the counts beside it (`ResultsRing`).
  static double ring(BlockCanvas c, ResultSplit split, {String title = 'Results', String firstLabel = '1st barrel'}) {
    final p = c.p, st = c.st;
    var y = head(c, 0, title, note: '${targets(split.targets)} recorded', legend: false) + BWMetrics.s3;
    final rows = [
      (firstLabel, split.first, st.first),
      if (split.second > 0 || firstLabel == '1st barrel') ('2nd barrel', split.second, st.second),
      ('Lost', split.lost, st.lost),
    ];
    final parts = [(split.first, st.first), (split.second, st.second), (split.lost, st.lost)];
    final body = _ringWithRows(
      c,
      y,
      parts,
      centre: split.hitText,
      under: 'hit',
      rows: [for (final r in rows) (r.$1, '${r.$2}', Analysis.percent(r.$2, split.targets), r.$3)],
    );
    y += body;
    if (p.measureOnly) return y;
    return y;
  }

  /// A ring of [parts] with a figure in the middle, and rows of (name, count, share, colour) beside or under it.
  static double _ringWithRows(
    BlockCanvas c,
    double y,
    List<(int, PaperColor)> parts, {
    required String centre,
    required String under,
    required List<(String, String, String?, PaperColor)> rows,
    double inner = 0.62,
  }) {
    final p = c.p, st = c.st;
    const ringSize = 130.0, square = 12.0;
    final labelSize = c.fs(BWTextSize.subheadline), shareSize = c.fs(BWTextSize.caption);
    var nameW = 80 * c.k, countW = 26 * c.k, shareW = 0.0;
    for (final r in rows) {
      nameW = math.max(nameW, p.width(r.$1, Face.semibold, labelSize));
      countW = math.max(countW, p.width(r.$2, Face.semibold, labelSize, figures: true));
      final share = r.$3;
      if (share != null) shareW = math.max(math.max(shareW, 44 * c.k), p.width(share, Face.regular, shareSize));
    }
    final rowsW = square + BWMetrics.s2 + nameW + BWMetrics.s2 + countW + (shareW > 0 ? BWMetrics.s2 + shareW : 0);
    final rowH = math.max(square, p.lineHeight(Face.semibold, labelSize));
    final rowsH = rows.length * rowH + (rows.length - 1) * BWMetrics.s2;
    final beside = ringSize + BWMetrics.s5 + rowsW <= c.w;
    final ringX = beside ? (c.w - (ringSize + BWMetrics.s5 + rowsW)) / 2 : (c.w - ringSize) / 2;
    final cx = ringX + ringSize / 2, cy = y + ringSize / 2;
    final total = parts.fold(0, (sum, part) => sum + part.$1);
    if (total <= 0) {
      p.sector(cx, cy, ringSize / 2, ringSize / 2 * inner, 0, 2 * math.pi, st.border);
    } else {
      var from = 0.0;
      for (final (n, color) in parts) {
        final to = from + 2 * math.pi * n / total;
        p.sector(cx, cy, ringSize / 2, ringSize / 2 * inner, from, to, color);
        from = to;
      }
    }
    final centreH = p.lineHeight(Face.numeric, 30), underH = p.lineHeight(Face.regular, shareSize);
    final hole = ringSize * inner - BWMetrics.s2;
    p
      ..text(
        centre,
        cx - hole / 2,
        cy - (centreH + underH) / 2,
        Face.numeric,
        30,
        st.ink,
        figures: true,
        align: TextAlignment.center,
        boxWidth: hole,
        shrink: true,
      )
      ..text(
        under,
        cx - hole / 2,
        cy - (centreH + underH) / 2 + centreH,
        Face.regular,
        shareSize,
        st.textMuted,
        align: TextAlignment.center,
        boxWidth: hole,
        shrink: true,
      );
    final rowsX = beside ? ringX + ringSize + BWMetrics.s5 : math.max(0.0, (c.w - rowsW) / 2);
    var ry = beside ? y + (ringSize - rowsH) / 2 : y + ringSize + BWMetrics.s3;
    final scaleDown = rowsW > c.w ? c.w / rowsW : 1.0;
    for (final r in rows) {
      var x = rowsX;
      p.rect(x, ry + (rowH - square) / 2, square, square, r.$4, corner: 2);
      x += square + BWMetrics.s2;
      final textTop = ry + (rowH - p.lineHeight(Face.semibold, labelSize)) / 2;
      p.text(r.$1, x, textTop, Face.semibold, labelSize, st.text, boxWidth: nameW * scaleDown, shrink: true);
      x += nameW * scaleDown + BWMetrics.s2;
      p.text(
        r.$2,
        x,
        textTop,
        Face.semibold,
        labelSize,
        st.text,
        figures: true,
        align: TextAlignment.trailing,
        boxWidth: countW * scaleDown,
        shrink: true,
      );
      final share = r.$3;
      if (share != null) {
        x += countW * scaleDown + BWMetrics.s2;
        p.text(
          share,
          x,
          ry + (rowH - p.lineHeight(Face.regular, shareSize)) / 2,
          Face.regular,
          shareSize,
          st.textMuted,
          align: TextAlignment.trailing,
          boxWidth: shareW * scaleDown,
          shrink: true,
        );
      }
      ry += rowH + BWMetrics.s2;
    }
    return beside ? math.max(ringSize, rowsH) : ringSize + BWMetrics.s3 + rowsH;
  }

  /// A ring with one slice per named count, the total in the middle (the finishes of several finals).
  static double countRing(
    BlockCanvas c,
    String title,
    List<(String, int, PaperColor)> slices, {
    required String centre,
    required String under,
  }) {
    final y = sectionLabel(c, 0, title) + BWMetrics.s3;
    return y +
        _ringWithRows(
          c,
          y,
          [for (final s in slices) (s.$2, s.$3)],
          centre: centre,
          under: under,
          rows: [for (final s in slices) (s.$1, '${s.$2}', null, s.$3)],
          inner: 0.5,
        );
  }

  /// Columns of 100 %, split by result, hit rate on top (`StackedColumns`).
  static double stackedColumns(BlockCanvas c, String title, String note, List<SplitRow> rows) {
    final p = c.p, st = c.st;
    final y = head(c, 0, title, note: note) + 2 * BWMetrics.s3;
    const chartH = 200.0;
    final axisSize = c.fs(BWTextSize.caption2), topSize = c.fs(BWTextSize.caption);
    final axisW = p.width('100%', Face.regular, axisSize) + BWMetrics.s1;
    final topH = p.lineHeight(Face.semibold, topSize) + BWMetrics.s1;
    final bottomH = p.lineHeight(Face.regular, axisSize) + BWMetrics.s1;
    final plotTop = y + topH, plotH = chartH - topH - bottomH;
    final plotW = c.w - axisW;
    for (final tick in const [0, 25, 50, 75, 100]) {
      final ty = plotTop + plotH * (1 - tick / 100);
      p
        ..line(axisW, ty, c.w, ty, st.border, 0.6)
        ..text(
          '$tick%',
          0,
          ty - p.lineHeight(Face.regular, axisSize) / 2,
          Face.regular,
          axisSize,
          st.textMuted,
          align: TextAlignment.trailing,
          boxWidth: axisW - BWMetrics.s1,
        );
    }
    if (rows.isEmpty) return y + chartH;
    final band = plotW / rows.length, barW = band * 0.42;
    for (final (i, r) in rows.indexed) {
      final t = math.max(1, r.split.targets).toDouble();
      final x = axisW + band * i + (band - barW) / 2;
      var bottom = plotTop + plotH;
      for (final (n, color) in [(r.split.first, st.first), (r.split.second, st.second), (r.split.lost, st.lost)]) {
        final h = plotH * n / t;
        if (h <= 0) continue;
        p.rect(x, bottom - h, barW, h, color);
        bottom -= h;
      }
      p
        ..text(
          r.split.hitText,
          axisW + band * i,
          y,
          Face.semibold,
          topSize,
          st.text,
          figures: true,
          align: TextAlignment.center,
          boxWidth: band,
          shrink: true,
        )
        ..text(
          r.label,
          axisW + band * i,
          plotTop + plotH + BWMetrics.s1,
          Face.regular,
          axisSize,
          st.textMuted,
          align: TextAlignment.center,
          boxWidth: band,
          shrink: true,
        );
    }
    return y + chartH;
  }

  /// Bars of two stacked parts over a row of bins, counts up the side, the unit under the right end
  /// (`BreakHistogram`, `TimingHistogram`).
  static double histogram(
    BlockCanvas c,
    double y,
    List<HistogramBin> bins,
    String Function(HistogramBin bin) binLabel,
    PaperColor lower,
    PaperColor upper,
    String unit,
  ) {
    final p = c.p, st = c.st;
    const chartH = 180.0;
    final axisSize = c.fs(BWTextSize.caption2);
    final lineH = p.lineHeight(Face.regular, axisSize);
    final most = bins.fold(0, (m, b) => math.max(m, b.total));
    final step = math.max(1, (most / 4).ceil());
    final top = math.max(step, (most / step).ceil() * step);
    final axisW = p.width('$top', Face.regular, axisSize, figures: true) + BWMetrics.s2;
    final bottomH = 2 * (lineH + BWMetrics.s1);
    final plotTop = y + lineH / 2, plotH = chartH - lineH / 2 - bottomH, plotW = c.w - axisW;
    for (var tick = 0; tick <= top; tick += step) {
      final ty = plotTop + plotH * (1 - tick / top);
      p
        ..line(axisW, ty, c.w, ty, st.border, 0.6)
        ..text(
          '$tick',
          0,
          ty - lineH / 2,
          Face.regular,
          axisSize,
          st.textMuted,
          figures: true,
          align: TextAlignment.trailing,
          boxWidth: axisW - BWMetrics.s1,
        );
    }
    if (bins.isNotEmpty) {
      final band = plotW / bins.length, barW = band * 0.7;
      var widest = 0.0;
      for (final b in bins) {
        widest = math.max(widest, p.width(binLabel(b), Face.regular, axisSize, figures: true));
      }
      final every = math.max(1, ((widest + BWMetrics.s1) / band).ceil());
      for (final (i, b) in bins.indexed) {
        final x = axisW + band * i + (band - barW) / 2;
        final ha = plotH * b.a / top, hb = plotH * b.b / top;
        p
          ..rect(x, plotTop + plotH - ha, barW, ha, lower)
          ..rect(x, plotTop + plotH - ha - hb, barW, hb, upper);
        if (i % every == 0) {
          final lw = band * every;
          p.text(
            binLabel(b),
            axisW + band * i + band / 2 - lw / 2,
            plotTop + plotH + BWMetrics.s1,
            Face.regular,
            axisSize,
            st.textMuted,
            figures: true,
            align: TextAlignment.center,
            boxWidth: lw,
          );
        }
      }
    }
    p.text(
      unit,
      0,
      plotTop + plotH + BWMetrics.s1 + lineH + BWMetrics.s1,
      Face.regular,
      axisSize,
      st.textMuted,
      align: TextAlignment.trailing,
      boxWidth: c.w,
    );
    return chartH;
  }

  /// A grid of figure tiles, as drawn on paper (on a screen the tiles are the design system's own widgets).
  static double tileGrid(BlockCanvas c, List<ReportTile> tiles, int columns) {
    final p = c.p, st = c.st;
    final n = math.max(1, columns);
    final tileW = (c.w - (n - 1) * BWMetrics.s3) / n;
    final labelSize = c.fs(BWTextSize.caption2), subSize = c.fs(BWTextSize.caption);
    final valueSize = BWTextSize.title.size * 1.25 + 4;
    final inner = tileW - 2 * BWMetrics.s3;
    double tile(Painter on, ReportTile t, double x, double top, {double? height}) {
      var y = top + BWMetrics.s3;
      y += on.paragraph(
        t.label.toUpperCase(),
        x + BWMetrics.s3,
        y,
        Face.semibold,
        labelSize,
        st.textMuted,
        inner,
        tracking: BWTracking.label,
      );
      y += BWMetrics.s2;
      y += on.text(
        t.value,
        x + BWMetrics.s3,
        y,
        Face.numeric,
        valueSize,
        st.ink,
        tracking: 0.5,
        figures: true,
        boxWidth: inner,
        shrink: true,
      );
      final sub = t.sub;
      if (sub != null) {
        y += BWMetrics.s2;
        y += on.paragraph(sub, x + BWMetrics.s3, y, Face.regular, subSize, st.textMuted, inner);
      }
      y += BWMetrics.s3;
      if (height != null) on.outline(x, top, tileW, height, st.border, 1, corner: BWMetrics.radiusSM);
      return y - top;
    }

    final measure = Painter(p.assets, measureOnly: true);
    var y = 0.0;
    for (var row = 0; row * n < tiles.length; row++) {
      final inRow = tiles.skip(row * n).take(n).toList();
      final h = inRow.map((t) => tile(measure, t, 0, 0)).reduce(math.max);
      for (final (i, t) in inRow.indexed) {
        tile(p, t, i * (tileW + BWMetrics.s3), y, height: h);
      }
      y += h + BWMetrics.s3;
    }
    return y - BWMetrics.s3;
  }

  /// A table: a deep-blue header, rows on alternate fills, every column the same width and centred.
  static double table(
    BlockCanvas c,
    double y,
    List<String> columns,
    List<List<String>> rows, {
    BWTextSize size = BWTextSize.footnote,
    bool firstColumnLeading = false,
  }) {
    final p = c.p, st = c.st;
    final headSize = c.fs(BWTextSize.caption2), cellSize = c.fs(size);
    final colW = (c.w - 2 * BWMetrics.s3) / columns.length;
    TextAlignment align(int i) => firstColumnLeading && i == 0 ? TextAlignment.leading : TextAlignment.center;
    final headH = p.lineHeight(Face.semibold, headSize) + 20;
    p.rect(0, y, c.w, headH, st.brand);
    for (final (i, title) in columns.indexed) {
      p.text(
        title.toUpperCase(),
        BWMetrics.s3 + colW * i + 2,
        y + 10,
        Face.semibold,
        headSize,
        st.onBrand,
        tracking: BWTracking.label,
        align: align(i),
        boxWidth: colW - 4,
        shrink: true,
      );
    }
    var top = y + headH;
    final rowH = p.lineHeight(Face.regular, cellSize) + 20 + 2 * BWMetrics.s1;
    for (final (n, row) in rows.indexed) {
      p
        ..rect(0, top, c.w, rowH, n.isEven ? st.surface : st.surfaceAlt)
        ..rect(0, top + rowH - 1, c.w, 1, st.border);
      for (final (i, cell) in row.indexed) {
        p.text(
          cell,
          BWMetrics.s3 + colW * i + 2,
          top + (rowH - p.lineHeight(Face.regular, cellSize)) / 2,
          Face.regular,
          cellSize,
          st.text,
          figures: true,
          align: align(i),
          boxWidth: colW - 4,
          shrink: true,
        );
      }
      top += rowH;
    }
    return top - y;
  }

  /// Plain-language notes with a bullet each (`Findings`).
  static double findings(BlockCanvas c, List<String> findings, {String? footnote}) {
    final p = c.p, st = c.st;
    final size = c.fs(BWTextSize.subheadline);
    var y = sectionLabel(c, 0, 'Findings');
    for (final f in findings) {
      y += BWMetrics.s2;
      p.dot(
        BWMetrics.featureBullet / 2,
        y + 7 * c.k + BWMetrics.featureBullet / 2,
        BWMetrics.featureBullet / 2,
        st.accent,
      );
      y += p.paragraph(
        f,
        BWMetrics.featureBullet + BWMetrics.s2,
        y,
        Face.regular,
        size,
        st.text,
        c.w - BWMetrics.featureBullet - BWMetrics.s2,
      );
    }
    if (footnote != null) y += BWMetrics.s2 + note(c, y + BWMetrics.s2, footnote, align: TextAlignment.leading);
    return y;
  }

  /// Scores of the latest rounds as bars, oldest left (the Analysis screen's `TrendBars`).
  static double trend(BlockCanvas c, List<TrendPoint> points) {
    final p = c.p, st = c.st;
    var y = sectionLabel(c, 0, 'Score trend') + BWMetrics.s2;
    if (points.isEmpty) return y + note(c, y, 'Full rounds appear here.', align: TextAlignment.leading);
    final size = c.fs(BWTextSize.caption2);
    final labelH = p.lineHeight(Face.regular, size);
    const barsH = 120.0;
    final band = (c.w - (points.length - 1) * BWMetrics.s1) / points.length;
    for (final (i, point) in points.indexed) {
      final x = i * (band + BWMetrics.s1);
      final h = point.score / 25 * barsH;
      p
        ..text(
          '${point.score}',
          x,
          y + barsH - h,
          Face.regular,
          size,
          st.textSecondary,
          figures: true,
          align: TextAlignment.center,
          boxWidth: band,
          shrink: true,
        )
        ..rect(x, y + labelH + 2 + barsH - h, band, h, st.accent, corner: math.min(BWMetrics.radiusXS, h / 2));
    }
    y += labelH + 2 + barsH;
    return y;
  }
}
