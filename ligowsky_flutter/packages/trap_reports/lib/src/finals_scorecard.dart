// Port of the scorecard half of Packages/TrapReports/Sources/TrapReports/FinalsScorecard.swift
// (`FinalsScorecardView`, `FinalsPDFExporter`). The analysis half is `finals_analysis_pdf.dart`.

import 'dart:typed_data';

import 'package:trap_core/trap_core.dart';

import 'exporter.dart';
import 'page.dart';
import 'pdf_render.dart';
import 'scorecard.dart';

/// A4 Finals scorecard: header band, shooter and result, details, the 30 targets in stages, footer.
abstract final class FinalsScorecard {
  static const double _margin = 30;

  /// Stages reached: 1–10, 11–15 … up to the last target shot (at least the first stage), as (first, end) with
  /// `first` 0-based and `end` exclusive.
  static List<(int, int)> stages(FinalsRound f) {
    const ends = [0, ...FinalsRound.stageEnds];
    final last = f.shot < 1 ? 1 : f.shot;
    return [
      for (var k = 1; k < ends.length; k++)
        if (ends[k - 1] < last) (ends[k - 1], ends[k]),
    ];
  }

  /// The scorecard of [f] as one page. [today] is the date in the footer ("yyyy-MM-dd").
  static ReportPage page({
    required FinalsRound f,
    required String appVersion,
    required ReportAssets assets,
    String? today,
  }) {
    final p = Painter(assets);
    const pageW = ReportPage.a4Width, pageH = ReportPage.a4Height;
    const contentW = pageW - 2 * _margin;
    p.rect(0, 0, pageW, pageH, Paper.white);

    // header band
    const headerH = 68.0;
    p.rect(0, 0, pageW, headerH, Paper.brand);
    const logoH = 54.0;
    if (p.logoTile(_margin, (headerH - logoH) / 2, logoH) != null) {
      // the logo on the left, the title and the version on the right, as on the round's scorecard
      final r1 = p.lineHeight(Face.numeric, 22), h2 = p.lineHeight(Face.regular, 9);
      final top = (headerH - (r1 + 2 + h2)) / 2;
      p
        ..text(
          'FINAL',
          _margin,
          top,
          Face.numeric,
          22,
          Paper.white,
          tracking: 1,
          align: TextAlignment.trailing,
          boxWidth: contentW,
        )
        ..text(
          'Ver $appVersion  ·  Olympic Trap',
          _margin,
          top + r1 + 2,
          Face.regular,
          9,
          Paper.white.over(Paper.brand, 0.75),
          align: TextAlignment.trailing,
          boxWidth: contentW,
        );
    } else {
      final h1 = p.lineHeight(Face.numeric, 30), h2 = p.lineHeight(Face.regular, 9);
      final top = (headerH - (h1 + 2 + h2)) / 2;
      p
        ..text(AppConstants.displayName, _margin, top, Face.numeric, 30, Paper.white, tracking: 1.5)
        ..text(
          'Ver $appVersion  ·  Olympic Trap',
          _margin,
          top + h1 + 2,
          Face.regular,
          9,
          Paper.white.over(Paper.brand, 0.75),
        )
        ..text(
          'FINAL',
          _margin,
          (headerH - p.lineHeight(Face.numeric, 22)) / 2,
          Face.numeric,
          22,
          Paper.white,
          tracking: 1,
          align: TextAlignment.trailing,
          boxWidth: contentW,
        );
    }

    var y = headerH + 18;

    // shooter and result, on the first line's baseline
    {
      final score = '${f.hits}/${f.shot}';
      final scoreW = p.width(score, Face.numeric, 40);
      final position = f.finish?.position ?? 'In progress';
      final rightW = scoreW > p.width(position, Face.semibold, 11) ? scoreW : p.width(position, Face.semibold, 11);
      final leftW = contentW - rightW - 8;
      final nameTop = y + assets.font(Face.numeric).ascentAt(40) - assets.font(Face.numeric).ascentAt(26);
      var ly = nameTop;
      ly += p.text(
        f.shooter.isEmpty ? 'Shooter' : f.shooter,
        _margin,
        ly,
        Face.numeric,
        26,
        Paper.ink,
        boxWidth: leftW,
        shrink: true,
      );
      ly += 3;
      ly += p.text(f.displayTitle, _margin, ly, Face.semibold, 10, Paper.ink, boxWidth: leftW, shrink: true);
      ly += 3;
      final field = f.field;
      ly += p.paragraph(
        [
          f.place,
          if (field != null) 'Field $field',
          'Scheme ${f.scheme}',
          'Starting station ${f.startPosition}',
        ].where((s) => s.isNotEmpty).join(' · '),
        _margin,
        ly,
        Face.regular,
        9.5,
        Paper.muted,
        leftW,
      );
      final conditions = Scorecard.finalConditions(f);
      if (conditions.isNotEmpty) {
        ly += 3;
        ly += p.paragraph(conditions, _margin, ly, Face.regular, 9.5, Paper.muted, leftW);
      }
      var ry = y;
      ry += p.text(
        score,
        _margin,
        ry,
        Face.numeric,
        40,
        Paper.ink,
        figures: true,
        align: TextAlignment.trailing,
        boxWidth: contentW,
      );
      ry += 2;
      ry += p.text(
        position,
        _margin,
        ry,
        Face.semibold,
        11,
        Paper.ink,
        align: TextAlignment.trailing,
        boxWidth: contentW,
      );
      y = ly > ry ? ly : ry;
    }

    // the targets, stage by stage
    for (final (first, end) in stages(f)) {
      y += 14;
      const pad = 10.0, boxW = 30.0, boxH = 18.0, gap = 4.0;
      final headH = p.lineHeight(Face.semibold, 9), smallH = p.lineHeight(Face.regular, 7);
      final cardH = pad + headH + 6 + smallH + 2 + boxH + 2 + smallH + pad;
      p.outline(_margin, y, contentW, cardH, Paper.line, 1);
      p.text(
        'Targets ${first + 1}–$end  ·  ${f.hitsThrough(end) - f.hitsThrough(first)} hit',
        _margin + pad,
        y + pad,
        Face.semibold,
        9,
        Paper.muted,
      );
      final top = y + pad + headH + 6;
      for (var i = first; i < end; i++) {
        final x = _margin + pad + (i - first) * (boxW + gap);
        final r = f.results[i];
        p
          ..text(
            '${i + 1}',
            x,
            top,
            Face.regular,
            7,
            Paper.muted,
            figures: true,
            align: TextAlignment.center,
            boxWidth: boxW,
          )
          ..rect(x, top + smallH + 2, boxW, boxH, r == null ? Paper.band : (r ? Paper.first : Paper.lost), corner: 3)
          ..text(
            '${f.station(i)} ${f.direction(i).rawValue}',
            x,
            top + smallH + 2 + boxH + 2,
            Face.regular,
            7,
            Paper.muted,
            align: TextAlignment.center,
            boxWidth: boxW,
          );
      }
      y += cardH;
    }
    y += 14;
    p.paragraph(
      'One shot per target. Green hit, red lost. Under each box: station and direction '
      '(R right, S straight, L left).',
      _margin,
      y,
      Face.regular,
      8.5,
      Paper.muted,
      contentW,
    );

    final day = today ?? DateText.day(DateTime.now());
    p.text(
      'Created with ${AppConstants.displayName} Ver $appVersion  ·  $day',
      0,
      pageH - 10 - p.lineHeight(Face.regular, 8),
      Face.regular,
      8,
      Paper.muted,
      align: TextAlignment.center,
      boxWidth: pageW,
    );
    return ReportPage(pageW, pageH, p.ops);
  }
}

/// The Finals scorecard as a vector PDF.
final class FinalsPDFExporter extends DocumentExporter<FinalsRound> {
  /// An exporter.
  const FinalsPDFExporter({required this.appVersion, required this.assets, this.today});

  /// Written on the page.
  final String appVersion;

  /// Fonts and logo.
  final ReportAssets assets;

  /// The footer's date; today when null.
  final String? today;

  @override
  ExportFormat get format => ExportFormat.pdf;

  @override
  String filename(FinalsRound input) =>
      '${AppConstants.exportName}-${input.displayTitle.isEmpty ? input.date : input.displayTitle}-final.pdf';

  @override
  Uint8List data(FinalsRound input) {
    if (input.shot <= 0) throw ExportError.nothingToExport;
    return PdfRenderer.render(
      [FinalsScorecard.page(f: input, appVersion: appVersion, assets: assets, today: today)],
      assets,
      PdfInfo(
        title: '${AppConstants.displayName} final ${input.displayTitle}',
        creator: '${AppConstants.displayName} $appVersion',
      ),
    );
  }
}
