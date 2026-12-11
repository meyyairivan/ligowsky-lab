// Port of Packages/TrapReports/Sources/TrapReports/TwelveSecondsReport.swift.

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:trap_core/trap_core.dart';
import 'package:trap_design/trap_design.dart';

import 'analysis_pdf.dart';
import 'exporter.dart';
import 'page.dart';
import 'pdf_render.dart';
import 'report_blocks.dart';
import 'report_style.dart';

/// The "12 Seconds" card (ADR-031): where in the 12 s after the tap the athlete calls, and how those targets ended.
/// One column per second, stacked by result, the hit rate on top, the best second shaded, a line at the average
/// call and one at the average 1st shot; then the summary lines and the table of the seconds that have targets.
/// The same drawing is the card on the Analysis screen and the body of the 12 Seconds PDF. It is a report of its own
/// and takes nothing from the other analysis sections.
abstract final class TwelveSecondsBlocks {
  /// The note under the title.
  static const note = 'When you call after the tap, second by second, and how those targets ended.';

  /// The line under the card in the PDF.
  static const method =
      'The call is timed from the tap on 12 Seconds; the 1st shot is the call plus the timer\'s call-to-shot time. '
      'A second is compared for Best once it has ${TwelveSeconds.minimumForBest} targets. '
      'Targets armed automatically, or with the beep, have no 12 Seconds time and are not in this report.';

  /// The card as a report block.
  static ReportBlock block(TwelveSecondsReport report) => ReportBlock.card((c) => card(c, report));

  /// Draws the card and returns its height.
  static double card(BlockCanvas c, TwelveSecondsReport r) {
    final p = c.p, st = c.st;
    final paper = st.medium == ReportMedium.paper;
    var y = Blocks.head(c, 0, '12 Seconds', note: note);
    if (r.isEmpty) {
      y += BWMetrics.s3;
      return y + p.paragraph(r.summary.first, 0, y, Face.regular, c.fs(BWTextSize.subheadline), st.textSecondary, c.w);
    }
    final tint = st.first.over(st.surface, 0.22);
    y += BWMetrics.s3 + BWMetrics.s2;
    y = _chart(c, y, r, paper ? 190 : 220, tint);
    y += BWMetrics.s3;
    y += Blocks.legend(c, y, const ['Average call', 'Average 1st shot', 'Best second'], [st.ink, st.textMuted, tint]);
    y += BWMetrics.s3;
    final lineSize = c.fs(paper ? BWTextSize.caption : BWTextSize.footnote);
    for (final line in r.summary) {
      y += p.paragraph(line, 0, y, line.startsWith('Best') ? Face.semibold : Face.regular, lineSize, st.text, c.w) + 4;
    }
    y += BWMetrics.s3 - 4;
    return _table(c, y, r, paper, st.first.over(st.surface, 0.14));
  }

  /// The shot record of one round: 25 rows of target, station, direction, call, 1st shot, a bar from the call to
  /// the 1st shot on a 0 to 12 s line, and the result; then the round's summary lines.
  static double record(BlockCanvas c, Round round) {
    final p = c.p, st = c.st;
    final lines = TwelveSeconds.lines(round);
    var y = Blocks.head(
      c,
      0,
      'Target by target',
      note: 'Each bar runs from the call to the 1st shot, on the 12 s after the tap.',
    );
    y += BWMetrics.s2;
    // column widths; the line between "1st shot" and "Result" takes the rest
    const widths = [38.0, 40.0, 56.0, 50.0, 50.0, 66.0];
    const linePad = 6.0, pad = 1.0;
    final size = c.fs(BWTextSize.caption2);
    final rowH = p.lineHeight(Face.semibold, size) + 2 * pad;
    final lineX = widths.take(5).fold(0.0, (a, b) => a + b) + linePad;
    final lineW = c.w - lineX - linePad - widths[5];
    double left(int k) => k < 5 ? widths.take(k).fold(0.0, (a, b) => a + b) : c.w - widths[5];
    void cells(List<String> texts, Face face, PaperColor color, {required bool figures}) {
      for (final (k, t) in texts.indexed) {
        p.text(
          t,
          left(k),
          y + pad,
          face,
          size,
          color,
          figures: figures,
          align: TextAlignment.center,
          boxWidth: widths[k],
          shrink: true,
        );
      }
    }

    cells(TwelveSeconds.lineHeads, Face.semibold, st.textSecondary, figures: false);
    for (final s in const [0, 3, 6, 9, 12]) {
      final label = s == 12 ? '12 s' : '$s';
      final w = p.width(label, Face.semibold, size, figures: true);
      p.text(label, lineX + lineW * s / 12 - w / 2, y + pad, Face.semibold, size, st.textSecondary, figures: true);
    }
    y += rowH;
    for (final l in lines) {
      p.line(0, y, c.w, y, st.border, 0.5);
      cells(l.cells, Face.regular, st.text, figures: true);
      final mid = y + rowH / 2;
      p.line(lineX, mid, lineX + lineW, mid, st.border, 0.7);
      final call = l.call;
      if (call != null) {
        final shot = math.min(TwelveSeconds.window, l.shot ?? call);
        final x0 = lineX + lineW * call / TwelveSeconds.window;
        final w = math.max(3.0, lineW * (shot - call) / TwelveSeconds.window);
        final color = switch (l.result) {
          TargetResult.hitFirst => st.first,
          TargetResult.hitSecond => st.second,
          TargetResult.lost => st.lost,
          null => st.textMuted,
        };
        p.rect(x0, mid - 3.5, w, 7, color);
      }
      y += rowH;
    }
    y += BWMetrics.s2 + BWMetrics.s1;
    final lineSize = c.fs(BWTextSize.caption);
    for (final line in TwelveSeconds.report([round]).summary) {
      y += p.paragraph(line, 0, y, line.startsWith('Best') ? Face.semibold : Face.regular, lineSize, st.text, c.w) + 3;
    }
    return y - 3;
  }

