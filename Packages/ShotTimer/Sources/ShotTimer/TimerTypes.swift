import AVFoundation
import Foundation

/// Timer settings as the shooter sets them (Timer tab > Timer settings). Same keys as the 7.x page config.
public struct TimerSettings: Equatable, Codable, Sendable {
    /// Call threshold, dB.
    public var callDb: Double = 85
    /// Shot threshold, dB.
    public var shotDb: Double = 112
    /// Shortest gap between two shots, ms.
    public var echoMs: Double = 120
    /// dB SPL at digital full scale (calibration).
    public var offset: Double = 120
    /// Shortest call, ms.
    public var minCallMs: Double = 80
    /// Window for a 2nd shot after the 1st, ms.
    public var secondWinMs: Double = 1000
    /// The gate handed to the detector: calls quieter than this are ignored. With `gateMode` fixed it is the shooter's
    /// value; with auto, `CallGate.resolved` fills it in from the round before the settings reach the timer.
    public var gateDb: Double?
    /// How the call gate is set. Auto is the 7.0.7 default.
    public var gateMode: CallGateMode = .auto
    /// Auto gate: dB below the athlete's median call (7.0.7 "Gate margin", 3 to 15).
    public var gateMargin: Double = 6
    public init() {}

    /// Call gate setting.
    public enum CallGateMode: String, Codable, CaseIterable, Sendable {
        /// Learns the athlete's call from the round (`CallGate`).
        case auto
        /// The shooter's own value in `gateDb`.
        case fixed
        /// No gate.
        case off
    }

    private enum CodingKeys: String, CodingKey { case callDb, shotDb, echoMs, offset, minCallMs, secondWinMs, gateDb, gateMode, gateMargin }

    /// Tolerant: settings saved before the auto gate load with it on, or as fixed when they held a gate value.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = TimerSettings()
        callDb = try c.decodeIfPresent(Double.self, forKey: .callDb) ?? d.callDb
        shotDb = try c.decodeIfPresent(Double.self, forKey: .shotDb) ?? d.shotDb
        echoMs = try c.decodeIfPresent(Double.self, forKey: .echoMs) ?? d.echoMs
        offset = try c.decodeIfPresent(Double.self, forKey: .offset) ?? d.offset
        minCallMs = try c.decodeIfPresent(Double.self, forKey: .minCallMs) ?? d.minCallMs
        secondWinMs = try c.decodeIfPresent(Double.self, forKey: .secondWinMs) ?? d.secondWinMs
        gateDb = try c.decodeIfPresent(Double.self, forKey: .gateDb)
        gateMode = try c.decodeIfPresent(CallGateMode.self, forKey: .gateMode) ?? (gateDb == nil ? .auto : .fixed)
        gateMargin = try c.decodeIfPresent(Double.self, forKey: .gateMargin) ?? d.gateMargin
    }

    var detectorConfig: AudioDetector.Config {
        var c = AudioDetector.Config()
        c.callDb = callDb; c.shotDb = shotDb; c.echoMs = echoMs; c.offset = offset
        c.minCallMs = minCallMs; c.secondWinMs = secondWinMs; c.gateDb = gateDb
        return c
    }
}

/// The receiver the timer is tuned and tested with: an External microphone, transmitter on the shooter, receiver plugged into
/// the iPhone. Recognised by its port name, which iOS takes from the receiver ("mic …"); the exact name is checked on a
/// device in Phase 4. Preference lives here and in `TimerSession`, never in `AudioDetector`.
public enum ReferenceReceiver {
    /// What the app calls any external input, on screen and in the round's data: no maker's or product's name is
    /// shown or saved (owner's decision, 19 Dec 2026). The port name is used only to recognise the receiver.
    public static let shownName = "External microphone"

    /// True for an external input whose port name contains "mic", in any case.
    public static func matches(label: String, isExternal: Bool) -> Bool {
        isExternal && label.range(of: "mic", options: .caseInsensitive) != nil
    }

    /// The input id to hand the detector. An input the shooter picked is always honoured. Under System default a
    /// connected External microphone wins over other external inputs; with none, "" keeps the detector's own rule
    /// (first external input, else the phone mic).
    public static func inputID(for choice: AudioInput, among inputs: [AudioInput]) -> String {
        guard choice.id.isEmpty else { return choice.id }
        return inputs.first(where: \.isReferenceReceiver)?.id ?? ""
    }
}

/// A microphone or receiver the session can use.
public struct AudioInput: Equatable, Identifiable, Sendable {
    public let id: String
    public let label: String
    /// True for anything but the built‑in microphone (external microphone, Lark, wired).
    public let isExternal: Bool
    public init(id: String, label: String, isExternal: Bool) { self.id = id; self.label = label; self.isExternal = isExternal }
    /// The External microphone (`ReferenceReceiver`).
    public var isReferenceReceiver: Bool { ReferenceReceiver.matches(label: label, isExternal: isExternal) }
    /// The name to show: an external input is "External microphone", whatever it calls itself.
    public var shownName: String { isExternal ? ReferenceReceiver.shownName : label }
    /// "System default": a plugged‑in External microphone first, then any other receiver, then the phone mic.
    public static let systemDefault = AudioInput(id: "", label: "System default", isExternal: false)
}

/// The input currently carrying audio.
public struct AudioRoute: Equatable, Sendable {
    public let id: String
    public let label: String
    public let isExternal: Bool
    public init(id: String, label: String, isExternal: Bool) { self.id = id; self.label = label; self.isExternal = isExternal }
    /// The External microphone (`ReferenceReceiver`).
    public var isReferenceReceiver: Bool { ReferenceReceiver.matches(label: label, isExternal: isExternal) }
    /// The name to show and to save with a target: an external input is "External microphone".
    public var shownName: String { isExternal ? ReferenceReceiver.shownName : label }
    public static let noInput = AudioRoute(id: "", label: "No input", isExternal: false)
}

