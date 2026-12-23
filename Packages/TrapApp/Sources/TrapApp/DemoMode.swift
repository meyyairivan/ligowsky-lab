import Foundation
import ShotTimer
import TrapCore
import TrapData
import TrapPlatform

/// Demo mode (launch argument `-demo`): sample rounds in memory and a timer that never touches the microphone.
/// It opens on Home like the app, with no sign-in (ADR-021). In a debug build, `-profile` puts the kept sign-in gate
/// in front and opens on its Profile page, as right after signing in, and `-coachRequest` receives a coach's request
/// (the athlete's pop-up, which hangs on the gate). `-whatsNew` opens "What's new" as after an update. `-intro` plays
/// the logo's opening animation (ADR-029).
/// `-autoArm` sets Arming to Automatic (the default is "12 Seconds" on Record, ADR‑030), for the UI tests and
/// screenshots that time a target with one tap on Record.
/// `-store` (with `-uitest`) is for the App Store screenshots (`Scripts/store-screenshots.sh`): the scripted timer
/// reports the External microphone receiving, as at the range (owner, 11 Dec 2026), and leaves out the demo note.
/// For screenshots in CI, previews and review; nothing is written to the real store.
enum DemoMode {
    static var isOn: Bool { ProcessInfo.processInfo.arguments.contains("-demo") }
    /// The App Store screenshot run (`-store`).
    static var isStoreShots: Bool { isOn && ProcessInfo.processInfo.arguments.contains("-store") }

    /// Sample names. The App Store pictures show no real person or maker (owner, 14 Dec 2026).
    static var shooterName: String { isStoreShots ? "Shooter" : "Yugan" }
    static var gunName: String { isStoreShots ? "Trap Gun" : "Perazzi MX8" }
    static var ammoName: String { isStoreShots ? "24 g 7.5" : "RC4 Champion 24 g 7.5" }
    /// The logo's opening animation plays in the app, and in demo mode only with `-intro` (ADR-029), so screenshots
    /// and UI tests are not covered by it.
    static var playsIntro: Bool { !isOn || ProcessInfo.processInfo.arguments.contains("-intro") }
    /// The kept sign-in gate is wanted (debug builds only, `TrapAppRoot.showsGate`).
    static var wantsGate: Bool {
        let args = ProcessInfo.processInfo.arguments
        return isOn && (args.contains("-profile") || args.contains("-coachRequest"))
    }

    @MainActor
    static func makeApp() -> AppModel {
        var settings = AppSettings()
        settings.profile.name = shooterName
        settings.profile.weapon = gunName
        settings.profile.ammo = ammoName
        if ProcessInfo.processInfo.arguments.contains("-autoArm") { settings.timing.arming = .auto }
        let rounds = sampleRounds()
        let defaults = UserDefaults(suiteName: "demo") ?? .standard
        defaults.removePersistentDomain(forName: "demo")
        defaults.set(rounds.last?.id, forKey: AppState.currentRoundKey)
        // "What's new" only with `-whatsNew`. Written, not left out: on the simulator a suite whose domain was removed
        // still reads the device-wide domain of the same name, which the package tests write with Xcode's version.
        defaults.set(ProcessInfo.processInfo.arguments.contains("-whatsNew") ? "0.0.0" : AppInfo.version,
                     forKey: AppState.whatsNewSeenKey)
        return AppModel(repository: InMemoryRoundRepository(rounds), timer: DemoTimer(), settings: settings, defaults: defaults,
                        account: TrapAppRoot.showsGate ? account : nil, profileFirst: ProcessInfo.processInfo.arguments.contains("-profile"),
                        coaching: CoachingModel(received: ProcessInfo.processInfo.arguments.contains("-coachRequest")
                                                ? [CoachingModel.demoRequest(for: account)] : []),
                        finals: sampleFinals())
    }

    /// The account behind the demo gate (`-profile`, `-coachRequest`).
    static let account = Account(id: "demo", fullName: "Yugan", email: "demo@trapshoot.app", mobile: "",
                                 country: "AE", dateOfBirth: "1990-01-01", role: .athlete, requestedRole: nil,
                                 invitationCode: "", emailVerified: false, createdAt: "2026-10-01T08:00:00.000Z")

