// Named intervals for the performance budgets of docs/performance.md (phase A8, finding F1): `timer.start` (from
// the granted microphone to the first level reading, budget < 300 ms) and `timer.restart` (the capture rebuilt after
// a route change or a stall, budget < 500 ms). They appear in DevTools' timeline of a profile build (Swift names the
// same budgets for an OSSignposter interval). Pure Dart: `dart:developer` only, no dependency on trap_platform.

import 'dart:developer' as developer;

/// Where [TimerSession] reports its intervals. Tests pass a recorder; the app uses [TimelineMarks].
abstract interface class PerformanceMarks {
  /// Starts the interval [name]; calling the returned function ends it.
  void Function() begin(String name);
}

/// The Dart timeline (DevTools → Performance, `flutter run --profile`).
final class TimelineMarks implements PerformanceMarks {
  /// The one instance the app needs.
  const TimelineMarks();

  @override
  void Function() begin(String name) {
    final task = developer.TimelineTask()..start(name);
    return task.finish;
  }
}
