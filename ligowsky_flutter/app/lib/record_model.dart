// Port of Packages/TrapApp/Sources/TrapApp/RecordModel.swift.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:trap_audio/trap_audio.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_data/trap_data.dart';
import 'package:trap_platform/trap_platform.dart' show TrapLog;

import 'app_settings.dart';
import 'timing_flow.dart';

/// The last call-to-shot times shown on the readout, seconds.
typedef Readout = ({double first, double? second});

/// The Record and Timer screens' model. Owns the live `RoundSession`, saves after every entry, feeds timer results
/// into the round through `TimingFlow`, and keeps the flow and the detector in step (7.0.7 range flow, CLAUDE.md
/// rule 6).
///
/// The repository is asynchronous here (Swift's is not), so every step changes the round and the flow at once,
/// tells its listeners, and returns a future that ends when the round is saved. Saves run one after the other in
/// the order of the entries.
class RecordModel extends ChangeNotifier {
  RecordModel._({
    required this.repository,
    required this.timer,
    required this._settings,
    required this._defaults,
    required this._session,
  }) {
    _flow.preferences = _settings.timing.copy();
    _flow.timingOffsetMs = _settings.breakDistance.timingOffsetMs;
    _memory = _readMemory(_defaults);
    _syncGate(force: true);
    timer.onEvent = handle;
  }

  static GateMemory? _readMemory(KeyValueStore defaults) {
    final text = defaults.string(AppState.gateMemoryKey);
    if (text == null) return null;
    try {
      final j = jsonDecode(text);
      return j is Map<String, Object?> ? GateMemory.fromJson(j) : null;
    } on Object {
      return null; // unreadable: the gates warm up as in a first round
    }
  }

  /// Builds the model. Kill-and-resume: reopens the round that was being recorded, else starts a fresh one.
  static Future<RecordModel> open({
    required RoundRepository repository,
    required ShotTimerControlling timer,
    required AppSettings settings,
    required KeyValueStore defaults,
  }) async {
    final id = defaults.string(AppState.currentRoundKey);
    Round? saved;
    if (id != null) {
      try {
        saved = await repository.fetch(id);
      } on Object {
        saved = null; // the store could not read it: a fresh round, and the list in Rounds still has the old one
      }
    }
    final round = saved ?? await _freshRound(repository, settings);
    return RecordModel._(
      repository: repository,
      timer: timer,
      settings: settings,
      defaults: defaults,
      session: RoundSession(round: round),
    );
  }

  /// Where rounds are kept.
  final RoundRepository repository;

  /// The shot timer.
  final ShotTimerControlling timer;
  final KeyValueStore _defaults;
  AppSettings _settings;
  RoundSession _session;
  final TimingFlow _flow = TimingFlow();
  Readout? _readout;
  String? _message;
  DisplayError? _error;
  final Map<RejectReason, int> _rejected = {};
  bool _stoppedInBackground = false;
  Future<void> _saving = Future.value();
  final _TimerChanges _timerChanges = _TimerChanges();

  /// Time source for the 400 ms NO TARGET guard; tests move it forward.
  DateTime Function() clock = DateTime.now;

  /// The round and where it is in its lifecycle.
  RoundSession get session => _session;

  /// What the timer is waiting for.
  TimingFlow get flow => _flow;

  /// The last call-to-shot times shown on the readout, seconds.
  Readout? get readout => _readout;

  /// One line of feedback under the entry (undo, NO TARGET).
  String? get message => _message;

  /// The error to show, or null.
  DisplayError? get error => _error;

  /// Counts of rejected sounds since the timer started.
  Map<RejectReason, int> get rejected => Map.unmodifiable(_rejected);

  /// Set when the timer stopped because the app went to the background.
  bool get stoppedInBackground => _stoppedInBackground;

  /// The settings in force.
  AppSettings get settings => _settings;

