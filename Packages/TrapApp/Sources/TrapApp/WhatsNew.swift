import Foundation

// Phase P2 (ADR-022, 27 Nov 2026): the "What's new" text. It is built into the app, so nothing is fetched: one entry per
// version, newest first, each with a short list of changes. Pure logic, no UIKit. Port of
// ligowsky_flutter/app/lib/whats_new.dart, same sentences.
//
// A new version gets a new entry at the top of `WhatsNew.entries`; `WhatsNewTests` fails while the first entry is not
// the app's MARKETING_VERSION.

/// What changed in one version of the app.
public struct WhatsNewEntry: Equatable, Sendable {
    /// The marketing version, as `AppInfo.version` writes it ("1.0.0").
    public let version: String
    /// One short sentence per change, in the shooter's words, most important first.
    public let changes: [String]
    public init(_ version: String, _ changes: [String]) { self.version = version; self.changes = changes }
}

/// The three things a launch can do about "What's new".
public enum WhatsNewLaunch: Equatable, Sendable {
    /// The version is the one already seen.
    case nothing
    /// A fresh install: keep the version, show nothing.
    case keepVersion
    /// The version changed: show the page once, then keep the version.
    case show
}

/// The built-in "What's new" text and the rule for showing it once after a version change.
public enum WhatsNew {
    /// Every version with its changes, newest first. 1.0.1 is iOS only so far. Both apps' first store version is 1.0.0 (MARKETING_VERSION
    /// here, decision V2 in docs/release-2/README.md, owner 1 Dec 2026). The sentences are Android's,
    /// with "this device" where Android says "this phone" (the app runs on iPad too).
    public static let entries: [WhatsNewEntry] = [
        WhatsNewEntry("1.0.1", [
            "Timing is now all on Record: tap 12 Seconds, call and shoot. The separate Timer page is gone.",
            "The microphone in the 12 Seconds button is green with an external microphone and red without one.",
            "Check your microphone in Settings, Microphone.",
            "Settings is shorter: the timer needs no tuning, and the timing offset is fixed at 149 ms.",
            "Use two fingers to enlarge the scorecard and the score strip.",
            "A new round starts with the scheme and type of your last round.",
            "The app no longer saves audio, and the choke field is removed."
        ]),
        WhatsNewEntry("1.0.0", [
            "Shot timer: the time from your call to your shot, heard through the microphone or an external microphone.",
            "Record a round of 25 targets, with the direction and the result of each.",
            "Rounds, Analysis, Schemes and Finals, with the scorecard as an image or a PDF, and CSV export.",
            "No account and no sign-in. Your rounds stay on this device.",
            "A name and a photo for your scorecards are optional, in Settings, Profile.",
            "Back up all rounds to a file, and erase all data, in Settings."
        ])
    ]

    /// What a launch does about the page: `seen` is the version kept in UserDefaults (nil on a fresh install),
    /// `current` the version that is running. A fresh install has nothing to be told and only keeps the version; the
    /// same version shows nothing; any other kept version is an update (or a downgrade) and shows the page once.
    public static func atLaunch(seen: String?, current: String) -> WhatsNewLaunch {
        guard let seen else { return .keepVersion }
        return seen == current ? .nothing : .show
    }
}