    /// One final for each way a final ends: 7th–8th, 5th–6th, 4th, Bronze, Silver, Gold (one a day, newest Gold).
    /// Three ranges, so Analysis can be filtered by range.
    static let ranges = ["Kongunadu (KRC)", "Dr. Karni Singh (DKSR)", "Moti Bagh (MBGC)"]

    static func sampleFinals(now: Date = Date()) -> [FinalsRound] {
        let plans: [(through: Int, lost: Set<Int>, gold: Bool?, start: Int)] = [
            (10, [1, 6, 8], nil, 8), (15, [3, 11], nil, 6), (20, [2, 13, 17], nil, 7),
            (25, [4, 19], nil, 2), (30, [7, 22], false, 5), (30, [12], true, 3)
        ]
        return plans.enumerated().map { k, p in
            var f = FinalsRound.new(now: now.addingTimeInterval(Double(k - plans.count) * 86_400))
            f.id = "demo-final-\(k)"; f.place = DemoMode.ranges[k % 3]; f.field = 1; f.scheme = k % 2 == 0 ? 2 : 7; f.startPosition = p.start
            f.shooter = shooterName; f.sessionId = SessionID.base(date: f.date, startTime: f.startTime, shooter: f.shooter)
            f.started = true
            while f.shot < p.through {
                f.record(hit: !p.lost.contains(f.shot))
                if f.pendingStage != nil, f.shot < p.through { f.continueFinal() }
            }
            if let g = p.gold { f.finishFinal(gold: g) } else { f.eliminate() }
            return f
        }
    }

    /// One final from position 7: through to target 20, out in 4th place.
    static func sampleFinal(now: Date = Date()) -> FinalsRound {
        var f = FinalsRound.new(now: now.addingTimeInterval(-86_400))
        f.id = "demo-final"; f.place = "Kongunadu (KRC)"; f.field = 1; f.scheme = 2; f.startPosition = 7
        f.shooter = shooterName; f.sessionId = SessionID.base(date: f.date, startTime: f.startTime, shooter: f.shooter)
        f.started = true
        for k in 0..<20 {
            f.record(hit: ![3, 12, 17].contains(k))
            if [10, 15].contains(f.shot) { f.continueFinal() }
        }
        f.eliminate()
        return f
    }

    /// 14 full rounds over the last weeks and one round in progress (12 of 25 targets), all obeying the station rule.
    static func sampleRounds(now: Date = Date()) -> [Round] {
        var rng = SeededRandom(seed: 20261022)
        // "12 Seconds" times (ADR‑031) from a generator of their own, so every other number of the demo rounds is
        // what it was: calls 2.6 to 8 s after the tap, and up to 2 s later for the lost targets.
        var readyRng = SeededRandom(seed: 20261209)
        var list: [Round] = []
        for k in 0..<15 {
            let day = now.addingTimeInterval(Double(k - 15) * 2 * 86_400)     // every other day, the last one today
            var r = Round.new(now: k == 14 ? now : day)
            r.id = "demo\(k)"
            r.startTime = k == 14 ? "09:30" : ["08:30", "09:00", "10:15", "16:40"][k % 4]
            r.shooter = shooterName
            r.sessionId = SessionID.base(date: r.date, startTime: r.startTime, shooter: r.shooter)
            r.place = DemoMode.ranges[k % 3]
            r.field = 1 + k % 4
            r.scheme = k % 5 == 4 ? 7 : 2
            r.type = [1, 3, 6, 8, 11].contains(k) ? "Competition" : "Training"     // 5 competition at every range, 10 training
            r.startStation = 1 + k % 5
            r.sky = Sky.allCases[k % 4].rawValue
            r.wind = Wind.allCases[k % 3].rawValue
            r.temperature = Double(24 + k % 9)
            r.humidity = Double(35 + (k * 7) % 30)
            r.weapon = gunName; r.ammo = ammoName
            // each station gets R, R, S, L, L in a shuffled order
            for s in 0..<Round.stationCount {
                let slots = (0..<Round.targetCount).filter { r.stationIndex(at: $0) == s }
                var dirs: [Direction] = [.right, .right, .straight, .left, .left]
                for i in stride(from: dirs.count - 1, to: 0, by: -1) { dirs.swapAt(i, rng.next(i + 1)) }
                for (n, i) in slots.enumerated() { r.directions[i] = dirs[n] }
            }
            let filled = k == 14 ? 12 : Round.targetCount
            let skill = 0.78 + Double(k) * 0.008
            for i in 0..<Round.targetCount {
                guard i < filled else { r.directions[i] = nil; continue }
                let hit = rng.unit() < skill, first = rng.unit() < 0.82
                r.results[i] = hit ? (first ? .hitFirst : .hitSecond) : .lost
                let t1 = 0.48 + rng.unit() * 0.24
                r.firstShot[i] = (t1 * 1000).rounded() / 1000
                if !(hit && first) { r.secondShot[i] = ((t1 + 0.28 + rng.unit() * 0.12) * 1000).rounded() / 1000 }
                r.callLevel[i] = (850 + rng.unit() * 100).rounded() / 10
                let u = readyRng.unit(), v = readyRng.unit()
                r.readyTime[i] = ((2.6 + u * 4.2 + (hit ? v * 1.2 : 0.8 + v * 2.4)) * 100).rounded() / 100
                r.timerMic[i] = ReferenceReceiver.shownName
            }
            list.append(r)
        }
        return list
    }
}

