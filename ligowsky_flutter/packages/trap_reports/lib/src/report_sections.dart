// Port of Packages/TrapReports/Sources/TrapReports/AnalysisSections.swift: the parts of the analysis report, in
// report order. The Analysis screen shows them as cards; the Analysis PDF packs the same drawing onto A4 pages, so
// the screen and the paper never disagree.

import 'dart:math' as math;

import 'package:trap_core/trap_core.dart';
import 'package:trap_design/trap_design.dart' show BWMetrics, BWTextSize;

import 'page.dart';
import 'report_blocks.dart';

/// The parts of the analysis report, in report order.
enum ReportSection {
  /// The six overview tiles.
  overview,

  /// The ring of all targets by result.
  results,

  /// Left, straight, right.
  direction,

  /// Stations 1 to 5.
  station,

  /// Targets 1 to 25 in blocks of 5.
  throughRound,

  /// Angle, height, sky, wind, temperature, humidity.
  conditions,

  /// Trap shapes lost most.
  topLost,

  /// Hit rate by trap of the report's scheme.
  trapBars,

  /// Trap totals and findings.
  trapSummary,

  /// One row per trap.
  trapTable,

  /// One row per station.
  stationTable,

  /// Break distance tiles.
  breakTiles,

  /// Where the clay broke, from above.
  breakAbove,

  /// Height and distance at the break.
  breakHeight,

  /// Break distances in 2 m steps.
  breakHistogram,

  /// Average break by direction.
  breakByDirection,

  /// Timing tiles.
  timingTiles,

  /// Shot time by result.
  timingByResult,

  /// First-shot times in 0.05 s steps.
  timingHistogram,

  /// First shot by direction.
  timingByDirection,

  /// First shot by station.
  timingByStation;

  /// Sections with something to show for this report.
  static List<ReportSection> shown(AnalysisReport r) => [
    for (final s in values)
      if (switch (s) {
        overview || results => r.results.targets > 0,
        direction => r.byDirection.isNotEmpty,
        station => r.byStation.isNotEmpty,
        throughRound => r.throughRound.isNotEmpty,
        conditions => r.conditions.isNotEmpty,
        topLost => r.topLost.isNotEmpty,
        trapBars || trapSummary || trapTable || stationTable => r.trap.totals.shots > 0,
        breakTiles || breakAbove || breakHeight || breakHistogram || breakByDirection => r.breaks != null,
        timingTiles || timingHistogram || timingByDirection || timingByStation => r.timing != null,
        timingByResult => r.timingByResult != null,
      })
        s,
  ];

  /// The band heading that starts a group in the PDF.
  String? get band => switch (this) {
    overview => 'Overview',
    trapBars => 'Traps',
    breakTiles => 'Breaks',
    timingTiles => 'Timing',
    _ => null,
  };

