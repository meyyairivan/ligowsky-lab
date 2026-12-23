// Port of Packages/TrapApp/Sources/TrapApp/AppSettings.swift, with the small part of TrapPlatform it stands on
// (`CodableDefaults` over UserDefaults): here a key-value store kept in one JSON file. Pure Dart.

import 'dart:convert';

import 'package:trap_audio/trap_audio.dart' show TimerSettings;
import 'package:trap_core/trap_core.dart';
import 'package:trap_platform/defaults.dart';

import 'timing_flow.dart';

// The store moved to trap_platform in phase A7; the app's files keep reaching it through this file.
export 'package:trap_platform/defaults.dart' show FileKeyValueStore, KeyValueStore, MemoryKeyValueStore;

/// The app's version, written into every round (`AppInfo.version` in Swift, read from the bundle there).
/// `test/gate_test.dart` keeps it equal to the version in `pubspec.yaml`.
abstract final class AppInfo {
  /// The marketing version.
  static const version = '1.0.1';

  /// The build number (Android `versionCode`; the `+1` of `pubspec.yaml`, kept equal by `test/gate_test.dart`).
  static const build = '4';
}

/// What the shooter enters once about themselves and their gun.
final class Profile {
  /// An empty profile.
  Profile();

  /// Reads the map written by [toJson]; a missing value keeps its default.
  factory Profile.fromJson(Map<String, Object?> j) {
    String s(String k) => j[k] is String ? j[k]! as String : '';
    return Profile()
      ..name = s('name')
      ..dateOfBirth = s('dateOfBirth')
      ..weapon = s('weapon')
      ..ammo = s('ammo');
  }

  /// Full name.
  String name = '';

  /// "yyyy-MM-dd" or "".
  String dateOfBirth = '';

  /// Shotgun.
  String weapon = '';

  /// Ammunition.
  String ammo = '';

  /// The keys Swift's `Codable` writes.
  Map<String, Object?> toJson() => {'name': name, 'dateOfBirth': dateOfBirth, 'weapon': weapon, 'ammo': ammo};
}

/// Everything the shooter sets once and keeps: profile, timer, break distance, weather, reminders.
/// One JSON value in the store under [storeKey]; a new field gets a default, so old values still load.
///
/// Swift's `AppSettings` is a value type. This is a class with value equality: use [copy] where Swift would copy.
final class AppSettings {
  /// The defaults.
  AppSettings();

  /// Reads the map written by [toJson]; a missing or wrong value keeps its default.
  factory AppSettings.fromJson(Map<String, Object?> j) {
    final s = AppSettings();
    Map<String, Object?>? map(String k) => j[k] is Map ? (j[k]! as Map).cast<String, Object?>() : null;
    final profile = map('profile'), timer = map('timer'), timing = map('timing'), brk = map('breakDistance');
    if (profile != null) s.profile = Profile.fromJson(profile);
    if (timer != null) {
      try {
        s.timer = TimerSettings.fromJson(timer);
      } on Object {
        // a value of the wrong type: the defaults stay
      }
    }
    if (timing != null) s.timing = TimingPreferences.fromJson(timing);
    if (brk != null) s.breakDistance = BreakSettings.fromJson(brk);
    final scheme = j['defaultScheme'], type = j['defaultType'], input = j['preferredInputID'];
    if (scheme is int && Schemes.isValid(scheme)) s.defaultScheme = scheme;
    if (type is String) s.defaultType = type;
    if (j['weatherAutoFill'] is bool) s.weatherAutoFill = j['weatherAutoFill']! as bool;
    if (j['unfinishedReminder'] is bool) s.unfinishedReminder = j['unfinishedReminder']! as bool;
    if (j['roundAudio'] is bool) s.roundAudio = j['roundAudio']! as bool;
    if (input is String) s.preferredInputID = input;
    if (j['darkTheme'] is bool) s.darkTheme = j['darkTheme']! as bool;
    return s;
  }

  /// The key the settings are stored under (Swift: "settings.v1" in UserDefaults).
  static const storeKey = 'settings.v1';

  /// The shooter and their gun.
  Profile profile = Profile();

  /// Thresholds and the call gate.
  TimerSettings timer = TimerSettings();

  /// Start signal and arming.
  TimingPreferences timing = TimingPreferences();

  /// Break-distance model.
  BreakSettings breakDistance = BreakSettings();

  /// Not used since 21 Dec 2026: a new round takes the scheme of the round before it (RecordModel). Kept so a
  /// saved settings file still reads and writes the same keys.
  int defaultScheme = Schemes.defaultScheme;

  /// Not used since 21 Dec 2026, as [defaultScheme]: a new round takes the type of the round before it.
  String defaultType = 'Training';

