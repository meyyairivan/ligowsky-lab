// Port of Packages/TrapReports/Sources/TrapReports/ScorecardView.swift and ScorecardExporters.swift.
//
// Swift draws the page as a SwiftUI view; here the same page is written as drawing steps (`page.dart`), in the same
// order and with the same sizes, and rendered to PNG and to vector PDF from those steps.

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:trap_core/trap_core.dart';

import 'canvas_render.dart';
import 'exporter.dart';
import 'page.dart';
import 'pdf_render.dart';

/// The A4 scorecard (595 × 842 pt), same content and order as the 7.0.7 report: header band, shooter and gun,
/// score, details band, 25-target strip, counts, target table with average rows per result, footer. Brand blue,
/// Inter and Bebas Neue on a white page.
abstract final class Scorecard {
  /// Column widths of the target table. With the 7 pt gaps they fill the 523 pt inside the table when timing and
  /// break distance are shown.
  static const double _wNumber = 20, _wStation = 28, _wDirection = 26, _wTrap = 34;
  static const double _wAngle = 40, _wHeight = 45, _wResult = 86, _wShot = 58, _wBreak = 58, _gap = 7;
  static const double _margin = 30;

  /// "1st barrel", "2nd barrel", "Miss".
  static String resultName(TargetResult r) => switch (r) {
    TargetResult.hitFirst => '1st barrel',
    TargetResult.hitSecond => '2nd barrel',
    TargetResult.lost => 'Miss',
  };

  /// "Sun, 24°C, 55% humidity, light wind" (the report's condition line).
  static String conditions(Round r) {
    final bits = <String>[];
    final sky = Sky.fromRaw(r.sky), wind = Wind.fromRaw(r.wind);
    final t = r.temperature, h = r.humidity;
    if (sky != null) bits.add(sky.displayName);
    if (t != null) bits.add('${t.truncate()}°C');
    if (h != null) bits.add('${h.truncate()}% humidity');
    if (wind != null) bits.add('${wind.displayName.toLowerCase()} wind');
    return bits.join(', ');
  }

  static PaperColor _color(TargetResult? r) => switch (r) {
    TargetResult.hitFirst => Paper.first,
    TargetResult.hitSecond => Paper.second,
    TargetResult.lost => Paper.lost,
    null => Paper.line,
  };

  static int _towards(Direction d) => switch (d) {
    Direction.left => -1,
    Direction.straight => 0,
    Direction.right => 1,
  };

