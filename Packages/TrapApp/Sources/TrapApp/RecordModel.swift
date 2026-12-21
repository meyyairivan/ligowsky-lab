import Foundation
import Observation
import ShotTimer
import TrapCore
import TrapData
import TrapPlatform

/// The Record screen's model (and the microphone section of Settings). Owns the live `RoundSession`, saves after every entry, feeds timer results
/// into the round through `TimingFlow`, and keeps the flow and the detector in step (7.0.7 range flow, CLAUDE.md rule 6).
@MainActor
@Observable
final class RecordModel {
    private(set) var session: RoundSession
    private(set) var flow = TimingFlow()
    /// The last shot times shown on the readout, seconds, less the timing offset (ADR‑026).
    private(set) var readout: (first: Double, second: Double?)?
    /// One line of feedback under the entry (undo, NO TARGET, errors).
    private(set) var message: String?
    private(set) var error: DisplayError?
    /// Counts of rejected sounds since the timer started.
    private(set) var rejected: [RejectReason: Int] = [:]
    /// Set when the timer stopped because the app went to the background.
    private(set) var stoppedInBackground = false

    @ObservationIgnored let repository: RoundRepository
    @ObservationIgnored let timer: ShotTimerControlling
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private(set) var settings: AppSettings
    /// Time source for the 400 ms NO TARGET guard; tests move it forward.
    @ObservationIgnored var clock: () -> Date = Date.init
    /// Tap arming: ends the 12 s of listening after a tap (ADR‑030). Not the measurement: times come from the detector.
    @ObservationIgnored private var windowTask: Task<Void, Never>?
    @ObservationIgnored private var windowDeadline: Date?
    /// "12 Seconds" was tapped with the timer off: listen as soon as the timer has started (ADR‑030).
    @ObservationIgnored private var armWhenStarted = false
    /// "12 Seconds": tap to call of the target being timed, kept from its 1st shot until its times are placed (ADR‑031).
    @ObservationIgnored private var pendingReady: Double?

    init(repository: RoundRepository, timer: ShotTimerControlling, settings: AppSettings, defaults: UserDefaults = .standard) {
        self.repository = repository
        self.timer = timer
        self.settings = settings
        self.defaults = defaults
        // kill-and-resume: reopen the round that was being recorded
        let saved = defaults.string(forKey: AppState.currentRoundKey).flatMap { try? repository.fetch(id: $0) }
        session = RoundSession(round: saved ?? Round.new())
        flow.preferences = settings.timing
        flow.timingOffsetMs = settings.breakDistance.timingOffsetMs
        if saved == nil { session = RoundSession(round: freshRound()) }
        syncGate(force: true)
        timer.onEvent = { [weak self] e in self?.handle(e) }
    }

    var round: Round { session.round }
    var isTimerRunning: Bool { timer.isRunning }

    // MARK: rounds

    func apply(_ s: AppSettings) {
        settings = s
        flow.preferences = s.timing
        flow.timingOffsetMs = s.breakDistance.timingOffsetMs
        syncGate(force: true)
    }

    /// The call gate line in Settings → Microphone: "Call gate: 98 dB (athlete call 104 dB)."
    var gateStatus: String {
        CallGate.status(settings.timer, callLevels: round.callLevel, beep: false)
    }

    /// Hands the timer its settings with the gate in force for this round (7.0.7 `pushCfg`): the auto gate follows
    /// the athlete's call levels, so it is recomputed after every change to the round. Applied only when it moved.
    private func syncGate(force: Bool = false) {
        let s = CallGate.resolved(settings.timer, callLevels: round.callLevel, beep: false)
        if force || s != timer.settings { timer.apply(s) }
    }

    /// Starts a new round with the profile's gun and ammunition and the last round's scheme and type. The unfinished
    /// one stays saved in Rounds.
    func newRound() {
        session = RoundSession(round: freshRound())
        readout = nil; message = nil; error = nil
        persist()
        command(flow.changed(session, running: timer.isRunning))
    }

    /// Erase all data: a fresh round with the (now empty) profile, not saved until its first entry, and no round to
    /// reopen at the next launch.
    func reset() {
        session = RoundSession(round: freshRound())
        readout = nil; message = nil; error = nil
        defaults.removeObject(forKey: AppState.currentRoundKey)
        command(flow.changed(session, running: timer.isRunning))
    }

    /// Opens a saved round for editing on the Record screen.
    func open(id: String) {
        guard let r = try? repository.fetch(id: id) else { error = DisplayError("That round could not be opened."); return }
        session = RoundSession(round: r)
        readout = nil; message = nil
        defaults.set(r.id, forKey: AppState.currentRoundKey)
        command(flow.changed(session, running: timer.isRunning))
    }