  /// The pieces of this section for [report]. With [paged] the long sections come in page-sized pieces (two
  /// condition groups, eight trap bars, ten table rows), so a PDF page is not left half empty.
  List<ReportBlock> blocks(AnalysisReport report, {String? breakNote, bool paged = false}) {
    final trap = report.trap, breaks = report.breaks, timing = report.timing, byResult = report.timingByResult;
    List<(int, int)> pieces(int count, int size) =>
        paged ? [for (var k = 0; k < count; k += size) (k, math.min(k + size, count))] : [(0, count)];
    switch (this) {
      case overview:
        final o = report.overview;
        return [
          ReportBlock.tiles([
            ReportTile('Rounds', '${o.rounds}', '${o.fullRounds} full'),
            ReportTile('Avg score', o.averageScoreText, 'full rounds'),
            ReportTile('Best score', o.bestScoreText, 'of 25'),
            ReportTile('Hit rate', o.hitRateText, Blocks.targets(o.targets)),
            ReportTile('1st barrel', o.firstBarrelText, 'broken with the 1st shot'),
            ReportTile('2nd barrel', o.secondBarrelText, 'broken with the 2nd shot'),
          ]),
        ];
      case results:
        return [ReportBlock.card((c) => Blocks.ring(c, report.results))];
      case direction:
        return [
          ReportBlock.card(
            (c) => Blocks.splitBars(
              c,
              'By direction',
              'Hit rate on the right. Bar split: 1st barrel, 2nd barrel, lost.',
              report.byDirection,
            ),
          ),
        ];
      case station:
        return [
          ReportBlock.card(
            (c) => Blocks.stackedColumns(c, 'By station', 'Share of targets, hit rate on top.', report.byStation),
          ),
        ];
      case throughRound:
        return [
          ReportBlock.card(
            (c) => Blocks.stackedColumns(
              c,
              'Through the round',
              'Targets 1 to 25 in blocks of 5. Shows a slow start or a late fade.',
              report.throughRound,
            ),
          ),
        ];
      case conditions:
        final groups = report.conditions;
        return [
          for (final (from, to) in pieces(groups.length, 2))
            ReportBlock.card((c) => _conditionBars(c, groups.sublist(from, to), head: from == 0)),
        ];
      case topLost:
        return [ReportBlock.card((c) => _lostTraps(c, report.topLost))];
      case trapBars:
        return [
          for (final (from, to) in pieces(trap.traps.length, 8)) ReportBlock.card((c) => _trapBars(c, trap, from, to)),
        ];
      case trapSummary:
        final average = trap.averageTime;
        return [
          ReportBlock.tiles([
            ReportTile('Targets hit', '${trap.totals.hits}/${trap.totals.shots}', 'scheme ${trap.scheme}'),
            ReportTile(
              'Hit rate',
              Analysis.percent(trap.totals.hits, trap.totals.shots),
              '${trap.rounds} round${trap.rounds == 1 ? '' : 's'}',
            ),
            ReportTile('Avg first shot', average == null ? '–' : Blocks.seconds(average), '${trap.timed} timed'),
            ReportTile('Misses', '${trap.totals.lost}', 'lost targets'),
          ]),
          if (report.findings.isNotEmpty)
            ReportBlock.card(
              (c) => Blocks.findings(
                c,
                report.findings,
                footnote:
                    'Each target is matched to its trap by station and direction. '
                    'Small samples are flags, not proof.',
              ),
            ),
        ];
      case trapTable:
        return [
          for (final (from, to) in pieces(trap.traps.length, 10))
            ReportBlock.card((c) => _trapTable(c, trap, from, to)),
        ];
      case stationTable:
        return [ReportBlock.card((c) => _stationTable(c, trap))];
      case breakTiles:
        if (breaks == null) return const [];
        return [
          ReportBlock.tiles([
            ReportTile('Avg break, 1st barrel', Blocks.metres(breaks.averageFirst)),
            ReportTile('Avg break, 2nd barrel', Blocks.metres(breaks.averageSecond)),
            ReportTile('Nearest', Blocks.metres(breaks.nearest)),
            ReportTile('Farthest', Blocks.metres(breaks.farthest)),
          ]),
        ];
      case breakAbove:
        if (breaks == null) return const [];
        return [ReportBlock.card((c) => _breakFromAbove(c, breaks.samples))];
      case breakHeight:
        if (breaks == null) return const [];
        return [ReportBlock.card((c) => _breakHeight(c, breaks.samples))];
      case breakHistogram:
        if (breaks == null) return const [];
        return [
          ReportBlock.card((c) {
            final y =
                Blocks.head(
                  c,
                  0,
                  'Break distance',
                  note: '${breaks.samples.length} breaks in 2 m steps',
                  legend: false,
                  legendLabels: const ['1st barrel', '2nd barrel'],
                  legendColors: [c.st.first, c.st.second],
                ) +
                BWMetrics.s3;
            return y +
                Blocks.histogram(
                  c,
                  y,
                  breaks.histogram,
                  (b) => '${b.start.toInt()}',
                  c.st.first,
                  c.st.second,
                  'metres',
                );
          }),
        ];
      case breakByDirection:
        if (breaks == null) return const [];
        return [
          ReportBlock.card((c) {
            var y = Blocks.sectionLabel(c, 0, 'Average break by direction') + BWMetrics.s2;
            y += Blocks.table(
              c,
              y,
              const ['Direction', 'Breaks', '1st m', '2nd m'],
              [
                for (final d in breaks.byDirection)
                  [
                    d.direction.displayName,
                    '${d.breaks}',
                    if (d.averageFirst case final v?) JSText.fixed(v, 1) else '–',
                    if (d.averageSecond case final v?) JSText.fixed(v, 1) else '–',
                  ],
              ],
            );
            if (breakNote != null) {
              y += BWMetrics.s3 + Blocks.note(c, y + BWMetrics.s3, breakNote, align: TextAlignment.leading);
            }
            return y;
          }),
        ];
      case timingTiles:
        if (timing == null) return const [];
        final split = timing.averageSplit;
        return [
          ReportBlock.tiles([
            ReportTile('Avg 1st shot', Blocks.seconds(timing.average)),
            ReportTile('Spread (SD)', '${JSMath.round(timing.sd * 1000).toInt()} ms'),
            ReportTile('Fastest', Blocks.seconds(timing.fastest)),
            ReportTile('Slowest', Blocks.seconds(timing.slowest)),
            ReportTile('Avg split, 1st to 2nd', split == null ? '–' : Blocks.seconds(split)),
            ReportTile('Timed targets', '${timing.timed}'),
          ]),
        ];
      case timingByResult:
        if (byResult == null) return const [];
        return [ReportBlock.card((c) => _timingByResult(c, byResult))];
      case timingHistogram:
        if (timing == null) return const [];
        return [
          ReportBlock.card((c) {
            final y =
                Blocks.head(
                  c,
                  0,
                  '1st shot time',
                  note: 'Each bar 0.05 s. Your spread shows how steady your timing is.',
                  legend: false,
                  legendLabels: const ['Hit', 'Lost'],
                  legendColors: [c.st.first, c.st.lost],
                ) +
                BWMetrics.s3;
            return y +
                Blocks.histogram(
                  c,
                  y,
                  timing.histogram,
                  (b) => JSText.fixed(b.start, 2),
                  c.st.first,
                  c.st.lost,
                  'seconds',
                );
          }),
        ];
      case timingByDirection:
        if (timing == null) return const [];
        return [
          ReportBlock.card(
            (c) => _spreadDots(c, '1st shot by direction', timing.byDirection, [
              ...timing.byDirection,
              ...timing.byStation,
            ]),
          ),
        ];
      case timingByStation:
        if (timing == null) return const [];
        return [
          ReportBlock.card(
            (c) =>
                _spreadDots(c, '1st shot by station', timing.byStation, [...timing.byDirection, ...timing.byStation]),
          ),
        ];
    }
  }