  /// Fill the conditions from the weather service when a round is opened (never on a metered connection).
  bool weatherAutoFill = true;

  /// The quiet reminder for a round left unfinished (ADR-011).
  bool unfinishedReminder = true;

  /// Record round audio while timing. Used only where [RoundAudio.isOffered]; the released app never saves audio.
  bool roundAudio = false;

  /// The input the shooter picked; "" is System default (External microphone first).
  String preferredInputID = '';

  /// The dark theme. Off by default: the app opens light whatever the phone's own theme (owner, 24 Nov 2026), and
  /// the switch on Sign in and in Settings changes it. Not in Swift, which follows the system.
  bool darkTheme = false;

  /// The keys Swift's `Codable` writes.
  Map<String, Object?> toJson() => {
    'profile': profile.toJson(),
    'timer': timer.toJson(),
    'timing': timing.toJson(),
    'breakDistance': breakDistance.toJson(),
    'defaultScheme': defaultScheme,
    'defaultType': defaultType,
    'weatherAutoFill': weatherAutoFill,
    'unfinishedReminder': unfinishedReminder,
    'roundAudio': roundAudio,
    'preferredInputID': preferredInputID,
    'darkTheme': darkTheme,
  };

  /// A separate value with the same fields.
  AppSettings copy() => AppSettings.fromJson(toJson());

  /// The settings saved in [store], or the defaults.
  static AppSettings load(KeyValueStore store) {
    final text = store.string(storeKey);
    if (text == null) return AppSettings();
    try {
      final j = jsonDecode(text);
      if (j is! Map) return AppSettings();
      // the timing offset is fixed (owner, 20 Dec 2026): whatever an earlier build saved, it is the default
      return AppSettings.fromJson(j.cast<String, Object?>())
        ..breakDistance.timingOffsetMs = BreakSettings().timingOffsetMs;
    } on FormatException {
      return AppSettings();
    }
  }

  /// Writes the settings to [store].
  Future<void> save(KeyValueStore store) => store.set(storeKey, jsonEncode(toJson()));

  @override
  bool operator ==(Object other) => other is AppSettings && jsonEncode(other.toJson()) == jsonEncode(toJson());

  @override
  int get hashCode => jsonEncode(toJson()).hashCode;
}

/// Small values that survive a relaunch: the round being recorded and the selected section.
abstract final class AppState {
  /// Id of the round on the Record screen.
  static const currentRoundKey = 'state.currentRoundID';

  /// The athlete's call and shot level on the last microphone (`GateMemory`), so the gates work from target 1.
  static const gateMemoryKey = 'timer.gateMemory';

  /// The open place of the app.
  static const sectionKey = 'state.section';

  /// Home's period filter.
  static const homePeriodKey = 'home.period';

  /// Home's type filter.
  static const homeTypeKey = 'home.type';

  /// The version whose "What's new" this install has seen (phase P2). Not personal data: Erase all data keeps it.
  static const whatsNewSeenKey = 'state.whatsNewSeen';
}

/// Round audio, the switch that saves what the microphone hears, is hidden (owner's decision, 19 Dec 2026): the
/// released app has no such switch and never saves audio, whatever an older version stored in the settings.
/// A build made with `--dart-define=ROUND_AUDIO=true` still offers it, for the owner's own detector recordings.
abstract final class RoundAudio {
  /// A test's answer in place of the build's.
  static bool? debugOverride;

  /// Whether the Timer shows the switch and the timer may save audio.
  static bool get isOffered => debugOverride ?? const bool.fromEnvironment('ROUND_AUDIO');
}

/// The shot timer's tuning rows in Settings (thresholds, echo gap, shortest call, 2nd shot window, calibration,
/// call gate, shot gate, reset) are hidden (owner's decision, 20 Dec 2026): Settings shows Arming only. The stored
/// values keep working as they are. A build made with `--dart-define=TIMER_TUNING=true` still shows the rows, for
/// the owner's own tuning on the range.
abstract final class TimerTuning {
  /// A test's answer in place of the build's.
  static bool? debugOverride;

  /// Whether Settings shows the tuning rows.
  static bool get isOffered => debugOverride ?? const bool.fromEnvironment('TIMER_TUNING');
}

/// The Break distance card of Settings (the switch, timing offset, clay speed, shot speed, shot size) is hidden
/// (owner's decision, 20 Dec 2026). It is hidden from Settings only: the stored values keep working and break
/// distances show wherever they did. A build made with `--dart-define=BREAK_SETTINGS=true` still shows it.
abstract final class BreakSettingsCard {
  /// A test's answer in place of the build's.
  static bool? debugOverride;

  /// Whether Settings shows the card.
  static bool get isOffered => debugOverride ?? const bool.fromEnvironment('BREAK_SETTINGS');
}