/// Deterministic numbers so every screenshot run shows the same rounds.
struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func unit() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 11) / Double(1 << 53)
    }
    mutating func next(_ upper: Int) -> Int { min(upper - 1, Int(unit() * Double(upper))) }
}

/// A timer for demo mode: lists an External microphone and the phone mic, never starts the microphone.
/// With the extra launch argument `-uitest` it is the scripted timer of the UI tests (docs/testing.md): Start reports
/// a started route, and every arm is answered 0.4 s later with a first shot at 612 ms and a target at 612 / 1034 ms,
/// so the Record flow can be driven end to end in the simulator without audio.
/// Observable like the real `TimerSession`, so a screen that reads `isRunning` follows it.
@Observable
@MainActor
final class DemoTimer: ShotTimerControlling {
    static var isScripted: Bool { ProcessInfo.processInfo.arguments.contains("-uitest") }
    var isRunning = false
    var isRecording = false
    var inputs = [AudioInput(id: "built-in", label: "iPhone Microphone", isExternal: false),
                  AudioInput(id: "usb-mic", label: "USB microphone", isExternal: true)]
    var route = AudioRoute.noInput
    var sampleRate: Double = 48_000
    var diagnostics = AudioDiagnostics()
    var voiceDb: Double?
    var peakDb: Double?
    var lastError: String?
    var lastNote: String?
    var lastRecordingURL: URL?
    var settings = TimerSettings()
    @ObservationIgnored var onEvent: ((TimerEvent) -> Void)?
    func start(input: AudioInput, record: Bool, sessionName: String) {
        if !DemoMode.isStoreShots {
            lastNote = "Demo mode: the microphone stays off."
            onEvent?(.note(lastNote ?? ""))
        }
        guard DemoTimer.isScripted else { return }
        isRunning = true
        route = AudioRoute(id: "usb-mic", label: "USB microphone", isExternal: true)
        if DemoMode.isStoreShots {
            diagnostics.label = route.label; diagnostics.portType = "AVAudioSessionPortUSBAudio"
            diagnostics.isExternal = true
            diagnostics.rate = sampleRate; diagnostics.hardwareRate = sampleRate
            diagnostics.channels = 2; diagnostics.flowing = true
            voiceDb = 62; peakDb = 71
        }
        onEvent?(.started(route: route, sampleRate: sampleRate, recording: nil))
    }
    func stop() {
        isRunning = false
        armToken += 1
    }
    func apply(_ settings: TimerSettings) { self.settings = settings }

    @ObservationIgnored private var armToken = 0
    func arm(beep: Bool, once: Bool) {
        guard DemoTimer.isScripted, isRunning else { return }
        armToken += 1
        let token = armToken
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard let self, self.isRunning, token == self.armToken else { return }
            self.onEvent?(.firstShot(ms: 612))
            self.onEvent?(.target(TimedTarget(firstMs: 612, secondMs: 1034, callDb: 91)))
        }
    }
    func disarm() { armToken += 1 }
    func refreshInputs() {}
    func recordingToShare() -> URL? { nil }
}
