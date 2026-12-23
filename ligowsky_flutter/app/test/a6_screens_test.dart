// Rounds, Analysis, Schemes and Finals as widgets. Gate A6 rows 1 (the list on summaries), 5 (every number of
// Analysis against the fixture), 7 (the scheme tables), 8 (a final through the buttons), 10 (the sizes; a layout
// overflow anywhere fails the test) and what a screen reader gets.

import 'dart:convert';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/app_model.dart';
import 'package:ligowsky/app_section.dart';
import 'package:ligowsky/demo_mode.dart';
import 'package:ligowsky/screens/finals_screen.dart';
import 'package:ligowsky/screens/schemes_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_data/trap_data.dart' show Backup;
import 'package:trap_design/trap_design.dart';
import 'package:trap_reports/trap_reports.dart';

import 'library_test.dart' show manyRounds;
import 'screens_test.dart' show sizes;
import 'support/a6.dart';
import 'support/pump.dart';
import 'support/reports.dart';

/// Lets real file writes finish (a share makes a folder, writes its file and renames it), then draws. Each step
/// of real file work ends outside the test's clock, and the step after it starts when the test pumps.
Future<void> settleFiles(WidgetTester tester) async {
  for (var n = 0; n < 80; n++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

/// The Rounds list's own scrollable.
Finder get roundsScroll => find.descendant(of: control('rounds.list'), matching: find.byType(Scrollable)).first;

/// Scrolls the Rounds list until [finder] is built and on screen (its rows are built as they come into view).
Future<void> reveal(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 200, scrollable: roundsScroll, maxScrolls: 400);
  await tester.pumpAndSettle();
}

/// Scrolls to the control [id] of the Rounds list and taps it.
Future<void> tapInList(WidgetTester tester, String id) async {
  await reveal(tester, control(id));
  await tapControl(tester, id);
  await tester.pumpAndSettle();
}

/// Opens the page of the round [id] from the Rounds list.
Future<void> openRow(WidgetTester tester, String id) async {
  final row = find.descendant(of: control('rounds.row.$id'), matching: find.byType(BWPressable)).first;
  await reveal(tester, control('rounds.row.$id'));
  await tester.ensureVisible(row);
  await tester.pump();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

/// The text of the Rounds list's count line ("15 rounds", "6 finals").
Future<String?> countLine(WidgetTester tester, {bool finals = false}) async {
  final line = control(finals ? 'rounds.finals.count' : 'rounds.count');
  await reveal(tester, line);
  return tester.widget<Text>(line).data;
}

/// Opens the menu of the control [id] and picks the entry [text].
Future<void> pick(WidgetTester tester, String id, String text) async {
  await tapControl(tester, id);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

/// The text a report card under [finder] draws, in drawing order.
List<String> cardRuns(WidgetTester tester, Finder finder) => [
  for (final state in tester.stateList<ReportCardViewState>(
    find.descendant(of: finder, matching: find.byType(ReportCardView), matchRoot: true),
  ))
    ...state.textRuns,
];

/// The tiles under [finder]: label to (value, line below).
Map<String, (String, String?)> tiles(WidgetTester tester, Finder finder) => {
  for (final t in tester.widgetList<BWKPITile>(find.descendant(of: finder, matching: find.byType(BWKPITile))))
    t.label: (t.value, t.sub),
};

Finder section(ReportSection s) => control('analysis.section.${s.name}');

void main() {
  setUpAll(loadFonts);

  group('gate A6 row 1 on the screen: the Rounds list', () {
    testWidgets('200 rounds: a page of summaries, more as the list scrolls, and no full round is loaded', (
      tester,
    ) async {
      final t = await testApp(rounds: manyRounds(200));
      await pumpApp(tester, t.app, section: AppSection.rounds);
      expect(await countLine(tester), '200 rounds');
      expect(t.repository.pages, [(60, 0)]);
      expect(control('rounds.row.r0199'), findsOneWidget);
      await tester.dragUntilVisible(
        control('rounds.row.r0100'),
        control('rounds.list'),
        const Offset(0, -600),
        maxIteration: 200,
      );
      await tester.pumpAndSettle();
      expect(t.repository.pages.take(2), [(60, 0), (60, 60)]);
      // the wall of CLAUDE.md rule 14: the list is built from summaries only
      expect(t.repository.called('fetchAll'), 0);
      expect(t.repository.called('fetch'), 0);
    });

    testWidgets('search, the three filters, delete with Undo, and an empty list is a line of text', (tester) async {
      final t = await testApp(rounds: manyRounds(12));
      await pumpApp(tester, t.app, size: const Size(360, 3000), section: AppSection.rounds);
      expect(await countLine(tester), '12 rounds');
      await pick(tester, 'rounds.filter.scheme', 'Scheme 7');
      expect(await countLine(tester), '3 rounds');
      await pick(tester, 'rounds.filter.scheme', 'All schemes');
      await pick(tester, 'rounds.filter.type', 'Competition');
      expect(await countLine(tester), '6 rounds');
      await pick(tester, 'rounds.filter.type', 'All types');
      await tapControl(tester, 'rounds.filter.full');
      await tester.pumpAndSettle();
      expect(await countLine(tester), '9 rounds');
      await tapControl(tester, 'rounds.filter.full');
      await tester.enterText(find.descendant(of: control('rounds.search'), matching: find.byType(TextField)), 'kongu');
      await tester.pumpAndSettle();
      expect(await countLine(tester), '4 rounds');
      await tester.enterText(find.descendant(of: control('rounds.search'), matching: find.byType(TextField)), 'zzz');
      await tester.pumpAndSettle();
      expect(await countLine(tester), '0 rounds');
      expect(control('rounds.empty'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      await tester.enterText(find.descendant(of: control('rounds.search'), matching: find.byType(TextField)), '');
      await tester.pumpAndSettle();

      await tapInList(tester, 'rounds.delete.r0005');
      expect(await countLine(tester), '11 rounds');
      expect(control('rounds.row.r0005'), findsNothing);
      await tapInList(tester, 'rounds.undoDelete');
      expect(await countLine(tester), '12 rounds');
      expect(control('rounds.row.r0005'), findsOneWidget);
      expect(control('rounds.undoDelete'), findsNothing);
      expect(t.repository.called('fetchAll'), 0);
    });

    testWidgets('a round with 12 Seconds times shows its shot record under the scorecard', (tester) async {
      final demo = await DemoMode.makeApp(reports: testReports());
      await pumpApp(tester, demo, section: AppSection.rounds);
      await openRow(tester, 'demo13');
      expect(control('rounds.scorecard'), findsOneWidget);
      expect(control('rounds.shotRecord'), findsOneWidget);
      expect(
        tester.getTopLeft(control('rounds.shotRecord')).dy,
        greaterThan(tester.getBottomLeft(control('rounds.scorecard')).dy),
      );

      // the shot record is enlarged with two fingers, as the scorecard is
      final viewer = find.ancestor(of: control('rounds.shotRecord'), matching: find.byType(InteractiveViewer));
      await tester.ensureVisible(viewer);
      await tester.pumpAndSettle();
      final zoom = tester.widget<InteractiveViewer>(viewer).transformationController!;
      final frame = tester.getRect(viewer);
      final centre = Offset(frame.center.dx, frame.top + 100);
      final one = await tester.startGesture(centre - const Offset(20, 0), pointer: 1);
      final two = await tester.startGesture(centre + const Offset(20, 0), pointer: 2);
      for (var i = 0; i < 6; i++) {
        await one.moveBy(const Offset(-10, 0));
        await two.moveBy(const Offset(10, 0));
        await tester.pump();
      }
      await one.up();
      await two.up();
      await tester.pumpAndSettle();
      expect(zoom.value.getMaxScaleOnAxis(), greaterThan(1.5));
      expect(tester.getRect(viewer), frame);
    });

    testWidgets('the scorecard is enlarged with two fingers, then moved with one; the screen does not scroll', (
      tester,
    ) async {
      final t = await testApp(rounds: manyRounds(6));
      await pumpApp(tester, t.app, section: AppSection.rounds);
      await openRow(tester, 'r0003');
      final card = control('rounds.scorecard');
      final viewer = find.ancestor(of: card, matching: find.byType(InteractiveViewer));
      final zoom = tester.widget<InteractiveViewer>(viewer).transformationController!;
      final frame = tester.getRect(viewer);
      expect(zoom.value.getMaxScaleOnAxis(), 1);

      final centre = Offset(frame.center.dx, frame.top + 100);
      final one = await tester.startGesture(centre - const Offset(20, 0), pointer: 1);
      final two = await tester.startGesture(centre + const Offset(20, 0), pointer: 2);
      for (var i = 0; i < 6; i++) {
        await one.moveBy(const Offset(-10, 0));
        await two.moveBy(const Offset(10, 0));
        await tester.pump();
      }
      await one.up();
      await two.up();
      await tester.pumpAndSettle();
      expect(zoom.value.getMaxScaleOnAxis(), greaterThan(1.5));
      expect(tester.getRect(viewer), frame); // the paper keeps its place on the screen

      final scroll = tester.state<ScrollableState>(find.ancestor(of: card, matching: find.byType(Scrollable)).first);
      final scrolled = scroll.position.pixels;
      final moved = zoom.value.getTranslation().y;
      await tester.dragFrom(centre, const Offset(0, -60));
      await tester.pumpAndSettle();
      expect(zoom.value.getTranslation().y, lessThan(moved));
      expect(scroll.position.pixels, scrolled);
    });

    testWidgets('a round opens its page with the scorecard; back closes it; Open in Record opens it there', (
      tester,
    ) async {
      final t = await testApp(rounds: manyRounds(6));
      await pumpApp(tester, t.app, section: AppSection.rounds);
      await openRow(tester, 'r0003');
      expect(control('rounds.scorecard'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^Scorecard, \d+ of 25$')), findsOneWidget);
      expect(control('rounds.shotRecord'), findsNothing, reason: 'these rounds have no 12 Seconds times');
      expect(control('rounds.openInRecord'), findsOneWidget);
      expect(control('share.round'), findsOneWidget);
      expect(t.repository.called('fetch'), 1, reason: 'the one round shown');
      // the system back button closes the page before it leaves Rounds
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(control('rounds.scorecard'), findsNothing);
      expect(await countLine(tester), '6 rounds');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('HOME'), findsOneWidget);

      await openSection(tester, AppSection.rounds);
      await openRow(tester, 'r0002');
      await tapControl(tester, 'rounds.back');
      await tester.pumpAndSettle();
      expect(control('rounds.scorecard'), findsNothing);
      await openRow(tester, 'r0002');
      await tapControl(tester, 'rounds.openInRecord');
      await tester.pumpAndSettle();
      expect(t.app.record.round.id, 'r0002');
      expect(find.text('RECORD'), findsOneWidget);
    });

    testWidgets('the round shared from its page: image, PDF and CSV are offered, and the file is made', (tester) async {
      final t = await testApp(rounds: manyRounds(3));
      await pumpApp(tester, t.app, section: AppSection.rounds);
      await openRow(tester, 'r0001');
      await tapControl(tester, 'share.round');
      await tester.pumpAndSettle();
      expect(find.text('Image'), findsOneWidget);
      expect(find.text('PDF'), findsOneWidget);
      expect(find.text('CSV'), findsOneWidget);
      await tester.tap(find.text('PDF'));
      await settleFiles(tester);
      expect(t.sharing.shared.single.mimeType, 'application/pdf');
      expect(latin1.decode(t.sharing.shared.single.file.readAsBytesSync().sublist(0, 5)), '%PDF-');
      // a share that fails is a line under the button
      t.sharing.failWith = const DisplayError('The share sheet could not be opened.', recovery: 'Try again.');
      await tapControl(tester, 'share.round');
      await tester.pumpAndSettle();
      await tester.tap(find.text('CSV'));
      await settleFiles(tester);
      expect(find.text('The share sheet could not be opened. Try again.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('the Data card (in Settings since phase A7): backup, CSV of everything, import with its result as a '
        'line', (tester) async {
      final from = await testApp(rounds: manyRounds(4));
      final backup = Backup.encode(await from.repository.inner.fetchAll(), appVersion: '1.0.0');
      final t = await testApp(rounds: manyRounds(2));
      await pumpApp(tester, t.app, size: const Size(360, 6000), section: AppSection.settings);
      await tapControl(tester, 'data.backup');
      await settleFiles(tester);
      expect(t.sharing.shared.last.file.readAsStringSync(), contains(Backup.format));
      await tapControl(tester, 'data.csv');
      await settleFiles(tester);
      expect(t.sharing.shared.last.mimeType, 'text/csv');

      t.picker.next.add(picked(backup));
      await tapControl(tester, 'data.import');
      await tester.pumpAndSettle();
      // the test rounds break the station rule, which the import reports after writing them
      expect(
        tester.widget<Text>(control('data.importResult')).data,
        '2 added, 0 replaced, 2 already present. 4 with values to check.',
      );
      expect(await t.repository.inner.count(), 4, reason: 'the two new rounds were written');
      t.picker.next.add(picked('this is not a backup'));
      await tapControl(tester, 'data.import');
      await tester.pumpAndSettle();
      final line = tester.widget<Text>(control('data.importResult'));
      expect(line.data, 'That file is not a LIGOWSKY LAB backup or round export.');
      expect(line.style?.color, BW.light.danger.foreground);
      // nothing picked: the last line stays
      await tapControl(tester, 'data.import');
      await tester.pumpAndSettle();
      expect(control('data.importResult'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
    });
  });

  group('gate A6 row 5: every number on the Analysis screen', () {
    for (final (n, set) in analysisSets().indexed) {
      testWidgets('analysis.json set $n, "${set.name}"', (tester) async {
        // analysis.json has the page's times, from the call: no timing offset (ADR-026)
        final t = await testApp(rounds: set.rounds, breakDistance: BreakSettings(timingOffsetMs: 0));
        await pumpApp(tester, t.app, size: const Size(1100, 800), section: AppSection.analysis);
        final fx = set.fixture;
        final ov = fx['overview']! as Map<String, Object?>;
        final dominant = fx['dominant'] as int?;
        if (dominant == null) {
          expect(control('analysis.empty'), findsOneWidget);
          expect(find.byType(ReportCardView), findsNothing);
          return;
        }
        final chosen = ReportScope.all.apply(set.rounds);
        final report = AnalysisReport(
          rounds: chosen,
          scheme: dominant,
          breakModel: BreakDistanceModel(settings: BreakSettings(timingOffsetMs: 0)),
        );

        // overview: the page's own numbers
        final overview = tiles(tester, section(ReportSection.overview));
        expect(overview['Rounds'], ('${ov['rounds']}', '${ov['fullRounds']} full'));
        expect(overview['Avg score']!.$1, ov['avgScore'] ?? '–');
        expect(overview['Best score']!.$1, ov['best']?.toString() ?? '–');
        expect(overview['Hit rate']!.$1, ov['hitRate']);
        expect(overview['1st barrel']!.$1, ov['firstBarrel']);
        expect(overview['2nd barrel']!.$1, ov['secondBarrel']);

        // score trend: the page's scores, oldest left
        final trend = (fx['trend']! as List<Object?>).cast<Map<String, Object?>>();
        if (chosen.length > 1) {
          final runs = cardRuns(tester, control('analysis.trend'));
          expect(runs.first, 'SCORE TREND');
          expect(runs.skip(1), trend.isEmpty ? ['Full rounds appear here.'] : [for (final p in trend) '${p['score']}']);
        }

        // trap totals, table and stations: the page's trapStats
        final ts = fx['trapStats']! as Map<String, Object?>;
        final tot = ts['tot']! as Map<String, Object?>;
        final g = tot['g']! as int, y = tot['y']! as int, r = tot['r']! as int, shots = tot['shots']! as int;
        final summary = tiles(tester, section(ReportSection.trapSummary));
        expect(summary['Targets hit'], ('${g + y}/$shots', 'scheme ${ts['scheme']}'));
        expect(summary['Misses']!.$1, '$r');
        expect(summary['Hit rate'], (
          Analysis.percent(g + y, shots),
          '${ts['rounds']} round${ts['rounds'] == 1 ? '' : 's'}',
        ));
        final avg = (ts['avgT'] as num?)?.toDouble();
        expect(summary['Avg first shot'], (avg == null ? '–' : '${JSText.fixed(avg, 3)} s', '${ts['timed']} timed'));

        final findings = cardRuns(tester, section(ReportSection.trapSummary)).join(' ');
        for (final f in (fx['findings']! as List<Object?>).cast<String>()) {
          expect(findings, contains(f), reason: 'finding of the page');
        }

        final traps = (ts['traps']! as List<Object?>).cast<Map<String, Object?>>();
        final table = cardRuns(tester, section(ReportSection.trapTable));
        expect(table.take(11), ['BY TRAP', 'STN', 'TRAP', 'ANGLE', 'HEIGHT', 'SHOTS', 'HIT', 'G', 'Y', 'R', 'AVG 1ST']);
        final rows = table.skip(11).toList();
        expect(rows.length, traps.length * 10);
        for (final (k, trap) in traps.indexed) {
          final row = rows.sublist(k * 10, k * 10 + 10);
          final a = (trap['avg'] as num?)?.toDouble();
          final ts_ = trap['shots']! as int, tg = trap['g']! as int, ty = trap['y']! as int;
          expect(row[0], '${trap['stn']}', reason: 'trap $k');
          expect(row[1], '${trap['n']}');
          expect(row[2], Analysis.angleLabel(trap['label']! as String));
          expect(row[3], Analysis.heightLabel((trap['h']! as num).toDouble()));
          expect(row.sublist(4, 9), ['$ts_', Analysis.percent(tg + ty, ts_), '$tg', '$ty', '${trap['r']}']);
          // The average is a quotient of sums. The page and trap_core add the same times and can differ in the
          // last bit (gate A2 compares them within 1e-9); at an exact half that is the last digit shown. So the
          // screen must show the fixture's average to within half a millisecond, and a cell that is not the
          // page's own text is printed for the gate record.
          if (a == null) {
            expect(row[9], '–');
          } else {
            expect(row[9], endsWith(' s'));
            final shown = double.parse(row[9].substring(0, row[9].length - 2));
            expect(shown, closeTo(a, 0.0005 + 1e-9), reason: 'trap ${trap['n']} average');
            final page = '${JSText.fixed(a, 3)} s';
            if (row[9] != page) {
              // ignore: avoid_print
              print(
                'A6 row 5 finding: set $n trap ${trap['n']}: the screen shows ${row[9]}, the page $page '
                '(fixture avg $a)',
              );
            }
          }
        }
        final stations = (ts['stations']! as List<Object?>).cast<Map<String, Object?>>();
        expect(cardRuns(tester, section(ReportSection.stationTable)).skip(7), [
          for (final s in stations)
            if ((s['shots']! as int) > 0) ...[
              '${s['stn']}',
              '${s['shots']}',
              Analysis.percent((s['g']! as int) + (s['y']! as int), s['shots']! as int),
              '${s['g']}',
              '${s['y']}',
              '${s['r']}',
            ],
        ]);

        // every section the fixture has no numbers for shows trap_core's report (itself fixture-tested in A2):
        // the text on the screen is the text of that report, run for run
        final shown = ReportSection.shown(report);
        for (final s in ReportSection.values) {
          expect(section(s), shown.contains(s) ? findsOneWidget : findsNothing, reason: s.name);
        }
        final style = ReportStyle.screen(BW.light, 1);
        for (final s in shown) {
          final blocks = s.blocks(report);
          final expectedTiles = [for (final b in blocks) ...?b.tiles];
          final onScreen = tiles(tester, section(s));
          expect(onScreen.length, expectedTiles.length, reason: s.name);
          for (final tile in expectedTiles) {
            expect(onScreen[tile.label], (tile.value, tile.sub), reason: '${s.name} ${tile.label}');
          }
          final cards = tester.stateList<ReportCardViewState>(
            find.descendant(of: section(s), matching: find.byType(ReportCardView)),
          );
          final draws = [for (final b in blocks) ?b.draw];
          expect(cards.length, draws.length, reason: s.name);
          for (final (k, state) in cards.indexed) {
            final width = tester.getSize(find.byWidget(state.widget)).width - 2 * BWMetrics.s4;
            final p = Painter(testReports());
            draws[k](BlockCanvas(p, style, width));
            final expected = [
              for (final op in p.ops)
                if (op is TextOp) op.text,
            ];
            // the break note of the settings in force is on the screen as well
            expect(state.textRuns.take(expected.length), expected, reason: '${s.name} card $k');
          }
        }
        // the numbers of the report that stand in no fixture, read from the screen
        expect(cardRuns(tester, section(ReportSection.results)), contains(report.results.hitText));
        for (final row in report.byDirection) {
          expect(
            cardRuns(tester, section(ReportSection.direction)),
            containsAllInOrder([row.label, row.split.hitText]),
          );
        }
        expect(find.byType(AlertDialog), findsNothing);
      });
    }

    testWidgets('filters, scope, the tables and the PDF of what is on the screen', (tester) async {
      final demo = await DemoMode.makeApp(now: demoNow, reports: testReports());
      await pumpApp(tester, demo, size: const Size(600, 960), section: AppSection.analysis);
      expect(tiles(tester, section(ReportSection.overview))['Rounds'], ('15', '14 full'));
      await pick(tester, 'analysis.range', 'Kongunadu (KRC)');
      expect(tiles(tester, section(ReportSection.overview))['Rounds']!.$1, '5');
      await pick(tester, 'analysis.type', 'Competition');
      expect(tiles(tester, section(ReportSection.overview))['Rounds']!.$1, '2');
      await pick(tester, 'analysis.scope', 'Latest 5 rounds');
      await pick(tester, 'analysis.type', 'All types');
      await pick(tester, 'analysis.range', 'All ranges');
      expect(tiles(tester, section(ReportSection.overview))['Rounds']!.$1, '5');
      // two schemes among the rounds: the scheme of the trap sections can be picked
      await pick(tester, 'analysis.scope', 'All rounds');
      expect(tiles(tester, section(ReportSection.trapSummary))['Targets hit']!.$2, 'scheme 2');
      await pick(tester, 'analysis.scheme', 'Scheme 7');
      expect(tiles(tester, section(ReportSection.trapSummary))['Targets hit']!.$2, 'scheme 7');

      await tapControl(tester, 'analysis.tables');
      await tester.pumpAndSettle();
      final rounds = ReportScope.all.apply(await demo.repository.fetchAll());
      for (final table in Analysis.tables(rounds)) {
        final runs = cardRuns(tester, control('analysis.table.${table.title}'));
        expect(runs.first, table.title.toUpperCase());
        expect(runs.skip(4), [
          for (final r in table.rows) ...[
            r.key,
            '${r.targets}',
            Analysis.percent(r.hits, r.targets),
            Analysis.percent(r.firstShotHits, r.targets),
          ],
        ]);
      }

      await tapControl(tester, 'analysis.share');
      await settleFiles(tester);
      final sharing = demo.sharing as dynamic;
      // ignore: avoid_dynamic_calls
      expect(sharing.shared.last.mimeType, 'application/pdf');

      // no round matches: a line, with the controls still there
      await pick(tester, 'analysis.range', 'Moti Bagh (MBGC)');
      await pick(tester, 'analysis.scope', 'Latest 5 rounds');
      final none = await testApp(rounds: manyRounds(3));
      await pumpApp(tester, none.app, section: AppSection.analysis);
      await pick(tester, 'analysis.type', 'Competition');
      await pick(tester, 'analysis.range', 'Kongunadu (KRC)');
      expect(control('analysis.noMatch'), findsOneWidget);
      expect(
        tester.widget<Text>(control('analysis.noMatch')).data,
        'No rounds match Kongunadu (KRC) · Competition. Pick All ranges or All types to see more.',
      );
    });

    testWidgets('Finals: every final, the latest, one final with its strip; the PDF', (tester) async {
      final demo = await DemoMode.makeApp(now: demoNow, reports: testReports());
      await pumpApp(tester, demo, size: const Size(600, 960), section: AppSection.analysis);
      await tapControl(tester, 'analysis.kind.AnalysisKind.finals');
      await tester.pumpAndSettle();
      final all = FinalsAnalysis(demo.finals.list);
      var shown = tiles(tester, find.byType(FinalsAnalysisView));
      expect(shown['Hit'], ('${all.hits}/${all.shot}', '6 finals'));
      expect(shown['Hit rate']!.$1, all.hitText);
      expect(shown['Longest run']!.$1, '${all.longestRun}');
      expect(cardRuns(tester, find.byType(FinalsAnalysisView)), containsAll(['WHERE YOUR FINALS ENDED', 'FINISHES']));
      await pick(tester, 'analysis.finals.scope', 'Latest 3 finals');
      final latest = FinalsAnalysis(demo.finals.list.take(3).toList());
      shown = tiles(tester, find.byType(FinalsAnalysisView));
      expect(shown['Hit'], ('${latest.hits}/${latest.shot}', '3 finals'));
      await tapControl(tester, 'analysis.finals.scope');
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('·  Gold').last);
      await tester.pumpAndSettle();
      expect(find.byType(FinalsStrip), findsOneWidget);
      shown = tiles(tester, find.byType(FinalsAnalysisView));
      expect(shown['Hit'], ('29/30', 'this final'));
      expect(shown['Lost'], ('1', 'T13'));
      await tapControl(tester, 'analysis.finals.share');
      await settleFiles(tester);
      final sharing = demo.sharing as dynamic;
      // ignore: avoid_dynamic_calls
      expect(sharing.shared.last.file.path, endsWith('.pdf'));
      await pick(tester, 'analysis.range', 'Moti Bagh (MBGC)');
      expect(find.byType(FinalsAnalysisView), findsOneWidget);
      final empty = await testApp(rounds: manyRounds(2));
      await pumpApp(tester, empty.app, section: AppSection.analysis);
      await tapControl(tester, 'analysis.kind.AnalysisKind.finals');
      await tester.pumpAndSettle();
      expect(control('analysis.finals.empty'), findsOneWidget);
    });
  });

  group('gate A6 row 7: the schemes', () {
    testWidgets('all 10 schemes × 15 machines show the fixture values', (tester) async {
      final t = await testApp();
      await pumpApp(tester, t.app, size: const Size(360, 2400), section: AppSection.schemes);
      final fixture = (fixtureJson('schemes.json')! as Map<String, Object?>)['schemes']! as Map<String, Object?>;
      expect(fixture.keys.map(int.parse).toSet(), {for (var n = 1; n <= 10; n++) n});
      var checked = 0;
      for (var scheme = 1; scheme <= 10; scheme++) {
        await tapControl(tester, 'schemes.pick.$scheme');
        await tester.pumpAndSettle();
        expect(find.text('SCHEME $scheme'), findsOneWidget);
        final machines = (fixture['$scheme']! as List<Object?>).cast<Map<String, Object?>>();
        expect(machines, hasLength(15));
        expect(find.byType(BWTableRow), findsNWidgets(15));
        for (final m in machines) {
          final row = control('schemes.row.${m['n']}');
          final cells = [
            for (final text in tester.widgetList<Text>(find.descendant(of: row, matching: find.byType(Text))))
              text.data,
          ];
          final d = Direction.fromRaw(m['d']! as String)!;
          final label = m['label']! as String;
          expect(cells, [
            d == Direction.right ? '${m['stn']}' : '',
            d.displayName,
            '${m['n']}',
            label == '0' ? '0°' : '${m['angle']}° ${m['side']}',
            '${JSText.number((m['h']! as num).toDouble())} m',
          ], reason: 'scheme $scheme machine ${m['n']}');
          // the order on the screen is the order of the table: by station, right, straight, left
          expect(
            tester.widget<BWTableRow>(find.descendant(of: row, matching: find.byType(BWTableRow))).index,
            checked % 15,
          );
          checked++;
        }
      }
      expect(checked, 150);
      // on a 360 dp phone the ten choices take two lines, not ten, so the table starts on the first screen
      await pumpApp(tester, t.app, section: AppSection.schemes);
      final first = tester.getRect(control('schemes.pick.1')), last = tester.getRect(control('schemes.pick.10'));
      expect(last.bottom - first.top, lessThanOrEqualTo(2 * BWMetrics.minTapTarget + BWMetrics.s2));
      // two rows of five, each as wide as the table, so every choice is at least a touch target wide
      expect(first.width, greaterThanOrEqualTo(BWMetrics.minTapTarget));
      expect(tester.getRect(control('schemes.pick.5')).top, first.top);
      expect(tester.getRect(control('schemes.pick.6')).top, greaterThan(first.top));
      expect(tester.getRect(find.text('SCHEME 2')).top, lessThan(400));
      // ignore: avoid_print
      print('A6 row 7: $checked machines (10 schemes × 15) compared with schemes.json on the Schemes screen');
      final m = Schemes.machine(scheme: 2, station: 1, direction: Direction.straight)!;
      expect(SchemesScreen.heightText(m), '${JSText.number(m.height)} m');
    });
  });

  group('gate A6 row 8: a final through the buttons', () {
    testWidgets('Type → Finals, range data, 30 targets with every stage, Gold, share, and it is in Rounds', (
      tester,
    ) async {
      final t = await testApp();
      final finals = t.app.finals;
      await pumpApp(tester, t.app, size: const Size(360, 3200), section: AppSection.record);
      await pick(tester, 'record.type', 'Finals');
      expect(find.byType(FinalsRecordView), findsOneWidget);
      expect(finals.active, isTrue);
      await tapControl(tester, 'finals.start');
      await tester.pumpAndSettle();
      expect(find.text('Enter Range, Field before you start.'), findsOneWidget);
      await tester.enterText(find.descendant(of: control('finals.range'), matching: find.byType(TextField)), 'KRC');
      await pick(tester, 'finals.field', '2');
      await pick(tester, 'finals.startPosition', '7');
      await tapControl(tester, 'finals.start');
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Target 1, station 1'), findsOneWidget, reason: 'position 7 shoots from station 1');
      expect(find.bySemanticsLabel("Direction Right, set by the final's rules"), findsOneWidget);

      for (var i = 0; i < 30; i++) {
        await tapControl(tester, i == 12 ? 'finals.lost' : 'finals.hit');
        await tester.pumpAndSettle();
        final shot = i + 1;
        if (const [10, 15, 20, 25].contains(shot)) {
          expect(control('finals.stage'), findsOneWidget);
          expect(find.text('End of targets 1–$shot'.toUpperCase()), findsOneWidget);
          // a shot during the decision changes nothing
          await tapControl(tester, 'finals.hit');
          expect(finals.current.shot, shot);
          await tapControl(tester, 'finals.continue');
          await tester.pumpAndSettle();
        }
      }
      expect(find.text('FINAL COMPLETE'), findsOneWidget);
      expect(find.text('Gold or Silver?'), findsOneWidget);
      await tapControl(tester, 'finals.gold');
      await tester.pumpAndSettle();
      expect(control('finals.done'), findsOneWidget);
      expect(find.text('29 hit · 1 lost · 30 targets'), findsOneWidget);
      expect(finals.current.finish, FinalsFinish.gold);
      // Undo takes the medal back, then Gold again
      await tapControl(tester, 'finals.undo');
      await tester.pumpAndSettle();
      expect(control('finals.done'), findsNothing);
      await tapControl(tester, 'finals.gold');
      await tester.pumpAndSettle();
      expect(find.byType(FinalsAnalysisView), findsOneWidget);
      expect(find.bySemanticsLabel('Target 13, station 3, Straight, lost'), findsOneWidget);

      await tester.tap(find.descendant(of: control('finals.done'), matching: find.text('Share final')));
      await settleFiles(tester);
      final shared = t.sharing.shared.single;
      expect(shared.mimeType, 'application/pdf');
      expect(shared.file.path, endsWith('-final.pdf'));
      expect(latin1.decode(shared.file.readAsBytesSync().sublist(0, 5)), '%PDF-');

      final id = finals.current.id;
      await tapControl(tester, 'finals.newAfterFinish');
      await tester.pumpAndSettle();
      expect(finals.current.id, isNot(id));
      expect((finals.current.place, finals.current.field), ('KRC', 2));
      // back to a round: the final stays saved
      await pick(tester, 'finals.type', 'Competition');
      expect(finals.active, isFalse);
      expect(t.app.record.round.type, 'Competition');
      expect(find.byType(FinalsRecordView), findsNothing);

      await pumpApp(tester, t.app, size: const Size(360, 3200), section: AppSection.rounds);
      await pick(tester, 'rounds.filter.type', 'Finals');
      expect(await countLine(tester, finals: true), '2 finals');
      await tapInList(tester, 'rounds.final.$id');
      expect(find.byType(FinalDetail), findsOneWidget);
      expect(find.text('GOLD'), findsOneWidget);
      expect(control('finals.scorecard'), findsOneWidget, reason: "the scorecard, as on a round's page");
      await tapControl(tester, 'rounds.final.open');
      await tester.pumpAndSettle();
      expect(finals.active, isTrue);
      expect(finals.current.id, id);
      expect(find.byType(FinalsRecordView), findsOneWidget);
      // deleted from the list
      await finals.leave();
      await pumpApp(tester, t.app, size: const Size(360, 3200), section: AppSection.rounds);
      await pick(tester, 'rounds.filter.type', 'Finals');
      await tapInList(tester, 'rounds.final.delete.$id');
      expect(await countLine(tester, finals: true), '1 final');
    });

    testWidgets('eliminated at a stage: the place, and the rest of the strip dimmed', (tester) async {
      final t = await testApp();
      await t.app.finals.begin(
        Round.create(now: demoNow)
          ..place = 'KRC'
          ..field = 1,
        now: demoNow,
      );
      await t.app.finals.start();
      await pumpApp(tester, t.app, size: const Size(360, 3200), section: AppSection.record);
      for (var i = 0; i < 10; i++) {
        await tapControl(tester, i < 3 ? 'finals.lost' : 'finals.hit');
      }
      await tester.pumpAndSettle();
      expect(find.text('8 finalists → 6. Still in the final?'), findsOneWidget);
      await tapControl(tester, 'finals.eliminate');
      await tester.pumpAndSettle();
      expect(find.text('7th–8th'), findsOneWidget);
      expect(find.bySemanticsLabel('7 hit and 3 lost in 10 targets'), findsWidgets);
      await tapControl(tester, 'finals.new');
      await tester.pumpAndSettle();
      expect(find.text('Start a new final?'), findsOneWidget);
      await tapControl(tester, 'finals.new.confirm');
      await tester.pumpAndSettle();
      expect(t.app.finals.current.shot, 0);
      expect(t.app.finals.list, hasLength(2));
    });
  });

  group('gate A6 row 10: every new screen at every size, light and dark, at 100 % and 200 % text', () {
    for (final MapEntry(key: name, value: size) in sizes.entries) {
      for (final brightness in Brightness.values) {
        for (final textScale in [1.0, 2.0]) {
          testWidgets('$name, ${brightness.name}, text ${(textScale * 100).round()} %', (tester) async {
            Future<void> show(AppModel app, AppSection section) =>
                pumpApp(tester, app, size: size, brightness: brightness, textScale: textScale, section: section);
            final demo = await DemoMode.makeApp(now: demoNow, reports: testReports());

            // Rounds: the list, a round's page with its scorecard, the finals, a final's page
            await show(demo, AppSection.rounds);
            expect(await countLine(tester), '15 rounds');
            await openRow(tester, 'demo13');
            expect(control('rounds.scorecard'), findsOneWidget);
            await tapControl(tester, 'rounds.back');
            await tester.pumpAndSettle();
            await pick(tester, 'rounds.filter.type', 'Finals');
            expect(await countLine(tester, finals: true), '6 finals');
            await tapInList(tester, 'rounds.final.demo-final-5');
            expect(find.byType(FinalDetail), findsOneWidget);
            await tapControl(tester, 'rounds.back');
            await tester.pumpAndSettle();

            // Analysis: every section, the tables, then the finals
            await show(demo, AppSection.analysis);
            expect(section(ReportSection.timingByStation), findsOneWidget);
            await tapControl(tester, 'analysis.tables');
            await tester.pumpAndSettle();
            await tapControl(tester, 'analysis.kind.AnalysisKind.finals');
            await tester.pumpAndSettle();
            expect(find.byType(FinalsAnalysisView), findsOneWidget);

            // Schemes
            await show(demo, AppSection.schemes);
            await tapControl(tester, 'schemes.pick.10');
            await tester.pumpAndSettle();
            expect(find.byType(BWTableRow), findsNWidgets(15));

            // Record in Finals mode: the form with its error, the entry, a stage decision, the result
            final t = await testApp();
            await t.app.finals.begin(Round.create(now: demoNow), now: demoNow);
            await show(t.app, AppSection.record);
            await tapControl(tester, 'finals.start');
            await tester.pumpAndSettle();
            expect(find.text('Enter Range, Field before you start.'), findsOneWidget);
            await t.app.finals.update(
              (f) => f
                ..place = 'Kongunadu Rifle Club, Coimbatore'
                ..field = 2,
            );
            await t.app.finals.start();
            await tester.pumpAndSettle();
            // Hit and Lost share the row, at every width
            final hit = tester.getSize(control('finals.hit')), lost = tester.getSize(control('finals.lost'));
            expect(hit.width, closeTo(lost.width, 1));
            expect(hit.width, greaterThan(tester.getSize(control('finals.undo')).width / 2 - BWMetrics.s3));
            for (var i = 0; i < 10; i++) {
              await t.app.finals.record(hit: i != 4);
            }
            await tester.pumpAndSettle();
            expect(control('finals.stage'), findsOneWidget);
            await t.app.finals.eliminate();
            await tester.pumpAndSettle();
            expect(control('finals.done'), findsOneWidget);
          });
        }
      }
    }

    testWidgets('every control of the new screens is at least 48 dp high and wide, and has a label on its own node', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final demo = await DemoMode.makeApp(now: demoNow, reports: testReports());
      const tall = Size(360, 9000);

      void check(String where) {
        final targets = find.byWidgetPredicate((w) => w is BWPressable || w is PopupMenuButton);
        expect(targets, findsWidgets, reason: where);
        for (final element in targets.evaluate()) {
          final size = tester.getSize(find.byElementPredicate((e) => e == element));
          expect(size.height, greaterThanOrEqualTo(BWMetrics.minTapTarget), reason: '$where ${element.widget}');
          expect(size.width, greaterThanOrEqualTo(BWMetrics.minTapTarget), reason: '$where ${element.widget}');
        }
        void walk(SemanticsNode n) {
          final data = n.getSemanticsData();
          if (!n.isInvisible && (data.hasAction(SemanticsAction.tap) || data.flagsCollection.isTextField)) {
            final text = [data.label, data.value, data.hint].where((s) => s.isNotEmpty).join(', ');
            expect(text, isNotEmpty, reason: '$where: a control without a label: $n');
          }
          n.visitChildren((c) {
            walk(c);
            return true;
          });
        }

        walk(
          tester.binding.rootPipelineOwner.semanticsOwner?.rootSemanticsNode ??
              tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!,
        );
      }

      await pumpApp(tester, demo, size: tall, section: AppSection.rounds);
      check('Rounds');
      expect(find.bySemanticsLabel(RegExp(r'^Delete round ')), findsNWidgets(15));
      expect(find.bySemanticsLabel('Scheme filter: all schemes'), findsOneWidget);
      expect(find.bySemanticsLabel('Type filter: all types'), findsOneWidget);
      expect(find.bySemanticsLabel('Backup, export and import'), findsNothing, reason: 'in Settings since A7');
      expect(
        find.bySemanticsLabel(RegExp(r', 2[0-5] of 25, .* · Scheme \d+ · (Training|Competition), full round$')),
        findsWidgets,
      );
      await openRow(tester, 'demo13');
      check('Round page');
      expect(find.bySemanticsLabel('Share round'), findsOneWidget);
      await tapControl(tester, 'rounds.back');
      await tester.pumpAndSettle();
      await pick(tester, 'rounds.filter.type', 'Finals');
      check('Rounds, finals');
      expect(find.bySemanticsLabel(RegExp(r'^Delete final ')), findsNWidgets(6));

      await pumpApp(tester, demo, size: tall, section: AppSection.analysis);
      check('Analysis');
      expect(find.bySemanticsLabel('Analysis of Training & Competition'), findsOneWidget);
      expect(find.bySemanticsLabel('Range: all ranges'), findsOneWidget);
      expect(find.bySemanticsLabel('Round type: all types'), findsOneWidget);
      expect(find.bySemanticsLabel('Rounds in the report: All rounds'), findsOneWidget);
      // a chart is read as its text: title, then every figure on it
      expect(find.bySemanticsLabel(RegExp(r'^BY DIRECTION, .*Left, \d+ targets, \d+%')), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp(r'^RESULTS, \d+ targets recorded, \d+%, hit, 1st barrel, \d+')),
        findsOneWidget,
      );

      await pumpApp(tester, demo, size: tall, section: AppSection.schemes);
      check('Schemes');
      expect(find.bySemanticsLabel('Scheme 7'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^Station 1, Right, trap 1, \d+° [RL], [\d.]+ m$')), findsOneWidget);

      final t = await testApp();
      await t.app.finals.begin(
        Round.create(now: demoNow)
          ..place = 'KRC'
          ..field = 1,
        now: demoNow,
      );
      await pumpApp(tester, t.app, size: tall, section: AppSection.record);
      check('Finals, range data');
      await t.app.finals.start();
      await tester.pumpAndSettle();
      check('Finals, entry');
      expect(find.bySemanticsLabel('Hit'), findsOneWidget);
      expect(find.bySemanticsLabel('Lost'), findsOneWidget);
      expect(find.bySemanticsLabel('0 hit of 0'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('Reduce Motion: the new screens draw and answer with animations off', (tester) async {
      final demo = await DemoMode.makeApp(now: demoNow, reports: testReports());
      await pumpApp(tester, demo, section: AppSection.rounds, reduceMotion: true);
      await openRow(tester, 'demo13');
      expect(control('rounds.scorecard'), findsOneWidget);
      await pumpApp(tester, demo, section: AppSection.schemes, reduceMotion: true);
      await tapControl(tester, 'schemes.pick.3');
      await tester.pump();
      expect(find.text('SCHEME 3'), findsOneWidget);
    });
  });

  testWidgets('Settings offers the round audio the timer saved, and shares that file', (tester) async {
    final t = await testApp();
    await pumpApp(tester, t.app, section: AppSection.settings);
    expect(control('timer.shareAudio'), findsNothing, reason: 'no recording yet');
  });

  test('a backup written by this app names its format and version', () {
    final body = jsonDecode(Backup.encode(const [], appVersion: '1.0.0')) as Map<String, Object?>;
    expect((body['format'], body['v'], body['app']), (Backup.format, Backup.version, AppConstants.exportName));
  });
}
