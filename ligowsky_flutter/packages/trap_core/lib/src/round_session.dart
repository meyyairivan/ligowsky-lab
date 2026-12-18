// Port of Packages/TrapCore/Sources/TrapCore/RoundSession.swift.

import 'dart:math';

import 'direction.dart';
import 'errors.dart';
import 'round.dart';
import 'round_rules.dart';
import 'shared.dart';

/// The round's lifecycle on the range. The Record screen drives this; nothing else mutates a round while it is live.
///
/// ```
///            start()  [guard: range and field entered]
///  SETUP ─────────────────────────▶ RECORDING ◀──────────────┐
///    ▲                                  │                     │ reopen() / noTarget() / undo()
///    │ editSetup()  (range data stays   │ last of 25 targets  │
///    │  editable; recording resumes)    ▼                     │
///    └──────────────────────────── COMPLETE ──────────────────┘
/// ```
/// Illegal moves throw a [RoundSessionError] the screen can show; nothing is changed on an error.
enum RoundPhase {
  /// Range data is being entered.
  setup,

  /// Targets are being entered.
  recording,

  /// All 25 targets have a direction and a result.
  complete,
}

/// Range data the shooter must enter before the first target. The web app's `checkSetup` also asked for sky,
/// temperature and humidity; LIGOWSKY makes the weather optional (owner's decision, 13 Nov 2026) so a round can
/// start without it, and Analysis leaves rounds without conditions out of those tables.
enum SetupField {
  /// The range's name.
  range('Range'),

  /// The field number.
  field('Field');

  const SetupField(this.rawValue);

  /// The name on screen.
  final String rawValue;
}

/// The cases of [RoundSessionError].
enum RoundSessionErrorKind {
  /// Range data is missing.
  missingSetup,

  /// The round has not been started.
  notRecording,

  /// The station already has its quota of the direction.
  directionFull,

  /// No such target.
  targetOutOfRange,

  /// The undo stack is empty.
  nothingToUndo,
}

/// An illegal move on a [RoundSession].
final class RoundSessionError extends UserFacingError {
  const RoundSessionError._(this.kind, {this.fields = const [], this.station, this.direction, this.target});

  /// `start()` before the range data is entered; [fields] are the ones to fill.
  const RoundSessionError.missingSetup(List<SetupField> fields) : this._(.missingSetup, fields: fields);

  /// An entry while the session is in setup.
  const RoundSessionError.notRecording() : this._(.notRecording);

  /// [station] already has its quota of [direction].
  const RoundSessionError.directionFull({required int station, required Direction direction})
    : this._(.directionFull, station: station, direction: direction);

  /// There is no target with index [target].
  const RoundSessionError.targetOutOfRange(int target) : this._(.targetOutOfRange, target: target);

  /// `undo()` with an empty stack.
  const RoundSessionError.nothingToUndo() : this._(.nothingToUndo);

  /// Which case this is.
  final RoundSessionErrorKind kind;

  /// The missing fields of [RoundSessionErrorKind.missingSetup].
  final List<SetupField> fields;

  /// The station (1...5) of [RoundSessionErrorKind.directionFull].
  final int? station;

  /// The direction of [RoundSessionErrorKind.directionFull].
  final Direction? direction;

  /// The target index of [RoundSessionErrorKind.targetOutOfRange].
  final int? target;

  @override
  String get message {
    switch (kind) {
      case .missingSetup:
        return 'Enter ${fields.map((f) => f.rawValue).join(', ')} before you start.';
      case .notRecording:
        return 'Start the round before recording targets.';
      case .directionFull:
        final d = direction!;
        return 'Wrong entry. Station $station already has ${d.quota} ${d.displayName.toLowerCase()}. '
            'Each station gets 2 right, 1 straight and 2 left.';
      case .targetOutOfRange:
        return 'There is no target ${target! + 1}.';
      case .nothingToUndo:
        return 'Nothing to undo.';
    }
  }

