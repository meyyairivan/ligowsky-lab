/// The native audio of trap_audio: the live detector and timer (`dart:ffi`, isolates).
/// The barrel exports this file on Android; the web build exports `web_unavailable.dart` instead.
library;

export 'capture/live_detector.dart';
export 'live_timer.dart';
