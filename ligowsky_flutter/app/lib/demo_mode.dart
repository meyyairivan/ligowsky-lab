// Port of Packages/TrapApp/Sources/TrapApp/DemoMode.swift: the sample rounds, the sample finals (phase A6), the
// timer that never touches the microphone, the profile name, and for the kept sign-in screens the demo account and
// the coach request (ADR-021: the shell opens without them).

import 'dart:async';

import 'package:trap_audio/trap_audio.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_data/trap_data.dart' show InMemoryFinalsStore, InMemoryRoundRepository;
import 'package:trap_platform/trap_platform.dart';
import 'package:trap_reports/trap_reports.dart' show ReportAssets;

import 'app_model.dart';
import 'app_settings.dart';
import 'auth.dart';
import 'coach_links.dart';

/// Demo mode: sample rounds in memory and a timer that never touches the microphone. For screenshots, the
/// integration test and review; nothing is written to the real store.
///
/// iOS turns it on with the launch argument `-demo`. An Android app has no launch arguments, so here it is its own
/// entry point, `lib/demo_main.dart`, and the shipped entry point does not contain it.
abstract final class DemoMode {
  /// Sample names. The store pictures show no real person or maker (owner, 14 Dec 2026).
  static String _shooterName(bool store) => store ? 'Shooter' : 'Yugan';
  static String _gunName(bool store) => store ? 'Trap Gun' : 'Perazzi MX8';
  static String _ammoName(bool store) => store ? '24 g 7.5' : 'RC4 Champion 24 g 7.5';

  /// The demo app: 14 full rounds, one in progress on the Record screen, and six finals, with the profile name
  /// "Yugan". The kept sign-in model is signed in as [account], for the Profile page and the coach request.
  /// With [scripted] the timer answers every arm with a target (the `-uitest` argument on iOS). Shared files are kept
  /// by [sharing] and no sheet opens; a pick of [picker] returns nothing unless a test scripts it. No network, no
  /// location, no notifications. With [store] (and [scripted]) it is the run of the Google Play screenshots
  /// (`tool/store_screenshots.sh`; iOS: `-store`): the timer shows no demo note and reads a voice and a peak level,
  /// and the sample names are neutral.
  static Future<AppModel> makeApp({
    bool scripted = false,
    bool store = false,
    DateTime? now,
    Haptics? haptics,
    FileSharing? sharing,
    FilePicking? picker,
    ReportAssets? reports,
    bool profileFirst = false,
    bool coachRequest = false,
  }) async {
    final settings = AppSettings()
      ..profile.name = _shooterName(store)
      ..profile.weapon = _gunName(store)
      ..profile.ammo = _ammoName(store);
    final rounds = sampleRounds(now: now, store: store);
    return AppModel.open(
      repository: InMemoryRoundRepository(rounds),
      finalsStore: InMemoryFinalsStore(sampleFinals(now: now, store: store)),
      timer: DemoTimer(scripted: scripted, store: store),
      defaults: MemoryKeyValueStore({AppState.currentRoundKey: rounds.last.id}),
      screen: NoScreenAwake(),
      haptics: haptics ?? NoHaptics(),
      sharing: sharing ?? RecordingFileSharing(),
      picker: picker ?? ScriptedFilePicking(),
      reports: reports,
      settings: settings,
      // the kept sign-in model starts signed in: behind a gate the Profile page and the coach request find the account
      authService: await inMemoryAuth(account),
      account: account.copy(),
      profileFirst: profileFirst,
      coaching: CoachingModel(received: coachRequest ? [CoachingModel.demoRequest(account)] : const []),
    );
  }

  /// Accounts in memory, 1,000 rounds hashed in place, holding [account] (no password) when given, so Profile saves
  /// find it (Swift: `DeviceAuthService.seededStore`). Also what the tests sign in with.
  static Future<AuthService> inMemoryAuth([Account? account]) async {
    final store = MemorySecretStore();
    if (account != null) await DeviceAuthService.seed(store, account);
    return DeviceAuthService(store: store, iterations: 1000, hash: PasswordHasher.direct);
  }

  /// The demo account (Swift: `DemoMode.account`). With `DEMO_PROFILE` the Profile page opens first, as right after
  /// signing in; with `DEMO_COACH_REQUEST` a coach's request waits (Swift: `-profile`, `-coachRequest`).
  static final account = Account(
    id: 'demo',
    fullName: 'Yugan',
    email: 'demo@trapshoot.app',
    country: 'AE',
    dateOfBirth: '1990-01-01',
    createdAt: '2026-10-01T08:00:00.000Z',
  );

  /// Three ranges, so Analysis can be filtered by range.
  static const ranges = ['Kongunadu (KRC)', 'Dr. Karni Singh (DKSR)', 'Moti Bagh (MBGC)'];

