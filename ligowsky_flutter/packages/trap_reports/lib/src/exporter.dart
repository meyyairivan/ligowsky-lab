// Port of Packages/TrapReports/Sources/TrapReports/Exporter.swift.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:trap_core/trap_core.dart';
import 'package:trap_data/trap_data.dart' show Backup;
import 'package:trap_io/trap_io.dart';

import 'page.dart';
import 'scorecard.dart';

/// The kinds of file the app sends out.
enum ExportFormat {
  /// One row per recorded target.
  csv('CSV', 'text/csv'),

  /// The whole library as one restorable file.
  json('Backup', 'application/json'),

  /// The scorecard as a picture.
  png('Image', 'image/png'),

  /// A page with vector text.
  pdf('PDF', 'application/pdf');

  const ExportFormat(this.displayName, this.mimeType);

  /// The name on the share menu (Swift: `name`).
  final String displayName;

  /// The type the share sheet is told (Swift: `contentType`).
  final String mimeType;

  /// The file name ending.
  String get fileExtension => name;
}

/// A file that was written.
final class ExportResult {
  /// A result.
  const ExportResult({required this.file, required this.filename, required this.format, required this.bytes});

  /// Where it is (Swift: `url`).
  final File file;

  /// Its name, safe for any app that receives it.
  final String filename;

  /// What it is.
  final ExportFormat format;

  /// Its size.
  final int bytes;

  @override
  bool operator ==(Object other) =>
      other is ExportResult &&
      other.file.path == file.path &&
      other.filename == filename &&
      other.format == format &&
      other.bytes == bytes;

  @override
  int get hashCode => Object.hash(file.path, filename, format, bytes);
}

/// Why nothing was exported.
final class ExportError extends UserFacingError {
  const ExportError._(this.message);

  /// No round, no recorded target.
  static const nothingToExport = ExportError._('There is nothing to export yet.');

  /// The page could not be drawn.
  static const renderFailed = ExportError._('The scorecard could not be drawn.');

  @override
  final String message;
}

/// One kind of document from one kind of input. [export] is the template method: produce bytes, name the file,
/// write it to a folder, hand back the result. Subtypes only say what the bytes and the name are.
///
/// [data] may answer later (Swift's is synchronous): a PNG is encoded by the engine off the Dart thread.
abstract class DocumentExporter<Input> {
  /// Const for subtypes.
  const DocumentExporter();

  /// What comes out.
  ExportFormat get format;

  /// The file's name before it is made safe.
  String filename(Input input);

  /// The file's bytes. Throws an [ExportError] when there is nothing to write.
  FutureOr<Uint8List> data(Input input);

  /// Writes the document of [input] into [folder] (created when missing) through a second file and a rename, so a
  /// half-written file never carries the final name.
  Future<ExportResult> export(Input input, {required Directory folder}) async {
    final bytes = await data(input);
    final name = Exporters.safeFilename(filename(input));
    await folder.create(recursive: true);
    final file = File('${folder.path}${Platform.pathSeparator}$name');
    final partial = File('${file.path}.part');
    await partial.writeAsBytes(bytes, flush: true);
    await partial.rename(file.path);
    return ExportResult(file: file, filename: name, format: format, bytes: bytes.length);
  }
}

/// File names.
abstract final class Exporters {
  static final RegExp _unsafe = RegExp(r'[^A-Za-z0-9._-]+');

  /// Characters a file name may carry across file managers, mail and messengers.
  static String safeFilename(String s) {
    final cleaned = s.replaceAll(_unsafe, '-');
    return cleaned.isEmpty ? 'export' : cleaned;
  }

  /// "LIGOWSKY-LAB-22-10-2026 | 09:30am | KRC", or the date when the round has no title.
  static String reportBase(Round r) =>
      '${AppConstants.exportName}-${r.displayTitle.isEmpty ? r.date.replaceAll('-', '') : r.displayTitle}';
}

