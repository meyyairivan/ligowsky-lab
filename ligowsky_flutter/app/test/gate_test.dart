// Phases A5, A6 and A7, kept true by a test: every Swift test of TrapAppTests has a Dart twin of the same name (the
// Swift files are read in place; a test added there fails this one until it has a twin), the shipped entry point
// holds no demo or debug code, and since A7: the only host the app connects to is Open-Meteo, the only network code
// is in trap_weather, and the logs carry no round data. Since ADR-024 the app is free: no store package, no billing
// library, no billing permission (P3's Premium of ADR-023 was removed).
// (The Swift tests of TrapReports, TrapPlatform and TrapWeather have their own gate tests in those packages.)

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/app_settings.dart';
import 'package:ligowsky/coach_links.dart';
import 'package:ligowsky/password_hash.dart' show Sha256;
import 'package:ligowsky/screens/auth_screens.dart' show SocialSignIn;

/// The Swift test folder, relative to the app folder (where `flutter test` runs).
const swiftTests = '../../Packages/TrapApp/Tests/TrapAppTests';

/// Swift test file to its Dart twins: the Dart file and the Swift classes of that file it twins (null: all).
const twins = <String, List<(String, List<String>?)>>{
  'RecordFlowTests.swift': [('record_flow_test.dart', null)],
  'TrapAppTests.swift': [('trap_app_test.dart', null)],
  'MachineLabelTests.swift': [('machine_label_test.dart', null)],
  'AuthAndHomeTests.swift': [
    ('home_stats_test.dart', ['HomeStatsTests']),
    // phase A7
    ('auth_test.dart', ['AuthRulesTests']),
  ],
  // phase A6
  'ReportExportRun.swift': [('report_export_run_test.dart', null)],
  // phase P1, written on the Mac (Session 4)
  'ProfileTests.swift': [('p1_test.dart', null)],
  // phase P2, written on the Mac (Session 4)
  'WhatsNewTests.swift': [('p2_test.dart', null)],
  // ADR-034, the disclaimer (11 Dec 2026)
  'DisclaimerTests.swift': [('disclaimer_test.dart', null)],
  // the Weather button on a final (23 Dec 2026)
  'FinalsWeatherTests.swift': [('finals_weather_test.dart', null)],
};

/// The `func test…` names of [source], by the `final class` they stand in.
Map<String, List<String>> swiftTestsByClass(String source) {
  final byClass = <String, List<String>>{};
  var current = '';
  for (final line in source.split('\n')) {
    final c = RegExp(r'^(?:@MainActor\s+)?final class (\w+)').firstMatch(line);
    if (c != null) current = c.group(1)!;
    final t = RegExp(r'func (test\w+)\(').firstMatch(line);
    if (t != null) byClass.putIfAbsent(current, () => []).add(t.group(1)!);
  }
  return byClass;
}

/// Every source file of the app and the packages that ships, with its path from `ligowsky_flutter`: Dart under
/// `lib`, Kotlin and Java under `android/src` and `android/app/src`, the manifests and resources. Generated and
/// build folders are left out.
List<File> shippedSources() {
  final roots = [
    Directory('lib'),
    Directory('android/app/src/main'),
    for (final p in Directory('../packages').listSync().whereType<Directory>()) ...[
      Directory('${p.path}/lib'),
      Directory('${p.path}/android/src/main'),
    ],
  ];
  return [
    for (final r in roots)
      if (r.existsSync())
        for (final f in r.listSync(recursive: true).whereType<File>())
          if (RegExp(r'\.(dart|kt|java|xml|c|h)$').hasMatch(f.path) && !f.path.endsWith('miniaudio.h')) f,
  ];
}

/// Blanks out comments (Dart, Kotlin, C, XML), keeping line breaks.
String withoutComments(String s) => s
    .replaceAllMapped(RegExp(r'/\*[\s\S]*?\*/|<!--[\s\S]*?-->'), (m) => m[0]!.replaceAll(RegExp(r'[^\n]'), ' '))
    .replaceAll(RegExp(r'(?<![:"])//[^\n]*'), '');

