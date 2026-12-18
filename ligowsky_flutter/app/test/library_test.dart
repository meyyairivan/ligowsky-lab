// Phase A6 without a screen: the Rounds list model (summaries only), the exports (CSV, backup, scorecards,
// reports) and the import. Gate A6 rows 1, 2, 3, 8 and 9.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/analysis_filters.dart';
import 'package:ligowsky/app_settings.dart';
import 'package:ligowsky/bootstrap.dart';
import 'package:ligowsky/demo_mode.dart';
import 'package:ligowsky/finals_model.dart';
import 'package:ligowsky/library_actions.dart';
import 'package:ligowsky/rounds_model.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_data/trap_data.dart';
import 'package:trap_platform/trap_platform.dart';
import 'package:trap_reports/trap_reports.dart';

import 'support/a6.dart';
import 'support/pump.dart' show demoNow;
import 'support/reports.dart';

/// [n] rounds, one a minute, newest last; every third at "Kongunadu (KRC)", every fourth scheme 7.
List<Round> manyRounds(int n) => [
  for (var k = 0; k < n; k++)
    () {
      final r = Round.create(now: DateTime(2026).add(Duration(minutes: k)))
        ..id = 'r${k.toString().padLeft(4, '0')}'
        ..place = k % 3 == 0 ? 'Kongunadu (KRC)' : 'Moti Bagh (MBGC)'
        ..scheme = k % 4 == 0 ? 7 : 2
        ..type = k.isEven ? 'Training' : 'Competition';
      r.sessionId = SessionID.base(date: r.date, startTime: r.startTime, shooter: 'Mohammad Tajudeen');
      final targets = k % 5 == 0 ? 12 : Round.targetCount;
      for (var i = 0; i < targets; i++) {
        r.directions[i] = const [
          Direction.right,
          Direction.right,
          Direction.straight,
          Direction.left,
          Direction.left,
        ][i % 5];
        r.results[i] = (i + k) % 7 == 0 ? TargetResult.lost : TargetResult.hitFirst;
      }
      return r;
    }(),
];

