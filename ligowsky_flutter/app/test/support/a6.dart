// Shared by the phase A6 tests: an app on in-memory stores with what the test wants to look at afterwards, a
// repository that counts what is asked of it, and the fixture rounds.

import 'dart:convert';
import 'dart:typed_data';

import 'package:ligowsky/app_model.dart';
import 'package:ligowsky/app_settings.dart';
import 'package:ligowsky/auth.dart';
import 'package:ligowsky/demo_mode.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_data/trap_data.dart';
import 'package:trap_platform/trap_platform.dart';

import 'reports.dart';

/// Counts every call, so a test can say "the list never loaded a full round".
final class CountingRepository implements RoundRepository {
  /// Wraps [inner].
  CountingRepository(this.inner);

  /// The store behind.
  final RoundRepository inner;

  /// Calls by method name.
  final Map<String, int> calls = {};

  /// Every `fetchSummaries` call as (limit, offset).
  final List<(int?, int)> pages = [];

  void _count(String name) => calls[name] = (calls[name] ?? 0) + 1;

  /// How often the method [name] was called.
  int called(String name) => calls[name] ?? 0;

  @override
  Future<List<Round>> fetchAll() {
    _count('fetchAll');
    return inner.fetchAll();
  }

  @override
  Future<Round?> fetch(String id) {
    _count('fetch');
    return inner.fetch(id);
  }

  @override
  Future<void> save(Round round) {
    _count('save');
    return inner.save(round);
  }

  @override
  Future<void> delete(String id) {
    _count('delete');
    return inner.delete(id);
  }

  @override
  Future<void> deleteAll() {
    _count('deleteAll');
    return inner.deleteAll();
  }

  @override
  Future<List<({String id, String sessionId})>> sessionIdentifiers() {
    _count('sessionIdentifiers');
    return inner.sessionIdentifiers();
  }

  @override
  Future<List<RoundSummary>> fetchSummaries({RoundFilter? filter, int? limit, int offset = 0}) {
    _count('fetchSummaries');
    pages.add((limit, offset));
    return inner.fetchSummaries(filter: filter, limit: limit, offset: offset);
  }

  @override
  Future<int> count({RoundFilter? filter}) {
    _count('count');
    return inner.count(filter: filter);
  }

  @override
  Future<void> saveMany(List<Round> rounds) {
    _count('saveMany');
    return inner.saveMany(rounds);
  }
}

/// An app with its test doubles.
typedef TestApp = ({
  AppModel app,
  CountingRepository repository,
  InMemoryFinalsStore finals,
  RecordingFileSharing sharing,
  ScriptedFilePicking picker,
  MemoryKeyValueStore defaults,
});

/// An app on in-memory stores holding [rounds] and [finals]. The round on the Record screen is a fresh one unless
/// [currentRound] names a saved round.
Future<TestApp> testApp({
  List<Round> rounds = const [],
  List<FinalsRound> finals = const [],
  String? currentRound,
  String shooter = 'Mohammad Tajudeen',
  BreakSettings? breakDistance,
}) async {
  final repository = CountingRepository(InMemoryRoundRepository(rounds));
  final finalsStore = InMemoryFinalsStore(finals);
  final sharing = RecordingFileSharing();
  final picker = ScriptedFilePicking();
  final defaults = MemoryKeyValueStore({AppState.currentRoundKey: ?currentRound});
  final settings = AppSettings()..profile.name = shooter;
  if (breakDistance != null) settings.breakDistance = breakDistance;
  final app = await AppModel.open(
    repository: repository,
    finalsStore: finalsStore,
    timer: DemoTimer(),
    defaults: defaults,
    screen: NoScreenAwake(),
    haptics: NoHaptics(),
    sharing: sharing,
    picker: picker,
    reports: testReports(),
    settings: settings,
    // signed in, so the shell opens (phase A7); the account's name is the shooter's
    authService: await DemoMode.inMemoryAuth(),
    account: Account(id: 'test', fullName: shooter, email: 'test@example.com'),
  );
  repository.calls.clear();
  repository.pages.clear();
  return (app: app, repository: repository, finals: finalsStore, sharing: sharing, picker: picker, defaults: defaults);
}

/// A round of the golden fixtures from its page-shaped map (the way trap_core's own tests read it).
Round fixtureRound(Map<String, Object?> r) => RoundDocument.round(r['id'] as String? ?? '', r);

/// The page's CSV without its `choke_1st` and `choke_2nd` columns, which the app no longer writes (ADR-035). Every
/// other cell keeps its text, so the comparison with our export stays byte for byte.
String withoutChokeColumns(String csv) {
  final rows = [
    [StringBuffer()],
  ];
  var quoted = false;
  for (final c in csv.split('')) {
    if (c == '"') quoted = !quoted;
    if (c == ',' && !quoted) {
      rows.last.add(StringBuffer());
    } else if (c == '\n' && !quoted) {
      rows.add([StringBuffer()]);
    } else {
      rows.last.last.write(c);
    }
  }
  // the page's `release_delay_ms` is the app's `timing_offset_ms` (ADR-038)
  final renamed = rows.first.indexWhere((name) => '$name' == 'release_delay_ms');
  if (renamed >= 0) rows.first[renamed] = StringBuffer('timing_offset_ms');
  final keep = [
    for (final (n, name) in rows.first.indexed)
      if (!'$name'.startsWith('choke_')) n,
  ];
  return [
    for (final row in rows)
      [
        for (final n in keep)
          if (n < row.length) row[n],
      ].join(','),
  ].join('\n');
}

/// The seven rounds of `rounds.json` with the CSV the 7.0.7 page made of each, less its choke columns
/// (ADR-035). Their ids are made distinct (the fixture rounds have none), which the CSV shows in its first column only.
List<({Round round, String csv, Map<String, Object?> fixture})> fixtureRounds() => [
  for (final fx in (fixtureJson('rounds.json')! as List<Object?>).cast<Map<String, Object?>>())
    (
      round: fixtureRound(fx['round']! as Map<String, Object?>),
      csv: withoutChokeColumns(fx['csv']! as String),
      fixture: fx,
    ),
];

/// The sets of `analysis.json`: name, rounds, and the page's numbers.
List<({String name, List<Round> rounds, Map<String, Object?> fixture})> analysisSets() => [
  for (final set in (fixtureJson('analysis.json')! as List<Object?>).cast<Map<String, Object?>>())
    (
      name: set['name']! as String,
      rounds: [for (final r in (set['rounds']! as List<Object?>).cast<Map<String, Object?>>()) fixtureRound(r)],
      fixture: set,
    ),
];

/// A file as the picker hands it over.
PickedFile picked(String text, {String name = 'backup.json'}) =>
    PickedFile(name: name, bytes: Uint8List.fromList(utf8.encode(text)));
