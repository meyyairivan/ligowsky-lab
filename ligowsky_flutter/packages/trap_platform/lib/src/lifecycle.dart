// Port of Packages/TrapPlatform/Sources/TrapPlatform/AppLifecycle.swift: the lifecycle policy (ADR-010) and
// `ScreenAwake`. Pure Dart apart from the mapping of Flutter's `AppLifecycleState`.

import 'dart:ui' show AppLifecycleState;

/// The three states the policy knows (Swift: `ScenePhase`).
enum AppPhase {
  /// On screen and taking touches.
  active,

  /// On screen but not taking touches: a call banner, the notification shade, the app switcher.
  inactive,

  /// Off screen: home, lock, another app.
  background;

  /// Flutter's state as a phase: `resumed` is active, `inactive` is inactive, `hidden`, `paused` and `detached`
  /// are background.
  static AppPhase of(AppLifecycleState state) => switch (state) {
    AppLifecycleState.resumed => AppPhase.active,
    AppLifecycleState.inactive => AppPhase.inactive,
    AppLifecycleState.hidden || AppLifecycleState.paused || AppLifecycleState.detached => AppPhase.background,
  };
}

/// Something that wants to know when the app changes state. All methods do nothing unless overridden.
///
/// Policy for this app (ADR-010):
/// - [appWillResignActive] (a call banner, the app switcher): **save** the current round. Timing keeps running.
/// - [appDidEnterBackground] (home, lock, another app): **stop the timer and end the recording**. There is no
///   background audio and no foreground service.
/// - [appWillEnterForeground]: refresh the input list (a receiver may have been plugged in meanwhile).
/// - [appDidBecomeActive]: tell the shooter the timer stopped, if it did, and offer Start again.
abstract mixin class LifecycleParticipant {
  /// The app is about to lose the screen.
  void appWillResignActive() {}

  /// The app left the screen.
  void appDidEnterBackground() {}

  /// The app is coming back.
  void appWillEnterForeground() {}

  /// The app is on screen and taking touches.
  void appDidBecomeActive() {}
}

/// Turns phase changes into the four lifecycle calls, in order (Swift: `LifecycleCoordinator`).
final class LifecycleCoordinator {
  /// A coordinator; [clock] gives the time of each change (tests fix it).
  LifecycleCoordinator({DateTime Function()? clock}) : _clock = clock ?? DateTime.now {
    launchedAt = _clock();
  }

  final DateTime Function() _clock;
  final List<WeakReference<LifecycleParticipant>> _participants = [];

  /// The phase now; [AppPhase.inactive] until the first change.
  AppPhase phase = AppPhase.inactive;

  /// When the coordinator was made.
  late final DateTime launchedAt;

  /// When the app last left the screen.
  DateTime? lastBackgroundedAt;

  /// When the app last came back.
  DateTime? lastForegroundedAt;

  /// True after a background → foreground cycle until the app reads it (for "the timer stopped while you were away").
  bool returnedFromBackground = false;

  /// Adds [p]; it is held weakly, as in Swift.
  void add(LifecycleParticipant p) {
    _participants
      ..removeWhere((w) => w.target == null)
      ..add(WeakReference(p));
  }

  List<LifecycleParticipant> get _live => [for (final w in _participants) ?w.target];

  /// Call with every phase change.
  void handle(AppPhase next) {
    final old = phase;
    if (next == old) return;
    phase = next;
    switch ((old, next)) {
      case (AppPhase.active, AppPhase.inactive):
        for (final p in _live) {
          p.appWillResignActive();
        }
      case (_, AppPhase.background):
        lastBackgroundedAt = _clock();
        for (final p in _live) {
          p.appDidEnterBackground();
        }
      case (AppPhase.background, AppPhase.inactive):
        _foreground();
      case (_, AppPhase.active):
        if (old == AppPhase.background) _foreground();
        for (final p in _live) {
          p.appDidBecomeActive();
        }
      default:
        break;
    }
  }

  void _foreground() {
    lastForegroundedAt = _clock();
    returnedFromBackground = true;
    for (final p in _live) {
      p.appWillEnterForeground();
    }
  }
}
