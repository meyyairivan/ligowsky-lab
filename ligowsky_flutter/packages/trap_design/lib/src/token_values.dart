import 'package:flutter/widgets.dart';

// The shape the generated token files (tokens_mobile.g.dart, tokens_web.g.dart) fill in. Written by hand: the
// generator (tools/theme/generate.py) emits the values, and every target defines the same names, so one spec serves
// Android, the desktop app and the web.

/// One status set as the generator writes it: text, fill, edge and dot.
@immutable
class TokenStatus {
  /// Creates a status set.
  const TokenStatus({required this.foreground, required this.background, required this.border, required this.dot});

  /// Text and icons.
  final Color foreground;

  /// Fill behind the text.
  final Color background;

  /// Edge of the pill or box.
  final Color border;

  /// The status dot.
  final Color dot;
}

/// One appearance (light or dark) as the generator writes it. Field names are the spec's theme keys.
@immutable
class ThemeTokenValues {
  /// Creates an appearance.
  const ThemeTokenValues({
    required this.ink,
    required this.paper,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.borderStrong,
    required this.glassFill,
    required this.glassBorder,
    required this.text,
    required this.textSecondary,
    required this.textMuted,
    required this.onInk,
    required this.accentSoft,
    required this.tint,
    required this.navFill,
    required this.panelBorder,
    required this.targetNumber,
    required this.stationNumber,
    required this.destructive,
    required this.success,
    required this.warning,
    required this.danger,
  });

  /// The strongest text.
  final Color ink;

  /// Card and sheet background.
  final Color paper;

  /// Page background.
  final Color surface;

  /// Zebra rows and quiet boxes.
  final Color surfaceAlt;

  /// Hairlines and dividers.
  final Color border;

  /// Control borders.
  final Color borderStrong;

  /// Glass buttons and icon buttons.
  final Color glassFill;

  /// The glass edge round cards and buttons.
  final Color glassBorder;

  /// Body text.
  final Color text;

  /// Secondary text and field labels.
  final Color textSecondary;

  /// Muted text, units, hints.
  final Color textMuted;

  /// Text on an ink fill.
  final Color onInk;

  /// Selected rows and soft highlights.
  final Color accentSoft;

  /// Links, toggles and bottom-nav icons.
  final Color tint;

  /// The bottom nav's glass.
  final Color navFill;

  /// Edge of the black panel.
  final Color panelBorder;

  /// Target number on the Record panel.
  final Color targetNumber;

  /// Station number on the Record panel.
  final Color stationNumber;

  /// Destructive button fill.
  final Color destructive;

  /// Success status.
  final TokenStatus success;

  /// Warning status.
  final TokenStatus warning;

  /// Danger status.
  final TokenStatus danger;
}
