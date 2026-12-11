import 'package:material_ui/material_ui.dart';

import 'bw_color.dart';
import 'bw_metrics.dart';
import 'bw_typography.dart';

/// The app theme for a brightness: carries [BW] as a theme extension, sets the flat page background, Inter as the
/// default face and the menu look. Use for `MaterialApp.theme` (light) and `MaterialApp.darkTheme` (dark).
ThemeData bwThemeData(Brightness brightness) {
  final bw = BW.forBrightness(brightness);
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: BW.brandBlue, brightness: brightness).copyWith(
    primary: bw.tint,
    onPrimary: dark ? BW.black : BW.white,
    surface: bw.paper,
    onSurface: bw.text,
    error: bw.destructive,
    onError: BW.onDestructive,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: bw.surface,
    fontFamily: BWFont.interFamily,
    package: BWFont.package,
    splashFactory: NoSplash.splashFactory,
    extensions: [bw],
    popupMenuTheme: PopupMenuThemeData(
      color: bw.paper,
      surfaceTintColor: bw.paper,
      textStyle: BWFont.body.copyWith(color: bw.text),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(BWMetrics.radiusMD),
        side: bwHairlineSide(bw.border),
      ),
    ),
  );
}