  static double _conditionBars(BlockCanvas c, List<SplitGroup> groups, {required bool head}) {
    var y = 0.0;
    if (head) {
      y += Blocks.head(
        c,
        0,
        'Trap angle, height and conditions',
        note: 'Hit rate by group. Groups with few targets are flags, not proof.',
      );
    }
    for (final g in groups) {
      if (y > 0) y += BWMetrics.s3 + BWMetrics.s1;
      y += Blocks.label(c, y, g.title, color: c.st.textMuted);
      for (final r in g.rows) {
        y += BWMetrics.s3;
        y += Blocks.splitRow(c, y, r.label, Blocks.targets(r.split.targets), r.split, labelWidth: 120);
      }
    }
    return y;
  }

  static double _lostTraps(BlockCanvas c, List<LostTrap> traps) {
    final p = c.p, st = c.st;
    var y = Blocks.head(
      c,
      0,
      traps.length == 1 ? 'Trap lost most' : 'Top ${traps.length} lost',
      note: 'Targets you lose most, all schemes. Same angle and height count as one target.',
      legend: false,
    );
    final labelSize = c.fs(BWTextSize.subheadline), smallSize = c.fs(BWTextSize.caption);
    final rowH = p.lineHeight(Face.semibold, labelSize) + 2 * BWMetrics.s2;
    for (final t in traps) {
      y += BWMetrics.s2;
      p.outline(0, y, c.w, rowH, st.lost, 1.5, corner: BWMetrics.radiusXS);
      final arrowSize = c.fs(BWTextSize.headline) * 0.7;
      var x = BWMetrics.s3;
      p.arrow(x + arrowSize / 2, y + rowH / 2, arrowSize, switch (t.direction) {
        Direction.left => -1,
        Direction.straight => 0,
        Direction.right => 1,
      }, st.lostText);
      x += arrowSize + BWMetrics.s3;
      final name = Analysis.angleLabel(t.label) == 'straight'
          ? 'Straight'
          : t.label.replaceAll('R', '° R').replaceAll('L', '° L');
      final shareW = math.min(70 * c.k, c.w * 0.22);
      final ratio = '${t.lost}/${t.shots}';
      final ratioW = p.width(ratio, Face.semibold, labelSize, figures: true);
      final rightW = ratioW + BWMetrics.s3 + shareW + BWMetrics.s3;
      final leftW = c.w - x - rightW - BWMetrics.s2;
      final nameW = math.min(80 * c.k, leftW * 0.5);
      final textTop = y + (rowH - p.lineHeight(Face.semibold, labelSize)) / 2;
      final smallTop = y + (rowH - p.lineHeight(Face.regular, smallSize)) / 2;
      p
        ..text(name, x, textTop, Face.semibold, labelSize, st.text, boxWidth: nameW, shrink: true)
        ..text(
          '${Analysis.heightLabel(t.height)} high',
          x + nameW + BWMetrics.s3,
          smallTop,
          Face.regular,
          smallSize,
          st.textMuted,
          boxWidth: math.max(0, leftW - nameW - BWMetrics.s3),
          shrink: true,
        )
        ..text(ratio, c.w - rightW, textTop, Face.semibold, labelSize, st.text, figures: true)
        ..text(
          'lost ${JSMath.round(t.lostRate * 100).toInt()}%',
          c.w - BWMetrics.s3 - shareW,
          smallTop,
          Face.regular,
          smallSize,
          st.textMuted,
          align: TextAlignment.trailing,
          boxWidth: shareW,
          shrink: true,
        );
      y += rowH;
    }
    return y;
  }

