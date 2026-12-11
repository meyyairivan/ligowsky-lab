// What the screens do with files, without a widget in it: make a document and hand it to the share sheet, and
// read a picked backup into the library. The logic of Swift's `ShareRoundButton.export`, `ShareRoundsButton.export`
// (ExportViews.swift) and `importBackup` (SettingsScreen.swift), so it can be tested without a screen.

import 'package:trap_core/trap_core.dart';
import 'package:trap_data/trap_data.dart' show Backup, BackupError, ImportPolicy, Importer;
import 'package:trap_io/trap_io.dart';
import 'package:trap_reports/trap_reports.dart';

import 'analysis_filters.dart';
import 'app_model.dart';
import 'app_settings.dart';

/// What an import did, as the line the screen shows.
final class ImportOutcome {
  /// An outcome.
  const ImportOutcome(this.text, {required this.failed});

  /// The line for the shooter.
  final String text;

  /// True when nothing was imported.
  final bool failed;

  @override
  String toString() => 'ImportOutcome(${failed ? 'failed' : 'done'}: $text)';
}

/// Sharing and importing.
abstract final class LibraryActions {
  /// The line a failed export shows: the error's own words when it is one the shooter can read, else [fallback].
  static String problemText(Object error, {required String fallback}) =>
      DisplayError.any(error, fallback: fallback).text;

  /// Makes the document of [input] with [exporter] in the share folder and opens the share sheet for it.
  ///
  /// The folder is emptied first: Android does not tell the app when the receiving app has read the file, so a
  /// shared file stays until the next one is made (Swift deletes it when its share sheet closes).
  static Future<ExportResult> share<I>(
    AppModel app,
    DocumentExporter<I> exporter,
    I input, {
    required String title,
  }) async {
    final folder = await app.sharing.folder();
    await _empty(folder);
    final result = await exporter.export(input, folder: folder);
    await app.sharing.share(result.file, mimeType: result.format.mimeType, title: title);
    return result;
  }

  static Future<void> _empty(Directory folder) async {
    if (!await folder.exists()) return;
    await for (final entry in folder.list()) {
      try {
        await entry.delete(recursive: true);
      } on FileSystemException {
        // a file another app still holds open is removed next time
      }
    }
  }

  /// The break-distance model of the settings in force.
  static BreakDistanceModel breakModel(AppModel app) => BreakDistanceModel(settings: app.settings.breakDistance);

  /// One round as scorecard image, PDF or CSV.
  static Future<ExportResult?> shareRound(AppModel app, Round round, ExportFormat format) async {
    final exporter = ExporterFactory.roundExporter(
      format,
      breakModel: breakModel(app),
      appVersion: AppInfo.version,
      assets: app.reports,
    );
    if (exporter == null) return null;
    return share(app, exporter, round, title: 'Share round');
  }

  /// One round's 12 Seconds shot record as PDF (ADR-031): a document of its own, beside the scorecard.
  static Future<ExportResult> shareTwelveSecondsRound(AppModel app, Round round) => share(
    app,
    TwelveSecondsRoundPDFExporter(appVersion: AppInfo.version, assets: app.reports),
    round,
    title: 'Share 12 Seconds shot record (PDF)',
  );

  /// Every round as CSV, or the whole library (rounds and finals) as a backup.
  static Future<ExportResult?> shareLibrary(AppModel app, ExportFormat format, {required String title}) async {
    // a backup also carries the finals, in their own section of the file
    final exporter = format == ExportFormat.json
        ? BackupExporter(appVersion: AppInfo.version, finals: app.finals.list)
        : ExporterFactory.roundsExporter(format, breakModel: breakModel(app), appVersion: AppInfo.version);
    if (exporter == null) return null;
    final rounds = await app.repository.fetchAll();
    if (rounds.isEmpty) throw ExportError.nothingToExport;
    return share(app, exporter, rounds, title: title);
  }

  /// The scorecard of a final as PDF.
  static Future<ExportResult> shareFinal(AppModel app, FinalsRound f) => share(
    app,
    FinalsPDFExporter(appVersion: AppInfo.version, assets: app.reports),
    f,
    title: 'Share final',
  );

  /// The analysis report as PDF.
  static Future<ExportResult> shareAnalysis(AppModel app, AnalysisPDFInput input) => share(
    app,
    AnalysisPDFExporter(appVersion: AppInfo.version, assets: app.reports),
    input,
    title: 'Share report (PDF)',
  );

