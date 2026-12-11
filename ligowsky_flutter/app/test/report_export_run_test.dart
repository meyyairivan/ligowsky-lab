// Port of Packages/TrapApp/Tests/TrapAppTests/ReportExportRun.swift: writes every analysis PDF made from the demo
// data. Swift skips the test unless REPORT_EXPORT_DIR is set; here it always runs, into that folder when it is
// set and into a temporary one otherwise, and every file is read back.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/app_settings.dart';
import 'package:ligowsky/demo_mode.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_reports/trap_reports.dart';

import 'support/pump.dart' show demoNow;
import 'support/reports.dart';

void main() {
  test('testWriteAllAnalysisPDFs', () {
    final wanted = Platform.environment['REPORT_EXPORT_DIR'];
    final out = wanted == null || wanted.isEmpty
        ? Directory.systemTemp.createTempSync('report-export-')
        : (Directory(wanted)..createSync(recursive: true));
    if (wanted == null || wanted.isEmpty) addTearDown(() => out.deleteSync(recursive: true));
    final assets = testReports();
    final rounds = DemoMode.sampleRounds(now: demoNow);
    final finals = DemoMode.sampleFinals(now: demoNow);
    const shooter = 'Mohammad Tajudeen';
    final model = BreakDistanceModel();
    final made = demoNow;
    var n = 0;
    final pages = <String, int>{};
    void write(String name, List<int> data) {
      n += 1;
      final file = File('${out.path}/${n.toString().padLeft(2, '0')} $name.pdf')..writeAsBytesSync(data);
      expect(latin1.decode(file.readAsBytesSync().sublist(0, 5)), '%PDF-', reason: name);
      pages[name] = '/Type /Page '.allMatches(latin1.decode(data)).length;
    }

    void roundsPDF(List<Round> list, String title) {
      final scheme = Analysis.dominantScheme(list) ?? Schemes.defaultScheme;
      final input = AnalysisPDFInput(
        report: AnalysisReport(rounds: list, scheme: scheme, breakModel: model),
        shooter: shooter,
        scopeTitle: '$title · ${list.length} round${list.length == 1 ? '' : 's'}',
        made: made,
      );
      write(
        'Training & Competition - $title',
        AnalysisPDFExporter(appVersion: AppInfo.version, assets: assets).data(input),
      );
    }

    // Training & Competition
    roundsPDF(rounds, 'All ranges, all types');
    for (final t in const ['Training', 'Competition']) {
      roundsPDF([
        for (final r in rounds)
          if (r.type == t) r,
      ], '$t only');
    }
    for (final range in DemoMode.ranges) {
      roundsPDF([
        for (final r in rounds)
          if (r.place == range) r,
      ], range);
    }
    // Finals analysis
    final finalsExporter = FinalsAnalysisPDFExporter(appVersion: AppInfo.version, assets: assets);
    write(
      'Finals analysis - All finals',
      finalsExporter.data(
        FinalsAnalysisPDFInput(
          finals: finals,
          shooter: shooter,
          scopeTitle: 'All finals · ${finals.length}',
          made: made,
        ),
      ),
    );
    for (final range in DemoMode.ranges) {
      final at = [
        for (final f in finals)
          if (f.place == range) f,
      ];
      if (at.isEmpty) continue;
      write(
        'Finals analysis - $range',
        finalsExporter.data(
          FinalsAnalysisPDFInput(
            finals: at,
            shooter: shooter,
            scopeTitle: 'Finals at $range · ${at.length}',
            made: made,
          ),
        ),
      );
    }
    // Each final's scorecard
    final byAge = [...finals]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    for (final f in byAge) {
      write(
        'Final scorecard - ${f.date} - ${f.finish?.position ?? 'In progress'}',
        FinalsPDFExporter(appVersion: AppInfo.version, assets: assets).data(f),
      );
    }
    // 12 Seconds (ADR-031): a report of its own
    write(
      '12 Seconds - All rounds',
      TwelveSecondsPDFExporter(appVersion: AppInfo.version, assets: assets).data(
        TwelveSecondsPDFInput(
          report: TwelveSeconds.report(rounds),
          shooter: shooter,
          scopeTitle: 'All rounds · ${rounds.length} rounds',
          made: made,
        ),
      ),
    );
    final full = rounds.firstWhere((r) => r.isComplete).copy()..shooter = shooter;
    write(
      '12 Seconds shot record - ${full.date}',
      TwelveSecondsRoundPDFExporter(appVersion: AppInfo.version, assets: assets, made: made).data(full),
    );
    expect(n, greaterThan(10));
    expect(out.listSync().whereType<File>(), hasLength(n));
    // six analysis reports, four finals reports, six scorecards of one page each, the 12 Seconds report and one
    // round's 12 Seconds shot record
    expect(n, 18);
    expect(pages['12 Seconds - All rounds'], 1);
    expect(pages['12 Seconds shot record - ${full.date}'], 1);
    expect(pages.entries.where((e) => e.key.startsWith('Final scorecard')).map((e) => e.value).toSet(), {1});
    // ignore: avoid_print
    print('testWriteAllAnalysisPDFs: $n PDFs written, pages ${pages.values.join(' ')}');
  });
}
