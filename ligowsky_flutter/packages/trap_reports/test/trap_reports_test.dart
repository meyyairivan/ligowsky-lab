// Port of Packages/TrapReports/Tests/TrapReportsTests/TrapReportsTests.swift: one Dart test per Swift test, same
// name. `test/gate_test.dart` fails when a Swift test has no twin here.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_reports/trap_reports.dart';

import 'pdf_reader.dart';
import 'support.dart';

void main() {
  final assets = fileAssets();

  test('testFilenamesAndSafety', () {
    expect(Exporters.safeFilename('a b/c:d.csv'), 'a-b-c-d.csv');
    expect(Exporters.safeFilename('///'), '-');
    expect(Exporters.reportBase(sampleRound()), 'LIGOWSKY-LAB-22-10-2026 | 09:30am | Capri Range');
    final noRange = sampleRound()..place = '';
    expect(Exporters.reportBase(noRange), 'LIGOWSKY-LAB-22-10-2026 | 09:30am | MT');
    final noSession = sampleRound()
      ..sessionId = ''
      ..place = '';
    expect(Exporters.reportBase(noSession), 'LIGOWSKY-LAB-22-10-2026 | 09:30am');
    expect(
      Exporters.safeFilename('LIGOWSKY-LAB-22-10-2026 | 09:30am | KRC.csv'),
      'LIGOWSKY-LAB-22-10-2026-09-30am-KRC.csv',
    );
  });

  test('testCSVAndBackupExporters', () async {
    final csv = CSVRoundsExporter(breakModel: BreakDistanceModel());
    expect(csv.filename([sampleRound()]), 'LIGOWSKY-LAB-22-10-2026 | 09:30am | Capri Range.csv');
    final text = utf8.decode(csv.data([sampleRound()]));
    expect(text, startsWith('round_id,shooter_id,'));
    expect(text.split('\n').where((l) => l.isNotEmpty), hasLength(2), reason: 'header + one recorded target');
    expect(() => csv.data([]), throwsA(ExportError.nothingToExport));
    final dir = Directory.systemTemp.createTempSync('reports-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final result = await csv.export([sampleRound()], folder: dir);
    expect(result.format, ExportFormat.csv);
    expect(result.bytes, greaterThan(100));
    expect(result.file.existsSync(), isTrue);
    // the name on disk is the safe one, and no half-written file is left beside it
    expect(result.filename, 'LIGOWSKY-LAB-22-10-2026-09-30am-Capri-Range.csv');
    expect(dir.listSync().map((f) => f.uri.pathSegments.last), [result.filename]);
    const backup = BackupExporter(appVersion: '1.0.0');
    expect(utf8.decode(backup.data([sampleRound()])), contains('ligowsky-backup'));
  });

  test('testFactoryAndConditions', () {
    final model = BreakDistanceModel();
    expect(ExporterFactory.formats(ExportContext.round), [ExportFormat.png, ExportFormat.pdf, ExportFormat.csv]);
    expect(ExporterFactory.formats(ExportContext.library), [ExportFormat.json, ExportFormat.csv]);
    expect(ExporterFactory.roundsExporter(ExportFormat.csv, breakModel: model, appVersion: '1.0.0'), isNotNull);
    expect(ExporterFactory.roundsExporter(ExportFormat.png, breakModel: model, appVersion: '1.0.0'), isNull);
    expect(
      ExporterFactory.roundExporter(ExportFormat.pdf, breakModel: model, appVersion: '1.0.0', assets: assets),
      isNotNull,
    );
    expect(Scorecard.conditions(sampleRound()), 'Part cloud, 24°C, 55% humidity, light wind');
  });

  test('testAnalysisPDFRendersEveryGroup', () {
    final rounds = [
      fullRound(id: 'a', lostAt: [0, 6]),
      fullRound(id: 'b', lostAt: [5]),
    ];
    final report = AnalysisReport(rounds: rounds, scheme: 1, breakModel: BreakDistanceModel());
    expect(ReportSection.shown(report).toSet(), ReportSection.values.toSet());
    final input = AnalysisPDFInput(
      report: report,
      shooter: 'Mohammad Tajudeen',
      scopeTitle: 'All rounds · 2 rounds',
      details: ['ID 20261017-1510-MT · 2026-10-17 15:10 · Training · Scheme 1'],
      breakNote: 'Estimates from the shot time.',
    );
    final exporter = AnalysisPDFExporter(appVersion: '1.0.0', assets: assets);
    expect(exporter.filename(input), startsWith('LIGOWSKY-LAB-analysis-'));
    final pdf = exporter.data(input);
    expect(latin1.decode(pdf.sublist(0, 5)), startsWith('%PDF'));
    final reader = PdfReader(pdf);
    final pages = reader.pages.length;
    expect(pages, greaterThanOrEqualTo(5));
    // every percentage in the text layer keeps its number
    final text = reader.text;
    expect(
      RegExp(r'(^|[^0-9.\s])\s*%', multiLine: true).hasMatch(text),
      isFalse,
      reason: 'a percentage lost its digits in the PDF text',
    );
    expect(pages, lessThanOrEqualTo(13));
    // every block fits on a page
    for (final (k, b) in exporter.blocks(input).indexed) {
      expect(b.height, lessThan(700), reason: 'block $k');
    }
    previewFolder?.let((dir) => File('${dir.path}/analysis-preview.pdf').writeAsBytesSync(pdf));
    final empty = AnalysisPDFInput(
      report: AnalysisReport(rounds: const [], scheme: 1),
      shooter: '',
      scopeTitle: 'All rounds',
    );
    expect(() => exporter.data(empty), throwsA(ExportError.nothingToExport));
  });

  // The 12 Seconds report (ADR-031): one page of its own, with the best second and every percentage in its text.
  test('testTwelveSecondsPDFRenders', () {
    final rounds = [
      fullRound(id: 'a', lostAt: [0, 6]),
      fullRound(id: 'b', lostAt: [5]),
    ];
    for (final (k, r) in rounds.indexed) {
      for (var i = 0; i < Round.targetCount; i++) {
        r.readyTime[i] = 2.5 + ((i * 5 + k * 3) % 11) * 0.5;
      }
    }
    final report = TwelveSeconds.report(rounds);
    expect(report.targets, 50);
    expect(report.best, isNotNull);
    final input = TwelveSecondsPDFInput(
      report: report,
      shooter: 'Mohammad Tajudeen',
      scopeTitle: 'All rounds · 2 rounds',
    );
    final exporter = TwelveSecondsPDFExporter(appVersion: '1.0.0', assets: assets);
    expect(exporter.filename(input), startsWith('LIGOWSKY-LAB-12-seconds-'));
    expect(exporter.filename(input), endsWith('.pdf'));
    final pdf = exporter.data(input);
    expect(latin1.decode(pdf.sublist(0, 5)), startsWith('%PDF'));
    final reader = PdfReader(pdf);
    expect(reader.pages.length, 1);
    final text = reader.text;
    expect(text, contains('12 SECONDS'));
    expect(text, contains(report.summary[2]), reason: 'the Best line is in the text layer');
    expect(
      RegExp(r'(^|[^0-9.\s])\s*%', multiLine: true).hasMatch(text),
      isFalse,
      reason: 'a percentage lost its digits in the PDF text',
    );
    previewFolder?.let((dir) => File('${dir.path}/twelve-seconds.pdf').writeAsBytesSync(pdf));
    // nothing to export without 12 Seconds times
    final empty = TwelveSecondsPDFInput(
      report: TwelveSeconds.report([fullRound(id: 'c', lostAt: [])]),
      shooter: '',
      scopeTitle: 'All rounds',
    );
    expect(() => exporter.data(empty), throwsA(ExportError.nothingToExport));
  });

  // One round's 12 Seconds shot record (ADR-031): one page of its own with a line per target.
  test('testTwelveSecondsRoundPDFRenders', () {
    final r = fullRound(id: 'a', lostAt: [0, 6])
      ..shooter = 'Mohammad Tajudeen'
      ..place = 'Kongunadu (KRC)';
    for (var i = 0; i < Round.targetCount; i++) {
      if (i != 4) r.readyTime[i] = 2.5 + ((i * 5) % 11) * 0.5;
    }
    final exporter = TwelveSecondsRoundPDFExporter(appVersion: '1.0.0', assets: assets);
    expect(exporter.filename(r), startsWith('LIGOWSKY-LAB-'));
    expect(exporter.filename(r), endsWith('-12-seconds.pdf'));
    final pdf = exporter.data(r);
    expect(latin1.decode(pdf.sublist(0, 5)), startsWith('%PDF'));
    final reader = PdfReader(pdf);
    expect(reader.pages.length, 1);
    final text = reader.text;
    expect(text, contains('12 SECONDS'));
    expect(text, contains('Shot record'));
    expect(text, contains(TwelveSeconds.lines(r)[0].cells[3]), reason: 'the call of target 1 is in the text layer');
    expect(text, contains(TwelveSeconds.report([r]).summary[0]));
    previewFolder?.let((dir) => File('${dir.path}/twelve-seconds-round.pdf').writeAsBytesSync(pdf));
    // nothing to export for a round without 12 Seconds times
    expect(() => exporter.data(fullRound(id: 'c', lostAt: [])), throwsA(ExportError.nothingToExport));
  });

  test('testFinalsScorecardRenders', () {
    final f = FinalsRound(id: 'f', createdAt: '2026-11-13T10:00:00.000Z', date: '2026-11-13', startTime: '10:00')
      ..place = 'Kongunadu (KRC)'
      ..startPosition = 7
      ..started = true;
    for (var k = 0; k < 12; k++) {
      f.record(hit: k != 4);
      if (f.shot == 10) f.continueFinal();
    }
    final exporter = FinalsPDFExporter(appVersion: '1.0.0', assets: assets);
    final pdf = exporter.data(f);
    expect(latin1.decode(pdf.sublist(0, 5)), startsWith('%PDF'));
    expect(exporter.filename(f), endsWith('-final.pdf'));
    previewFolder?.let((dir) {
      final gold = goldFinal();
      File('${dir.path}/finals-scorecard.pdf').writeAsBytesSync(exporter.data(gold));
    });
    expect(
      () => exporter.data(FinalsRound(id: 'e', createdAt: '', date: '2026-11-13', startTime: '')),
      throwsA(ExportError.nothingToExport),
    );
  });

  test('testFinalsScorecardShowsTheWeather', () {
    final f = FinalsRound(id: 'f', createdAt: '2026-12-23T10:00:00.000Z', date: '2026-12-23', startTime: '10:00')
      ..place = 'Capri Range'
      ..started = true;
    for (var k = 0; k < 10; k++) {
      f.record(hit: k != 4);
    }
    String text() {
      final reader = PdfReader(FinalsPDFExporter(appVersion: '1.0.1', assets: assets).data(f));
      return reader.textRuns(reader.pages.first).join(' ');
    }

    expect(text(), isNot(contains('humidity')), reason: 'no line without conditions');
    f
      ..sky = 'part'
      ..wind = 'light'
      ..temperature = 24
      ..humidity = 55;
    expect(text(), contains('Part cloud, 24°C, 55% humidity, light wind'));
  });

  testWidgets('testScorecardRenders', (tester) async {
    final model = BreakDistanceModel();
    await tester.runAsync(() async {
      await loadFonts();
      final image = ScorecardImageExporter(breakModel: model, appVersion: '1.0.0', assets: assets);
      final png = await image.data(sampleRound());
      expect(png.length, greaterThan(10000));
      expect(png.sublist(1, 4), 'PNG'.codeUnits);
      final document = ScorecardPDFExporter(breakModel: model, appVersion: '1.0.0', assets: assets);
      final pdf = document.data(sampleRound());
      expect(latin1.decode(pdf.sublist(0, 5)), startsWith('%PDF'));
      final dir = previewFolder;
      if (dir != null) {
        final preview = fullRound(id: 't', lostAt: [0, 6]);
        // 2nd shots after a 1st-barrel hit (field trial)
        preview.secondShot[3] = 1.322;
        preview.secondShot[7] = 1.241;
        File('${dir.path}/scorecard-preview.png').writeAsBytesSync(await image.data(preview));
        File('${dir.path}/scorecard-preview.pdf').writeAsBytesSync(document.data(preview));
      }
    });
  });

  // The PDF's text layer must keep digits, "-" and ":" so a coach can copy, search or read it with a screen reader.
  test('testScorecardPDFTextKeepsDigitsDashesAndColons', () {
    final pdf = ScorecardPDFExporter(
      breakModel: BreakDistanceModel(),
      appVersion: '1.0.0',
      assets: assets,
    ).data(fullRound(id: 't', lostAt: [0, 6]));
    final reader = PdfReader(pdf);
    final text = reader.textRuns(reader.pages.first).join(' ');
    // shot times less the timing offset: 0.720 s after the call shows as 0.571 with the 149 ms default (ADR-026)
    for (final expected in [
      '17-10-2026 | 03:10pm',
      '2026-10-17',
      '0.571',
      'T1',
      '2.50 m',
      'Ver 1.0.0',
      'Shot times: call to shot less 149 ms offset',
    ]) {
      expect(text, contains(expected), reason: '"$expected" missing from the PDF text');
    }
    expect(text, isNot(contains('\u{FFFD}')), reason: 'a glyph has no character in the text layer');
    expect(RegExp(r'\d+%').hasMatch(text), isTrue, reason: 'the result percentages lost their digits');
    // the average rows carry a break distance; misses have none; the after-hit note is gone
    expect(RegExp(r'AVERAGE \d\.\d{3} \d\.\d{3} \d+\.\d').hasMatch(text), isTrue, reason: 'no break average');
    expect(RegExp(r'Miss · 2 \d\.\d{3} \d\.\d{3}\s*–').hasMatch(text), isTrue, reason: 'misses have no break average');
    expect(text, isNot(contains('not in the averages')));
  });

  test('testScorecardCarriesTheLIGOWSKYLogo', () {
    expect(assets.logo, isNotNull, reason: 'ligowsky-logo.png must ship in the trap_reports package');
    // the same file as the Swift package's
    expect(
      File('assets/${ReportAssets.logoFile}').readAsBytesSync(),
      File('../../../Packages/TrapReports/Sources/TrapReports/Resources/ligowsky-logo.png').readAsBytesSync(),
    );
    expect(File('pubspec.yaml').readAsStringSync(), contains('- assets/${ReportAssets.logoFile}'));
    final page = Scorecard.page(
      round: sampleRound(),
      breakModel: BreakDistanceModel(),
      appVersion: '1.0.0',
      assets: assets,
    );
    expect(page.ops.whereType<LogoOp>(), hasLength(1));
  });
}

/// The gold final of the Swift preview: 29 of 30 from position 3.
FinalsRound goldFinal() {
  final gold = FinalsRound(id: 'g', createdAt: '2026-11-12T15:28:00.000Z', date: '2026-11-12', startTime: '20:58')
    ..place = 'Kongunadu (KRC)'
    ..field = 1
    ..scheme = 7
    ..startPosition = 3
    ..started = true
    ..shooter = 'Mohammad Tajudeen'
    ..sessionId = '20261112-2058-MT';
  while (gold.shot < 30) {
    gold.record(hit: gold.shot != 12);
    if (gold.pendingStage != null && gold.shot < 30) gold.continueFinal();
  }
  return gold..finishFinal(gold: true);
}

extension<T extends Object> on T {
  R let<R>(R Function(T it) f) => f(this);
}
