// Port of Packages/TrapReports/Sources/TrapReports/FinalsAnalysisView.swift and of the analysis half of
// FinalsScorecard.swift (`FinalsAnalysisPDFInput`, `FinalsAnalysisPDFExporter`).

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:trap_core/trap_core.dart';
import 'package:trap_design/trap_design.dart' show BW, BWMetrics, BWTextSize;

import 'analysis_pdf.dart';
import 'exporter.dart';
import 'page.dart';
import 'pdf_render.dart';
import 'report_blocks.dart';

/// Analysis of one final or of all finals, at whatever stage they ended. Hit (green) and lost (red) only: a final
/// has one shot per target. Kept apart from the 25-target analysis.
abstract final class FinalsAnalysisBlocks {
  /// Medal colours, then blues and greys for the eliminated places (the slices of the finishes ring).
  static PaperColor finishColor(String label, PaperColor fallback) => switch (label) {
    'Gold' => const PaperColor(0xD4A017),
    'Silver' => const PaperColor(0xA8A9AD),
    'Bronze' => const PaperColor(0xB0703A),
    '4th' => PaperColor.of(BW.brandBlueDeep),
    '5th–6th' => PaperColor.of(BW.brandBlue),
    '7th–8th' => const PaperColor(0x8CC9DE),
    _ => fallback,
  };

  /// The pieces of the analysis, in order: tiles, the hit ring, the finishes (several finals), stage, direction,
  /// station and trap bars, findings.
  static List<ReportBlock> blocks(FinalsAnalysis a) {
    const hitLost = ['Hit', 'Lost'];
    ReportBlock? card(String title, String? note, List<SplitRow> rows, double labelWidth) {
      if (rows.isEmpty) return null;
      BlockDraw part(int from, int to) =>
          (c) => Blocks.splitBars(
            c,
            title,
            note,
            rows,
            labelWidth: labelWidth,
            sub: (split) => '${split.hits}/${split.targets}',
            legendLabels: hitLost,
            legendColors: [c.st.first, c.st.lost],
            from: from,
            to: to,
          );
      return ReportBlock.card(part(0, rows.length), rows: (count: rows.length, part: part));
    }

    return [
      ReportBlock.tiles([
        ReportTile('Hit', '${a.hits}/${a.shot}', a.finals == 1 ? 'this final' : '${a.finals} finals'),
        ReportTile('Hit rate', a.hitText, 'one shot per target'),
        ReportTile('Longest run', '${a.longestRun}', 'hits without a miss'),
        ReportTile('Lost', '${a.shot - a.hits}', a.lostTargets.isEmpty ? 'targets' : 'T${a.lostTargets.join(', T')}'),
      ]),
      ReportBlock.card(
        (c) => Blocks.ring(
          c,
          ResultSplit(first: a.hits, lost: a.shot - a.hits),
          title: 'Hit and lost',
          firstLabel: 'Hit',
        ),
      ),
      if (a.finals > 1) ...[
        ReportBlock.card(
          (c) => Blocks.countRing(
            c,
            'Where your finals ended',
            [for (final f in a.finishes) (f.label, f.count, finishColor(f.label, c.st.textMuted))],
            centre: '${a.finals}',
            under: a.finals == 1 ? 'final' : 'finals',
          ),
        ),
        ReportBlock.card((c) => _finishes(c, a)),
      ],
      ?card('Stage by stage', 'Each stage of the final the shooter reached.', a.stages, 120),
      ?card('By direction', null, a.byDirection, 90),
      ?card('By station', null, a.byStation, 90),
      ?card('By trap', 'Weakest first. Angle and height at 10 m.', a.byTrap, 120),
      if (a.findings.isNotEmpty) ReportBlock.card((c) => Blocks.findings(c, a.findings)),
    ];
  }

  /// How often each place was reached: a count over its name, side by side.
  static double _finishes(BlockCanvas c, FinalsAnalysis a) {
    final p = c.p, st = c.st;
    final y = Blocks.sectionLabel(c, 0, 'Finishes') + BWMetrics.s2;
    if (a.finishes.isEmpty) return y;
    final valueSize = BWTextSize.title.size * 1.25 + 4, nameSize = c.fs(BWTextSize.caption);
    final n = a.finishes.length;
    final tileW = (c.w - (n - 1) * BWMetrics.s2) / n;
    final tileH = 2 * BWMetrics.s2 + p.lineHeight(Face.numeric, valueSize) + 2 + p.lineHeight(Face.semibold, nameSize);
    for (final (i, f) in a.finishes.indexed) {
      final x = i * (tileW + BWMetrics.s2);
      final nameColor = switch (f.label) {
        'Gold' => st.gold,
        'Silver' || 'Bronze' => st.text,
        _ => st.textSecondary,
      };
      p
        ..rect(x, y, tileW, tileH, st.surfaceAlt, corner: BWMetrics.radiusXS)
        ..text(
          '${f.count}',
          x,
          y + BWMetrics.s2,
          Face.numeric,
          valueSize,
          st.ink,
          figures: true,
          align: TextAlignment.center,
          boxWidth: tileW,
          shrink: true,
        )
        ..text(
          f.label,
          x + 2,
          y + BWMetrics.s2 + p.lineHeight(Face.numeric, valueSize) + 2,
          Face.semibold,
          nameSize,
          nameColor,
          align: TextAlignment.center,
          boxWidth: math.max(1, tileW - 4),
          shrink: true,
        );
    }
    return y + tileH;
  }
}