/// One row per recorded target; one round or many.
final class CSVRoundsExporter extends DocumentExporter<List<Round>> {
  /// An exporter with the break-distance settings in force; [now] dates the file name of a list (tests fix it).
  const CSVRoundsExporter({required this.breakModel, this.now});

  /// The break-distance model of the `break_m` column.
  final BreakDistanceModel breakModel;

  /// The day in the file name of a list of rounds; today when null.
  final DateTime? now;

  @override
  ExportFormat get format => ExportFormat.csv;

  @override
  String filename(List<Round> input) => input.length == 1
      ? '${Exporters.reportBase(input[0])}.csv'
      : '${AppConstants.exportName}-rounds-${DateText.day(now ?? DateTime.now())}.csv';

  @override
  Uint8List data(List<Round> input) {
    if (input.isEmpty) throw ExportError.nothingToExport;
    return utf8.encode(CSVExport.csv(rounds: input, breakModel: breakModel));
  }
}

/// The whole library as one restorable file.
final class BackupExporter extends DocumentExporter<List<Round>> {
  /// An exporter; finals ride along in their own section of the file.
  const BackupExporter({required this.appVersion, this.finals = const [], this.now});

  /// Written into the file.
  final String appVersion;

  /// The finals of the library.
  final List<FinalsRound> finals;

  /// The moment written into the file and its name; now when null.
  final DateTime? now;

  @override
  ExportFormat get format => ExportFormat.json;

  @override
  String filename(List<Round> input) =>
      '${AppConstants.exportName}-backup-${DateText.day(now ?? DateTime.now())}.${Backup.fileExtension}';

  @override
  Uint8List data(List<Round> input) =>
      utf8.encode(Backup.encode(input, finals: finals, now: now, appVersion: appVersion));
}

/// Which screen is exporting; the factory picks the exporter.
enum ExportContext {
  /// One round.
  round,

  /// The filtered list of rounds.
  roundList,

  /// Everything.
  library,
}

/// Picks the exporter for a screen and a format.
abstract final class ExporterFactory {
  /// Formats a screen offers.
  static List<ExportFormat> formats(ExportContext context) => switch (context) {
    ExportContext.round => const [ExportFormat.png, ExportFormat.pdf, ExportFormat.csv],
    ExportContext.roundList => const [ExportFormat.csv],
    ExportContext.library => const [ExportFormat.json, ExportFormat.csv],
  };

  /// The exporter of a list of rounds, or null when the format has none.
  static DocumentExporter<List<Round>>? roundsExporter(
    ExportFormat format, {
    required BreakDistanceModel breakModel,
    required String appVersion,
  }) => switch (format) {
    ExportFormat.csv => CSVRoundsExporter(breakModel: breakModel),
    ExportFormat.json => BackupExporter(appVersion: appVersion),
    ExportFormat.png || ExportFormat.pdf => null,
  };

  /// The exporter of one round, or null when the format has none. The two scorecards need [assets] (Swift takes
  /// its fonts and logo from the bundle).
  static DocumentExporter<Round>? roundExporter(
    ExportFormat format, {
    required BreakDistanceModel breakModel,
    required String appVersion,
    required ReportAssets assets,
  }) => switch (format) {
    ExportFormat.png => ScorecardImageExporter(breakModel: breakModel, appVersion: appVersion, assets: assets),
    ExportFormat.pdf => ScorecardPDFExporter(breakModel: breakModel, appVersion: appVersion, assets: assets),
    ExportFormat.csv => SingleRoundCSVExporter(breakModel: breakModel),
    ExportFormat.json => null,
  };
}

/// CSV of one round, as its own type so the factory can return an exporter of one round.
final class SingleRoundCSVExporter extends DocumentExporter<Round> {
  /// An exporter with the break-distance settings in force.
  SingleRoundCSVExporter({required BreakDistanceModel breakModel}) : _inner = CSVRoundsExporter(breakModel: breakModel);

  final CSVRoundsExporter _inner;

  @override
  ExportFormat get format => ExportFormat.csv;

  @override
  String filename(Round input) => _inner.filename([input]);

  @override
  Uint8List data(Round input) => _inner.data([input]);
}
