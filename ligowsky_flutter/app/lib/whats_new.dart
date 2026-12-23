// Phase P2 (ADR-022, 27 Nov 2026): the "What's new" text. It is built into the app, so nothing is fetched: one entry
// per version, newest first, each with a short list of changes. Pure Dart.
//
// A new version gets a new entry at the top of [WhatsNew.entries]; `test/p2_test.dart` fails while the first entry is
// not the version of `AppInfo`. Swift twin: Packages/TrapApp/Sources/TrapApp/WhatsNew.swift (mac-notes item 26).

/// What changed in one version of the app.
final class WhatsNewEntry {
  /// The changes of [version], most important first.
  const WhatsNewEntry(this.version, this.changes);

  /// The marketing version, as `AppInfo.version` writes it ("1.0.0").
  final String version;

  /// One short sentence per change, in the shooter's words.
  final List<String> changes;
}

/// The built-in "What's new" text and the rule for showing it once after a version change.
abstract final class WhatsNew {
  /// Every version with its changes, newest first.
  static const entries = <WhatsNewEntry>[
    WhatsNewEntry('1.0.1', [
      'Timing is now all on Record: tap 12 Seconds, call and shoot. The separate Timer page is gone.',
      'The microphone in the 12 Seconds button is green with an external microphone and red without one.',
      'Check your microphone in Settings, Microphone.',
      'Settings is shorter: the timer needs no tuning, and the timing offset is fixed at 149 ms.',
      'Use two fingers to enlarge the scorecard and the score strip.',
      'A new round starts with the scheme and type of your last round.',
      'The app no longer saves audio.',
    ]),
    WhatsNewEntry('1.0.0', [
      'Shot timer: the time from your call to your shot, heard through the microphone or an external microphone.',
      'Record a round of 25 targets, with the direction and the result of each.',
      'Rounds, Analysis, Schemes and Finals, with the scorecard as an image or a PDF, and CSV export.',
      'No account and no sign-in. Your rounds stay on this phone.',
      'A name and a photo for your scorecards are optional, in Settings, Profile.',
      'Back up all rounds to a file, and erase all data, in Settings.',
    ]),
  ];

  /// What a launch does about the screen: [seen] is the version kept in the store (null on a fresh install),
  /// [current] the version that is running.
  ///
  /// A fresh install has nothing to be told and only keeps the version; the same version shows nothing; any other
  /// kept version is an update (or a downgrade) and shows the screen once.
  static WhatsNewLaunch atLaunch({required String? seen, required String current}) {
    if (seen == null) return WhatsNewLaunch.keepVersion;
    return seen == current ? WhatsNewLaunch.nothing : WhatsNewLaunch.show;
  }
}

/// The three things a launch can do about "What's new".
enum WhatsNewLaunch {
  /// The version is the one already seen.
  nothing,

  /// A fresh install: keep the version, show nothing.
  keepVersion,

  /// The version changed: show the screen once, then keep the version.
  show,
}
