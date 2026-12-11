// Fails when a screen or model of the app names a concrete store or timer class instead of its interface
// (gate A3 left this open: "only through the interfaces is a rule, not a wall"; phase A5 adds the wall).
//
//   dart run tool/check_interfaces.dart            checks app/lib
//   dart run tool/check_interfaces.dart <folder>…  checks the given folders
//
// Exit code 0 when clean, 1 with one line per finding (`file:line: class: code`).
//
// The app reaches storage through `RoundRepository` and `FinalsStore` (trap_data) and the timer through
// `ShotTimerControlling` (trap_audio); since phase A7 sign-in through `AuthService` and `SecretStore`, the weather
// through `WeatherService`, `TrapHttpClient` and `LocationOnce`, and the phone through trap_platform's interfaces
// (`NetworkMonitor`, `PowerMonitor`, `LocalNotifying`, `PhotoPicking`, `ScreenAwake`,
// `AppFolders`, `FileSharing`, `FilePicking`). (Phase P3's store, `PurchaseService`, left with ADR-024.)
// The classes behind them may be named in the places that put the app
// together, and nowhere else:
//   bootstrap.dart   the shipped app: the database, the real timer, the keystore, the network, the location
//   demo_mode.dart   demo mode: the in-memory stores and the in-memory sign-in only
//   *_main.dart      the second entry points (timer check, storage timing, demo, gallery), except main.dart itself

import 'dart:io';

/// The classes behind the interfaces.
const concrete = [
  // trap_data
  'DriftRoundRepository',
  'TrapDatabase',
  'FileFinalsStore',
  'InMemoryRoundRepository',
  'InMemoryFinalsStore',
  // trap_audio
  'TimerSession',
  'LiveTimer',
  'LiveDetector',
  'AudioChannel',
  'RoundRecorder',
  // phase A7: sign-in and its key store
  'DeviceAuthService',
  'KeystoreSecretStore',
  'MemorySecretStore',
  // phase A7: the weather (the HTTP client, the service, the location)
  'IoHttpClient',
  'OpenMeteoClient',
  'ChannelLocation',
  // phase A7: the phone (trap_platform's channel classes)
  'ChannelNetworkMonitor',
  'ChannelPowerMonitor',
  'LocalNotifier',
  'ChannelPhotoPicking',
  'ChannelScreenAwake',
  'ChannelAppFolders',
  'ChannelFileSharing',
  'ChannelFilePicking',
];

/// The in-memory stores and sign-in, which demo mode may name.
const inMemory = ['InMemoryRoundRepository', 'InMemoryFinalsStore', 'DeviceAuthService', 'MemorySecretStore'];

/// The classes the file called [name] may name.
List<String> allowedIn(String name) {
  if (name == 'bootstrap.dart') return concrete;
  if (name == 'demo_mode.dart') return inMemory;
  // the file that defines the device sign-in names it
  if (name == 'auth.dart') return const ['DeviceAuthService'];
  if (name.endsWith('_main.dart')) return concrete;
  return const [];
}

/// Blanks out comments and string literals, keeping every line break.
String strip(String source) {
  final pattern = RegExp(
    r"//[^\n]*|/\*[\s\S]*?\*/|r?'''[\s\S]*?'''|"
    r'r?"""[\s\S]*?"""|'
    r"r?'(?:\\.|[^'\\\n])*'|"
    r'r?"(?:\\.|[^"\\\n])*"',
  );
  return source.replaceAllMapped(pattern, (m) => m[0]!.replaceAll(RegExp(r'[^\n]'), ' '));
}

/// The findings in one Dart [source]; [path] decides what is allowed and is used in the messages.
List<String> findConcrete(String source, String path) {
  final name = path.replaceAll(r'\', '/').split('/').last;
  final allowed = allowedIn(name);
  final code = strip(source).split('\n');
  final lines = source.split('\n');
  return [
    for (final (n, line) in code.indexed)
      for (final c in concrete)
        if (!allowed.contains(c) && RegExp('\\b$c\\b').hasMatch(line)) '$path:${n + 1}: $c: ${lines[n].trim()}',
  ];
}

/// The findings in every Dart file under [folders].
List<String> checkFolders(Iterable<Directory> folders) => [
  for (final folder in folders)
    if (folder.existsSync())
      for (final file
          in folder.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')).toList()
            ..sort((a, b) => a.path.compareTo(b.path)))
        ...findConcrete(file.readAsStringSync(), file.path.replaceAll(r'\', '/')),
];

void main(List<String> arguments) {
  final folders = arguments.isEmpty
      ? [Directory('${Directory.current.path}/app/lib')]
      : arguments.map(Directory.new).toList();
  final files = [
    for (final folder in folders)
      if (folder.existsSync())
        ...folder.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')),
  ];
  final findings = checkFolders(folders);
  findings.forEach(stdout.writeln);
  stdout.writeln(
    findings.isEmpty
        ? 'check_interfaces: ${files.length} files in ${folders.length} folders, screens and models name the '
              'interfaces only'
        : 'check_interfaces: ${findings.length} uses of a concrete class; take its interface (RoundRepository, '
              'FinalsStore, ShotTimerControlling, AuthService, SecretStore, WeatherService, LocationOnce, or the '
              'interface of trap_platform)',
  );
  exitCode = findings.isEmpty ? 0 : 1;
}