/// What the Finals analysis PDF needs.
final class FinalsAnalysisPDFInput {
  /// The input of one report.
  FinalsAnalysisPDFInput({required this.finals, required this.shooter, required this.scopeTitle, DateTime? made})
    : made = made ?? DateTime.now();

  /// The finals covered.
  final List<FinalsRound> finals;

  /// The shooter's name.
  final String shooter;

  /// "All finals", "Finals at Kongunadu (KRC)".
  final String scopeTitle;

  /// When the report was made.
  final DateTime made;
}

/// The Finals analysis (rings, stages, direction, station, trap, findings) as an A4 PDF, a band on top of each page
/// and page numbers below.
///
/// Swift lays the whole analysis out as one tall view and cuts it into page-high slices, wherever the cut falls.
/// Here the cards are packed onto pages whole, as in the Analysis PDF: same cards, same order. A card taller than a
/// page (BY TRAP with many traps) runs on to the next page between two rows, its head repeated; no row is cut.
final class FinalsAnalysisPDFExporter extends DocumentExporter<FinalsAnalysisPDFInput> {
  /// An exporter.
  const FinalsAnalysisPDFExporter({required this.appVersion, required this.assets});

  /// Written on every page.
  final String appVersion;

  /// Fonts and logo.
  final ReportAssets assets;

  @override
  ExportFormat get format => ExportFormat.pdf;

  @override
  String filename(FinalsAnalysisPDFInput input) =>
      '${AppConstants.exportName}-finals-analysis-${DateText.day(input.made)}.pdf';

  double _head(Painter p, FinalsAnalysisPDFInput input) {
    const bandH = 76.0, margin = ReportPages.margin;
    p.rect(0, 0, ReportPages.pageW, bandH, Paper.brand);
    final h1 = p.lineHeight(Face.numeric, 24), h2 = p.lineHeight(Face.regular, 9);
    final top = (bandH - h1 - 2 - h2) / 2;
    const logoH = 58.0;
    // the logo on the left; the line under the title then sits on the right, beside the logo
    final tileW = p.logoTile(margin, (bandH - logoH) / 2, logoH);
    if (tileW == null) p.text(AppConstants.displayName, margin, top, Face.numeric, 24, Paper.white, tracking: 1.5);
    final lineX = tileW == null ? margin : margin + tileW + 12;
    p
      ..text(
        'FINALS ANALYSIS',
        margin,
        top + (h1 - p.lineHeight(Face.numeric, 18)) / 2,
        Face.numeric,
        18,
        Paper.white,
        tracking: 1,
        align: TextAlignment.trailing,
        boxWidth: ReportPages.width,
      )
      ..text(
        '${input.shooter.isEmpty ? 'Shooter' : input.shooter}  ·  ${input.scopeTitle}  ·  '
        'made ${DateText.day(input.made)}',
        lineX,
        top + h1 + 2,
        Face.regular,
        9,
        Paper.white.over(Paper.brand, 0.85),
        align: tileW == null ? TextAlignment.leading : TextAlignment.trailing,
        boxWidth: ReportPages.width - (lineX - margin),
        shrink: true,
      );
    return bandH + 20 - ReportPages.gap;
  }

  /// The report as pages.
  List<ReportPage> pages(FinalsAnalysisPDFInput input) => ReportPages.pack(
    blocks: [
      for (final b in FinalsAnalysisBlocks.blocks(FinalsAnalysis(input.finals))) ReportPages.measured(b, assets),
    ],
    assets: assets,
    firstHead: (p) => _head(p, input),
    laterHead: (p) => _head(p, input),
    footerText: (n, of) => '${AppConstants.displayName} Ver $appVersion  ·  Page $n of $of',
  );

  @override
  Uint8List data(FinalsAnalysisPDFInput input) {
    if (!input.finals.any((f) => f.shot > 0)) throw ExportError.nothingToExport;
    return PdfRenderer.render(
      pages(input),
      assets,
      PdfInfo(title: '${AppConstants.displayName} finals analysis', creator: '${AppConstants.displayName} $appVersion'),
    );
  }
}
