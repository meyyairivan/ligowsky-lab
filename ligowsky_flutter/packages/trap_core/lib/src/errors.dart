// Port of Packages/TrapCore/Sources/TrapCore/Errors.swift.

/// An error the shooter can read. Every error that can reach a screen extends this, so screens never show the
/// text of a system error and never show nothing.
abstract class UserFacingError implements Exception {
  /// For subclasses.
  const UserFacingError();

  /// One sentence, plain words, what happened.
  String get message;

  /// One sentence, what to do; null when there is nothing to do.
  String? get recovery => null;

  /// Message and recovery joined for a single label.
  String get text {
    final r = recovery;
    return r == null ? message : '$message $r';
  }

  @override
  String toString() => text;
}

/// A round that cannot be written as document JSON (a time, level or weather value that is not a finite number).
final class RoundDocumentError extends UserFacingError {
  const RoundDocumentError._();

  /// The one case: a value JSON cannot hold.
  static const notEncodable = RoundDocumentError._();

  @override
  String get message => 'This round has a value that cannot be saved.';

  @override
  String? get recovery => 'Check the times and weather of the round, then save again.';
}

/// Wraps any error for display. Unknown errors get a generic message; the detail goes to the log, not the screen.
final class DisplayError extends UserFacingError {
  /// An error with the given text.
  const DisplayError(this.message, {this.recovery});

  /// The text of [error] when it is a [UserFacingError], else [fallback].
  factory DisplayError.any(Object error, {String fallback = 'Something went wrong.'}) =>
      error is UserFacingError ? DisplayError(error.message, recovery: error.recovery) : DisplayError(fallback);

  @override
  final String message;

  @override
  final String? recovery;

  @override
  bool operator ==(Object other) => other is DisplayError && other.message == message && other.recovery == recovery;

  @override
  int get hashCode => Object.hash(message, recovery);
}
