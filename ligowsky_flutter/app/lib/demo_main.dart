// Demo mode: sample rounds in memory and a timer that never touches the microphone (iOS: the launch argument
// `-demo`). Not the app: a second entry point, built only when it is named. For screenshots and review; nothing is
// written to the real store.
//
//   cd ligowsky_flutter/app
//   flutter run -t lib/demo_main.dart
//   flutter run -t lib/demo_main.dart --dart-define=DEMO_SCRIPTED=true     (the timer answers every arm: `-uitest`)
//   flutter run -t lib/demo_main.dart --dart-define=DEMO_SECTION=record    (opens on that place)
//   flutter run -t lib/demo_main.dart --dart-define=DEMO_THEME=dark        (light or dark, whatever the phone says)
//   flutter run -t lib/demo_main.dart --dart-define=DEMO_PROFILE=true      (the Profile page first: `-profile`)
//   flutter run -t lib/demo_main.dart --dart-define=DEMO_COACH_REQUEST=true (a coach's request waits: `-coachRequest`)
//   flutter run -t lib/demo_main.dart --dart-define=INTRO=true              (the logo's opening animation, ADR-029)
//
// The two before the last show screens that are kept for the server release and are not in the app (ADR-021): only with one of
// them does this entry point put the sign-in gate in front of the shell. The shipped entry point never does.

import 'package:material_ui/material_ui.dart';
import 'package:trap_platform/trap_platform.dart';

import 'app_settings.dart';
import 'demo_mode.dart';
import 'screens/app_shell.dart';
import 'screens/auth_screens.dart' show AuthGate;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const profileFirst = bool.fromEnvironment('DEMO_PROFILE');
  const coachRequest = bool.fromEnvironment('DEMO_COACH_REQUEST');
  final app = await DemoMode.makeApp(
    // ignore: avoid_redundant_argument_values, false only when the build does not define it
    scripted: const bool.fromEnvironment('DEMO_SCRIPTED'),
    haptics: const SystemHaptics(),
    // ignore: avoid_redundant_argument_values, false only when the build does not define it
    profileFirst: profileFirst,
    // ignore: avoid_redundant_argument_values, false only when the build does not define it
    coachRequest: coachRequest,
  );
  const section = String.fromEnvironment('DEMO_SECTION');
  if (section.isNotEmpty) await app.defaults.set(AppState.sectionKey, section);
  // --dart-define=DEMO_FINALS=true: Record opens in Finals mode on the newest sample final (phase A6 screenshots)
  // ignore: do_not_use_environment
  if (const bool.fromEnvironment('DEMO_FINALS') && app.finals.list.isNotEmpty) {
    await app.finals.openFinal(app.finals.list.first);
  }
  const theme = String.fromEnvironment('DEMO_THEME');
  runApp(
    TrapAppRoot(
      app: app,
      // ignore: dead_code, false only when the build defines neither
      gate: profileFirst || coachRequest ? (shell) => AuthGate(child: shell) : null,
      // ignore: avoid_redundant_argument_values, false only when the build does not define it
      intro: const bool.fromEnvironment('INTRO'),
      themeMode: switch (theme) {
        'dark' => ThemeMode.dark,
        'light' => ThemeMode.light,
        _ => null,
      },
    ),
  );
}
