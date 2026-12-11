// Port of Packages/TrapPlatform/Sources/TrapPlatform/Storage.swift: recordings, the storage report and the byte
// text. `AppPaths` is `AppFiles` in app/lib/bootstrap.dart and `AppFolders` here; `CodableDefaults` is in
// defaults.dart; `AppInfo` is in app/lib/app_settings.dart. Pure Dart over dart:io.

import 'package:trap_io/trap_io.dart';

/// One saved round-audio file and its settings sidecar.
final class Recording {
  /// A recording.
  const Recording({required this.file, required this.sidecar, required this.bytes, required this.modified});

  /// The `.m4a` file.
  final File file;

  /// The `.json` beside it, when there is one.
  final File? sidecar;

  /// Its size.
  final int bytes;

  /// When it was last written.
  final DateTime modified;

  /// The file name.
  String get name => file.uri.pathSegments.last;
}

/// Lists and deletes recordings. Recordings are the only files that grow (about 1 MB per minute), so Settings →
/// Data shows their total and offers to delete old ones.
final class RecordingsStore {
  /// The recordings in [folder] (the audio plugin's `recordingsDir`).
  const RecordingsStore(this.folder);

  /// Where they are.
  final Directory folder;

  /// Every `.m4a`, newest first.
  List<Recording> list() {
    if (!folder.existsSync()) return const [];
    final out = <Recording>[];
    for (final f in folder.listSync().whereType<File>()) {
      final name = f.uri.pathSegments.last;
      if (name.startsWith('.') || !name.toLowerCase().endsWith('.m4a')) continue;
      final sidecar = File('${f.path.substring(0, f.path.length - 4)}.json');
      final stat = f.statSync();
      out.add(
        Recording(file: f, sidecar: sidecar.existsSync() ? sidecar : null, bytes: stat.size, modified: stat.modified),
      );
    }
    return out..sort((a, b) => b.modified.compareTo(a.modified));
  }

  /// Their total size.
  int get totalBytes => list().fold(0, (sum, r) => sum + r.bytes);

  /// Deletes [r] and its sidecar.
  void delete(Recording r) {
    r.file.deleteSync();
    try {
      r.sidecar?.deleteSync();
    } on FileSystemException {
      // the sidecar alone is harmless
    }
  }

  /// Deletes recordings older than [days]; returns how many.
  int deleteOlder(int days, {DateTime? now}) {
    final cutoff = (now ?? DateTime.now()).subtract(Duration(days: days));
    var n = 0;
    for (final r in list()) {
      if (!r.modified.isBefore(cutoff)) continue;
      try {
        delete(r);
        n += 1;
      } on FileSystemException {
        // left as it is
      }
    }
    return n;
  }
}

/// What the Data card shows: how big things are and how much room is left.
final class StorageReport {
  /// A report.
  const StorageReport({
    required this.storeBytes,
    required this.recordingsBytes,
    required this.recordingsCount,
    required this.freeBytes,
  });

  /// The database with its `-wal` and `-shm` files.
  final int storeBytes;

  /// The round audio.
  final int recordingsBytes;

  /// How many recordings.
  final int recordingsCount;

  /// Free space on the app's volume; null when unknown.
  final int? freeBytes;

  /// Measures [store] (with its `-wal` and `-shm` beside it) and [recordings]; [freeBytes] comes from the phone.
  static StorageReport measure({required File? store, required RecordingsStore? recordings, int? freeBytes}) {
    var storeBytes = 0;
    if (store != null) {
      for (final suffix in const ['', '-wal', '-shm']) {
        final f = File('${store.path}$suffix');
        if (f.existsSync()) storeBytes += f.lengthSync();
      }
    }
    final list = recordings?.list() ?? const <Recording>[];
    return StorageReport(
      storeBytes: storeBytes,
      recordingsBytes: list.fold(0, (s, r) => s + r.bytes),
      recordingsCount: list.length,
      freeBytes: freeBytes,
    );
  }

  /// Under 200 MB free: warn before starting round audio.
  bool get lowOnSpace => (freeBytes ?? 1 << 62) < 200 * 1048576;

  /// A size the way the system's file sizes read (Swift: `ByteCountFormatter`, `.file`): decimal units,
  /// "Zero KB", "512 bytes", "17 KB", "1 MB", "1.2 MB", "3.45 GB".
  static String text(int bytes) {
    if (bytes == 0) return 'Zero KB';
    if (bytes.abs() < 1000) return '$bytes ${bytes.abs() == 1 ? 'byte' : 'bytes'}';
    const units = ['KB', 'MB', 'GB', 'TB'];
    var value = bytes / 1000;
    var unit = 0;
    while (value.abs() >= 999.5 && unit < units.length - 1) {
      value /= 1000;
      unit += 1;
    }
    final places = unit == 0 ? 0 : (unit == 1 ? 1 : 2);
    var s = value.toStringAsFixed(places);
    if (s.contains('.')) s = s.replaceFirst(RegExp(r'\.?0+$'), '');
    return '$s ${units[unit]}';
  }
}