    private func freshRound() -> Round {
        var r = (try? repository.makeRound(now: Date(), shooter: settings.profile.name)) ?? Round.new()
        r.shooter = settings.profile.name
        r.weapon = settings.profile.weapon; r.ammo = settings.profile.ammo
        let last = lastSetup()
        r.scheme = last.scheme; r.type = last.type
        r.appVersion = AppInfo.version
        return r
    }

    /// Scheme and type for a new round: those of the newest round in the store, so a new round starts like the one
    /// before it (owner's decision, 21 Dec 2026; Settings no longer has a "New rounds" section). With no round yet,
    /// or a value a new round cannot take, the scheme is `Schemes.defaultScheme` and the type "Training".
    private func lastSetup() -> (scheme: Int, type: String) {
        var setup = (scheme: Schemes.defaultScheme, type: "Training")
        guard let last = (try? repository.summaries(filter: RoundFilter(), limit: 1, offset: 0))?.first else { return setup }
        if Schemes.numbers.contains(last.scheme) { setup.scheme = last.scheme }
        if ["Training", "Competition"].contains(last.type) { setup.type = last.type }
        return setup
    }

    // MARK: setup

    func updateSetup(_ change: (inout Round) -> Void) {
        do { try session.updateSetup(change); error = nil; persist() } catch { show(error) }
    }

    /// SETUP → RECORDING. Says which fields are missing.
    func start() {
        do {
            try session.start(); error = nil; persist()
            command(flow.changed(session, running: timer.isRunning))
        } catch { show(error) }
    }

    func editSetup() { session.editSetup() }

    // MARK: entry

    /// A result can be entered only once the target has a direction (owner's decision, 15 Nov 2026);
    /// until then the result buttons are muted and a tap on one says so.
    var canEnterResult: Bool { round.directions[session.index] != nil }

    /// The amber tip beside the RESULT label when a result is tapped before the direction.
    static let directionFirst = "Select the direction first."
    /// Counts taps on a muted result button; the screen shows the tip, plays a warning haptic and hides the tip
    /// after a moment each time it changes.
    private(set) var directionHintTicket = 0
    /// Whether the tip is up; the screen also hides it once the target has a direction.
    private(set) var showsDirectionHint = false
    func hideDirectionHint() { showsDirectionHint = false }

    func record(direction: Direction? = nil, result: TargetResult? = nil) {
        if result != nil, direction == nil, !canEnterResult { directionHintTicket += 1; showsDirectionHint = true; return }
        if direction != nil { showsDirectionHint = false }
        do {
            let completed = try session.record(direction: direction, result: result)
            error = nil; message = completed ? "Round complete: \(round.score) of 25." : nil
            persist()
            command(flow.changed(session, running: timer.isRunning))
        } catch { show(error) }
    }

    func select(_ i: Int) {
        do { try session.select(target: i); error = nil; command(flow.changed(session, running: timer.isRunning)) } catch { show(error) }
    }
    func previous() { session.previous(); command(flow.changed(session, running: timer.isRunning)) }
    func next() { session.next(); command(flow.changed(session, running: timer.isRunning)) }

    func noTarget() {
        session.noTarget()
        readout = nil; error = nil
        persist()
        command(flow.noTarget(session, running: timer.isRunning, now: clock()))
        message = flow.status
    }

    func undo() {
        let index = session.undoStack.last?.index
        do {
            message = try session.undo(); error = nil
            persist()
            command(flow.undid(index: index ?? session.index, session, running: timer.isRunning))
        } catch { show(error) }
    }

    /// Skip: no time for the target on screen.
    func skip() {
        guard let i = flow.slot(session) else { return }
        session.skipTiming(at: i)
        command(flow.skipped(i))
    }

    /// Re-time T#: clear the time of the target on screen and time it again.
    func retime() {
        session.retime(at: session.index)
        readout = nil
        persist()
        command(flow.retime(session, running: timer.isRunning, now: clock()))
    }

    // MARK: timer

    func startTimer(input: AudioInput) {
        stoppedInBackground = false
        rejected = [:]
        timer.start(input: input, record: RoundAudio.isOffered && settings.roundAudio, sessionName: round.displayTitle.isEmpty ? "round" : round.displayTitle)
    }

    func stopTimer() {
        armWhenStarted = false
        timer.stop()
        flow.timerStopped()
    }

    /// Tap arming: the scorer taps "12 Seconds" when the athlete is ready; the timer listens for 12 s.
    /// With the timer off the tap starts it first (on the input chosen in Settings) and listens as soon as it runs
    /// (ADR‑030).
    func armTapped() {
        message = nil
        guard timer.isRunning else {
            armWhenStarted = true
            startTimerOnChosenInput()
            return
        }
        command(flow.arm(session, manual: true, running: true, now: clock()))
    }

    /// Starts the timer on the input chosen in Settings: "Check microphone" there, and "Start timer" on Record with
    /// automatic arming.
    func startTimerOnChosenInput() {
        message = nil
        if timer.inputs.isEmpty { timer.refreshInputs() }
        startTimer(input: chosenInput ?? .systemDefault)
    }

