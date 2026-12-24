// The app on its real store: the database file and the settings file in a folder, as `openApp` builds it on the
// phone (the folder is a temporary one here). Gate A5 row 6 on this PC: kill at target 13, reopen, resume.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/app_model.dart';
import 'package:ligowsky/app_settings.dart';
import 'package:ligowsky/bootstrap.dart';
import 'package:ligowsky/timing_flow.dart';
import 'package:trap_audio/trap_audio.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_data/trap_data.dart';
import 'package:trap_platform/trap_platform.dart';

import 'support/reports.dart';
import 'support/scripted_timer.dart';
import 'timing_flow_test.dart' show openDirection;

final class _Folder implements AppFolders {
  _Folder(this.folder);
  final Directory folder;

  @override
  Future<Directory> data() async => folder;
}

final class _NoFolder implements AppFolders {
  @override
  Future<Directory> data() async => throw const FileSystemException('no folder');
}

void main() {
  // since phase A7 `openApp` also starts the network and power monitors, which talk to the phone through channels;
  // with the test binding a channel without a phone answers "no plugin" and the monitors stay at their defaults
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory folder;
  final opened = <AppModel>[];

  Future<(AppModel, ScriptedTimer)> launch() async {
    final timer = ScriptedTimer();
    final app = await openApp(
      folders: _Folder(folder),
      timer: timer,
      screen: NoScreenAwake(),
      haptics: NoHaptics(),
      reports: testReports(),
    );
    opened.add(app);
    return (app, timer);
  }

  setUp(() async => folder = await Directory.systemTemp.createTemp('a5-store-'));

  tearDown(() async {
    for (final app in opened) {
      await app.record.saved;
      final repository = app.repository;
      if (repository is DriftRoundRepository) await repository.close();
    }
    opened.clear();
    await folder.delete(recursive: true);
  });

  group('gate A5 row 6 on this PC: the round is on disk after every entry', () {
    test('kill the app at target 13, open it again: the round resumes at target 13 with all entries', () async {
      final (app, timer) = await launch();
      expect(app.storeProblem, isNull);
      expect(app.repository, isA<DriftRoundRepository>());
      final m = app.record;
      // automatic arming, the 7.0.7 flow this row follows; it is saved, so the second launch has it too
      app.update(
        (s) => s
          ..profile.name = 'Mohammad Tajudeen'
          ..timing.arming = Arming.auto,
      );
      await m.newRound(); // a round with the name just entered
      await fillSetup(m, startStation: 3);
      await m.start();
      await m.startTimer(input: AudioInput.systemDefault);
      for (var i = 0; i < 12; i++) {
        timer.target(600.0 + i, secondMs: i.isOdd ? 1000.0 + i : null, callDb: 95.0 + i);
        await m.record(direction: openDirection(m.round, i));
        await m.record(result: TargetResult.values[i % 3]);
      }
      // target 13: its time and its direction are in, the result is not; and one NO TARGET before that
      timer.target(613, callDb: 99);
      await m.record(direction: openDirection(m.round, 12));
      await m.saved;
      expect(m.session.index, 12);
      final before = m.round.copy();

      // the kill: nothing is closed, stopped or flushed; a second launch opens the same files
      final (again, againTimer) = await launch();
      final r = again.record;
      expect(r.round.id, before.id);
      expect(Validation.sanitized(r.round), Validation.sanitized(before), reason: 'every field of the round');
      expect(r.round.recorded, 12);
      expect(r.session.index, 12, reason: 'target 13');
      expect(r.session.phase, RoundPhase.recording);
      expect(r.round.firstShot[12], 0.613);
      expect(r.round.directions[12], before.directions[12]);
      expect(r.round.results[12], isNull);
      expect(r.round.station(12), 5);
      expect(again.settings.profile.name, 'Mohammad Tajudeen', reason: 'the settings file');
      expect(again.repository, isNot(same(app.repository)));

      // and it goes on: the timer, started again, waits for the result of target 13, then arms 14
      await r.startTimer(input: AudioInput.systemDefault);
      expect(r.flow.phase, TimingPhase.entry);
      await r.record(result: TargetResult.hitFirst);
      expect(r.session.index, 13);
      expect(r.flow.phase, TimingPhase.armed);
      expect(againTimer.commands.last, 'arm');
      await r.saved;
      expect(await again.repository.count(), 1, reason: 'the same round, not a second one');
    });

    test('the files are where phase A5 puts them, and a save is one row in the database', () async {
      final (app, _) = await launch();
      await fillSetup(app.record);
      await app.record.saved;
      final names = [
        for (final f in folder.listSync(recursive: true).whereType<File>())
          f.path.substring(folder.path.length + 1).replaceAll(r'\', '/'),
      ]..sort();
      expect(names, containsAll(['state.json', 'store/LIGOWSKY.sqlite']));
      expect(names.where((n) => !n.startsWith('store/LIGOWSKY.sqlite') && n != 'state.json'), isEmpty);
      final state = jsonDecode(await AppFiles.state(folder).readAsString()) as Map;
      expect(state[AppState.currentRoundKey], app.record.round.id);
      expect(await app.repository.count(), 1);
    });

    test('a round that was deleted meanwhile, or a damaged settings file: a fresh round, no crash', () async {
      final (app, _) = await launch();
      await fillSetup(app.record);
      await app.record.saved;
      await app.repository.delete(app.record.round.id);
      final (second, _) = await launch();
      expect(second.record.round.id, isNot(app.record.round.id));
      expect(second.record.session.phase, RoundPhase.setup);

      await AppFiles.state(folder).writeAsString('{"settings.v1": 12, broken');
      final (third, _) = await launch();
      expect(third.settings, AppSettings());
      expect(third.storeProblem, isNull);
      expect(third.record.session.phase, RoundPhase.setup);
    });

    test('when the store cannot open the app says so and records in memory', () async {
      final app = await openApp(
        folders: _NoFolder(),
        timer: ScriptedTimer(),
        screen: NoScreenAwake(),
        haptics: NoHaptics(),
        reports: testReports(),
      );
      expect(app.storeProblem, AppModel.storeProblemText);
      expect(app.repository, isA<InMemoryRoundRepository>());
      await fillSetup(app.record);
      await app.record.start();
      expect(app.record.error, isNull);
      expect(app.record.session.phase, RoundPhase.recording);
    });
  });

  group('settings and small values', () {
    test('the settings are written with the keys the Swift app writes, and old values still load', () {
      final s = AppSettings()
        ..profile.name = 'Yugan'
        ..timing.arming = Arming.tap
        ..timing.startSignal = StartSignal.beep
        ..timer.gateMode = CallGateMode.fixed
        ..timer.gateDb = 92
        ..roundAudio = true
        ..preferredInputID = '9'
        ..defaultScheme = 7;
      final j = jsonDecode(jsonEncode(s.toJson())) as Map<String, Object?>;
      expect(j.keys.toList()..sort(), [
        'breakDistance',
        'darkTheme',
        'defaultScheme',
        'defaultType',
        'preferredInputID',
        'profile',
        'roundAudio',
        'timer',
        'timing',
        'unfinishedReminder',
        'weatherAutoFill',
      ]);
      expect(j['timing'], {'startSignal': 'beep', 'arming': 'tap'});
      expect((j['profile']! as Map).keys.toList(), ['name', 'dateOfBirth', 'weapon', 'ammo']);
      expect(AppSettings.fromJson(j), s);
      expect(s.copy(), s);
      expect(s.copy()..roundAudio = false, isNot(s));
      // a value saved by an older build: missing fields get their defaults, wrong types are ignored
      final old = AppSettings.fromJson({
        'profile': {'name': 'A'},
        'defaultScheme': 99,
        'roundAudio': 'yes',
        'timing': {'arming': 'sometimes'},
      });
      expect(old.profile.name, 'A');
      expect(old.defaultScheme, Schemes.defaultScheme);
      expect(old.roundAudio, isFalse);
      expect(old.timing, TimingPreferences());
      expect(old.timer, TimerSettings());
    });

    test('the file store keeps its values across launches and survives a file that is not JSON', () async {
      final file = File('${folder.path}/sub/state.json');
      final store = await FileKeyValueStore.open(file);
      expect(store.string('a'), isNull);
      await store.set('a', '1');
      final last = store.set('b', 'two');
      expect(store.string('b'), 'two', reason: 'a read sees the write at once');
      await last;
      expect(jsonDecode(await file.readAsString()), {'a': '1', 'b': 'two'});
      await store.set('a', null);
      final again = await FileKeyValueStore.open(file);
      expect(again.string('a'), isNull);
      expect(again.string('b'), 'two');
      expect(File('${file.path}.new').existsSync(), isFalse, reason: 'the swap file was renamed');

      await file.writeAsString('not json');
      final broken = await FileKeyValueStore.open(file);
      expect(broken.string('b'), isNull);
      await broken.set('c', '3');
      expect(jsonDecode(await file.readAsString()), {'c': '3'});
    });

    test('changing a setting saves it and reaches the timer; an unchanged setting writes nothing', () async {
      final (app, timer) = await launch();
      var notified = 0;
      app.addListener(() => notified += 1);
      app.update((s) => s.timer.callDb = 90);
      expect(notified, 1);
      expect(timer.settings.callDb, 90);
      app.update((s) => s.timer.callDb = 90);
      expect(notified, 1);
      // writes run one after the other, so once this one is done the setting is on disk too
      await app.defaults.set('test.lastWrite', '1');
      final (again, _) = await launch();
      expect(again.settings.timer.callDb, 90);
    });
  });
}
