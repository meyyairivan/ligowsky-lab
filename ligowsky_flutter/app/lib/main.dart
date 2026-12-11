import 'package:material_ui/material_ui.dart';

import 'bootstrap.dart';
import 'screens/app_shell.dart';

/// The app: the shell with Home, Record and Timer (phase A5). No network call is made at launch or anywhere else in
/// this phase. The logo's opening animation plays over the shell, which loads under it (ADR-029).
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(TrapAppRoot(app: await openApp(), intro: true));
}