  static double _trapBars(BlockCanvas c, TrapAnalysis trap, int from, int to) {
    var y = 0.0;
    if (from == 0) {
      y += Blocks.head(c, 0, 'Hit rate by trap', note: 'Scheme ${trap.scheme}, traps in station order');
    }
    for (final t in trap.traps.sublist(from, to)) {
      if (y > 0) y += BWMetrics.s3;
      y += Blocks.splitRow(
        c,
        y,
        'T${t.number} ${t.label}',
        'St ${t.station} · ${Analysis.heightLabel(t.height)}',
        ResultSplit(first: t.hitFirst, second: t.hitSecond, lost: t.lost),
        labelWidth: 96,
      );
    }
    return y;
  }

  static double _trapTable(BlockCanvas c, TrapAnalysis trap, int from, int to) {
    var y = 0.0;
    if (from == 0) y += Blocks.sectionLabel(c, 0, 'By trap') + BWMetrics.s2;
    return y +
        Blocks.table(
          c,
          y,
          const ['Stn', 'Trap', 'Angle', 'Height', 'Shots', 'Hit', 'G', 'Y', 'R', 'Avg 1st'],
          [
            for (final t in trap.traps.sublist(from, to))
              [
                '${t.station}',
                '${t.number}',
                Analysis.angleLabel(t.label),
                Analysis.heightLabel(t.height),
                '${t.shots}',
                Analysis.percent(t.hits, t.shots),
                '${t.hitFirst}',
                '${t.hitSecond}',
                '${t.lost}',
                if (t.averageTime case final v?) Blocks.seconds(v) else '–',
              ],
          ],
          size: BWTextSize.caption,
        );
  }