  /// The 12 Seconds report as PDF (ADR-031): a document of its own.
  static Future<ExportResult> shareTwelveSeconds(AppModel app, TwelveSecondsPDFInput input) => share(
    app,
    TwelveSecondsPDFExporter(appVersion: AppInfo.version, assets: app.reports),
    input,
    title: 'Share 12 Seconds report (PDF)',
  );

  /// "All rounds · KRC · Training · 15 rounds": the line under the shooter's name in the Analysis and 12 Seconds PDFs.
  static String _scopeTitle(List<Round> all, List<Round> chosen, ReportScope scope, String? range, String? type) =>
      '${[scope.title(all), ?range, ?type].join(' · ')} · ${chosen.length} round${chosen.length == 1 ? '' : 's'}';

  /// What the 12 Seconds PDF is made from: the rounds chosen on the Analysis screen and the same title line.
  static TwelveSecondsPDFInput twelveSecondsInput(
    AppModel app, {
    required List<Round> all,
    required List<Round> chosen,
    required ReportScope scope,
    String? range,
    String? type,
    DateTime? made,
  }) => TwelveSecondsPDFInput(
    report: TwelveSeconds.report(chosen),
    shooter: shooter(app),
    scopeTitle: _scopeTitle(all, chosen, scope, range, type),
    made: made,
  );

  /// The finals analysis as PDF.
  static Future<ExportResult> shareFinalsAnalysis(AppModel app, FinalsAnalysisPDFInput input) => share(
    app,
    FinalsAnalysisPDFExporter(appVersion: AppInfo.version, assets: app.reports),
    input,
    title: 'Share report (PDF)',
  );

  /// The round audio the timer saved last.
  static Future<void> shareRecording(AppModel app, String path) =>
      app.sharing.share(File(path), mimeType: 'audio/mp4', title: 'Share round audio');

  /// Lets the shooter pick a backup or round export and adds what is new in it to the library. Validates at the
  /// boundary (CLAUDE.md rule 12): size limit, tolerant decode, sanitise, then report. A round or final already on
  /// the phone is never replaced. Null when no file was picked.
  static Future<ImportOutcome?> importBackup(AppModel app) async {
    try {
      final picked = await app.picker.pick(maxBytes: Backup.maxBytes);
      if (picked == null) return null;
      if (picked.tooLarge) throw BackupError.tooLarge;
      final text = Backup.text(picked.bytes);
      final rounds = Backup.decode(text);
      // finals travel in their own section; new ones are added, ones already on the phone are kept
      final known = {for (final f in app.finals.list) f.id};
      final finals = [
        for (final f in Backup.decodeFinals(text))
          if (!known.contains(f.id)) f,
      ];
      if (rounds.isEmpty && finals.isEmpty) return const ImportOutcome('No rounds found in that file.', failed: true);
      final report = await Importer.merge(rounds, into: app.repository, policy: ImportPolicy.skipExisting);
      if (finals.isNotEmpty) {
        await app.finals.saved;
        await app.finals.store.saveMany(finals);
        await app.finals.reload();
      }
      app.libraryChanged();
      return ImportOutcome(
        report.summary + (finals.isEmpty ? '' : ' ${finals.length} ${finals.length == 1 ? 'final' : 'finals'} added.'),
        failed: false,
      );
    } on Object catch (e) {
      return ImportOutcome(
        problemText(e, fallback: 'That file is not a ${AppConstants.displayName} backup or round export.'),
        failed: true,
      );
    }
  }

  /// The shooter's name on a report: Settings → Profile; "" when the shooter gave none (ADR-021).
  static String shooter(AppModel app) => app.shooterName;

  /// What the Analysis PDF needs for [chosen], the rounds on screen.
  static AnalysisPDFInput analysisInput(
    AppModel app, {
    required List<Round> all,
    required List<Round> chosen,
    required ReportScope scope,
    required int scheme,
    String? range,
    String? type,
    DateTime? made,
  }) => AnalysisPDFInput(
    report: AnalysisReport(
      rounds: chosen,
      scheme: scheme,
      breakModel: AnalysisFilters.breakModel(app.settings),
      releaseDelayMs: app.settings.breakDistance.releaseDelayMs,
    ),
    shooter: shooter(app),
    scopeTitle: _scopeTitle(all, chosen, scope, range, type),
    details: AnalysisFilters.details(chosen),
    breakNote: AnalysisFilters.breakNote(app.settings),
    made: made,
  );
}
