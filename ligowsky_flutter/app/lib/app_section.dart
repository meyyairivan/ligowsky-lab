// The `AppSection` of Packages/TrapApp/Sources/TrapApp/TrapAppRoot.swift. Pure Dart.

/// The seven places of the app: the bottom nav on a phone, sidebar rows on a tablet.
enum AppSection {
  /// The dashboard.
  home('Home'),

  /// The 25-target entry.
  record('Record'),

  /// The shot timer.
  timer('Timer'),

  /// Saved rounds.
  rounds('Rounds'),

  /// Tables and charts.
  analysis('Analysis'),

  /// The ISSF scheme tables.
  schemes('Schemes'),

  /// Profile and settings.
  settings('Settings');

  const AppSection(this.title);

  /// The name on the nav.
  final String title;

  /// The stored value (Swift: the raw value).
  String get rawValue => name;

  /// The places with their own slot on the phone's bottom nav.
  static const main = [home, record, timer, rounds];

  /// The places behind More.
  static const more = [analysis, schemes, settings];

  /// The section with this stored value, or null.
  static AppSection? fromRaw(String? raw) {
    for (final s in values) {
      if (s.rawValue == raw) return s;
    }
    return null;
  }
}