  static double _chart(BlockCanvas c, double y, TwelveSecondsReport r, double chartH, PaperColor tint) {
    final p = c.p, st = c.st;
    final axisSize = c.fs(BWTextSize.caption2);
    final lineH = p.lineHeight(Face.regular, axisSize);
    final most = r.tallestBand;
    final step = math.max(1, (most / 4).ceil());
    final top = math.max(step, (most / step).ceil() * step);
    final axisW = p.width('$top', Face.regular, axisSize, figures: true) + BWMetrics.s2;
    final rightPad = p.width('12', Face.regular, axisSize, figures: true) / 2;
    final topH = p.lineHeight(Face.semibold, axisSize) + BWMetrics.s1;
    final bottomH = 2 * (lineH + BWMetrics.s1);
    final plotTop = y + topH, plotH = chartH - topH - bottomH, plotW = c.w - axisW - rightPad;
    final band = plotW / TwelveSeconds.bandCount;
    double x(double seconds) => axisW + plotW * seconds / TwelveSeconds.window;

    final best = r.best;
    if (best != null) p.rect(x(r.bands[best].from.toDouble()), y, band, topH + plotH, tint);
    for (var tick = 0; tick <= top; tick += step) {
      final ty = plotTop + plotH * (1 - tick / top);
      p
        ..line(axisW, ty, axisW + plotW, ty, st.border, 0.6)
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
    for (var s = 0; s <= TwelveSeconds.bandCount; s++) {
      final sx = x(s.toDouble());
      p
        ..line(sx, plotTop, sx, plotTop + plotH, st.border, 0.4)
        ..text(
          '$s',
          sx - band / 2,
          plotTop + plotH + BWMetrics.s1,
          Face.regular,
          axisSize,
          st.textMuted,
          figures: true,
          align: TextAlignment.center,
          boxWidth: band,
        );
    }
    for (final b in r.bands) {
      if (b.targets == 0) continue;
      final bx = x(b.from + 0.12), bw = band * 0.76;
      var base = plotTop + plotH;
      for (final (n, color) in [(b.hitFirst, st.first), (b.hitSecond, st.second), (b.lost, st.lost)]) {
        if (n == 0) continue;
        final h = plotH * n / top;
        base -= h;
        p.rect(bx, base, bw, h, color);
      }
      p.text(
        TwelveSeconds.percent(b.hits, b.targets).replaceAll(' ', ''),
        x(b.from.toDouble()),
        base - topH,
        Face.semibold,
        axisSize,
        st.text,
        figures: true,
        align: TextAlignment.center,
        boxWidth: band,
      );
    }
    final call = r.meanCall, shot = r.meanShot;
    if (call != null) p.line(x(call), plotTop, x(call), plotTop + plotH, st.ink, 1.5);
    if (shot != null) {
      // a dashed line: 4 on, 3 off
      for (var dy = 0.0; dy < plotH; dy += 7) {
        p.line(x(shot), plotTop + dy, x(shot), plotTop + math.min(plotH, dy + 4), st.textMuted, 1.5);
      }
    }
    p.text(
      'seconds after the tap on 12 Seconds',
      0,
      plotTop + plotH + BWMetrics.s1 + lineH + BWMetrics.s1,
      Face.regular,
      axisSize,
      st.textMuted,
      align: TextAlignment.trailing,
      boxWidth: c.w,
    );
    return y + chartH;
  }

  static double _table(BlockCanvas c, double top, TwelveSecondsReport r, bool paper, PaperColor tint) {
    final p = c.p, st = c.st;
    const heads = ['Call', 'Targets', '1st', '2nd', 'Lost', 'Hit'];
    // the first column is wider: it holds "2 to 3 s  (best)"
    final firstW = c.w * 0.3, col = (c.w - firstW) / (heads.length - 1);
    double left(int k) => k == 0 ? 0 : firstW + col * (k - 1);
    double wide(int k) => k == 0 ? firstW : col;
    final headSize = c.fs(BWTextSize.caption), cellSize = c.fs(paper ? BWTextSize.caption2 : BWTextSize.caption);
    var y = top + 4;
    for (final (i, h) in heads.indexed) {
      p.text(h, left(i), y, Face.semibold, headSize, st.textSecondary, align: TextAlignment.center, boxWidth: wide(i));
    }
    y += p.lineHeight(Face.semibold, headSize) + 4;
    final pad = paper ? 1.5 : 3.0;
    final rowH = p.lineHeight(Face.semibold, cellSize) + 2 * pad;
    for (final (i, b) in r.bands.indexed) {
      if (b.targets == 0) continue;
      final isBest = r.best == i;
      if (isBest) p.rect(0, y, c.w, rowH, tint);
      p.line(0, y, c.w, y, st.border, 0.5);
      final cells = [
        isBest ? '${b.label}  (best)' : b.label,
        '${b.targets}',
        '${b.hitFirst}',
        '${b.hitSecond}',
        '${b.lost}',
        TwelveSeconds.percent(b.hits, b.targets),
      ];
      for (final (k, t) in cells.indexed) {
        final bold = isBest && (k == 0 || k == cells.length - 1);
        p.text(
          t,
          left(k),
          y + pad,
          bold ? Face.semibold : Face.regular,
          cellSize,
          st.text,
          figures: k > 0,
          align: TextAlignment.center,
          boxWidth: wide(k),
        );
      }
      y += rowH;
    }
    return y;
  }
}

/// What the 12 Seconds PDF needs: the figures, who, and which rounds.
final class TwelveSecondsPDFInput {
  /// The input of one report.
  TwelveSecondsPDFInput({required this.report, required this.shooter, required this.scopeTitle, DateTime? made})
    : made = made ?? DateTime.now();