  @override
  String? get recovery =>
      kind == .directionFull ? 'Check the arrow on your scorecard, or fix an earlier target at this station.' : null;

  @override
  bool operator ==(Object other) =>
      other is RoundSessionError &&
      other.kind == kind &&
      listEquals(other.fields, fields) &&
      other.station == station &&
      other.direction == direction &&
      other.target == target;

  @override
  int get hashCode => Object.hash(kind, Object.hashAll(fields), station, direction, target);
}

/// Everything about one target that an undo must put back.
final class TargetSnapshot {
  /// A snapshot with the given values.
  const TargetSnapshot({
    this.direction,
    this.result,
    this.firstShot,
    this.secondShot,
    this.callLevel,
    this.readyTime,
    this.timerMic = '',
  });

  /// Target [i] of [r] as it is now.
  TargetSnapshot.of(Round r, int i)
    : direction = r.directions[i],
      result = r.results[i],
      firstShot = r.firstShot[i],
      secondShot = r.secondShot[i],
      callLevel = r.callLevel[i],
      readyTime = r.readyTime[i],
      timerMic = r.timerMic[i];

  /// A target with nothing entered.
  static const cleared = TargetSnapshot();

  /// Direction, when recorded.
  final Direction? direction;

  /// Result, when recorded.
  final TargetResult? result;

  /// Call-to-first-shot, seconds.
  final double? firstShot;

  /// Call-to-second-shot, seconds.
  final double? secondShot;

  /// Call level, dB.
  final double? callLevel;

  /// "12 Seconds": tap to call, seconds.
  final double? readyTime;

  /// Microphone label.
  final String timerMic;

  /// Writes the snapshot back into target [i] of [r].
  void restore(Round r, int i) {
    r.directions[i] = direction;
    r.results[i] = result;
    r.firstShot[i] = firstShot;
    r.secondShot[i] = secondShot;
    r.callLevel[i] = callLevel;
    r.readyTime[i] = readyTime;
    r.timerMic[i] = timerMic;
  }

  @override
  bool operator ==(Object other) =>
      other is TargetSnapshot &&
      other.direction == direction &&
      other.result == result &&
      other.firstShot == firstShot &&
      other.secondShot == secondShot &&
      other.callLevel == callLevel &&
      other.readyTime == readyTime &&
      other.timerMic == timerMic;

  @override
  int get hashCode => Object.hash(direction, result, firstShot, secondShot, callLevel, readyTime, timerMic);
}

/// The cases of [UndoEntry].
enum UndoKind {
  /// Direction or result entered.
  entry,

  /// Timer wrote a time.
  timing,

  /// NO TARGET cleared the target.
  noTarget,

  /// Target was skipped for timing.
  skip,
}

/// One step the shooter can take back.
final class UndoEntry {
  const UndoEntry._(this.kind, this.index, this.before, {this.wasSkipped = false});

  /// Direction or result entered.
  const UndoEntry.entry({required int index, required TargetSnapshot before}) : this._(.entry, index, before);

  /// Timer wrote a time.
  const UndoEntry.timing({required int index, required TargetSnapshot before}) : this._(.timing, index, before);

  /// NO TARGET cleared the target.
  const UndoEntry.noTarget({required int index, required TargetSnapshot before, required bool wasSkipped})
    : this._(.noTarget, index, before, wasSkipped: wasSkipped);

  /// Target was skipped for timing.
  const UndoEntry.skip({required int index}) : this._(.skip, index, null);

  /// Which case this is.
  final UndoKind kind;

  /// The target the step touched.
  final int index;

  /// The target before the step; null for a skip.
  final TargetSnapshot? before;

  /// Whether the target was in the skip set before NO TARGET.
  final bool wasSkipped;

  @override
  bool operator ==(Object other) =>
      other is UndoEntry &&
      other.kind == kind &&
      other.index == index &&
      other.before == before &&
      other.wasSkipped == wasSkipped;

