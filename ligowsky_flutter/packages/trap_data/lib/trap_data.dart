/// Storage: repository, summaries, saveMany, backup, 7.x importer, finals store.
///
/// Mirrors the Swift package `TrapData` file by file (phase A3 of `docs/android/phases.md`). The app reaches
/// storage only through [RoundRepository] and [FinalsStore].
library;

export 'src/backup.dart';
export 'src/drift_repository.dart' if (dart.library.js_interop) 'src/web_unavailable.dart';
export 'src/finals_store.dart';
export 'src/queries.dart';
export 'src/round_repository.dart';
