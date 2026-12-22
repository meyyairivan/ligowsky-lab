import Foundation
import ShotTimer
import TrapCore
import TrapPlatform

/// Everything the shooter sets once and keeps: profile, timer, break distance, weather, reminders.
/// One Codable value in UserDefaults (`CodableDefaults`); a new field gets a default, so old values still load.
public struct AppSettings: Equatable, Codable, Sendable {
    public struct Profile: Equatable, Codable, Sendable {
        public var name = ""
        public var dateOfBirth = ""
        public var weapon = ""
        public var ammo = ""
        public init() {}
    }

    public var profile = Profile()
    public var timer = TimerSettings()
    public var timing = TimingPreferences()
    public var breakDistance = BreakSettings()
    /// Not used since 21 Dec 2026: a new round takes the scheme of the round before it (`RecordModel`). Kept so a
    /// saved settings file still reads and writes the same keys.
    public var defaultScheme = Schemes.defaultScheme
    /// Not used since 21 Dec 2026, as `defaultScheme`: a new round takes the type of the round before it.
    public var defaultType = "Training"
    /// Fill the conditions from the weather service when a round is opened (never on Low Data Mode).
    public var weatherAutoFill = true
    /// The quiet reminder for a round left unfinished (ADR-011).
    public var unfinishedReminder = true
    /// Record round audio while timing. Used only where `RoundAudio.isOffered`; the released app never saves audio.
    public var roundAudio = false
    /// The input the shooter picked; "" is System default (External microphone first).
    public var preferredInputID = ""

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        profile = try c.decodeIfPresent(Profile.self, forKey: .profile) ?? d.profile
        timer = try c.decodeIfPresent(TimerSettings.self, forKey: .timer) ?? d.timer
        timing = try c.decodeIfPresent(TimingPreferences.self, forKey: .timing) ?? d.timing
        breakDistance = try c.decodeIfPresent(BreakSettings.self, forKey: .breakDistance) ?? d.breakDistance
        // the timing offset is fixed (owner, 20 Dec 2026): whatever an earlier build saved, it is the default
        breakDistance.timingOffsetMs = d.breakDistance.timingOffsetMs
        defaultScheme = try c.decodeIfPresent(Int.self, forKey: .defaultScheme) ?? d.defaultScheme
        defaultType = try c.decodeIfPresent(String.self, forKey: .defaultType) ?? d.defaultType
        weatherAutoFill = try c.decodeIfPresent(Bool.self, forKey: .weatherAutoFill) ?? d.weatherAutoFill
        unfinishedReminder = try c.decodeIfPresent(Bool.self, forKey: .unfinishedReminder) ?? d.unfinishedReminder
        roundAudio = try c.decodeIfPresent(Bool.self, forKey: .roundAudio) ?? d.roundAudio
        preferredInputID = try c.decodeIfPresent(String.self, forKey: .preferredInputID) ?? d.preferredInputID
    }

    static let store = settingsStore(in: .standard)

    /// Where the settings are kept in `defaults` (tests and demo mode give their own suite).
    static func settingsStore(in defaults: UserDefaults) -> CodableDefaults<AppSettings> {
        CodableDefaults(key: "settings.v1", fallback: AppSettings(), defaults: defaults)
    }
}

/// Small values that survive a relaunch: the round being recorded and the selected section.
enum AppState {
    static let currentRoundKey = "state.currentRoundID"
    static let sectionKey = "state.section"
    /// The version whose "What's new" was last shown, or kept on a fresh install (ADR-022). Erase all data keeps it.
    static let whatsNewSeenKey = "state.whatsNewSeen"
}

/// Round audio, the switch that saves what the microphone hears, is hidden (owner's decision, 19 Dec 2026): the
/// released app has no such switch and never saves audio, whatever an older version stored in the settings.
/// A debug build started with the argument `-roundAudio` still offers it, for the owner's own detector recordings.
public enum RoundAudio {
    /// Whether the Timer shows the switch and the timer may save audio.
    public static var isOffered: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-roundAudio")
        #else
        return false
        #endif
    }
}

/// The shot timer's tuning rows in Settings (thresholds, echo gap, shortest call, 2nd shot window, calibration,
/// call gate, reset) are hidden (owner's decision, 20 Dec 2026): Settings shows Arming only. The stored values
/// keep working as they are. A debug build started with the argument `-timerTuning` still shows the rows, for
/// the owner's own tuning on the range.
public enum TimerTuning {
    /// Whether Settings shows the tuning rows.
    public static var isOffered: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-timerTuning")
        #else
        return false
        #endif
    }
}

/// The Break distance section of Settings (the switch, timing offset, clay speed, shot speed, shot size) is hidden
/// (owner's decision, 20 Dec 2026). It is hidden from Settings only: the stored values keep working and break
/// distances show wherever they did. A debug build started with the argument `-breakSettings` still shows it.
public enum BreakSettingsSection {
    /// Whether Settings shows the section.
    public static var isOffered: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-breakSettings")
        #else
        return false
        #endif
    }
}