    /// The input picked in Settings, when it is plugged in.
    private var chosenInput: AudioInput? {
        let id = settings.preferredInputID
        return timer.inputs.first { $0.id == id }
    }

    /// Colour of the microphone in the "12 Seconds" button: the running timer's input, or the one it would start on.
    var usesExternalMicrophone: Bool {
        if timer.isRunning { return timer.route.isExternal }
        return chosenInput?.isExternal ?? timer.inputs.contains(where: \.isExternal)
    }

    /// Record shows "Start timer": automatic arming has no tap per target, so the timer is started once here.
    var showsStartTimer: Bool {
        flow.phase == .off && settings.timing.arming == .auto && session.hasStarted && flow.slot(session) != nil
    }

    /// Record shows "12 Seconds": the running timer waits for a tap, or (tap arming) the timer is off and the target
    /// on screen can take a time, so the tap starts it.
    var showsTwelveSeconds: Bool {
        if flow.phase == .idle { return true }
        return flow.phase == .off && settings.timing.arming == .tap && session.hasStarted && flow.slot(session) != nil
    }

    /// The 12 s after the tap are over. The window task calls it with its own deadline as `at`, so a wall clock
    /// that was set back in between cannot keep the timer listening; tests call it after moving `clock`.
    func listenWindowElapsed(at: Date? = nil) {
        let c = flow.windowClosed(session, now: at ?? clock())
        guard c != .none else { return }
        message = "No shot in 12 s. Tap 12 Seconds again."
        command(c)
    }

    /// A call-to-shot time as the screens show it: less the timing offset (ADR‑026).
    func shownTime(_ t: Double?) -> Double? { OffsetTime.of(t, offsetMs: settings.breakDistance.timingOffsetMs) }

    func handle(_ e: TimerEvent) {
        switch e {
        case .started:
            let tapped = armWhenStarted
            armWhenStarted = false
            command(flow.arm(session, manual: tapped, running: true, now: clock()))
        case .restarted:
            if flow.phase == .armed { command(flow.arm(session, running: true)) }
        case .firstShot(let ms):
            // The tap was 12 s before the deadline; the call was `ms` before this shot.
            pendingReady = nil
            if let until = flow.listenUntil {
                let tap = until.addingTimeInterval(-TimingPreferences.listenWindow)
                pendingReady = TwelveSeconds.readyTime(tapToShot: clock().timeIntervalSince(tap), callToShot: ms / 1000)
            }
            flow.firstShot(ms: ms, session, now: clock())
            readout = shownTime(ms / 1000).map { ($0, nil) }
        case .target(let t):
            let (placement, cmd) = flow.target(firstMs: t.firstMs, secondMs: t.secondMs, callDb: t.callDb, session, now: clock())
            command(cmd)
            let ready = pendingReady
            pendingReady = nil
            guard let p = placement else { return }
            session.recordTiming(at: p.index, firstShot: p.firstShot, secondShot: p.secondShot, callLevel: p.callLevel, readyTime: ready,
                                 mic: timer.route.shownName)
            readout = shownTime(p.firstShot).map { ($0, shownTime(p.secondShot)) }
            persist()
            command(flow.afterTiming(placed: p.index, session))
        case .rejected(let r):
            rejected[r, default: 0] += 1
        case .error(let m):
            armWhenStarted = false
            flow.timerStopped()
            error = DisplayError(m)
        default:
            break
        }
    }

    /// Every change on the Record screen ends here, so the gate is brought up to date before the detector is armed.
    private func command(_ c: TimerCommand) {
        syncGate()
        switch c {
        case .none: break
        case .disarm: timer.disarm()
        case .arm(let beep, let once): timer.arm(beep: beep, once: once)
        }
        scheduleListenWindow()
    }

    /// Keeps one sleeping task in step with the flow's deadline.
    private func scheduleListenWindow() {
        guard flow.listenUntil != windowDeadline else { return }
        windowTask?.cancel(); windowTask = nil
        windowDeadline = flow.listenUntil
        guard let until = windowDeadline else { return }
        let wait = max(0, until.timeIntervalSince(clock()))
        windowTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled, let self, self.windowDeadline == until else { return }
            self.listenWindowElapsed(at: until)
        }
    }

    // MARK: lifecycle

    /// Background: stop timing, keep the round (ADR-010).
    func enteredBackground() {
        persist()
        if timer.isRunning { stopTimer(); stoppedInBackground = true }
    }

    func acknowledgeBackgroundStop() { stoppedInBackground = false }

    // MARK: saving

    /// Autosave after every entry. Saves a sanitised copy; the screen keeps what the shooter typed.
    func persist() {
        do {
            try repository.save(Validation.sanitized(session.round))
            defaults.set(session.round.id, forKey: AppState.currentRoundKey)
        } catch {
            show(error)
        }
    }

    private func show(_ e: Error) { error = DisplayError(any: e) }
}