  static double _stationTable(BlockCanvas c, TrapAnalysis trap) {
    final y = Blocks.sectionLabel(c, 0, 'By station') + BWMetrics.s2;
    return y +
        Blocks.table(
          c,
          y,
          const ['Stn', 'Shots', 'Hit', 'G', 'Y', 'R'],
          [
            for (final s in trap.stations)
              if (s.shots > 0)
                [
                  '${s.station}',
                  '${s.shots}',
                  Analysis.percent(s.hits, s.shots),
                  '${s.hitFirst}',
                  '${s.hitSecond}',
                  '${s.lost}',
                ],
          ],
        );
  }

  /// Plan view: shooter at the bottom, rings every 5 m, the trench at 15 m, one dot per break.
  static double _breakFromAbove(BlockCanvas c, List<BreakSample> samples) {
    final p = c.p, st = c.st;
    final top =
        Blocks.head(
          c,
          0,
          'Where the clay broke, from above',
          note: 'Rings every 5 m from the shooter.',
          legend: false,
          legendLabels: const ['1st barrel', '2nd barrel'],
          legendColors: [st.first, st.second],
        ) +
        BWMetrics.s3;
    const height = 260.0, reach = 60.0;
    final small = 9 * c.k;
    final s = math.min(c.w / (2 * reach * 0.87), (height - 24) / reach);
    final ox = c.w / 2, oy = top + height - 20;
    (double, double) at(double across, double forward) => (ox + across * s, oy - forward * s);
    void write(String text, (double, double) point, PaperColor color) =>
        p.text(text, point.$1, point.$2 - p.lineHeight(Face.regular, small) / 2, Face.regular, small, color);
    for (var r = 15.0; r <= reach; r += 5) {
      p.path(
        Painter.arc(ox, oy, r * s, -150 * math.pi / 180, -30 * math.pi / 180),
        st.border,
        stroke: r.toInt() % 10 == 0 ? 1 : 0.6,
      );
      if (r.toInt() % 10 == 0 || r == 15) write('${r.toInt()} m', at(2.5, r + 1.2), st.textMuted);
    }
    final far = at(0, reach), trenchFrom = at(-9, 15), trenchTo = at(9, 15);
    p
      ..line(ox, oy, far.$1, far.$2, st.border, 0.8)
      ..line(trenchFrom.$1, trenchFrom.$2, trenchTo.$1, trenchTo.$2, st.textMuted, 2.5);
    write('trench', at(10, 15), st.textMuted);
    for (final b in samples) {
      final (x, y) = at(b.point.across, b.point.forward);
      p.dot(x, y, 4, b.barrel == 1 ? st.first : st.second, edge: st.surface, edgeStroke: 0.8);
    }
    p.path([
      PathStep.move(ox, oy - 7),
      PathStep.line(ox - 6, oy + 4),
      PathStep.line(ox + 6, oy + 4),
      const PathStep.close(),
    ], st.ink);
    write('shooter', (ox + 10, oy), st.textSecondary);
    return top + height;
  }