  /// A call-to-shot time as the screens show it: less the timing offset (ADR-026).
  double? shownTime(double? t) => OffsetTime.of(t, offsetMs: _settings.breakDistance.timingOffsetMs);

  /// The round on screen.
  Round get round => _session.round;

  /// The microphone runs.
  bool get isTimerRunning => timer.isRunning;

  /// Fires on every timer event (level, audio check line, inputs), where the model itself has nothing new to show.
  /// The parts of the Timer screen that follow the timer listen here, so a level update repaints the meter only.
  Listenable get timerChanges => _timerChanges;

  /// Ends when every save asked for so far has been written.
  Future<void> get saved => _saving;

  // rounds

  /// New settings from the app model.
  void apply(AppSettings s) {
    _settings = s;
    _flow.preferences = s.timing.copy();
    _flow.timingOffsetMs = s.breakDistance.timingOffsetMs;
    _syncGate(force: true);
    notifyListeners();
  }

  /// There is no beep start (ADR-036); the gates always run as for a voice call.
  static const bool _beep = false;

  // What the gates know of the athlete from earlier rounds, and the 1st-shot levels of the targets timed since
  // this round was opened. Shot levels are not part of a round (document v2 has no field for them).
  GateMemory? _memory;
  final List<double> _shotLevels = [];
  double? _pendingShotDb;
  bool _dropTarget = false;

  /// The memory, when it was learned on the microphone in use.
  GateMemory? get _seed => _memory?.on(timer.route.displayName);

  double? get _shotGate => ShotGate.value(_settings.timer, shotLevels: _shotLevels, beep: _beep, seed: _seed?.shotDb);

  /// The call gate line for the Timer tab: "Call gate: 98 dB (athlete call 104 dB)."
  String get gateStatus =>
      CallGate.status(_settings.timer, callLevels: round.callLevel, beep: _beep, seed: _seed?.callDb);

  /// The shot gate line under it: "Shot gate: 108 dB."
  String get shotGateStatus =>
      ShotGate.status(_settings.timer, shotLevels: _shotLevels, beep: _beep, seed: _seed?.shotDb);

  /// A new round on screen: its shots are not known yet.
  void _roundChanged() {
    _shotLevels.clear();
    _pendingShotDb = null;
    _dropTarget = false;
  }

  /// Keeps what this round taught the gates for the next one.
  void _remember() {
    final m = GateMemory.learned(
      before: _memory,
      // not shown anywhere: the device's own name, so a level learned on one microphone is not used on another
      mic: timer.route.displayName,
      callLevels: round.callLevel,
      shotLevels: _shotLevels,
    );
    if (m == _memory) return;
    _memory = m;
    unawaited(_defaults.set(AppState.gateMemoryKey, m == null ? null : jsonEncode(m.toJson())));
  }

  /// Hands the timer its settings with the gate in force for this round (7.0.7 `pushCfg`): the auto gate follows
  /// the athlete's call levels, so it is recomputed after every change to the round. Applied only when it moved.
  void _syncGate({bool force = false}) {
    final s = CallGate.resolved(_settings.timer, callLevels: round.callLevel, beep: _beep, seed: _seed?.callDb);
    if (force || s != timer.settings) timer.apply(s);
  }

  /// Starts a new round with the profile's defaults. The unfinished one stays saved in Rounds.
  Future<void> newRound() async {
    final r = await _freshRound(repository, _settings);
    _session = RoundSession(round: r);
    _roundChanged();
    _readout = null;
    _message = null;
    _error = null;
    final save = persist();
    _command(_flow.changed(_session, running: timer.isRunning));
    notifyListeners();
    await save;
  }

  /// Settings → Erase all data: a fresh round that is not saved until something is entered, as at a first launch.
  Future<void> reset() async {
    final r = await _freshRound(repository, _settings);
    _session = RoundSession(round: r);
    _roundChanged();
    _memory = null;
    _readout = null;
    _message = null;
    _error = null;
    _command(_flow.changed(_session, running: timer.isRunning));
    notifyListeners();
    await _defaults.set(AppState.gateMemoryKey, null);
    await _defaults.set(AppState.currentRoundKey, null);
  }