  /// The figures.
  final TwelveSecondsReport report;

  /// The shooter's name.
  final String shooter;

  /// "All rounds · 15 rounds".
  final String scopeTitle;

  /// When the report was made.
  final DateTime made;
}

/// The 12 Seconds report as a one-page A4 PDF with vector text (ADR-031). A document of its own, beside the
/// Analysis PDF.
final class TwelveSecondsPDFExporter extends DocumentExporter<TwelveSecondsPDFInput> {
  /// An exporter.
  const TwelveSecondsPDFExporter({required this.appVersion, required this.assets});

  /// Written on the page.
  final String appVersion;

  /// Fonts and logo.
  final ReportAssets assets;

  @override
  ExportFormat get format => ExportFormat.pdf;

  @override
  String filename(TwelveSecondsPDFInput input) {
    final d = input.made.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${AppConstants.exportName}-12-seconds-'
        '${d.year.toString().padLeft(4, '0')}${two(d.month)}${two(d.day)}-${two(d.hour)}${two(d.minute)}.pdf';
  }

  /// Brand band, shooter, rounds covered, date made.
  double _title(Painter p, TwelveSecondsPDFInput input) => _paperTitle(
    p,
    appVersion: appVersion,
    subtitle: 'Call and shot report',
    shooter: input.shooter,
    lines: [input.scopeTitle],
    made: input.made,
  );

  /// The report as pages (one).
  List<ReportPage> pages(TwelveSecondsPDFInput input) =>
      _paperPages(TwelveSecondsBlocks.block(input.report), assets, appVersion, (p) => _title(p, input));

