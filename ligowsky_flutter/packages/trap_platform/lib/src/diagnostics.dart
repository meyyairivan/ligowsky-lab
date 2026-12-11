// Port of Packages/TrapPlatform/Sources/TrapPlatform/Diagnostics.swift: the logging wrapper (`TrapLog`), the support
// bundle, and in place of MetricKit the phone's record of why the app last stopped (`ApplicationExitInfo`,
// Android 11 and later). No file is uploaded; the bundle leaves the phone only if the shooter shares it.

import 'dart:collection';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'channels.dart';
import 'storage.dart';

/// How much a line matters.
enum LogLevel {
  /// Detail for development.
  debug,

  /// Something happened.
  info,

  /// Something the support bundle should show.
  notice,

  /// Something failed.
  error,
}

/// One line of the log.
final class LogEntry {
  /// A line.
  const LogEntry(this.time, this.category, this.level, this.text);

  /// When.
  final DateTime time;

  /// "app", "timer", "audio", "data", "network", "ui", "auth".
  final String category;

  /// How much it matters.
  final LogLevel level;

  /// The message with private values already replaced by `<private>`.
  final String text;

  /// `2026-11-20T09:30:00.000Z [data] round saved id=<private>`
  String get line => '${time.toUtc().toIso8601String()} [$category] $text';
}

/// Logging, one category per area (Swift: `TrapLog`, `os.Logger`). Round data is never logged in the clear: pass it
/// in [private]. A private value is written only to the console of a debug build; everywhere else (a release build's
/// console, the support bundle) it reads `<private>`. Counts, states and durations go in the message.
///
///     TrapLog.data.info('import', public: {'added': 3}, private: {'file': name});
final class TrapLog {
  const TrapLog._(this.category);

  /// The app as a whole.
  static const app = TrapLog._('app');

  /// The range flow.
  static const timer = TrapLog._('timer');

  /// Capture and files.
  static const audio = TrapLog._('audio');

  /// The store, backup and import.
  static const data = TrapLog._('data');

  /// The weather fill.
  static const network = TrapLog._('network');

  /// Screens.
  static const ui = TrapLog._('ui');

  /// Sign-in.
  static const auth = TrapLog._('auth');

  /// This category's name.
  final String category;

  /// True in a release build; private values are then never written anywhere. Tests may set it.
  static bool isRelease = kReleaseMode;

  /// Where console lines go (logcat through `debugPrint`); tests may catch them.
  static void Function(String line) console = debugPrint;

  static final _recent = ListQueue<LogEntry>();

  /// Most lines kept for the support bundle.
  static const keep = 600;

  /// A line that happened.
  void info(String message, {Map<String, Object?> public = const {}, Map<String, Object?> private = const {}}) =>
      _log(LogLevel.info, message, public, private);

  /// A line the support bundle should show.
  void notice(String message, {Map<String, Object?> public = const {}, Map<String, Object?> private = const {}}) =>
      _log(LogLevel.notice, message, public, private);

  /// A failure.
  void error(String message, {Map<String, Object?> public = const {}, Map<String, Object?> private = const {}}) =>
      _log(LogLevel.error, message, public, private);

  /// Development detail: written to a debug build's console only, never kept.
  void debug(String message, {Map<String, Object?> private = const {}}) {
    if (isRelease) return;
    console('[$category] ${_compose(message, const {}, private, redact: false)}');
  }

  void _log(LogLevel level, String message, Map<String, Object?> public, Map<String, Object?> private) {
    final redacted = _compose(message, public, private, redact: true);
    _recent.addLast(LogEntry(DateTime.now(), category, level, redacted));
    while (_recent.length > keep) {
      _recent.removeFirst();
    }
    console('[$category] ${isRelease ? redacted : _compose(message, public, private, redact: false)}');
  }

  static String _compose(
    String message,
    Map<String, Object?> public,
    Map<String, Object?> private, {
    required bool redact,
  }) {
    final b = StringBuffer(message);
    public.forEach((k, v) => b.write(' $k=$v'));
    private.forEach((k, v) => b.write(' $k=${redact ? '<private>' : v}'));
    return b.toString();
  }

  /// The lines of the last [minutes], oldest first, private values replaced (the support bundle and the debug
  /// screen).
  static List<String> recentEntries({int minutes = 60, DateTime? now}) {
    final since = (now ?? DateTime.now()).subtract(Duration(minutes: minutes));
    return [
      for (final e in _recent)
        if (!e.time.isBefore(since)) e.line,
    ];
  }

  /// Empties the kept lines: tests.
  @visibleForTesting
  static void clear() => _recent.clear();