  @override
  int get hashCode => Object.hash(kind, index, before, wasSkipped);
}

/// Aggregate: the round plus its phase, the current target, the timer skip set and a bounded undo stack.
///
/// Swift's `RoundSession` is a value type. This is a class: the Record model keeps one and tells its listeners
/// after each call; saving means handing [round] to the repository.
final class RoundSession {
  /// A session on a copy of [round]: in setup when it is empty, recording or complete when it has data.
  RoundSession({required Round round}) : _round = round.copy(), _hasStarted = round.hasData {
    _phase = _round.isComplete
        ? .complete
        : _hasStarted
        ? .recording
        : .setup;
    _index = _round.firstIncomplete;
  }

  /// Most steps [undo] can take back; older ones are dropped.
  static const undoLimit = 50;

  Round _round;
  late RoundPhase _phase;
  late int _index;
  final Set<int> _skipped = {};
  final List<UndoEntry> _undoStack = [];
  bool _hasStarted;

  /// The round as it stands. Read it; change it only through this session.
  Round get round => _round;

  /// Where the round is in its lifecycle.
  RoundPhase get phase => _phase;

  /// Index of the target being entered, 0...24.
  int get index => _index;

  /// Targets the shooter chose not to time.
  Set<int> get skipped => Set.unmodifiable(_skipped);

  /// The steps [undo] can take back, oldest first.
  List<UndoEntry> get undoStack => List.unmodifiable(_undoStack);

  /// True once [start] succeeded; range data edits after that return to recording, not to a fresh start.
  bool get hasStarted => _hasStarted;

  // setup

  /// The range data [r] still lacks.
  static List<SetupField> missingSetup(Round r) => [
    if (SwiftText.trimSpaces(r.place).isEmpty) SetupField.range,
    if (r.field == null) SetupField.field,
  ];

  /// Range data and conditions, editable at any time, the starting station included (owner's decision,
  /// 13 Nov 2026: a wrongly picked station is corrected afterwards). Targets 1, 6, 11, 16, 21 always share a station
  /// whatever the start, so a new start only relabels the stations and never breaks the 2-1-2 rule.
  void updateSetup(void Function(Round round) change) {
    final r = _round.copy();
    change(r);
    _round = r;
  }

  /// SETUP → RECORDING. Throws [RoundSessionError.missingSetup] with the fields to fill.
  void start() {
    if (!_hasStarted) {
      final missing = missingSetup(_round);
      if (missing.isNotEmpty) throw RoundSessionError.missingSetup(missing);
      _hasStarted = true;
    }
    _phase = _round.isComplete ? .complete : .recording;
  }

  /// Back to the range data form. Recording resumes with [start]; no guard the second time.
  void editSetup() => _phase = .setup;

  /// COMPLETE → RECORDING, to change an earlier target.
  void reopen() {
    if (_phase == .complete) _phase = .recording;
  }

  // targets

  /// Makes [target] the current one. Throws [RoundSessionError.targetOutOfRange].
  void select(int target) {
    if (target < 0 || target >= Round.targetCount) throw RoundSessionError.targetOutOfRange(target);
    _index = target;
    reopen();
  }

  /// One target back, wrapping round.
  void previous() {
    _index = (_index + Round.targetCount - 1) % Round.targetCount;
    reopen();
  }

  /// One target on, wrapping round.
  void next() {
    _index = (_index + 1) % Round.targetCount;
    reopen();
  }