/// Why a sound was not counted.
public enum RejectReason: String, Sendable {
    case noCall = "nocall", click, quietCall = "quiet", loudVoice = "loudvoice"
    public var text: String {
        switch self {
        case .noCall: return "Shot with no call before it"
        case .click: return "Click, too short for a call"
        case .quietCall: return "Call below gate (next shooter)"
        case .loudVoice: return "Loud sound without shot character"
        }
    }
}

/// The audio check line on the Timer tab.
public struct AudioDiagnostics: Equatable, Sendable {
    public var label = "No input"
    public var portType = ""
    public var hardwareRate: Double = 0
    public var rate: Double = 0
    public var channels = 0
    public var activeChannel = 1
    public var buffers = 0
    public var flowing = false
    public var restarts = 0
    /// The input is the External microphone.
    public var isReferenceReceiver = false
    /// The input is not the phone's own microphone.
    public var isExternal = false
    public init() {}

    /// The audio check line, worded as the 7.0.7 page's `diag` handler, with an external input named without its maker:
    /// "Audio in: External microphone (USBAudio) · 48 kHz · 2 ch, using ch 1 · receiving".
    public var line: String {
        let kind = portType.hasPrefix("AVAudioSessionPort") ? String(portType.dropFirst("AVAudioSessionPort".count)) : portType
        let name = isExternal || isReferenceReceiver ? ReferenceReceiver.shownName : (label.isEmpty ? "input" : label)
        let khz = (rate / 100).rounded() / 10                     // Math.round(rate / 100) / 10
        let rateText = khz == khz.rounded() ? String(Int(khz)) : String(khz)
        return "Audio in: " + name + (kind.isEmpty ? "" : " (\(kind))") + " · \(rateText) kHz · \(channels) ch"
            + (channels > 1 ? ", using ch \(activeChannel)" : "") + " · " + (flowing ? "receiving" : "NO AUDIO")
            + (restarts > 0 ? " · restarted \(restarts)x" : "")
    }
}

/// Result of one timed target.
public struct TimedTarget: Equatable, Sendable {
    /// Call to 1st shot, ms.
    public let firstMs: Double
    /// Call to 2nd shot, ms, when fired inside the window.
    public let secondMs: Double?
    /// Call peak, dB.
    public let callDb: Double?
    public init(firstMs: Double, secondMs: Double?, callDb: Double?) { self.firstMs = firstMs; self.secondMs = secondMs; self.callDb = callDb }
}

/// Everything the session reports, in the order the page received it from MicBridge.
public enum TimerEvent: Equatable, Sendable {
    case started(route: AudioRoute, sampleRate: Double, recording: String?)
    case inputs([AudioInput])
    case route(AudioRoute)
    case restarted(route: AudioRoute, sampleRate: Double, reason: String)
    case error(String)
    case note(String)
    case firstShot(ms: Double)
    case target(TimedTarget)
    case rejected(RejectReason)
    case level(voiceDb: Double?, peakDb: Double?)
    case diagnostics(AudioDiagnostics)
    case recordingSaved(name: String, seconds: Double, megabytes: Double)
}

/// Everything a screen needs from a shot timer. `TimerSession` is the real one; a scripted timer for previews and
/// UI tests conforms too, so no screen ever downcasts.
@MainActor
public protocol ShotTimerControlling: AnyObject {
    var isRunning: Bool { get }
    var isRecording: Bool { get }
    var inputs: [AudioInput] { get }
    var route: AudioRoute { get }
    var sampleRate: Double { get }
    var diagnostics: AudioDiagnostics { get }
    var voiceDb: Double? { get }
    var peakDb: Double? { get }
    var lastError: String? { get }
    var lastNote: String? { get }
    var lastRecordingURL: URL? { get }
    var settings: TimerSettings { get }
    /// Every event, in order.
    var onEvent: ((TimerEvent) -> Void)? { get set }
    func start(input: AudioInput, record: Bool, sessionName: String)
    func stop()
    func apply(_ settings: TimerSettings)
    func arm(beep: Bool, once: Bool)
    func disarm()
    func refreshInputs()
    func recordingToShare() -> URL?
}

/// The parts of `AudioDetector` the session uses. The real detector conforms by extension; tests inject a fake.
protocol ShotDetecting: AnyObject {
    var onFirstShot: ((Double) -> Void)? { get set }
    var onTarget: ((Double, Double?, Double?) -> Void)? { get set }
    var onReject: ((AudioDetector.Reject) -> Void)? { get set }
    var onLevel: ((Double, Double) -> Void)? { get set }
    var tap: ((AVAudioPCMBuffer, Int) -> Void)? { get set }
    var sr: Double { get }
    var inputChannels: Int { get }
    var activeChannel: Int { get }
    var engineForNotifications: AVAudioEngine { get }
    func setConfig(_ c: AudioDetector.Config)
    func start(preferredInput: String) throws
    func rebuild() throws
    func stop()
    func arm(beep: Bool, once: Bool)
    func disarm()
    func bufferCount() -> Int
}
extension AudioDetector: ShotDetecting {}

/// The parts of `RoundRecorder` the session uses.
protocol RoundRecording: AnyObject {
    var isRecording: Bool { get }
    var sampleRate: Double { get }
    func begin(name: String, sampleRate: Double, meta: [String: Any]) throws -> URL
    func append(_ buffer: AVAudioPCMBuffer, channel: Int)
    func finish(_ done: @escaping (URL?, Double, Double) -> Void)
}
extension RoundRecorder: RoundRecording {}