  /// Measures [body] as a timeline event (Swift: a signpost interval), for DevTools' timeline and the performance
  /// budgets.
  static T measure<T>(String name, T Function() body) {
    final clock = Stopwatch()..start();
    try {
      return developer.Timeline.timeSync(name, body);
    } finally {
      onMeasured?.call(name, clock.elapsed);
    }
  }

  /// [measure] for work that waits.
  static Future<T> measureAsync<T>(String name, Future<T> Function() body) async {
    final task = developer.TimelineTask()..start(name);
    final clock = Stopwatch()..start();
    try {
      return await body();
    } finally {
      task.finish();
      onMeasured?.call(name, clock.elapsed);
    }
  }

  /// Called with every measured interval's name and length: tests, to see that an interval is reported.
  @visibleForTesting
  static void Function(String name, Duration took)? onMeasured;
}

/// Debug, Profile or Release (Swift: `AppInfo.channel`, Debug / TestFlight / App Store).
String get buildChannel => kReleaseMode ? 'Release' : (kProfileMode ? 'Profile' : 'Debug');

/// The phone and the installed app, from the system.
final class DeviceFacts {
  /// The facts.
  const DeviceFacts({
    required this.manufacturer,
    required this.model,
    required this.release,
    required this.sdk,
    required this.versionName,
    required this.versionCode,
    this.freeBytes,
    this.exits = const [],
  });

  /// Unknown: a host without the plugin.
  static const unknown = DeviceFacts(
    manufacturer: '?',
    model: '?',
    release: '?',
    sdk: 0,
    versionName: '?',
    versionCode: '?',
  );

  /// "Google".
  final String manufacturer;

  /// "Pixel 8".
  final String model;

  /// "15".
  final String release;

  /// 35.
  final int sdk;

  /// The app's version name ("1.0.0").
  final String versionName;

  /// The app's build number ("1").
  final String versionCode;

  /// Free space where the app keeps its files.
  final int? freeBytes;

  /// Why the app last stopped, newest first ("2026-11-20T09:31:00Z crash", "… low memory"): Android's
  /// `ApplicationExitInfo`, Android 11 and later; empty before.
  final List<String> exits;

  /// "Google Pixel 8, Android 15 (API 35)"
  String get line => '$manufacturer $model, Android $release (API $sdk)';

  /// Reads the facts through the `ligowsky/platform` channel.
  static Future<DeviceFacts> read() async {
    try {
      final m = await PlatformChannels.methods.invokeMapMethod<Object?, Object?>('device');
      if (m == null) return unknown;
      String s(String k) => m[k] is String ? m[k]! as String : '?';
      final free = m['freeBytes'], sdk = m['sdk'], exits = m['exits'];
      return DeviceFacts(
        manufacturer: s('manufacturer'),
        model: s('model'),
        release: s('release'),
        sdk: sdk is int ? sdk : 0,
        versionName: s('versionName'),
        versionCode: s('versionCode'),
        freeBytes: free is int ? free : null,
        exits: exits is List
            ? [
                for (final e in exits)
                  if (e is String) e,
              ]
            : const [],
      );
    } on PlatformException {
      return unknown;
    } on MissingPluginException {
      return unknown;
    }
  }
}

/// A text file the shooter can share from Settings → About → Send diagnostics (Swift: `SupportBundle`).
/// Contains: app and device facts, the audio check line, the storage report, why the app last stopped, and the
/// recent log lines with private values replaced. No round data, no name, no email.
abstract final class SupportBundle {
  /// The file name.
  static const fileName = 'LIGOWSKY-LAB-diagnostics.txt';

  /// The bundle's text.
  static String make({
    required String appName,
    required String appVersion,
    required DeviceFacts device,
    required String audioLine,
    required StorageReport storage,
    Map<String, String> extra = const {},
    DateTime? now,
    List<String>? log,
  }) {
    final at = now ?? DateTime.now();
    final lines = <String>[
      '$appName support bundle',
      'Generated: ${at.toUtc().toIso8601String()}',
      'App: $appName $appVersion (${device.versionCode}) $buildChannel',
      'Device: ${device.line}',
      'Audio: $audioLine',
      'Storage: store ${StorageReport.text(storage.storeBytes)}, recordings ${storage.recordingsCount} files '
              '${StorageReport.text(storage.recordingsBytes)}, free '
              '${storage.freeBytes == null ? '?' : StorageReport.text(storage.freeBytes!)}'
          .toString(),
      for (final k in extra.keys.toList()..sort()) '$k: ${extra[k]}',
      '',
      '--- last exits ---',
      if (device.exits.isEmpty) '(none recorded)' else ...device.exits,
      '',
      '--- log, last 60 minutes ---',
      ...(log ?? TrapLog.recentEntries(now: at)),
    ];
    return lines.join('\n');
  }
}