  /// Opens a saved round for editing on the Record screen.
  Future<void> openRound(String id) async {
    Round? r;
    try {
      r = await repository.fetch(id);
    } on Object {
      r = null;
    }
    if (r == null) {
      _error = const DisplayError('That round could not be opened.');
      notifyListeners();
      return;
    }
    _session = RoundSession(round: r);
    _roundChanged();
    _readout = null;
    _message = null;
    final save = _defaults.set(AppState.currentRoundKey, r.id);
    _command(_flow.changed(_session, running: timer.isRunning));
    notifyListeners();
    await save;
  }

  static Future<Round> _freshRound(RoundRepository repository, AppSettings settings) async {
    Round r;
    try {
      r = await repository.makeRound(now: DateTime.now(), shooter: settings.profile.name);
    } on Object {
      r = Round.create();
    }
    // Scheme and type are those of the newest round in the store, so a new round starts like the one before it
    // (owner's decision, 21 Dec 2026; Settings no longer has a "New rounds" card). With no round yet, or a value a
    // new round cannot take, the scheme is Schemes.defaultScheme and the type "Training".
    RoundSummary? last;
    try {
      final rows = await repository.fetchSummaries(limit: 1);
      last = rows.isEmpty ? null : rows.first;
    } on Object {
      last = null;
    }
    final scheme = last != null && Schemes.isValid(last.scheme) ? last.scheme : Schemes.defaultScheme;
    final type = last != null && const ['Training', 'Competition'].contains(last.type) ? last.type : 'Training';
    return r
      ..shooter = settings.profile.name
      ..weapon = settings.profile.weapon
      ..ammo = settings.profile.ammo
      ..scheme = scheme
      ..type = type
      ..appVersion = AppInfo.version;
  }

  // setup

  /// Range data and conditions.
  Future<void> updateSetup(void Function(Round round) change) => _step(() {
    _session.updateSetup(change);
    _error = null;
    return persist();
  });

  /// SETUP → RECORDING. Says which fields are missing.
  Future<void> start() => _step(() {
    _session.start();
    _error = null;
    final save = persist();
    _command(_flow.changed(_session, running: timer.isRunning));
    return save;
  });

  /// Back to the range data form.
  void editSetup() {
    _session.editSetup();
    notifyListeners();
  }

  // entry

  /// A result can be entered only once the target has a direction (owner's decision, 15 Nov 2026);
  /// until then the result buttons are muted and a tap on one says so.
  bool get canEnterResult => round.directions[_session.index] != null;

  /// The amber tip beside the RESULT label when a result is tapped before the direction.
  static const directionFirst = 'Select the direction first.';

  int _directionHintTicket = 0;
  bool _showsDirectionHint = false;

  /// Counts taps on a muted result button; the screen shows the tip, plays a warning haptic and hides the tip
  /// after a moment each time it changes.
  int get directionHintTicket => _directionHintTicket;

  /// Whether the tip is up; the screen also hides it once the target has a direction.
  bool get showsDirectionHint => _showsDirectionHint;

  /// Takes the tip down.
  void hideDirectionHint() {
    if (!_showsDirectionHint) return;
    _showsDirectionHint = false;
    notifyListeners();
  }

  /// Enter a direction, a result, or both for the target on screen.
  Future<void> record({Direction? direction, TargetResult? result}) {
    if (result != null && direction == null && !canEnterResult) {
      _directionHintTicket += 1;
      _showsDirectionHint = true;
      notifyListeners();
      return Future.value();
    }
    if (direction != null) _showsDirectionHint = false;
    return _step(() {
      final completed = _session.record(direction: direction, result: result);
      _error = null;
      _message = completed ? 'Round complete: ${round.score} of 25.' : null;
      final save = persist();
      _command(_flow.changed(_session, running: timer.isRunning));
      return save;
    });
  }