  /// One final for each way a final ends: 7th–8th, 5th–6th, 4th, Bronze, Silver, Gold (one a day, newest Gold).
  static List<FinalsRound> sampleFinals({DateTime? now, bool store = false}) {
    final t = now ?? DateTime.now();
    const plans = <({int through, Set<int> lost, bool? gold, int start})>[
      (through: 10, lost: {1, 6, 8}, gold: null, start: 8),
      (through: 15, lost: {3, 11}, gold: null, start: 6),
      (through: 20, lost: {2, 13, 17}, gold: null, start: 7),
      (through: 25, lost: {4, 19}, gold: null, start: 2),
      (through: 30, lost: {7, 22}, gold: false, start: 5),
      (through: 30, lost: {12}, gold: true, start: 3),
    ];
    return [
      for (final (k, p) in plans.indexed)
        () {
          final f = FinalsRound.create(now: t.add(Duration(days: k - plans.length)))
            ..id = 'demo-final-$k'
            ..place = ranges[k % 3]
            ..field = 1
            ..scheme = k.isEven ? 2 : 7
            ..startPosition = p.start
            ..shooter = _shooterName(store);
          f
            ..sessionId = SessionID.base(date: f.date, startTime: f.startTime, shooter: f.shooter)
            ..started = true;
          while (f.shot < p.through) {
            f.record(hit: !p.lost.contains(f.shot));
            if (f.pendingStage != null && f.shot < p.through) f.continueFinal();
          }
          final gold = p.gold;
          if (gold != null) {
            f.finishFinal(gold: gold);
          } else {
            f.eliminate();
          }
          return f;
        }(),
    ];
  }

  /// One final from position 7: through to target 20, out in 4th place.
  static FinalsRound sampleFinal({DateTime? now}) {
    final f = FinalsRound.create(now: (now ?? DateTime.now()).subtract(const Duration(days: 1)))
      ..id = 'demo-final'
      ..place = 'Kongunadu (KRC)'
      ..field = 1
      ..scheme = 2
      ..startPosition = 7
      ..shooter = 'Yugan';
    f
      ..sessionId = SessionID.base(date: f.date, startTime: f.startTime, shooter: f.shooter)
      ..started = true;
    for (var k = 0; k < 20; k++) {
      f.record(hit: !const [3, 12, 17].contains(k));
      if (const [10, 15].contains(f.shot)) f.continueFinal();
    }
    return f..eliminate();
  }

  /// 14 full rounds over the last weeks and one round in progress (12 of 25 targets), all obeying the station rule.
  static List<Round> sampleRounds({DateTime? now, bool store = false}) {
    final t = now ?? DateTime.now();
    final rng = SeededRandom(20261022);
    // "12 Seconds" times (ADR-031) from a generator of their own, so every other number of the demo rounds is
    // what it was: calls 2.6 to 8 s after the tap, and up to 2 s later for the lost targets.
    final readyRng = SeededRandom(20261209);
    final list = <Round>[];
    for (var k = 0; k < 15; k++) {
      final day = t.add(Duration(days: (k - 15) * 2)); // every other day, the last one today
      final r = Round.create(now: k == 14 ? t : day)
        ..id = 'demo$k'
        ..startTime = k == 14 ? '09:30' : const ['08:30', '09:00', '10:15', '16:40'][k % 4]
        ..shooter = _shooterName(store);
      r
        ..sessionId = SessionID.base(date: r.date, startTime: r.startTime, shooter: r.shooter)
        ..place = ranges[k % 3]
        ..field = 1 + k % 4
        ..scheme = k % 5 == 4 ? 7 : 2
        // 5 competition at every range, 10 training
        ..type = const [1, 3, 6, 8, 11].contains(k) ? 'Competition' : 'Training'
        ..startStation = 1 + k % 5
        ..sky = Sky.values[k % 4].rawValue
        ..wind = Wind.values[k % 3].rawValue
        ..temperature = (24 + k % 9).toDouble()
        ..humidity = (35 + (k * 7) % 30).toDouble()
        ..weapon = _gunName(store)
        ..ammo = _ammoName(store);
      // each station gets R, R, S, L, L in a shuffled order
      for (var s = 0; s < Round.stationCount; s++) {
        final slots = [
          for (var i = 0; i < Round.targetCount; i++)
            if (r.stationIndex(i) == s) i,
        ];
        final dirs = [Direction.right, Direction.right, Direction.straight, Direction.left, Direction.left];
        for (var i = dirs.length - 1; i > 0; i--) {
          final j = rng.next(i + 1);
          final swap = dirs[i];
          dirs[i] = dirs[j];
          dirs[j] = swap;
        }
        for (final (n, i) in slots.indexed) {
          r.directions[i] = dirs[n];
        }
      }
      final filled = k == 14 ? 12 : Round.targetCount;
      final skill = 0.78 + k * 0.008;
      for (var i = 0; i < Round.targetCount; i++) {
        if (i >= filled) {
          r.directions[i] = null;
          continue;
        }
        final hit = rng.unit() < skill, first = rng.unit() < 0.82;
        r.results[i] = hit ? (first ? TargetResult.hitFirst : TargetResult.hitSecond) : TargetResult.lost;
        final t1 = 0.48 + rng.unit() * 0.24;
        r.firstShot[i] = (t1 * 1000).roundToDouble() / 1000;
        if (!(hit && first)) r.secondShot[i] = ((t1 + 0.28 + rng.unit() * 0.12) * 1000).roundToDouble() / 1000;
        r.callLevel[i] = (850 + rng.unit() * 100).roundToDouble() / 10;
        final u = readyRng.unit(), v = readyRng.unit();
        r.readyTime[i] = ((2.6 + u * 4.2 + (hit ? v * 1.2 : 0.8 + v * 2.4)) * 100).roundToDouble() / 100;
        r.timerMic[i] = ReferenceReceiver.shownName;
      }
      list.add(r);
    }
    return list;
  }
}