  /// Height against distance along the ground, one dot per break.
  static double _breakHeight(BlockCanvas c, List<BreakSample> samples) {
    final p = c.p, st = c.st;
    final top =
        Blocks.head(
          c,
          0,
          'Height and distance at the break',
          note: 'Distance along the ground from the shooter.',
          legend: false,
          legendLabels: const ['1st barrel', '2nd barrel'],
          legendColors: [st.first, st.second],
        ) +
        BWMetrics.s3;
    const chartH = 180.0, xFrom = 10.0, xTo = 60.0;
    final axisSize = c.fs(BWTextSize.caption2), lineH = p.lineHeight(Face.regular, axisSize);
    final highest = samples.fold(0.0, (m, s) => math.max(m, s.point.height));
    final yTo = math.max(6.0, highest.ceilToDouble() + 1);
    final yStep = yTo <= 8 ? 1.0 : (yTo / 6).ceilToDouble();
    final axisW = p.width('${yTo.toInt()} m', Face.regular, axisSize, figures: true) + BWMetrics.s2;
    final plotTop = top + lineH / 2,
        plotH = chartH - lineH / 2 - lineH - BWMetrics.s1,
        plotW = c.w - axisW - BWMetrics.s3;
    double px(double v) => axisW + plotW * (v - xFrom) / (xTo - xFrom);
    double py(double v) => plotTop + plotH * (1 - v / yTo);
    for (var v = 0.0; v <= yTo; v += yStep) {
      p
        ..line(axisW, py(v), axisW + plotW, py(v), st.border, 0.6)
        ..text(
          '${v.toInt()} m',
          0,
          py(v) - lineH / 2,
          Face.regular,
          axisSize,
          st.textMuted,
          figures: true,
          align: TextAlignment.trailing,
          boxWidth: axisW - BWMetrics.s1,
        );
    }
    for (var v = xFrom; v <= xTo; v += 10) {
      final labelW = plotW / 5;
      p
        ..line(px(v), plotTop, px(v), plotTop + plotH, st.border, 0.6)
        ..text(
          '${v.toInt()} m',
          px(v) - labelW / 2,
          plotTop + plotH + BWMetrics.s1,
          Face.regular,
          axisSize,
          st.textMuted,
          figures: true,
          align: TextAlignment.center,
          boxWidth: labelW,
          shrink: true,
        );
    }
    for (final s in samples) {
      final g = s.point.ground.clamp(xFrom, xTo).toDouble();
      p.dot(px(g), py(s.point.height.clamp(0, yTo).toDouble()), 3.5, s.barrel == 1 ? st.first : st.second);
    }
    return top + chartH;
  }

  /// Average, fastest and slowest 1st and 2nd shot of 1st-barrel hits, 2nd-barrel hits and lost targets. One
  /// heading per result, then a line per shot, so it fits a phone as well as the page.
  static double _timingByResult(BlockCanvas c, List<ResultTimingRow> rows) {
    final p = c.p, st = c.st;
    var y = Blocks.head(
      c,
      0,
      'Shot time by result',
      note:
          'Every recorded time of each result, call to shot. A 2nd shot after a 1st-barrel hit is shown apart '
          'and left out of the 2nd-shot times.',
      legend: false,
    );
    final valueSize = c.fs(BWTextSize.subheadline), smallSize = c.fs(BWTextSize.caption);
    final headSize = c.fs(BWTextSize.caption2);
    final valueW = math.min(72 * c.k, (c.w - 60 * c.k - 3 * BWMetrics.s2) / 3);
    double column(int i) => c.w - (3 - i) * valueW - (2 - i) * BWMetrics.s2;
    final labelW = column(0) - BWMetrics.s2;
    y += BWMetrics.s2;
    for (final (i, title) in const ['Avg', 'Fastest', 'Slowest'].indexed) {
      p.text(
        title.toUpperCase(),
        column(i),
        y,
        Face.semibold,
        headSize,
        st.textMuted,
        align: TextAlignment.trailing,
        boxWidth: valueW,
        shrink: true,
      );
    }
    y += p.lineHeight(Face.semibold, headSize);
    double shot(String label, double top, double? average, ClosedRange? range) {
      final h = p.lineHeight(Face.semibold, valueSize);
      p.text(
        label,
        20,
        top + (h - p.lineHeight(Face.regular, smallSize)) / 2,
        Face.regular,
        smallSize,
        st.textMuted,
        boxWidth: labelW - 20,
        shrink: true,
      );
      final values = [
        average == null ? '–' : Blocks.seconds(average),
        range == null ? '–' : Blocks.seconds(range.lower),
        range == null ? '–' : Blocks.seconds(range.upper),
      ];
      for (final (i, v) in values.indexed) {
        p.text(
          v,
          column(i),
          top,
          Face.semibold,
          valueSize,
          st.text,
          figures: true,
          align: TextAlignment.trailing,
          boxWidth: valueW,
          shrink: true,
        );
      }
      return h;
    }

    for (final row in rows) {
      y += BWMetrics.s2 + BWMetrics.s1;
      final (name, color) = switch (row.result) {
        TargetResult.hitFirst => (Blocks.resultNames[0], st.first),
        TargetResult.hitSecond => (Blocks.resultNames[1], st.second),
        TargetResult.lost => (Blocks.resultNames[2], st.lost),
      };
      final h = p.lineHeight(Face.semibold, valueSize);
      p
        ..rect(0, y + (h - 12) / 2, 12, 12, color, corner: 2)
        ..text(name, 12 + BWMetrics.s2, y, Face.semibold, valueSize, st.text)
        ..text(
          Blocks.targets(row.timing.count),
          12 + BWMetrics.s2 + p.width(name, Face.semibold, valueSize) + BWMetrics.s2,
          y + (h - p.lineHeight(Face.regular, smallSize)) / 2,
          Face.regular,
          smallSize,
          st.textMuted,
        );
      y += h + BWMetrics.s1;
      y += shot('1st shot', y, row.timing.firstShot, row.timing.firstRange);
      if (row.result == TargetResult.hitFirst) {
        // a 2nd shot at a target already broken is a habit, not a 2nd-barrel time: shown apart, never averaged in
        if (row.timing.afterHitShots > 0) {
          y += BWMetrics.s1;
          y += shot('2nd after a hit · ${row.timing.afterHitShots}', y, row.timing.afterHit, null);
        }
      } else {
        y += BWMetrics.s1;
        y += shot('2nd shot', y, row.timing.secondShot, row.timing.secondRange);
      }
    }
    return y;
  }