  /// Goes to target [i].
  void select(int i) => unawaited(
    _step(() {
      _session.select(i);
      _error = null;
      _command(_flow.changed(_session, running: timer.isRunning));
      return null;
    }),
  );

  /// One target back.
  void previous() {
    _session.previous();
    _command(_flow.changed(_session, running: timer.isRunning));
    notifyListeners();
  }

  /// One target on.
  void next() {
    _session.next();
    _command(_flow.changed(_session, running: timer.isRunning));
    notifyListeners();
  }

  /// NO TARGET: the clay did not come or came out broken. `noTarget()` in the page.
  Future<void> noTarget() => _step(() {
    _session.noTarget();
    _readout = null;
    _error = null;
    final save = persist();
    _command(_flow.noTarget(_session, running: timer.isRunning, now: clock()));
    _message = _flow.status;
    return save;
  });

  /// Takes back the last step. `undo()` in the page.
  Future<void> undo() => _step(() {
    final stack = _session.undoStack;
    final index = stack.isEmpty ? null : stack.last.index;
    _message = _session.undo();
    _error = null;
    final save = persist();
    _command(_flow.undid(index: index ?? _session.index, session: _session, running: timer.isRunning));
    return save;
  });

  /// Skip: no time for the target on screen. `skip()` in the page.
  void skip() {
    final i = _flow.slot(_session);
    if (i == null) return;
    _session.skipTiming(i);
    _command(_flow.skipped(i));
    notifyListeners();
  }

  /// Re-time T#: clear the time of the target on screen and time it again. `here()` in the page.
  Future<void> retime() => _step(() {
    _session.retime(_session.index);
    _readout = null;
    final save = persist();
    _command(_flow.retime(_session, running: timer.isRunning, now: clock()));
    return save;
  });

  // timer

  /// Asks for the microphone and starts timing on [input].
  Future<void> startTimer({required AudioInput input}) async {
    _stoppedInBackground = false;
    _rejected.clear();
    _error = null;
    notifyListeners();
    final title = round.displayTitle;
    await timer.start(
      input: input,
      record: RoundAudio.isOffered && _settings.roundAudio,
      sessionName: title.isEmpty ? 'round' : title,
    );
    notifyListeners();
  }

  /// Stops the microphone.
  Future<void> stopTimer() async {
    _armWhenStarted = false;
    _flow.timerStopped();
    notifyListeners();
    await timer.stop();
    _flow.timerStopped();
    _scheduleListenWindow();
    notifyListeners();
    _timerChanges.fire();
  }

  /// Tap arming: the scorer taps "12 Seconds" when the athlete is ready; the timer listens for 12 s.
  ///
  /// With the timer off the tap starts it first (on the input chosen in Settings) and listens as soon as it runs
  /// (ADR-030).
  void armTapped() {
    _message = null;
    if (!timer.isRunning) {
      _armWhenStarted = true;
      unawaited(startTimerOnChosenInput());
      return;
    }
    _command(_flow.arm(_session, manual: true, running: true, now: clock()));
    notifyListeners();
  }

  // "12 Seconds" was tapped with the timer off: listen as soon as the timer has started.
  bool _armWhenStarted = false;

  // "12 Seconds": tap to call of the target being timed, kept from its 1st shot until its times are placed.
  double? _pendingReady;

  /// Starts the timer on the input chosen in Settings: "Check microphone" there, and "Start timer" on Record with
  /// automatic arming.
  Future<void> startTimerOnChosenInput() async {
    _message = null;
    if (timer.inputs.isEmpty) await timer.refreshInputs();
    await startTimer(input: _chosenInput ?? AudioInput.systemDefault);
  }

  // The input picked in Settings, when it is plugged in.
  AudioInput? get _chosenInput {
    final id = _settings.preferredInputID;
    return timer.inputs.where((i) => i.id == id).firstOrNull;
  }