String rel(File f) => f.path.replaceAll(r'\', '/').replaceFirst(RegExp(r'^(\.\./)?'), '');

void main() {
  test('every Swift test of TrapAppTests has a Dart twin of the same name (phases A5, A6, A7)', () {
    final swiftFiles = [
      for (final f in Directory(swiftTests).listSync().whereType<File>())
        if (f.path.endsWith('.swift')) f.uri.pathSegments.last,
    ]..sort();
    expect(swiftFiles, twins.keys.toList()..sort(), reason: 'a Swift test file was added or removed');
    var swiftCount = 0, dartCount = 0;
    final table = StringBuffer();
    for (final MapEntry(key: swift, value: dartFiles) in twins.entries) {
      final byClass = swiftTestsByClass(File('$swiftTests/$swift').readAsStringSync());
      final covered = <String>{};
      for (final (dart, classes) in dartFiles) {
        if (classes != null) {
          expect(byClass.keys, containsAll(classes), reason: '$swift no longer has ${classes.join(', ')}');
        }
        final swiftNames = [
          for (final MapEntry(key: name, value: tests) in byClass.entries)
            if (classes == null || classes.contains(name)) ...tests,
        ]..sort();
        covered.addAll(classes ?? byClass.keys);
        final source = File('test/$dart').readAsStringSync();
        final dartNames = [for (final m in RegExp(r"test(?:Widgets)?\('(test\w+)'").allMatches(source)) m.group(1)!]
          ..sort();
        expect(dartNames, swiftNames, reason: '$dart against $swift');
        expect(source, isNot(contains('skip:')), reason: '$dart: no twin is skipped');
        swiftCount += swiftNames.length;
        dartCount += dartNames.length;
        table.writeln(
          '$swift${classes == null ? '' : ' (${classes.join(', ')})'} ${swiftNames.length} = $dart ${dartNames.length}',
        );
      }
      expect(covered, containsAll(byClass.keys), reason: '$swift: every class has its twin file');
    }
    expect(dartCount, swiftCount);
    // ignore: avoid_print
    print('${table}Swift tests of TrapAppTests $swiftCount, Dart twins $dartCount; none left for a later phase');
  });

  test('RecordFlowTests has its fourteen tests, and AuthRulesTests its twenty', () {
    final record = swiftTestsByClass(File('$swiftTests/RecordFlowTests.swift').readAsStringSync());
    expect(record['RecordFlowTests'], hasLength(14));
    expect("test('test".allMatches(File('test/record_flow_test.dart').readAsStringSync()).length, 14);
    final auth = swiftTestsByClass(File('$swiftTests/AuthAndHomeTests.swift').readAsStringSync());
    expect(auth['AuthRulesTests'], hasLength(20));
    expect(auth['HomeStatsTests'], hasLength(2));
  });

  test('the logic files import no Flutter: TimingFlow is pure Dart (phase A5, build item 2)', () {
    const pure = [
      'timing_flow.dart',
      'home_stats.dart',
      'machine_label.dart',
      'app_section.dart',
      'app_settings.dart',
      'analysis_filters.dart', // phase A6
      'countries.dart', // phase A7
      'password_hash.dart',
      'whats_new.dart', // phase P2
    ];
    for (final name in pure) {
      final source = File('lib/$name').readAsStringSync();
      expect(source, isNot(contains('package:flutter')), reason: name);
      expect(source, isNot(contains('package:material_ui')), reason: name);
      expect(source, isNot(contains("'dart:ui'")), reason: name);
      expect(source, isNot(contains('package:trap_platform/trap_platform.dart')), reason: name);
    }
    expect(
      RegExp(
        r"^import '([^']+)'",
        multiLine: true,
      ).allMatches(File('lib/timing_flow.dart').readAsStringSync()).map((m) => m[1]),
      ['package:trap_core/trap_core.dart'],
    );
  });

  test('the version and build written into rounds and the support bundle are those of pubspec.yaml', () {
    final version = RegExp(
      r'^version: ([\d.]+)\+(\d+)',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync());
    expect(AppInfo.version, version?.group(1));
    expect(AppInfo.build, version?.group(2));
  });

  test('the shipped entry point does not contain demo mode, the gallery or a debug screen', () {
    final seen = <String>{};
    void follow(String path) {
      if (!seen.add(path)) return;
      final source = File(path).readAsStringSync();
      final folder = File(path).parent.path;
      for (final m in RegExp(r"^import '([^':]+\.dart)'", multiLine: true).allMatches(source)) {
        follow(File('$folder/${m[1]}').absolute.uri.normalizePath().toFilePath());
      }
    }

    follow(File('lib/main.dart').absolute.path);
    final names = [for (final p in seen) p.replaceAll(r'\', '/').split('/lib/').last]..sort();
    expect(names, isNot(contains('demo_mode.dart')));
    expect(names.where((n) => n.contains('gallery') || n.endsWith('_main.dart')), isEmpty);
    expect(names, containsAll(['bootstrap.dart', 'record_model.dart', 'timing_flow.dart', 'screens/app_shell.dart']));
    expect(
      names,
      containsAll([
        'screens/rounds_screen.dart',
        'screens/analysis_screen.dart',
        'screens/schemes_screen.dart',
        'screens/finals_screen.dart',
        'finals_model.dart',
        'library_actions.dart',
        // phase A7
        'screens/settings_screen.dart',
        'screens/auth_screens.dart',
        'auth.dart',
        'auth_model.dart',
        'weather_model.dart',
        'coach_links.dart',
      ]),
    );
    final shell = File('lib/screens/app_shell.dart').readAsStringSync();
    expect(shell, isNot(contains('ComingScreen(')), reason: 'every place is a screen since phase A7');
    // ADR-021: the app opens on the shell. The sign-in gate is not in the tree, and no file of the app builds the
    // gate or a sign-in screen except the file that holds them and Settings (ADR-032, below).
    expect(shell, isNot(contains('AuthGate')), reason: 'no sign-in in front of the shell');
    expect(shell, isNot(contains('auth_screens.dart')));
    expect(File('lib/main.dart').readAsStringSync(), isNot(contains('gate:')));
    final builders = RegExp(r'\b(AuthGate|SignInScreen|CreateAccountScreen|ProfileScreen)\(');
    final users = [
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart') && builders.hasMatch(withoutComments(f.readAsStringSync())))
          f.path.replaceAll(r'\', '/').replaceFirst(RegExp(r'^(.*/)?lib/'), ''),
    ];
    // demo_main.dart is the review entry point, which the test above keeps out of the shipped one
    // and Settings, whose Account card opens the optional account (ADR-032): never at launch, only on a tap
    expect(users, unorderedEquals(['demo_main.dart', 'screens/auth_screens.dart', 'screens/settings_screen.dart']));
    final settings = File('lib/screens/settings_screen.dart').readAsStringSync();
    expect(settings, contains('AccountFlow.open(context)'));
    expect(settings, isNot(contains('AuthGate')), reason: 'the account is offered, never required');
    expect(settings, contains('eraseAllData()'));
    for (final name in ['screens/home_screen.dart', 'screens/app_shell.dart', 'library_actions.dart']) {
      expect(File('lib/$name').readAsStringSync(), isNot(contains('app.auth')), reason: name);
    }
  });

  test('phase A6: the Rounds list model asks for summaries, never for every round', () {
    final model = File('lib/rounds_model.dart').readAsStringSync();
    expect(model, contains('fetchSummaries('));
    expect(model, isNot(contains('fetchAll')), reason: 'CLAUDE.md rule 14');
    final screen = File('lib/screens/rounds_screen.dart').readAsStringSync();
    expect(screen, isNot(contains('fetchAll')), reason: 'the list screen itself never loads every round');
    // fetchAll is for Analysis, Home and the exports
    final users = [
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart') && f.readAsStringSync().contains('.fetchAll('))
          f.path.replaceAll(r'\', '/').replaceFirst(RegExp(r'^(.*/)?lib/'), ''),
    ]..sort();
    expect(users, ['library_actions.dart', 'screens/analysis_screen.dart', 'screens/home_screen.dart']);
  });

  test('no screen opens a dialog for an error; the dialogs are questions; the scratch files are gone', () {
    for (final f in Directory('lib/screens').listSync().whereType<File>()) {
      final source = f.readAsStringSync();
      // the dialogs of the app are questions: "New round?", "Start a new final?" and "Erase all data?" (one
      // function, `_ask`, in Settings)
      final dialogs = 'showDialog<'.allMatches(source).length;
      final name = f.uri.pathSegments.last;
      expect(
        dialogs,
        const {'record_screen.dart': 1, 'finals_screen.dart': 1, 'settings_screen.dart': 1}[name] ?? 0,
        reason: name,
      );
      expect(source, isNot(contains('SnackBar')), reason: name);
    }
    expect(File('test/scratch_test.dart').existsSync(), isFalse);
  });

  group('phase A7', () {
    test('the only host the app connects to is api.open-meteo.com, and only trap_weather holds network code', () {
      final sources = shippedSources();
      expect(sources.length, greaterThan(100));
      final hosts = <String, Set<String>>{};
      // Dart's and Android's ways to open a connection
      final network = RegExp(
        r'\b(HttpClient|HttpRequest|WebSocket|RawSocket|SecureSocket|Socket\.connect|ServerSocket|RawDatagramSocket)\b|'
        r'package:http/|dart:html|HttpURLConnection|HttpsURLConnection|java\.net\.(URL|Socket)|okhttp|\bURL\(|'
        r'openConnection\(|WebView|DownloadManager',
      );
      final offenders = <String>[];
      for (final f in sources) {
        final path = rel(f);
        final code = withoutComments(f.readAsStringSync());
        for (final m in RegExp(r'''(?:https?|wss?)://([A-Za-z0-9.\-]+)''').allMatches(code)) {
          hosts.putIfAbsent(m[1]!, () => {}).add(path);
        }
        // trap_io's web stand-in names HttpClient so the code compiles for the web demo; every request it gets fails
        // at once, nothing connects (packages/trap_io/lib/src/io_web.dart)
        final inWeather = path.startsWith('packages/trap_weather/') || path == 'packages/trap_io/lib/src/io_web.dart';
        if (!inWeather && network.hasMatch(code)) {
          offenders.add('$path: ${network.firstMatch(code)![0]}');
        }
      }
      // XML namespaces are names, not addresses: nothing is fetched from them
      hosts.remove('schemas.android.com');
      // trap_weather builds its address from the constant `host`
      hosts.remove(r'$host');
      expect(hosts.keys, isEmpty, reason: 'a host other than Open-Meteo: $hosts');
      expect(offenders, isEmpty, reason: 'network code outside trap_weather');
      final weather = File('../packages/trap_weather/lib/src/weather.dart').readAsStringSync();
      expect(RegExp(r"static const host = '([^']+)'").firstMatch(weather)?[1], 'api.open-meteo.com');
      // ignore: avoid_print
      print(
        'A7 network: ${sources.length} shipped source files read; network code only in trap_weather; the one host the '
        'app connects to is api.open-meteo.com',
      );
    });

    test('ADR-024: the app is free, so nothing in it can sell: no store package, no billing library or permission', () {
      expect(Directory('../packages/trap_store').existsSync(), isFalse, reason: 'the store package was removed');
      final pubspecs = [File('pubspec.yaml'), File('../pubspec.yaml')];
      for (final f in pubspecs) {
        expect(f.readAsStringSync(), isNot(contains('trap_store')), reason: '${f.path} names trap_store');
      }
      final users = <String>{
        for (final f in shippedSources())
          if (RegExp(
            r'billingclient|BillingClient|vending\.BILLING|StoreKit|PurchaseService',
            caseSensitive: false,
          ).hasMatch(withoutComments(f.readAsStringSync())))
            rel(f),
      };
      expect(users, isEmpty, reason: 'billing code in a shipped file');
      final gradleFiles = [
        File('android/build.gradle.kts'),
        File('android/app/build.gradle.kts'),
        for (final p in Directory('../packages').listSync().whereType<Directory>())
          File('${p.path}/android/build.gradle.kts'),
      ].where((f) => f.existsSync());
      for (final f in gradleFiles) {
        expect(withoutComments(f.readAsStringSync()), isNot(contains('billingclient')), reason: rel(f));
      }
      final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest, isNot(contains('BILLING')));
    });

    test('nothing reaches the network at launch: bootstrap and main make no request', () {
      for (final name in ['main.dart', 'bootstrap.dart', 'app_model.dart', 'screens/app_shell.dart']) {
        final code = withoutComments(File('lib/$name').readAsStringSync());
        expect(code, isNot(contains('.current(')), reason: '$name: no weather call');
        expect(code, isNot(contains('.fetch(')), reason: '$name: no location');
        // app_model asks for the reminder at a round's first target; the next test pins that down
        if (name != 'app_model.dart') {
          expect(code, isNot(contains('requestAuthorization')), reason: '$name: no permission');
        }
      }
      // the weather model is reached from the Record screen only, after the form shows a round or a tap
      final users = [
        for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
          if (f.path.endsWith('.dart') && RegExp(r'\.(autoFill|manualFill)\(').hasMatch(f.readAsStringSync()))
            f.path.replaceAll(r'\', '/').replaceFirst(RegExp(r'^(.*/)?lib/'), ''),
      ];
      expect(users, ['screens/record_screen.dart']);
    });

    test('no permission is asked at launch: each is asked from a call that follows the shooter', () {
      final kotlin = File(
        '../packages/trap_platform/android/src/main/kotlin/com/arthagnanam/ligowsky/trap_platform/TrapPlatformPlugin.kt',
      ).readAsStringSync();
      // requestPermissions only inside the handlers of "requestNotifications" and "location"
      final asks = RegExp(r'requestPermissions\(arrayOf\(Manifest\.permission\.(\w+)\)').allMatches(kotlin);
      expect([for (final m in asks) m[1]]..sort(), ['ACCESS_COARSE_LOCATION', 'POST_NOTIFICATIONS']);
      final attach = kotlin.substring(kotlin.indexOf('override fun onAttachedToActivity'));
      expect(
        attach.substring(0, attach.indexOf('override fun onDetachedFromActivity')),
        isNot(contains('requestPermissions')),
      );
      // the notification permission is asked from the Record model's first target, never at launch
      final model = File('lib/app_model.dart').readAsStringSync();
      expect(RegExp(r'requestAuthorizationIfNeeded\(\)').allMatches(model), hasLength(1));
      expect(model, contains('_recordChanged'));
    });

    test('logs: only the logging wrapper writes to the console; no round data or account in a log line', () {
      final offenders = <String>[];
      for (final f in shippedSources().where((f) => f.path.endsWith('.dart'))) {
        final path = rel(f);
        final code = withoutComments(f.readAsStringSync());
        // the timer check screen of gate A4 is a second entry point, not the app
        if (path.endsWith('_main.dart') || path.endsWith('trap_platform/lib/src/diagnostics.dart')) continue;
        if (RegExp(r'\b(print|debugPrint)\(|developer\.log\(').hasMatch(code)) offenders.add(path);
        // a log call that interpolates a value into its message instead of passing it as public or private
        for (final m in RegExp(r"TrapLog\.\w+\.\w+\('([^']*)'").allMatches(code)) {
          if (m[1]!.contains(r'$')) offenders.add('$path: ${m[0]}');
        }
      }
      expect(offenders, isEmpty);
      // the Kotlin log lines name no file path (the round audio's name carries the session id)
      for (final f in shippedSources().where((f) => f.path.endsWith('.kt'))) {
        for (final m in RegExp(r'Log\.\w\(TAG, "([^"]*)"').allMatches(f.readAsStringSync())) {
          expect(m[1], isNot(contains('path')), reason: rel(f));
        }
      }
    });

    test('coach links and social sign-in are drawn in a debug build only, decided by kDebugMode', () {
      expect(CoachLinks.isShown, kDebugMode);
      expect(SocialSignIn.isShown, kDebugMode);
      final source = File('lib/coach_links.dart').readAsStringSync();
      expect(source, contains('static const isShown = kDebugMode;'));
    });
  });

  group('phase A8', () {
    /// Width and height of a PNG, from its IHDR chunk.
    (int, int) pngSize(String path) {
      final b = File(path).readAsBytesSync();
      expect(b.sublist(1, 4), 'PNG'.codeUnits, reason: '$path is not a PNG');
      int at(int i) => (b[i] << 24) | (b[i + 1] << 16) | (b[i + 2] << 8) | b[i + 3];
      return (at(16), at(20));
    }

    const res = 'android/app/src/main/res';
    const densities = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4};

    test('the launcher icon is the LIGOWSKY icon made from the iOS AppIcon-1024.png, not Flutter\'s', () {
      final record = File('android/icon-source.json').readAsStringSync();
      final source = File('../../LIGOWSKY/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png');
      final digest = Sha256.hash(source.readAsBytesSync()).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      expect(
        record,
        contains('"sha256": "$digest"'),
        reason: 'the source changed: run python Scripts/android-icons.py',
      );
      expect(digest, '433c4862b4c04362c2fe941a6238b3292486e2ca9d635177e901770ebad21b58');

      final adaptive = File('$res/mipmap-anydpi-v26/ic_launcher.xml').readAsStringSync();
      expect(adaptive, contains('<background android:drawable="@color/ic_launcher_background" />'));
      expect(adaptive, contains('<foreground android:drawable="@mipmap/ic_launcher_foreground" />'));
      expect(adaptive, contains('<monochrome android:drawable="@mipmap/ic_launcher_monochrome" />'));
      expect(
        File('$res/values/ic_launcher_background.xml').readAsStringSync(),
        contains('<color name="ic_launcher_background">#FFFFFF</color>'),
      );
      expect(File('android/app/src/main/AndroidManifest.xml').readAsStringSync(), contains('@mipmap/ic_launcher'));
      // SHA-256 of Flutter 3.50.0's template ic_launcher.png (packages/flutter_tools/templates/app/android.tmpl),
      // which has the same sizes, so its bytes are what is ruled out.
      const flutterTemplate = {
        'mdpi': 'c7c0c0189145e4e32a401c61c9bdc615754b0264e7afae24e834bb81049eaf81',
        'hdpi': '6a7c8f0d703e3682108f9662f813302236240d3f8f638bb391e32bfb96055fef',
        'xhdpi': 'e14aa40904929bf313fded22cf7e7ffcbf1d1aac4263b5ef1be8bfce650397aa',
        'xxhdpi': '4d470bf22d5c17d84edc5f82516d1ba8a1c09559cd761cefb792f86d9f52b540',
        'xxxhdpi': '3c34e1f298d0c9ea3455d46db6b7759c8211a49e9ec6e44b635fc5c87dfb4180',
      };
      String hex(List<int> bytes) => bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      for (final MapEntry(key: d, value: scale) in densities.entries) {
        final layer = (108 * scale).round(), legacy = (48 * scale).round();
        expect(pngSize('$res/mipmap-$d/ic_launcher_foreground.png'), (layer, layer));
        // the dark launch screen's icon (ADR-029): swift Tools/brand/make_launch_icon_dark.swift
        expect(pngSize('$res/mipmap-$d/ic_launcher_foreground_dark.png'), (layer, layer));
        expect(pngSize('$res/mipmap-$d/ic_launcher_monochrome.png'), (layer, layer));
        expect(pngSize('$res/mipmap-$d/ic_launcher.png'), (legacy, legacy));
        expect(hex(Sha256.hash(File('$res/mipmap-$d/ic_launcher.png').readAsBytesSync())), isNot(flutterTemplate[d]));
      }
    });

    test('the reminder\'s small icon is the logo\'s white shape at every density', () {
      const platformRes = '../packages/trap_platform/android/src/main/res';
      for (final MapEntry(key: d, value: scale) in densities.entries) {
        final side = (24 * scale).round();
        expect(pngSize('$platformRes/drawable-$d/ligowsky_stat_reminder.png'), (side, side));
      }
      expect(File('$platformRes/drawable/ligowsky_stat_reminder.xml').existsSync(), isFalse);
      expect(
        File('../packages/trap_platform/android/src/main/kotlin/com/arthagnanam/ligowsky/trap_platform/Reminders.kt')
            .readAsStringSync(),
        contains('setSmallIcon(R.drawable.ligowsky_stat_reminder)'),
      );
    });
  });
}
