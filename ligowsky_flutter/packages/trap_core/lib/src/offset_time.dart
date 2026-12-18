import 'round.dart';

/// Shot times as the app shows them (ADR-026): call-to-shot less the timing offset, a fixed figure the shooter
/// chooses in Settings. Rounds keep the call-to-shot times the detector measured (the break-distance model, the
/// document and the CSV need them); everything that shows a time to the shooter goes through here.
/// Swift: `OffsetTime` in `OffsetTime.swift`.
abstract final class OffsetTime {
  /// [callTime] (seconds after the call) minus [offsetMs]; null when there is no time or it is not longer than
  /// the offset.
  static double? of(double? callTime, {required double offsetMs}) {
    if (callTime == null || !callTime.isFinite) return null;
    final r = callTime - offsetMs / 1000;
    return r > 0 ? r : null;
  }
}

/// Swift: `Round.lessOffset(offsetMs:)`.
extension RoundLessOffset on Round {
  /// This round with the timing offset taken off every shot time ([OffsetTime]), for the screens and reports
  /// that show times. Break distances must still be worked out from the round itself.
  Round lessOffset({required double offsetMs}) {
    if (offsetMs == 0) return this;
    return copy()
      ..firstShot = [for (final t in firstShot) OffsetTime.of(t, offsetMs: offsetMs)]
      ..secondShot = [for (final t in secondShot) OffsetTime.of(t, offsetMs: offsetMs)];
  }
}