/// Deterministic numbers so every screenshot run shows the same rounds. The same generator as Swift's: a 64-bit
/// linear congruential step that wraps. It is kept in [BigInt] so the web (where ints are doubles) gets the same
/// numbers as the VM and Android; `test/seeded_random_test.dart` checks it against the wrapping int form.
final class SeededRandom {
  /// Starts at [seed].
  SeededRandom(int seed) : _state = BigInt.from(seed).toUnsigned(64);

  BigInt _state;

  static final BigInt _mask = (BigInt.one << 64) - BigInt.one;
  static final BigInt _multiplier = BigInt.parse('6364136223846793005');
  static final BigInt _increment = BigInt.parse('1442695040888963407');

  /// The next number in 0 ..< 1.
  double unit() {
    _state = (_state * _multiplier + _increment) & _mask;
    return (_state >> 11).toDouble() / 9007199254740992; // 1 << 53
  }

  /// The next whole number in 0 ..< [upper].
  int next(int upper) {
    final v = (unit() * upper).toInt();
    return v < upper - 1 ? v : upper - 1;
  }
}

/// A timer for demo mode: lists an External microphone and the phone mic, never starts the microphone.
/// When [scripted] it is the timer of the integration test: Start reports a started route, and every arm is
/// answered 0.4 s later with a first shot at 612 ms and a target at 612 / 1034 ms, so the Record flow can be driven
/// end to end without audio.
final class DemoTimer implements ShotTimerControlling {
  /// Creates the timer.
  DemoTimer({this.scripted = false, this.store = false});

  /// Answers every arm with a target.
  final bool scripted;

  /// The store screenshot run: no demo note, and a voice and a peak level on the Timer screen.
  final bool store;

  /// How long after an arm the scripted target arrives.
  static const answerAfter = Duration(milliseconds: 400);

  @override
  bool isRunning = false;

  @override
  bool isRecording = false;

  @override
  List<AudioInput> inputs = const [
    AudioInput(id: 'built-in', label: 'Phone microphone', isExternal: false),
    AudioInput(id: 'usb-mic', label: 'USB microphone', isExternal: true),
  ];

  @override
  AudioRoute route = AudioRoute.noInput;

  @override
  double sampleRate = 48000;

  @override
  AudioDiagnostics diagnostics = AudioDiagnostics();

  @override
  double? voiceDb;

  @override
  double? peakDb;

  @override
  String? lastError;

  @override
  String? lastNote;

  @override
  String? lastRecordingPath;

  @override
  TimerSettings settings = TimerSettings();

  @override
  void Function(TimerEvent event)? onEvent;

  int _armToken = 0;

  @override
  Future<void> start({
    AudioInput input = AudioInput.systemDefault,
    bool record = false,
    String sessionName = '',
  }) async {
    if (!store) {
      lastNote = 'Demo mode: the microphone stays off.';
      onEvent?.call(TimerNote(lastNote!));
    }
    if (!scripted) return;
    isRunning = true;
    route = const AudioRoute(id: 'usb-mic', label: 'USB microphone', isExternal: true);
    diagnostics = AudioDiagnostics()
      ..label = route.label
      ..portType = 'USB device'
      ..rate = sampleRate
      ..hardwareRate = sampleRate
      ..channels = 2
      ..flowing = true
      ..isExternal = true;
    if (store) {
      voiceDb = 62;
      peakDb = 71;
    }
    onEvent?.call(TimerStarted(route: route, sampleRate: sampleRate));
  }

  @override
  Future<void> stop() async {
    isRunning = false;
    _armToken += 1;
  }

  @override
  void apply(TimerSettings settings) => this.settings = settings;

  @override
  void arm({required bool beep, required bool once}) {
    if (!scripted || !isRunning) return;
    _armToken += 1;
    final token = _armToken;
    unawaited(
      Future<void>.delayed(answerAfter, () {
        if (!isRunning || token != _armToken) return;
        onEvent?.call(const TimerFirstShot(612));
        onEvent?.call(const TimerTargetTimed(TimedTarget(firstMs: 612, secondMs: 1034, callDb: 91)));
      }),
    );
  }

  @override
  void disarm() => _armToken += 1;

  @override
  Future<void> refreshInputs() async {}

  @override
  String? recordingToShare() => null;
}