  /// The scorecard of [round] as one page. [today] is the date in the footer ("yyyy-MM-dd").
  static ReportPage page({
    required Round round,
    required BreakDistanceModel breakModel,
    required String appVersion,
    required ReportAssets assets,
    String? today,
  }) {
    final p = Painter(assets);
    const pageW = ReportPage.a4Width, pageH = ReportPage.a4Height;
    final timing = [
      for (var i = 0; i < Round.targetCount; i++) round.firstShot[i] != null || round.secondShot[i] != null,
    ].any((t) => t);
    final showBreak = timing && breakModel.settings.enabled;
    // shot times are shown from clay release (ADR-026); break distances use `round`
    final shown = round.fromRelease(delayMs: breakModel.settings.releaseDelayMs);
    final delayMs = breakModel.settings.releaseDelayMs.round();
    final counts = round.counts;
    final resultRows = [
      (Paper.first, '${counts.hitFirst} first barrel', TargetResult.hitFirst, counts.hitFirst),
      (Paper.second, '${counts.hitSecond} second barrel', TargetResult.hitSecond, counts.hitSecond),
      (Paper.lost, '${counts.lost} miss', TargetResult.lost, counts.lost),
    ];

    p.rect(0, 0, pageW, pageH, Paper.white);

    // header band
    const headerH = 62.0;
    p.rect(0, 0, pageW, headerH, Paper.brand);
    const logoH = 50.0;
    if (p.logoTile(_margin, (headerH - logoH) / 2, logoH) == null) {
      final h = p.lineHeight(Face.numeric, 30);
      p.text(AppConstants.displayName, _margin, (headerH - h) / 2, Face.numeric, 30, Paper.white, tracking: 1.5);
    }
    {
      final h1 = p.lineHeight(Face.numeric, 20), h2 = p.lineHeight(Face.regular, 9);
      final top = (headerH - (h1 + 2 + h2)) / 2;
      const boxW = 260.0;
      p
        ..text(
          'SCORECARD',
          pageW - _margin - boxW,
          top,
          Face.numeric,
          20,
          Paper.white,
          tracking: 1,
          align: TextAlignment.trailing,
          boxWidth: boxW,
        )
        ..text(
          'Ver $appVersion  ·  Olympic Trap',
          pageW - _margin - boxW,
          top + h1 + 2,
          Face.regular,
          9,
          Paper.white.over(Paper.brand, 0.7),
          align: TextAlignment.trailing,
          boxWidth: boxW,
        );
    }

    const contentW = pageW - 2 * _margin;
    var y = headerH + 14;

    // shooter, gun, result ring, score
    {
      final total = resultRows.fold(0, (sum, r) => sum + r.$4);
      var legendW = 0.0;
      for (final r in resultRows) {
        final pct = total > 0 ? '${(r.$4 * 100 / total).round()}%' : '';
        legendW = math.max(
          legendW,
          6 + 4 + p.width(resultName(r.$3), Face.regular, 8) + 4 + p.width(pct, Face.semibold, 8, figures: true),
        );
      }
      final pieW = total > 0 ? 58 + 10 + legendW : 0.0;
      final sideW = (contentW - pieW - (total > 0 ? 16 : 8)) / 2;
      var ly = y;
      ly += p.text(
        round.shooter.isEmpty ? 'Shooter' : round.shooter,
        _margin,
        ly,
        Face.semibold,
        22,
        Paper.ink,
        boxWidth: sideW,
        shrink: true,
      );
      ly += 3;
      ly += p.paragraph(
        [round.weapon, round.ammo].where((s) => s.isNotEmpty).join('  ·  '),
        _margin,
        ly,
        Face.regular,
        10,
        Paper.muted,
        sideW,
      );
      if (round.choke1.isNotEmpty || round.choke2.isNotEmpty) {
        ly += 3;
        ly += p.paragraph(
          'Choke   1st barrel: ${round.choke1.isEmpty ? '–' : round.choke1}    '
          '2nd barrel: ${round.choke2.isEmpty ? '–' : round.choke2}',
          _margin,
          ly,
          Face.regular,
          10,
          Paper.muted,
          sideW,
        );
      }
      if (total > 0) {
        // a little right of centre, without taking width from the gun and choke lines
        final px = _margin + sideW + 8 + 50;
        const r = 29.0;
        var from = 0.0;
        for (final row in resultRows) {
          final to = from + 2 * math.pi * row.$4 / total;
          p.sector(px + r, y + r, r, r * 0.55, from, to, row.$1);
          from = to;
        }
        final rowH = p.lineHeight(Face.regular, 8);
        var legendY = y + (58 - (3 * rowH + 2 * 3)) / 2;
        for (final row in resultRows) {
          final lx = px + 58 + 10;
          p.dot(lx + 3, legendY + rowH / 2, 3, row.$1);
          final name = resultName(row.$3);
          p
            ..text(name, lx + 10, legendY, Face.regular, 8, Paper.muted)
            ..text(
              '${(row.$4 * 100 / total).round()}%',
              lx + 10 + p.width(name, Face.regular, 8) + 4,
              legendY,
              Face.semibold,
              8,
              Paper.ink,
              figures: true,
            );
          legendY += rowH + 3;
        }
      }
      // the score, with "/25" on its baseline
      final scoreText = '${round.score}';
      final slashW = p.width('/25', Face.numeric, 20);
      final scoreW = p.width(scoreText, Face.numeric, 56);
      const right = _margin + contentW;
      final baseline = y + assets.font(Face.numeric).ascentAt(56);
      p
        ..text(scoreText, right - slashW - 2 - scoreW, y, Face.numeric, 56, Paper.ink)
        ..text('/25', right - slashW, baseline - assets.font(Face.numeric).ascentAt(20), Face.numeric, 20, Paper.muted);
      y = math.max(math.max(ly, y + p.lineHeight(Face.numeric, 56)), total > 0 ? y + 58 : y);
    }
    y += 8;

    // details band
    {
      final left = [
        ('Round', round.displayTitle),
        ('Date', round.date),
        ('Range', round.place),
        ('Field', round.field?.toString() ?? ''),
      ];
      final right = [
        ('Scheme', 'Scheme ${round.scheme}'),
        ('Type', round.type),
        ('Starting station', '${round.startStation}'),
        ('Conditions', conditions(round)),
      ];
      const padH = 10.0, padV = 6.0, between = 16.0, labelW = 80.0;
      const columnW = (contentW - 2 * padH - between) / 2;
      double column(Painter on, List<(String, String)> rows, double x, double top) {
        var cy = top;
        for (final (n, row) in rows.indexed) {
          if (n > 0) cy += 2;
          final valueTop = cy;
          // long conditions or range names wrap instead of "…"
          final h = on.paragraph(
            row.$2,
            x + labelW + 6,
            valueTop,
            Face.medium,
            9,
            Paper.ink,
            columnW - labelW - 6,
            maxLines: 2,
          );
          final rowH = math.max(h, on.lineHeight(Face.medium, 9));
          // the label sits on the first line's baseline
          final labelTop = valueTop + assets.font(Face.medium).ascentAt(9) - assets.font(Face.semibold).ascentAt(7);
          on.text(
            row.$1.toUpperCase(),
            x,
            labelTop,
            Face.semibold,
            7,
            Paper.muted,
            tracking: 0.4,
            boxWidth: labelW,
            shrink: true,
          );
          cy += rowH;
        }
        return cy - top;
      }

      final measure = Painter(assets, measureOnly: true);
      final bandH = math.max(column(measure, left, 0, 0), column(measure, right, 0, 0)) + 2 * padV;
      p.rect(_margin, y, contentW, bandH, Paper.band);
      column(p, left, _margin + padH, y + padV);
      column(p, right, _margin + padH + columnW + between, y + padV);
      y += bandH;
    }
    y += 8;

    // the 25 targets in one strip
    {
      const spacing = 2.0;
      const cellW = (contentW - 24 * spacing) / 25;
      for (var i = 0; i < Round.targetCount; i++) {
        final x = _margin + i * (cellW + spacing);
        final d = round.directions[i];
        if (d != null) p.arrow(x + cellW / 2, y + 5, 7, _towards(d), Paper.ink);
        p
          ..rect(x, y + 10 + 3, cellW, 30, _color(round.results[i]))
          ..text(
            '${round.station(i)}',
            x,
            y + 10 + 3 + 30 + 3,
            Face.regular,
            8,
            Paper.muted,
            figures: true,
            align: TextAlignment.center,
            boxWidth: cellW,
          );
      }
      y += 10 + 3 + 30 + 3 + p.lineHeight(Face.regular, 8);
    }
    y += 8;

    // the count of each result and "25 of 25 recorded", on one line above the table
    {
      final h = p.lineHeight(Face.medium, 10);
      var x = _margin;
      for (final row in resultRows) {
        p
          ..dot(x + 4, y + h / 2, 4, row.$1)
          ..text(row.$2, x + 8 + 5, y + (h - p.lineHeight(Face.medium, 9)) / 2, Face.medium, 9, Paper.ink);
        x += 8 + 5 + p.width(row.$2, Face.medium, 9) + 16;
      }
      p.text(
        '${round.recorded} of 25 recorded',
        _margin,
        y,
        Face.medium,
        10,
        Paper.muted,
        align: TextAlignment.trailing,
        boxWidth: contentW,
      );
      y += h;
    }
    y += 8;

    // the table
    {
      final columns = <(String, double, TextAlignment)>[
        ('#', _wNumber, TextAlignment.trailing),
        ('STN', _wStation, TextAlignment.center),
        ('DIR', _wDirection, TextAlignment.center),
        ('TRAP', _wTrap, TextAlignment.leading),
        ('ANGLE', _wAngle, TextAlignment.leading),
        ('HEIGHT', _wHeight, TextAlignment.center),
        ('RESULT', _wResult, TextAlignment.center),
        if (timing) ('1ST SHOT S', _wShot, TextAlignment.trailing),
        if (timing) ('2ND SHOT S', _wShot, TextAlignment.trailing),
        if (showBreak) ('BREAK M', _wBreak, TextAlignment.trailing),
      ];
      final xs = <double>[];
      {
        var x = _margin + 6;
        for (final c in columns) {
          xs.add(x);
          x += c.$2 + _gap;
        }
      }
      final tableTop = y;
      const headH = 18.0, rowH = 16.0;
      p.rect(_margin, y, contentW, headH, Paper.brand);
      for (final (k, c) in columns.indexed) {
        p.text(
          c.$1,
          xs[k],
          y + (headH - p.lineHeight(Face.semibold, 8)) / 2,
          Face.semibold,
          8,
          Paper.white,
          align: c.$3,
          boxWidth: c.$2,
        );
      }
      y += headH;

      void cell(String s, int column, double top, {PaperColor? color, Face face = Face.regular}) {
        if (s.isEmpty) return;
        final c = columns[column];
        p.text(
          s,
          xs[column],
          top + (rowH - p.lineHeight(face, 9)) / 2,
          face,
          9,
          color ?? Paper.ink,
          figures: true,
          align: c.$3,
          boxWidth: c.$2,
          shrink: true,
        );
      }

      void resultCell(PaperColor dot, String label, double top) {
        final w = 7 + 4 + p.width(label, Face.medium, 9);
        final x = xs[6] + (_wResult - w) / 2;
        p
          ..dot(x + 3.5, top + rowH / 2, 3.5, dot)
          ..text(label, x + 11, top + (rowH - p.lineHeight(Face.medium, 9)) / 2, Face.medium, 9, Paper.ink);
      }

      for (var i = 0; i < Round.targetCount; i++) {
        if (i.isOdd) p.rect(_margin, y, contentW, rowH, Paper.band);
        final t = round.machine(i), res = round.results[i], d = round.directions[i];
        cell('${i + 1}', 0, y);
        cell('${round.station(i)}', 1, y);
        if (d != null) p.arrow(xs[2] + _wDirection / 2, y + rowH / 2, 7, _towards(d), Paper.ink);
        cell(t == null ? '–' : 'T${t.number}', 3, y);
        cell(t?.label ?? '–', 4, y);
        cell(t == null ? '–' : '${t.height.toStringAsFixed(2)} m', 5, y);
        if (res != null) resultCell(_color(res), resultName(res), y);
        if (timing) {
          final first = shown.firstShot[i], second = shown.secondShot[i];
          cell(first == null ? '' : first.toStringAsFixed(3), 7, y);
          // fired after a hit: greyed, not averaged
          cell(
            second == null ? '' : second.toStringAsFixed(3),
            8,
            y,
            color: round.afterHitSecondShot(i) == null ? Paper.ink : Paper.muted,
          );
        }
        if (showBreak) {
          final brk = round.breakDistance(i, breakModel);
          cell(brk == null ? '' : brk.toStringAsFixed(1), 9, y);
        }
        y += rowH;
      }

      if (timing) {
        p.rect(_margin, y, contentW, 1, Paper.brand);
        y += 1;
        String mean(List<double> v, [int digits = 3]) =>
            v.isEmpty ? '–' : (v.reduce((a, b) => a + b) / v.length).toStringAsFixed(digits);

        // A row under the 25 targets: the average 1st shot, 2nd shot and break distance of `targets` (one result, or
        // every target on the bold "Average" row), each under its own column. Misses have no break distance.
        void summaryRow(PaperColor? dot, String label, List<int> targets, {required bool bold, required bool banded}) {
          if (banded) p.rect(_margin, y, contentW, rowH, Paper.band);
          final first = [for (final i in targets) ?shown.firstShot[i]];
          final second = [for (final i in targets) ?shown.countedSecondShot(i)];
          final breaks = showBreak ? [for (final i in targets) ?round.breakDistance(i, breakModel)] : <double>[];
          final face = bold ? Face.semibold : Face.regular;
          if (bold) {
            p
              ..rect(_margin, y, contentW, 0.5, Paper.line)
              ..text(
                label.toUpperCase(),
                xs[0],
                // on the baseline of the figures beside it, so the row reads as one line of text
                y +
                    (rowH - p.lineHeight(Face.semibold, 9)) / 2 +
                    assets.font(Face.semibold).ascentAt(9) -
                    assets.font(Face.semibold).ascentAt(8),
                Face.semibold,
                8,
                Paper.ink,
                tracking: 0.5,
                align: TextAlignment.trailing,
                boxWidth: xs[5] + _wHeight - xs[0],
              );
          }
          if (dot != null) resultCell(dot, '$label · ${targets.length}', y);
          cell(mean(first), 7, y, face: face);
          cell(mean(second), 8, y, face: face);
          if (showBreak) cell(mean(breaks, 1), 9, y, face: face);
          y += rowH;
        }

        for (final (k, r) in resultRows.indexed) {
          summaryRow(
            r.$1,
            resultName(r.$3),
            [
              for (var i = 0; i < Round.targetCount; i++)
                if (round.results[i] == r.$3) i,
            ],
            bold: false,
            banded: k.isOdd,
          );
        }
        summaryRow(null, 'Average', [for (var i = 0; i < Round.targetCount; i++) i], bold: true, banded: false);
      }
      p.outline(_margin, tableTop, contentW, y - tableTop, Paper.line, 0.5);
    }

    // footer
    {
      final day = today ?? DateText.day(DateTime.now());
      final h = p.lineHeight(Face.regular, 8);
      p.text(
        '${timing && delayMs != 0 ? 'Shot times from clay release (call + $delayMs ms)  ·  ' : ''}'
        'Created with ${AppConstants.displayName} Ver $appVersion  ·  $day',
        0,
        pageH - 8 - h,
        Face.regular,
        8,
        Paper.muted,
        align: TextAlignment.center,
        boxWidth: pageW,
      );
    }
    return ReportPage(pageW, pageH, p.ops);
  }
}