  /// Dot at the average, line one standard deviation either side. [all] is every spread drawn on the page, so
  /// both charts share one scale.
  static double _spreadDots(BlockCanvas c, String title, List<Spread> rows, List<Spread> all) {
    final p = c.p, st = c.st;
    final lowest = all.isEmpty ? 0.7 : all.map((s) => s.mean - s.sd).reduce(math.min);
    final highest = all.isEmpty ? 1.0 : all.map((s) => s.mean + s.sd).reduce(math.max);
    final lo = (lowest * 10).floorToDouble() / 10;
    final hi = math.max(lo + 0.3, (highest * 10).ceilToDouble() / 10);
    var y = Blocks.head(c, 0, title, note: 'Dot: average. Line: plus or minus one SD.', legend: false);
    final labelSize = c.fs(BWTextSize.subheadline), axisSize = c.fs(BWTextSize.caption2);
    final labelW = math.min(80 * c.k, c.w * 0.3), valueW = math.min(70 * c.k, c.w * 0.3);
    final barX = labelW + BWMetrics.s3, barW = c.w - labelW - valueW - 2 * BWMetrics.s3;
    double x(double v) => barX + barW * (v - lo) / (hi - lo);
    final rowH = math.max(14.0, p.lineHeight(Face.semibold, labelSize));
    for (final r in rows) {
      y += BWMetrics.s3;
      p.text(r.label, 0, y, Face.semibold, labelSize, st.text, boxWidth: labelW, shrink: true);
      final from = x(r.mean - r.sd), to = x(r.mean + r.sd);
      p
        ..rect(from, y + rowH / 2 - 1, math.max(1, to - from), 2, st.textMuted)
        ..dot(x(r.mean), y + rowH / 2, 6, st.ink)
        ..text(
          Blocks.seconds(r.mean),
          c.w - valueW,
          y,
          Face.semibold,
          labelSize,
          st.text,
          figures: true,
          align: TextAlignment.trailing,
          boxWidth: valueW,
          shrink: true,
        );
      y += rowH;
    }
    y += BWMetrics.s3;
    final third = barW / 3;
    p
      ..text('${JSText.fixed(lo, 1)} s', barX, y, Face.regular, axisSize, st.textMuted, boxWidth: third, shrink: true)
      ..text(
        '${JSText.fixed((lo + hi) / 2, 2)} s',
        barX + third,
        y,
        Face.regular,
        axisSize,
        st.textMuted,
        align: TextAlignment.center,
        boxWidth: third,
        shrink: true,
      )
      ..text(
        '${JSText.fixed(hi, 1)} s',
        barX + 2 * third,
        y,
        Face.regular,
        axisSize,
        st.textMuted,
        align: TextAlignment.trailing,
        boxWidth: third,
        shrink: true,
      );
    return y + p.lineHeight(Face.regular, axisSize);
  }
}