  /// Enter a direction, a result, or both for the current target. Returns true when this entry completed the round.
  /// Throws [RoundSessionError.notRecording] in setup and [RoundSessionError.directionFull] when the station
  /// already has its quota of [direction].
  bool record({Direction? direction, TargetResult? result}) {
    if (_phase == .setup) throw const RoundSessionError.notRecording();
    if (direction != null && _round.directions[_index] != direction && _round.isFull(_index, direction)) {
      throw RoundSessionError.directionFull(station: _round.station(_index), direction: direction);
    }
    final wasComplete = _round.isComplete;
    _push(UndoEntry.entry(index: _index, before: TargetSnapshot.of(_round, _index)));
    if (direction != null) _round.directions[_index] = direction;
    if (result != null) _round.results[_index] = result;
    if (!_round.isIncomplete(_index)) _index = _round.nextIncomplete(_index);
    if (_round.isComplete && !wasComplete) {
      _phase = .complete;
      return true;
    }
    return false;
  }

  /// The timer's result for target [i] (seconds). Ignored while in setup; the timer is disarmed then.
  /// [readyTime]: seconds from the tap on "12 Seconds" to the call, when the target was armed with a tap (ADR-031).
  void recordTiming(
    int i, {
    required double? firstShot,
    required double? secondShot,
    required double? callLevel,
    double? readyTime,
    required String mic,
  }) {
    if (i < 0 || i >= Round.targetCount) return;
    _push(UndoEntry.timing(index: i, before: TargetSnapshot.of(_round, i)));
    _round.firstShot[i] = firstShot;
    _round.secondShot[i] = secondShot;
    _round.callLevel[i] = callLevel;
    _round.readyTime[i] = readyTime;
    _round.timerMic[i] = mic;
  }

  /// Skip = no time for target [i].
  void skipTiming(int i) {
    if (i < 0 || i >= Round.targetCount || _skipped.contains(i)) return;
    _skipped.add(i);
    _push(UndoEntry.skip(index: i));
  }

  /// Re-time T# = time target [i] again.
  void retime(int i) {
    _skipped.remove(i);
    recordTiming(i, firstShot: null, secondShot: null, callLevel: null, mic: '');
  }

  /// NO TARGET: the clay did not come or came out broken. The target is cleared and recorded afresh.
  /// The target keeps its number and station; direction, result and times clear; the press is counted.
  void noTarget() {
    final i = _index;
    _push(UndoEntry.noTarget(index: i, before: TargetSnapshot.of(_round, i), wasSkipped: _skipped.contains(i)));
    TargetSnapshot.cleared.restore(_round, i);
    _skipped.remove(i);
    _round.noTarget[i] = _round.noTargetCount(i) + 1;
    reopen();
  }

  /// Puts back the last change and says what it did. Throws [RoundSessionError.nothingToUndo].
  String undo() {
    if (_undoStack.isEmpty) throw const RoundSessionError.nothingToUndo();
    final u = _undoStack.removeLast();
    final i = u.index;
    switch (u.kind) {
      case .entry:
        u.before!.restore(_round, i);
        _index = i;
        reopen();
        return 'Target ${i + 1} is back as it was.';
      case .timing:
        u.before!.restore(_round, i);
        return 'Time removed from target ${i + 1}.';
      case .noTarget:
        u.before!.restore(_round, i);
        if (u.wasSkipped) _skipped.add(i);
        _round.noTarget[i] = max(0, _round.noTargetCount(i) - 1);
        _index = i;
        if (_round.isComplete) _phase = .complete;
        return 'No target undone. Target ${i + 1} is back as it was.';
      case .skip:
        _skipped.remove(i);
        return 'Target ${i + 1} is back in the timing queue.';
    }
  }

  /// True when there is a step to take back.
  bool get canUndo => _undoStack.isNotEmpty;

  /// Every target has a direction and a result.
  bool get isComplete => _round.isComplete;

  void _push(UndoEntry e) {
    _undoStack.add(e);
    if (_undoStack.length > undoLimit) _undoStack.removeRange(0, _undoStack.length - undoLimit);
  }
}

/// Completion of a round.
extension RoundCompletion on Round {
  /// Every target has a direction and a result.
  bool get isComplete {
    for (var i = 0; i < Round.targetCount; i++) {
      if (isIncomplete(i)) return false;
    }
    return true;
  }
}
