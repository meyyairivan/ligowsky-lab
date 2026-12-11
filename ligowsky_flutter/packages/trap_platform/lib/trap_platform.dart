/// Platform: lifecycle, power, network policy, notifications, secure storage, diagnostics, and what the app asks of
/// the phone (screen, haptics, folders, share sheet, file and photo pickers, location).
///
/// Mirrors the Swift package `TrapPlatform` (phase A7 of `docs/android/phases.md`). With trap_audio, the only package
/// whose code talks to Android (its Kotlin plugin `TrapPlatformPlugin`); fixed decision 9. No network code here: the
/// one network call lives in trap_weather.
library;

export 'src/defaults.dart';
export 'src/diagnostics.dart';
export 'src/lifecycle.dart';
export 'src/location.dart';
export 'src/network.dart';
export 'src/notifications.dart';
export 'src/phone.dart';
export 'src/power.dart';
export 'src/secrets.dart';
export 'src/storage.dart';