void main() {
  group('gate A6 row 1: the Rounds list reads summaries, a page at a time', () {
    test('2,000 rounds: the first screen is one page of 60 summaries and a count; no round is loaded', () async {
      final t = await testApp(rounds: manyRounds(2000));
      final model = RoundsModel(repository: t.repository);
      await model.reload();
      expect(model.rows, hasLength(RoundsModel.pageSize));
      expect(model.total, 2000);
      expect(model.hasMore, isTrue);
      expect(model.rows.first.id, 'r1999', reason: 'newest first');
      expect(t.repository.pages, [(60, 0)]);
      await model.loadMore();
      await model.loadMore();
      expect(model.rows, hasLength(180));
      expect(model.rows.map((r) => r.id).toSet(), hasLength(180), reason: 'no row twice');
      expect(t.repository.pages, [(60, 0), (60, 60), (60, 120)]);
      // the wall: the list never asks for full rounds
      expect(t.repository.called('fetchAll'), 0);
      expect(t.repository.called('fetch'), 0);
      expect(t.repository.called('fetchSummaries'), 3);
    });

    test('a round that was opened and never used is not listed; one with an entry is', () async {
      final t = await testApp(rounds: manyRounds(3));
      final model = RoundsModel(repository: t.repository);
      await t.app.record.newRound();
      await model.reload();
      expect(model.total, 3);
      expect(await t.repository.inner.count(), 4, reason: 'saved, so it is there when the app opens again');
      await t.app.record.updateSetup(
        (r) => r
          ..place = 'Kongunadu (KRC)'
          ..field = 1,
      );
      await model.reload();
      expect(model.total, 3, reason: 'range data alone does not list it');
      await t.app.record.start();
      await t.app.record.record(direction: Direction.left);
      await model.reload();
      expect(model.total, 4);
    });

    test('search and filters go to the query, and each change starts again at the first page', () async {
      final t = await testApp(rounds: manyRounds(300));
      final model = RoundsModel(repository: t.repository);
      await model.reload();
      await model.loadMore();
      await model.setText('kongunadu');
      expect(model.total, 100);
      expect(model.rows, hasLength(60));
      expect(model.rows.every((r) => r.place == 'Kongunadu (KRC)'), isTrue);
      await model.setScheme(7);
      expect(model.rows.every((r) => r.scheme == 7), isTrue);
      await model.setType('Training');
      expect(model.rows.every((r) => r.type == 'Training'), isTrue);
      await model.setFullOnly(on: true);
      expect(model.rows.every((r) => r.isFull), isTrue);
      expect(model.total, model.rows.length, reason: 'fewer than a page are left');
      expect(model.hasMore, isFalse);
      expect(
        model.filter,
        RoundFilter(scheme: 7, type: 'Training', fullOnly: true, startedOnly: true, text: 'kongunadu'),
      );
      // setting a filter to what it is asks nothing
      final before = t.repository.called('fetchSummaries');
      await model.setScheme(7);
      expect(t.repository.called('fetchSummaries'), before);
      await model.setText('20260101-0003');
      await model.setScheme(null);
      await model.setType(null);
      await model.setFullOnly(on: false);
      expect(model.rows.map((r) => r.id), ['r0003'], reason: 'by session id');
      expect(t.repository.called('fetchAll'), 0);
      expect(t.repository.called('fetch'), 0);
    });

    test('an answer that arrives after a newer request is dropped', () async {
      final t = await testApp(rounds: manyRounds(50));
      final model = RoundsModel(repository: t.repository);
      final first = model.setText('kongunadu');
      final second = model.setText('');
      await Future.wait([first, second]);
      expect(model.total, 50);
    });

    test('delete reads the one round it removes, and Undo puts it back', () async {
      final t = await testApp(rounds: manyRounds(5));
      final model = RoundsModel(repository: t.repository);
      await model.reload();
      await model.delete('r0002');
      expect(model.rows.map((r) => r.id), ['r0004', 'r0003', 'r0001', 'r0000']);
      expect(model.deleted?.id, 'r0002');
      expect(t.repository.called('fetch'), 1);
      expect(t.repository.called('fetchAll'), 0);
      await model.undoDelete();
      expect(model.total, 5);
      expect(model.deleted, isNull);
      expect(model.rows[2].id, 'r0002');
    });

    test('2,000 rounds in the database on this PC: the first page, timed (a PC reading, not the phone)', () async {
      final folder = Directory.systemTemp.createTempSync('rounds-');
      final database = DriftRoundRepository(TrapDatabase.open(TrapDatabase.fileIn(folder)));
      addTearDown(() async {
        await database.close();
        folder.deleteSync(recursive: true);
      });
      await database.saveMany(manyRounds(2000));
      final model = RoundsModel(repository: database);
      await model.reload(); // opens the file
      final times = <int>[];
      for (var n = 0; n < 5; n++) {
        final watch = Stopwatch()..start();
        await model.reload();
        times.add(watch.elapsedMicroseconds);
      }
      times.sort();
      expect(model.rows, hasLength(60));
      expect(model.total, 2000);
      // ignore: avoid_print
      print(
        'A6 row 1, this PC: first page of 2,000 rounds (60 summaries + count), median of 5: '
        '${(times[2] / 1000).toStringAsFixed(1)} ms; fastest ${(times.first / 1000).toStringAsFixed(1)} ms',
      );
      expect(times[2], lessThan(50000), reason: 'under 50 ms on this PC');
    });
  });

  group('gate A6 row 2: the CSV', () {
    test('each fixture round exported through the share button is the fixture CSV, byte for byte', () async {
      final fixtures = fixtureRounds();
      // The page's release delay (50 ms, BRK_DEF), which the fixture CSV was written with; the app's default is
      // 150 ms since ADR-025.
      final t = await testApp(
        rounds: [for (final f in fixtures) f.round],
        breakDistance: BreakSettings(releaseDelayMs: 50),
      );
      var compared = 0;
      for (final (n, f) in fixtures.indexed) {
        if (f.round.recorded == 0) {
          // the page writes a header-only file; the exporter does the same for a round with nothing recorded
          expect(f.csv.trim().split('\n'), hasLength(1), reason: 'round $n');
        }
        final result = await LibraryActions.shareRound(t.app, f.round, ExportFormat.csv);
        final bytes = result!.file.readAsBytesSync();
        expect(bytes, utf8.encode(f.csv), reason: 'round $n');
        expect(t.sharing.shared.last.mimeType, 'text/csv');
        expect(result.filename, endsWith('.csv'));
        compared++;
      }
      expect(compared, 7);
      // ignore: avoid_print
      print(
        'A6 row 2: $compared fixture rounds exported; each file equals rounds.json[n].csv less choke, byte for byte',
      );
    });

    test('the column layout is the fixture header, and a cell that starts a formula is made text', () async {
      final header = fixtureRounds().first.csv.split('\n').first;
      expect(CSVExport.header.join(','), header);
      final r = fixtureRounds().first.round.copy()
        ..place = '=HYPERLINK("http://x","y")'
        ..notes = '+1+1'
        ..shooter = '@SUM(A1)'
        ..weapon = '-2+3';
      final t = await testApp(rounds: [r]);
      final result = await LibraryActions.shareRound(t.app, r, ExportFormat.csv);
      final rows = const LineSplitter().convert(result!.file.readAsStringSync()).skip(1).toList();
      expect(rows, isNotEmpty);
      for (final row in rows) {
        expect(row, contains('\'=HYPERLINK'), reason: 'a leading = is quoted as text');
        expect(row, contains("'+1+1"));
        expect(row, contains("'@SUM(A1)"));
        expect(row, contains("'-2+3"));
        for (final cell in row.split(',')) {
          expect(RegExp(r'^"?[=+@\t\r]').hasMatch(cell), isFalse, reason: 'cell $cell');
        }
      }
    });

    test('all rounds as CSV: every recorded target of every round, in the order of the library', () async {
      final fixtures = fixtureRounds();
      final t = await testApp(rounds: [for (final f in fixtures) f.round]);
      final result = await LibraryActions.shareLibrary(t.app, ExportFormat.csv, title: 'Export all rounds as CSV');
      final lines = const LineSplitter().convert(result!.file.readAsStringSync());
      final expected = fixtures.fold(0, (sum, f) => sum + const LineSplitter().convert(f.csv).length - 1);
      expect(lines.length - 1, expected);
      expect(result.filename, matches(r'^LIGOWSKY-LAB-rounds-\d{4}-\d{2}-\d{2}\.csv$'));
      expect(t.repository.called('fetchAll'), 1, reason: 'an export may load the rounds (CLAUDE.md rule 14)');
    });
  });

  group('gate A6 row 3: the JSON export comes back as the same rounds', () {
    test('a backup of the fixture rounds and the demo finals restores into an empty app, round for round', () async {
      // the fixture rounds carry a 7.x server user id; an import drops it (no accounts in this app), so the rounds
      // of this test are the fixture rounds as this app holds them: without one
      final rounds = [
        for (final (n, f) in fixtureRounds().indexed)
          f.round.copy()
            ..id = 'fx$n'
            ..uid = '',
      ];
      final finals = DemoMode.sampleFinals(now: demoNow);
      final from = await testApp(rounds: rounds, finals: finals);
      final result = await LibraryActions.shareLibrary(from.app, ExportFormat.json, title: 'Back up all rounds');
      expect(result!.filename, matches(r'^LIGOWSKY-LAB-backup-\d{4}-\d{2}-\d{2}\.trapbackup\.json$'));
      expect(from.sharing.shared.single.mimeType, 'application/json');
      final text = result.file.readAsStringSync();
      final body = jsonDecode(text) as Map<String, Object?>;
      expect(body['format'], Backup.format);
      expect(body['v'], Backup.version);
      expect((body['rounds']! as List).first, containsPair('doc', containsPair('v', RoundDocument.version)));

      final to = await testApp();
      to.picker.next.add(picked(text));
      final outcome = await LibraryActions.importBackup(to.app);
      expect(outcome!.failed, isFalse, reason: outcome.text);
      expect(outcome.text, startsWith('7 added, 0 replaced, 0 already present.'));
      expect(outcome.text, endsWith('6 finals added.'));
      expect(to.picker.asked, [Backup.maxBytes]);
      final restored = {for (final r in await to.repository.inner.fetchAll()) r.id: r};
      for (final r in rounds) {
        // imports are sanitised at the boundary; a round that was already clean comes back as it was
        expect(restored[r.id], Validation.sanitized(r), reason: r.id);
        expect(RoundDocument.document(restored[r.id]!, now: demoNow), RoundDocument.document(r, now: demoNow));
      }
      expect({for (final f in await to.finals.all()) f.id: f}, {for (final f in finals) f.id: f});
      expect(to.app.finals.list, hasLength(6), reason: 'the list on screen was read again');
      expect(to.app.libraryVersion, 1, reason: 'lists are told');

      // a second import of the same file replaces nothing
      to.picker.next.add(picked(text));
      final again = await LibraryActions.importBackup(to.app);
      // one fixture round has a value the validation reports; it is written, and counted in the line
      expect(again!.text, '0 added, 0 replaced, 7 already present. 1 with values to check.');
    });

    test('a round already on the phone is never replaced by an import', () async {
      final mine = fixtureRounds().first.round.copy()..id = 'same';
      final theirs = mine.copy()..place = 'Somewhere else';
      final t = await testApp(rounds: [mine]);
      t.picker.next.add(picked(Backup.encode([theirs], appVersion: '0')));
      final outcome = await LibraryActions.importBackup(t.app);
      expect(outcome!.text, '0 added, 0 replaced, 1 already present.');
      expect((await t.repository.inner.fetch('same'))!.place, mine.place);
    });

    test('what the Swift importer accepts is accepted: a single document, a list, the 7.x cache shapes', () async {
      final r = fixtureRounds()[2].round.copy()
        ..id = 'one'
        ..uid = '';
      final doc = RoundDocument.document(r, now: demoNow);
      final shapes = <String, Object?>{
        'a backup': jsonDecode(Backup.encode([r], appVersion: '0')),
        'a single document with an id': {...doc, 'id': 'one'},
        'a list of rows': [
          {'id': 'one', 'uid': 'u', 'doc': doc},
        ],
        'the 7.x rounds cache': {
          'u': [
            {'id': 'one', 'uid': 'u', 'doc': doc},
          ],
        },
        'the 7.x pending queue': {
          'one': {'id': 'one', 'uid': 'u', 'doc': doc, 'at': 1},
        },
      };
      for (final MapEntry(key: name, value: shape) in shapes.entries) {
        final t = await testApp();
        t.picker.next.add(picked(jsonEncode(shape)));
        final outcome = await LibraryActions.importBackup(t.app);
        expect(outcome!.failed, isFalse, reason: '$name: ${outcome.text}');
        expect(outcome.text, startsWith('1 added'), reason: name);
        expect(await t.repository.inner.fetch('one'), Validation.sanitized(r), reason: name);
      }
    });

    test('an import is sanitised, then reported: bad values are repaired and counted, nothing is a dialog', () async {
      final r = fixtureRounds()[0].round.copy()..id = 'dirty';
      final doc = RoundDocument.document(r, now: demoNow)
        ..['place'] = 'x' * 500
        ..['scheme'] = 99;
      final t = await testApp();
      t.picker.next.add(
        picked(
          jsonEncode([
            {'id': 'dirty', 'doc': doc},
          ]),
        ),
      );
      final outcome = await LibraryActions.importBackup(t.app);
      expect(outcome!.failed, isFalse);
      final saved = (await t.repository.inner.fetch('dirty'))!;
      expect(saved, Validation.sanitized(saved), reason: 'what was written is clean');
      expect(SwiftText.count(saved.place), lessThanOrEqualTo(Validation.textLimit));
      expect(Schemes.isValid(saved.scheme), isTrue);
    });

    test('a file that is not a backup, an empty one, one too large, a cancelled pick: one line each', () async {
      final t = await testApp();
      Future<String?> run(PickedFile? file) async {
        t.picker.next.add(file);
        return (await LibraryActions.importBackup(t.app))?.text;
      }

      expect(await run(null), isNull, reason: 'nothing picked, nothing said');
      expect(await run(picked('not json at all')), BackupError.notABackup.message);
      expect(await run(picked('{"rounds":[]}')), 'No rounds found in that file.');
      expect(await run(picked('[1,2,3]')), 'No rounds found in that file.');
      expect(
        await run(PickedFile(name: 'big.json', bytes: Uint8List(0), tooLarge: true)),
        BackupError.tooLarge.message,
      );
      expect(await t.repository.inner.count(), 0);
      expect(t.app.libraryVersion, 0);
    });
  });

  group('gate A6 rows 4 and 8: what the share buttons make', () {
    test('a round as image, PDF and CSV; each file is in the share folder and the one before it is gone', () async {
      final r = fixtureRounds().first.round.copy()
        ..id = 'share'
        ..place = 'Kongunadu (KRC)';
      final t = await testApp(rounds: [r]);
      final folder = await t.sharing.folder();
      final names = <String>[];
      await TestWidgetsFlutterBinding.ensureInitialized().runAsync(() async {
        for (final format in ExporterFactory.formats(ExportContext.round)) {
          final result = await LibraryActions.shareRound(t.app, r, format);
          names.add(result!.filename);
          expect(folder.listSync().map((f) => f.uri.pathSegments.last), [result.filename]);
          expect(result.file.lengthSync(), result.bytes);
          expect(t.sharing.shared.last.mimeType, format.mimeType);
          expect(t.sharing.shared.last.title, 'Share round');
        }
      });
      expect(names.map((n) => n.split('.').last), ['png', 'pdf', 'csv']);
      for (final name in names) {
        expect(RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(name), isTrue, reason: name);
      }
      expect(
        ExporterFactory.roundExporter(
          ExportFormat.json,
          breakModel: BreakDistanceModel(),
          appVersion: '1',
          assets: testReports(),
        ),
        isNull,
      );
    });

    test('the analysis report and the finals report as PDF, and a final\'s scorecard', () async {
      final demo = await DemoMode.makeApp(now: demoNow, reports: testReports());
      final rounds = await demo.repository.fetchAll();
      final chosen = ReportScope.all.apply(rounds);
      final input = LibraryActions.analysisInput(
        demo,
        all: rounds,
        chosen: chosen,
        scope: ReportScope.all,
        scheme: AnalysisFilters.scheme(chosen, null),
        range: 'Kongunadu (KRC)',
        made: demoNow,
      );
      expect(input.shooter, 'Yugan');
      expect(input.scopeTitle, 'All rounds · Kongunadu (KRC) · 15 rounds');
      expect(
        input.breakNote,
        startsWith(
          'Shot times are call to shot, less your timing offset. Break distances are estimates from the shot time '
          'with the break-distance model: timing offset 150 ms',
        ),
      );
      final analysis = await LibraryActions.shareAnalysis(demo, input);
      expect(analysis.filename, 'LIGOWSKY-LAB-analysis-20261120-0930.pdf');
      expect(latin1.decode(analysis.file.readAsBytesSync().sublist(0, 5)), '%PDF-');
      final finals = await LibraryActions.shareFinalsAnalysis(
        demo,
        FinalsAnalysisPDFInput(finals: demo.finals.list, shooter: 'Yugan', scopeTitle: 'All finals · 6', made: demoNow),
      );
      expect(finals.filename, 'LIGOWSKY-LAB-finals-analysis-2026-11-20.pdf');
      final card = await LibraryActions.shareFinal(demo, demo.finals.list.first);
      expect(card.filename, endsWith('-final.pdf'));
      expect(RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(card.filename), isTrue);
      final sharing = demo.sharing as RecordingFileSharing;
      expect(sharing.shared.map((s) => s.mimeType).toSet(), {'application/pdf'});
      // nothing to export is said in words
      final empty = await testApp();
      await expectLater(
        LibraryActions.shareLibrary(empty.app, ExportFormat.csv, title: 't'),
        throwsA(ExportError.nothingToExport),
      );
      expect(LibraryActions.problemText(ExportError.nothingToExport, fallback: 'x'), 'There is nothing to export yet.');
      expect(
        LibraryActions.problemText(StateError('boom'), fallback: 'The file could not be made.'),
        'The file could not be made.',
      );
    });

    test('one round: the detail line of its report; break distances off: no break note', () async {
      final r = fixtureRounds().first.round;
      final line = AnalysisFilters.details([r]).single;
      expect(
        line,
        startsWith(
          '${r.displayTitle.isEmpty ? r.date : r.displayTitle} · ${r.type} · Scheme ${r.scheme} · ${r.score}/${r.recorded}',
        ),
      );
      expect(AnalysisFilters.details([r, r]), isEmpty);
      final off = AppSettings()..breakDistance = BreakSettings(enabled: false);
      expect(AnalysisFilters.breakNote(off), isNull);
      expect(AnalysisFilters.breakModel(off), isNull);
      expect(AnalysisFilters.key('  KRC '), 'KRC');
      expect(AnalysisFilters.key(' '), 'No range');
      expect(AnalysisFilters.ranges(['b', 'a ', 'a', '']), ['No range', 'a', 'b']);
    });
  });

  group('finals', () {
    test('where the finals file lives: finals/finals.json under the data folder, beside the database', () async {
      final data = Directory.systemTemp.createTempSync('files-');
      addTearDown(() => data.deleteSync(recursive: true));
      expect(AppFiles.finals(data).path, '${data.path}${Platform.pathSeparator}finals');
      final store = FileFinalsStore(AppFiles.finals(data));
      final defaults = await FileKeyValueStore.open(AppFiles.state(data));
      final model = await FinalsModel.open(store: store, defaults: defaults);
      final round = Round.create(now: demoNow)
        ..place = 'Kongunadu (KRC)'
        ..field = 2
        ..scheme = 7
        ..shooter = 'Mohammad Tajudeen';
      await model.begin(round, now: demoNow);
      await model.start();
      for (var k = 0; k < 10; k++) {
        await model.record(hit: k != 3);
      }
      expect(File('${data.path}/finals/${FileFinalsStore.fileName}').existsSync(), isTrue);
      expect(AppFiles.database(data).parent.path, isNot(AppFiles.finals(data).path));

      // the app is closed and opened again: the final is on the Record screen where it was
      final again = await FinalsModel.open(
        store: FileFinalsStore(AppFiles.finals(data)),
        defaults: await FileKeyValueStore.open(AppFiles.state(data)),
      );
      expect(again.active, isTrue);
      expect(again.current, model.current);
      expect(again.current.shot, 10);
      expect(again.current.pendingStage, 10);
      expect(again.current.sessionId, '20261120-0930-MT');
      expect((again.current.place, again.current.field, again.current.scheme), ('Kongunadu (KRC)', 2, 7));
    });

    test('the model: start needs range and field; stages, medals, undo, a new final, delete', () async {
      final t = await testApp();
      final finals = t.app.finals;
      expect(finals.active, isFalse);
      await finals.begin(Round.create(now: demoNow), now: demoNow);
      expect(finals.active, isTrue);
      await finals.start();
      expect(finals.error?.text, 'Enter Range, Field before you start.');
      expect(finals.current.started, isFalse);
      await finals.update((f) => f.place = 'KRC');
      await finals.start();
      expect(finals.error?.text, 'Enter Field before you start.');
      await finals.update(
        (f) => f
          ..field = 1
          ..startPosition = 99,
      );
      expect(finals.current.startPosition, 1, reason: 'a start position outside 1...8 falls back to 1');
      await finals.start();
      expect(finals.error, isNull);
      expect(finals.current.started, isTrue);
      while (finals.current.shot < 30) {
        await finals.record(hit: finals.current.shot != 12);
        if (finals.current.pendingStage != null && finals.current.shot < 30) await finals.continueFinal();
      }
      expect(finals.current.pendingStage, 30);
      await finals.finish(gold: true);
      expect(finals.current.finish, FinalsFinish.gold);
      await finals.undo();
      expect(finals.current.finish, isNull);
      await finals.finish(gold: false);
      expect(finals.current.finish?.position, 'Silver');
      expect((await t.finals.all()).single, finals.current, reason: 'every step is in the store');
      final first = finals.current.id;
      await finals.newFinal(now: demoNow.add(const Duration(minutes: 1)));
      expect(finals.current.id, isNot(first));
      expect((finals.current.place, finals.current.field, finals.current.started), ('KRC', 1, false));
      expect(finals.list.map((f) => f.id), [finals.current.id, first], reason: 'newest first');
      await finals.eliminate();
      expect(finals.current.finish, isNull, reason: 'no stage is waiting');
      await finals.leave();
      expect(finals.active, isFalse);
      expect(t.defaults.string(FinalsModel.activeKey), 'false');
      await finals.openFinal(finals.list.last);
      expect(finals.active, isTrue);
      expect(finals.current.id, first);
      final version = finals.version;
      await finals.delete(first);
      expect(finals.active, isFalse);
      expect(finals.version, greaterThan(version));
      expect(finals.list.map((f) => f.id), isNot(contains(first)));
      expect((await t.finals.all()).map((f) => f.id), isNot(contains(first)));
    });

    test('a final that cannot be written is said in a line', () async {
      final model = await FinalsModel.open(store: _FailingFinals(), defaults: MemoryKeyValueStore());
      expect(model.error?.text, 'The saved finals could not be read.');
      await model.begin(Round.create(now: demoNow), now: demoNow);
      expect(model.error?.text, FinalsModel.notSavedText);
      expect(model.active, isTrue, reason: 'the final stays on screen');
    });

    test('the demo finals: one for each way a final ends, over three ranges', () {
      final finals = DemoMode.sampleFinals(now: demoNow);
      expect(finals.map((f) => f.finish?.position), ['7th–8th', '5th–6th', '4th', 'Bronze', 'Silver', 'Gold']);
      expect(finals.map((f) => f.shot), [10, 15, 20, 25, 30, 30]);
      expect(finals.map((f) => f.hits), [7, 13, 17, 23, 28, 29]);
      expect(finals.map((f) => f.place).toSet(), DemoMode.ranges.toSet());
      expect(finals.map((f) => f.id), [for (var k = 0; k < 6; k++) 'demo-final-$k']);
      expect(finals.last.date, '2026-11-19', reason: 'one a day, the newest yesterday');
      final one = DemoMode.sampleFinal(now: demoNow);
      expect((one.shot, one.hits, one.finish?.position, one.startPosition), (20, 17, '4th', 7));
    });
  });
}

final class _FailingFinals implements FinalsStore {
  @override
  Future<List<FinalsRound>> all() async => throw const FileSystemException('unreadable');

  @override
  Future<void> delete(String id) async => throw const FileSystemException('read-only');

  @override
  Future<void> save(FinalsRound f) async => throw const FileSystemException('disk full');

  @override
  Future<void> saveMany(List<FinalsRound> list) async => throw const FileSystemException('disk full');
}
