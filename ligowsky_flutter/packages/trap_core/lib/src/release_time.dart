import 'round.dart';

/// Shot times counted from clay release instead of from the call (ADR-026): call-to-shot minus the release delay,
/// the figure a range monitor shows. Rounds keep the call-to-shot times the detector measured (the break-distance
/// model, the document and the CSV need them); everything that shows a time to the shooter goes through here.
/// Swift: `ReleaseTime` in `ReleaseTime.swift`.
abstract final class ReleaseTime {
  /// [callTime] (seconds after the call) minus [delayMs]; null when there is no time or it would not be after the
  /// release.
  static double? of(double? callTime, {required double delayMs}) {
    if (callTime == null || !callTime.isFinite) return null;
    final r = callTime - delayMs / 1000;
    return r > 0 ? r : null;
  }
}

/// Swift: `Round.fromRelease(delayMs:)`.
extension RoundFromRelease on Round {
  /// This round with every shot time counted from clay release ([ReleaseTime]), for the screens and reports that
  /// show times. Break distances must still be worked out from the round itself.
  Round fromRelease({required double delayMs}) {
    if (delayMs == 0) return this;
    return copy()
      ..firstShot = [for (final t in firstShot) ReleaseTime.of(t, delayMs: delayMs)]
      ..secondShot = [for (final t in secondShot) ReleaseTime.of(t, delayMs: delayMs)];
  }
}