  @override
  Uint8List data(TwelveSecondsPDFInput input) {
    if (input.report.isEmpty) throw ExportError.nothingToExport;
    return PdfRenderer.render(
      pages(input),
      assets,
      PdfInfo(
        title: '${AppConstants.displayName} 12 Seconds ${input.shooter}',
        creator: '${AppConstants.displayName} $appVersion',
      ),
    );
  }
}

/// The head of both 12 Seconds PDFs: brand band, shooter, the [lines] under the name (the first one bold), date made.
double _paperTitle(
  Painter p, {
  required String appVersion,
  required String subtitle,
  required String shooter,
  required List<String> lines,
  required DateTime made,
}) {
  const bandH = 70.0, margin = ReportPages.margin;
  p.rect(0, 0, ReportPages.pageW, bandH, Paper.brand);
  final soft = Paper.white.over(Paper.brand, 0.75);
  final h1 = p.lineHeight(Face.numeric, 30), h2 = p.lineHeight(Face.regular, 9);
  final r1 = p.lineHeight(Face.numeric, 22);
  const logoH = 56.0;
  final hasLogo = p.logoTile(margin, (bandH - logoH) / 2, logoH) != null;
  if (!hasLogo) {
    p
      ..text(AppConstants.displayName, margin, (bandH - h1 - 2 - h2) / 2, Face.numeric, 30, Paper.white, tracking: 1.5)
      ..text('Ver $appVersion  ·  Olympic Trap', margin, (bandH - h1 - 2 - h2) / 2 + h1 + 2, Face.regular, 9, soft);
  }
  p
    ..text(
      '12 SECONDS',
      margin,
      (bandH - r1 - 2 - h2) / 2,
      Face.numeric,
      22,
      Paper.white,
      tracking: 1,
      align: TextAlignment.trailing,
      boxWidth: ReportPages.width,
    )
    ..text(
      hasLogo ? '$subtitle  ·  Ver $appVersion' : subtitle,
      margin,
      (bandH - r1 - 2 - h2) / 2 + r1 + 2,
      Face.regular,
      9,
      soft,
      align: TextAlignment.trailing,
      boxWidth: ReportPages.width,
    );
  var y = bandH + 14;
  y += p.text(
    shooter.isEmpty ? 'Shooter' : shooter,
    margin,
    y,
    Face.numeric,
    26,
    Paper.ink,
    boxWidth: ReportPages.width,
    shrink: true,
  );
  for (final (k, line) in lines.indexed) {
    y += 3;
    y += k == 0
        ? p.paragraph(line, margin, y, Face.semibold, 11, Paper.ink, ReportPages.width)
        : p.paragraph(line, margin, y, Face.regular, 9.5, Paper.muted, ReportPages.width);
  }
  y += 3;
  y += p.text('Made ${ReportPages.madeText(made)}', margin, y, Face.regular, 9.5, Paper.muted);
  return y + 4;
}

/// The card and the line on how the time is taken, on one A4 page under [head].
List<ReportPage> _paperPages(
  ReportBlock card,
  ReportAssets assets,
  String appVersion,
  double Function(Painter p) head,
) {
  double method(Painter p) =>
      p.paragraph(TwelveSecondsBlocks.method, 0, 0, Face.regular, 8.5, Paper.muted, ReportPages.width);
  return ReportPages.pack(
    blocks: [
      ReportPages.measured(card, assets),
      PagedBlock(height: method(Painter(assets, measureOnly: true)), isBand: false, draw: method),
    ],
    assets: assets,
    firstHead: head,
    laterHead: head,
    footerText: (n, of) => '${AppConstants.displayName} Ver $appVersion  ·  Page $n of $of',
  );
}

/// One round's 12 Seconds shot record as a one-page A4 PDF (ADR-031): a line per target with its call and 1st shot
/// on the 12 s after the tap, then the round's summary. A document of its own, beside the scorecard, which is not
/// changed.
final class TwelveSecondsRoundPDFExporter extends DocumentExporter<Round> {
  /// An exporter.
  TwelveSecondsRoundPDFExporter({required this.appVersion, required this.assets, DateTime? made})
    : made = made ?? DateTime.now();

  /// Written on the page.
  final String appVersion;

  /// Fonts and logo.
  final ReportAssets assets;

  /// When the report was made.
  final DateTime made;

  @override
  ExportFormat get format => ExportFormat.pdf;

  @override
  String filename(Round input) => '${Exporters.reportBase(input)}-12-seconds.pdf';

  /// The lines under the shooter's name: the round's title, then date, time, range, scheme and type.
  static List<String> details(Round r) => [
    if (r.displayTitle.isNotEmpty) r.displayTitle,
    [r.date, r.startTime, r.place, 'Scheme ${r.scheme}', r.type].where((s) => s.isNotEmpty).join(' · '),
  ];

  /// The report as pages (one).
  List<ReportPage> pages(Round r) => _paperPages(
    ReportBlock.card((c) => TwelveSecondsBlocks.record(c, r)),
    assets,
    appVersion,
    (p) => _paperTitle(
      p,
      appVersion: appVersion,
      subtitle: 'Shot record',
      shooter: r.shooter,
      lines: details(r),
      made: made,
    ),
  );

  @override
  Uint8List data(Round input) {
    if (!TwelveSeconds.hasTimes(input)) throw ExportError.nothingToExport;
    return PdfRenderer.render(
      pages(input),
      assets,
      PdfInfo(
        title: '${AppConstants.displayName} 12 Seconds shot record ${input.shooter}',
        creator: '${AppConstants.displayName} $appVersion',
      ),
    );
  }
}
