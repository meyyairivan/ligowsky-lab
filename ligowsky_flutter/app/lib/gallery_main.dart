// The design gallery of phase A1: every token and component on one screen. Not the app: a second entry point,
// built only when it is named.
//
//   cd ligowsky_flutter/app
//   flutter run -t lib/gallery_main.dart

import 'package:material_ui/material_ui.dart';
import 'package:trap_design/trap_design.dart';

import 'gallery/gallery_screen.dart';

void main() => runApp(const GalleryApp());

/// The gallery as an app.
class GalleryApp extends StatelessWidget {
  /// Creates the app; [themeMode] follows the system unless a test fixes it.
  const GalleryApp({super.key, this.themeMode = ThemeMode.system});

  /// Light, dark or the system's choice.
  final ThemeMode themeMode;

  static final ThemeData _light = bwThemeData(Brightness.light);
  static final ThemeData _dark = bwThemeData(Brightness.dark);

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'LIGOWSKY gallery',
    debugShowCheckedModeBanner: false,
    theme: _light,
    darkTheme: _dark,
    themeMode: themeMode,
    builder: (context, child) => BreakpointReader(child: child!),
    home: const GalleryScreen(),
  );
}