  /// Colour of the microphone in the "12 Seconds" button: the running timer's input, or the one it would start on.
  bool get usesExternalMicrophone {
    if (timer.isRunning) return timer.route.isExternal;
    return _chosenInput?.isExternal ?? timer.inputs.any((i) => i.isExternal);
  }

  /// Record shows "Start timer": automatic arming has no tap per target, so the timer is started once there.
  bool get showsStartTimer =>
      _flow.phase == TimingPhase.off &&
      _settings.timing.arming == Arming.auto &&
      _session.hasStarted &&
      _flow.slot(_session) != null;

  /// Record shows "12 Seconds": the running timer waits for a tap, or (tap arming) the timer is off and the target
  /// on screen can take a time, so the tap starts it.
  bool get showsTwelveSeconds {
    if (_flow.phase == TimingPhase.idle) return true;
    return _flow.phase == TimingPhase.off &&
        _settings.timing.arming == Arming.tap &&
        _session.hasStarted &&
        _flow.slot(_session) != null;
  }

  /// The 12 s after the tap are over. The window timer calls it with its own deadline as [at], so a wall clock that
  /// was set back in between cannot keep the timer listening; tests call it after moving [clock].
  void listenWindowElapsed({DateTime? at}) {
    final c = _flow.windowClosed(_session, now: at ?? clock());
    if (c == TimerCommand.none) return;
    _message = 'No shot in 12 s. Tap 12 Seconds again.';
    _command(c);
    notifyListeners();
    _timerChanges.fire();
  }

  // Tap arming: ends the 12 s of listening after a tap (ADR-030). Not the measurement: times come from the detector.
  Timer? _windowTimer;
  DateTime? _windowDeadline;

  /// Keeps one timer in step with the flow's deadline.
  void _scheduleListenWindow() {
    final until = _flow.listenUntil;
    if (until == _windowDeadline) return;
    _windowTimer?.cancel();
    _windowTimer = null;
    _windowDeadline = until;
    if (until == null) return;
    final wait = until.difference(clock());
    _windowTimer = Timer(wait.isNegative ? Duration.zero : wait, () {
      if (_windowDeadline == until) listenWindowElapsed(at: until);
    });
  }