/// PNG at 2× for sharing to messages and photos.
final class ScorecardImageExporter extends DocumentExporter<Round> {
  /// An exporter with the break-distance settings in force.
  const ScorecardImageExporter({
    required this.breakModel,
    required this.appVersion,
    required this.assets,
    this.scale = 2,
    this.today,
  });

  /// The break-distance model of the BREAK M column.
  final BreakDistanceModel breakModel;

  /// Written on the page.
  final String appVersion;

  /// Fonts and logo.
  final ReportAssets assets;

  /// Pixels to a point.
  final double scale;

  /// The footer's date; today when null.
  final String? today;

  @override
  ExportFormat get format => ExportFormat.png;

  @override
  String filename(Round input) => '${Exporters.reportBase(input)}-scorecard.png';

  @override
  Future<Uint8List> data(Round input) async {
    final page = Scorecard.page(
      round: input,
      breakModel: breakModel,
      appVersion: appVersion,
      assets: assets,
      today: today,
    );
    try {
      return await CanvasRenderer.png(page, assets, scale: scale);
    } on Object {
      throw ExportError.renderFailed;
    }
  }
}

/// A4 PDF with vector text (selectable, crisp at any zoom), one page per round.
final class ScorecardPDFExporter extends DocumentExporter<Round> {
  /// An exporter with the break-distance settings in force.
  const ScorecardPDFExporter({required this.breakModel, required this.appVersion, required this.assets, this.today});

  /// The break-distance model of the BREAK M column.
  final BreakDistanceModel breakModel;

  /// Written on the page and into the file.
  final String appVersion;

  /// Fonts and logo.
  final ReportAssets assets;

  /// The footer's date; today when null.
  final String? today;

  @override
  ExportFormat get format => ExportFormat.pdf;

  @override
  String filename(Round input) => '${Exporters.reportBase(input)}-scorecard.pdf';

  @override
  Uint8List data(Round input) {
    final page = Scorecard.page(
      round: input,
      breakModel: breakModel,
      appVersion: appVersion,
      assets: assets,
      today: today,
    );
    return PdfRenderer.render(
      [page],
      assets,
      PdfInfo(
        title: '${AppConstants.displayName} scorecard ${input.displayTitle}',
        creator: '${AppConstants.displayName} $appVersion',
      ),
    );
  }
}