  /// Every event of the timer, in order.
  void handle(TimerEvent e) {
    _timerChanges.fire();
    switch (e) {
      case TimerStarted():
        final tapped = _armWhenStarted;
        _armWhenStarted = false;
        _command(_flow.arm(_session, manual: tapped, running: true, now: clock()));
      case TimerRestarted():
        // a rebuilt capture comes up disarmed (gate A4): arm again for the target on screen
        final c = _flow.restarted(_session);
        if (c == TimerCommand.none) return;
        _command(c);
      case TimerFirstShot(:final ms, :final shotDb):
        _dropTarget = false;
        if (ShotGate.rejects(shotDb, _shotGate)) {
          // The next shooter's gun. Its target is dropped, and arming again makes the detector forget it at once,
          // so the athlete's own call is not taken for that target's 2nd shot.
          _rejected[RejectReason.quietShot] = (_rejected[RejectReason.quietShot] ?? 0) + 1;
          _dropTarget = true;
          if (_flow.phase == TimingPhase.armed) {
            timer.arm(beep: false, once: _flow.preferences.arming == Arming.tap);
          }
          break;
        }
        _pendingShotDb = shotDb;
        // "12 Seconds" (ADR-031): the tap was 12 s before the deadline; the call was `ms` before this shot.
        _pendingReady = null;
        final until = _flow.listenUntil;
        if (until != null) {
          final tap = until.subtract(TimingPreferences.listenWindow);
          _pendingReady = TwelveSeconds.readyTime(
            tapToShot: clock().difference(tap).inMicroseconds / 1e6,
            callToShot: ms / 1000,
          );
        }
        _flow.firstShot(ms: ms, session: _session, now: clock());
        _scheduleListenWindow();
        final first = shownTime(ms / 1000);
        _readout = first == null ? null : (first: first, second: null);
      case TimerTargetTimed(:final target):
        if (_dropTarget) {
          _dropTarget = false; // the target of a shot the shot gate rejected
          break;
        }
        final shotDb = _pendingShotDb;
        _pendingShotDb = null;
        final (placement, command) = _flow.target(
          firstMs: target.firstMs,
          secondMs: target.secondMs,
          callDb: target.callDb,
          session: _session,
          now: clock(),
        );
        _command(command);
        final ready = _pendingReady;
        _pendingReady = null;
        if (placement != null) {
          _session.recordTiming(
            placement.index,
            firstShot: placement.firstShot,
            secondShot: placement.secondShot,
            callLevel: placement.callLevel,
            readyTime: ready,
            mic: timer.route.displayName,
          );
          final first = shownTime(placement.firstShot);
          _readout = first == null ? null : (first: first, second: shownTime(placement.secondShot));
          if (shotDb != null && shotDb.isFinite) _shotLevels.add(shotDb);
          _remember();
          unawaited(persist());
          _command(_flow.afterTiming(placed: placement.index, session: _session));
        }
      case TimerRejected(:final reason):
        _rejected[reason] = (_rejected[reason] ?? 0) + 1;
      case TimerError(:final message):
        _armWhenStarted = false;
        _flow.timerStopped();
        _error = DisplayError(message);
      case TimerNote() || TimerInputs() || TimerRouteChanged() || TimerRecordingSaved():
        break; // read from the timer by the Timer screen
      case TimerLevel() || TimerDiagnostics():
        return; // the meter and the audio check line follow `timerChanges`; nothing of the model changed
    }
    notifyListeners();
  }

  /// Every change on the Record screen ends here, so the gate is brought up to date before the detector is armed.
  void _command(TimerCommand c) {
    _syncGate();
    if (c == TimerCommand.disarm) {
      timer.disarm();
    } else if (c.isArm) {
      timer.arm(beep: c.beep, once: c.once);
    }
    _scheduleListenWindow();
  }

  // lifecycle

  /// Background: stop timing, keep the round (ADR-010).
  Future<void> enteredBackground() async {
    final save = persist();
    if (timer.isRunning) {
      _stoppedInBackground = true;
      await stopTimer();
    }
    await save;
  }

  /// The shooter read the line.
  void acknowledgeBackgroundStop() {
    _stoppedInBackground = false;
    notifyListeners();
  }

  // saving

  /// Autosave after every entry. Saves a sanitised copy; the screen keeps what the shooter typed.
  Future<void> persist() {
    final Round copy;
    try {
      copy = Validation.sanitized(_session.round);
    } on Object catch (e) {
      _show(e);
      return _saving;
    }
    return _saving = _saving.then((_) async {
      try {
        // `data.save` (docs/performance.md, < 10 ms): the save as the model waits for it, from the UI isolate
        await TrapLog.measureAsync('data.save', () => repository.save(copy));
        await _defaults.set(AppState.currentRoundKey, copy.id);
      } on Object catch (e) {
        _show(e);
        notifyListeners();
      }
    });
  }

  /// Runs one step: an illegal move becomes the error line and changes nothing else.
  Future<void> _step(Future<void>? Function() body) async {
    Future<void>? save;
    try {
      save = body();
    } on Object catch (e) {
      _show(e);
    }
    notifyListeners();
    if (save != null) await save;
  }

  void _show(Object e) => _error = DisplayError.any(e);

  @override
  void dispose() {
    if (timer.onEvent == handle) timer.onEvent = null;
    _windowTimer?.cancel();
    _timerChanges.dispose();
    super.dispose();
  }
}

class _TimerChanges extends ChangeNotifier {
  void fire() => notifyListeners();
}
