import XCTest
import ShotTimer
import TrapCore
import TrapData
@testable import TrapApp

/// A timer driven by the test: records what the model asked of it and lets the test send events.
@MainActor
final class ScriptedTimer: ShotTimerControlling {
    var isRunning = false
    var isRecording = false
    var inputs: [AudioInput] = []
    var route = AudioRoute(id: "ext-mic", label: "External microphone", isExternal: true)
    var sampleRate: Double = 48_000
    var diagnostics = AudioDiagnostics()
    var voiceDb: Double?
    var peakDb: Double?
    var lastError: String?
    var lastNote: String?
    var lastRecordingURL: URL?
    var settings = TimerSettings()
    var onEvent: ((TimerEvent) -> Void)?
    var commands: [String] = []

    func start(input: AudioInput, record: Bool, sessionName: String) {
        isRunning = true
        onEvent?(.started(route: route, sampleRate: sampleRate, recording: nil))
    }
    func stop() { isRunning = false; commands.append("stop") }
    func apply(_ settings: TimerSettings) { self.settings = settings }
    func arm(beep: Bool, once: Bool) { commands.append(beep ? "beep" : once ? "arm-once" : "arm") }
    func disarm() { commands.append("disarm") }
    func refreshInputs() {}
    func recordingToShare() -> URL? { nil }
    func send(_ e: TimerEvent) { onEvent?(e) }
}

@MainActor
final class RecordFlowTests: XCTestCase {
    /// `arming` is Automatic unless a test asks for the default: the 7.0.7 range flow these tests follow arms by itself.
    private func makeModel(repo: InMemoryRoundRepository? = nil, defaults: UserDefaults? = nil, arming: TimingPreferences.Arming = .auto) -> (RecordModel, ScriptedTimer, UserDefaults) {
        let repo = repo ?? InMemoryRoundRepository()          // built here, on the main actor, not in a default argument
        let d = defaults ?? UserDefaults(suiteName: "test-\(UUID().uuidString)")!
        let timer = ScriptedTimer()
        var s = AppSettings(); s.profile.name = "Mohammad Tajudeen"
        s.timing.arming = arming
        return (RecordModel(repository: repo, timer: timer, settings: s, defaults: d), timer, d)
    }

    private func fillSetup(_ m: RecordModel) {
        m.updateSetup { r in r.place = "Al Ain"; r.field = 2; r.sky = "sun"; r.temperature = 31; r.humidity = 40 }
    }

    /// Owner's decision, 21 Dec 2026: Settings has no "New rounds" section; a new round starts like the one before it.
    func testANewRoundTakesTheSchemeAndTypeOfTheRoundBeforeIt() {
        let repo = InMemoryRoundRepository()
        let (m, _, d) = makeModel(repo: repo)
        XCTAssertEqual(m.round.scheme, Schemes.defaultScheme)     // no round yet
        XCTAssertEqual(m.round.type, "Training")
        m.newRound()
        m.updateSetup { $0.scheme = 7; $0.type = "Competition" }
        m.newRound()
        XCTAssertEqual(m.round.scheme, 7)
        XCTAssertEqual(m.round.type, "Competition")
        // a saved Settings value is ignored
        var s = AppSettings(); s.defaultScheme = 4; s.defaultType = "Training"
        d.removeObject(forKey: AppState.currentRoundKey)
        let next = RecordModel(repository: repo, timer: ScriptedTimer(), settings: s, defaults: d)
        XCTAssertEqual(next.round.scheme, 7)
        XCTAssertEqual(next.round.type, "Competition")
    }

    func testStartNeedsTheRangeData() {
        let (m, _, _) = makeModel()
        m.start()
        XCTAssertEqual(m.session.phase, .setup)
        XCTAssertEqual(m.error?.message, "Enter Range, Field before you start.")
        fillSetup(m); m.start()
        XCTAssertEqual(m.session.phase, .recording)
        XCTAssertNil(m.error)
        XCTAssertTrue(m.round.sessionId.hasSuffix("-MT"))
    }

    func testResultWaitsForTheDirection() {
        let (m, _, _) = makeModel()
        fillSetup(m); m.start()
        XCTAssertFalse(m.canEnterResult)
        m.record(result: .hitFirst)
        XCTAssertNil(m.round.results[0])
        XCTAssertEqual(m.session.index, 0)
        XCTAssertTrue(m.showsDirectionHint)
        XCTAssertEqual(m.directionHintTicket, 1)
        XCTAssertNil(m.message)                                   // the tip, not the message line under the buttons
        m.record(direction: .right)
        XCTAssertTrue(m.canEnterResult)
        XCTAssertFalse(m.showsDirectionHint)
        m.record(result: .hitFirst)
        XCTAssertEqual(m.round.results[0], .hitFirst)
        XCTAssertEqual(m.session.index, 1)
        XCTAssertFalse(m.canEnterResult)
    }

    /// 7.0.7 auto call gate: after 3 timed targets the detector gets the athlete's median call minus 6 dB, so the next
    /// shooter's quieter call is rejected; it follows undo and is off with a beep start.
    func testAutoCallGateLearnsTheAthletesCall() {
        let (m, timer, _) = makeModel()
        fillSetup(m); m.start()
        m.startTimer(input: .systemDefault)
        XCTAssertNil(timer.settings.gateDb)
        XCTAssertEqual(m.gateStatus, "Call gate starts after 3 timed targets.")
        for db in [104.0, 101, 106] {
            timer.send(.firstShot(ms: 600))
            timer.send(.target(TimedTarget(firstMs: 600, secondMs: nil, callDb: db)))
            m.record(direction: .right, result: .hitFirst)
        }
        XCTAssertEqual(timer.settings.gateDb, 98)                        // median 104 − 6
        XCTAssertEqual(m.gateStatus, "Call gate: 98 dB (athlete call 104 dB).")

        timer.send(.rejected(.quietCall))
        XCTAssertEqual(m.rejected[.quietCall], 1)
        XCTAssertEqual(RejectReason.quietCall.text, "Call below gate (next shooter)")

        m.undo(); m.undo()                                               // entry, then the time of target 3
        XCTAssertNil(m.round.callLevel[2])
        XCTAssertNil(timer.settings.gateDb, "back under 3 call levels: no gate")

        // a beep start left in older settings changes nothing: there is no beep start (ADR-036)
        let before = m.gateStatus
        var s = m.settings; s.timing.startSignal = .beep
        m.apply(s)
        XCTAssertEqual(m.gateStatus, before)
        XCTAssertNotEqual(m.gateStatus, "Call gate off.")
    }

    func testRangeFlowTimesEntersAndArmsTheNextTarget() {
        let (m, timer, _) = makeModel()
        fillSetup(m); m.start()
        m.startTimer(input: .systemDefault)
        XCTAssertEqual(m.flow.phase, .armed)
        XCTAssertEqual(m.flow.status, "Target 1 · Station 1. Listening for the call.")
        XCTAssertEqual(timer.commands.last, "arm")

        timer.send(.firstShot(ms: 612.7))
        XCTAssertEqual(m.flow.phase, .timing)
        // shown less the timing offset, 149 ms after the call (ADR-026); stored as measured from the call
        XCTAssertEqual(m.flow.status, "Target 1: 1st shot 0.464 s. Waiting for a 2nd shot.")
        timer.send(.target(TimedTarget(firstMs: 612.7, secondMs: 1034.0, callDb: 91.24)))
        XCTAssertEqual(m.round.firstShot[0], 0.613)
        XCTAssertEqual(m.round.secondShot[0], 1.034)
        XCTAssertEqual(m.readout?.first ?? 0, 0.464, accuracy: 1e-9)
        XCTAssertEqual(m.readout?.second ?? 0, 0.885, accuracy: 1e-9)
        XCTAssertEqual(m.flow.status, "Target 1: 0.464 s, 2nd 0.885 s. Enter direction and result.")
        XCTAssertEqual(m.round.callLevel[0], 91.2)
        XCTAssertEqual(m.round.timerMic[0], "External microphone", "saved without the maker's name")
        XCTAssertEqual(m.flow.phase, .entry)
        XCTAssertEqual(timer.commands.last, "disarm")

        // a shot while the result is being entered is not counted
        timer.send(.target(TimedTarget(firstMs: 480, secondMs: nil, callDb: nil)))
        XCTAssertEqual(m.round.firstShot[0], 0.613)
        XCTAssertNil(m.round.firstShot[1])
        XCTAssertEqual(m.flow.phase, .entry)

        m.record(direction: .right, result: .hitFirst)
        XCTAssertEqual(m.session.index, 1)
        XCTAssertEqual(m.flow.phase, .armed)
        XCTAssertEqual(m.flow.status, "Target 2 · Station 2. Listening for the call.")
        XCTAssertEqual(timer.commands.last, "arm")
    }

    func testNoTargetSkipRetimeAndUndo() {
        let (m, timer, _) = makeModel()
        fillSetup(m); m.start(); m.startTimer(input: .systemDefault)
        timer.send(.target(TimedTarget(firstMs: 700, secondMs: nil, callDb: 88)))
        XCTAssertEqual(m.round.firstShot[0], 0.7)

        m.noTarget()
        XCTAssertNil(m.round.firstShot[0], "NO TARGET clears the target")
        XCTAssertEqual(m.round.noTarget[0], 1)
        XCTAssertEqual(m.flow.phase, .armed, "re-armed for the same target")
        XCTAssertTrue(m.flow.status.hasPrefix("No target. Target 1 stays at station 1. Timer reset."))
        m.undo()
        XCTAssertEqual(m.round.firstShot[0], 0.7, "undo puts the time back")
        XCTAssertEqual(m.round.noTarget[0], 0)

        m.record(direction: .left, result: .lost)            // target 1 done, on to target 2
        m.skip()
        XCTAssertTrue(m.session.skipped.contains(1))
        XCTAssertEqual(m.flow.phase, .entry)
        XCTAssertEqual(timer.commands.last, "disarm")
        m.record(direction: .straight, result: .hitSecond)
        XCTAssertEqual(m.session.index, 2)

        m.select(0)
        XCTAssertEqual(m.flow.phase, .review)
        m.clock = { Date().addingTimeInterval(1) }             // the range moves on: past the 400 ms NO TARGET guard
        m.retime()
        XCTAssertNil(m.round.firstShot[0])
        XCTAssertEqual(m.flow.phase, .armed, "a complete target can be timed again")
        timer.send(.target(TimedTarget(firstMs: 655.4, secondMs: nil, callDb: nil)))
        XCTAssertEqual(m.round.firstShot[0], 0.655)
        XCTAssertEqual(m.round.results[0], .lost, "re-timing keeps the result")
    }

    func testEventsRightAfterNoTargetAreDropped() {
        let (m, timer, _) = makeModel()
        fillSetup(m); m.start(); m.startTimer(input: .systemDefault)
        m.noTarget()
        timer.send(.target(TimedTarget(firstMs: 640, secondMs: nil, callDb: nil)))
        XCTAssertNil(m.round.firstShot[0], "within 400 ms the shot belongs to the cleared clay")
        m.clock = { Date().addingTimeInterval(1) }
        timer.send(.target(TimedTarget(firstMs: 640, secondMs: nil, callDb: nil)))
        XCTAssertEqual(m.round.firstShot[0], 0.64)
    }

    func testTapArmingAndBeep() {
        let (m, timer, _) = makeModel()
        var s = m.settings; s.timing.arming = .tap; m.apply(s)
        fillSetup(m); m.start(); m.startTimer(input: .systemDefault)
        XCTAssertEqual(m.flow.phase, .idle)
        XCTAssertEqual(timer.commands.last, "disarm")
        m.armTapped()
        XCTAssertEqual(timer.commands.last, "arm-once")
        s.timing.startSignal = .beep; m.apply(s)                 // from older settings: ignored (ADR-036)
        m.armTapped()
        XCTAssertEqual(timer.commands.last, "arm-once")
        XCTAssertFalse(timer.commands.contains("beep"))
    }

    /// ADR‑030: "12 Seconds" is the default, the timer listens for 12 s after the tap, and a round is shot with one
    /// tap per target.
    func testTwelveSecondsIsTheDefaultAndListensForTwelveSeconds() {
        XCTAssertEqual(AppSettings().timing.arming, .tap)
        XCTAssertEqual(TimingPreferences.listenWindow, 12)
        let (m, timer, _) = makeModel(arming: AppSettings().timing.arming)
        let t0 = Date(timeIntervalSince1970: 1_000)
        m.clock = { t0 }
        fillSetup(m); m.start(); m.startTimer(input: .systemDefault)
        XCTAssertEqual(m.flow.phase, .idle, "Start timer does not listen yet")
        XCTAssertEqual(timer.commands.last, "disarm")

        // tap, nothing heard: after 11.9 s still listening, after 12 s back to the button
        m.armTapped()
        XCTAssertEqual(m.flow.phase, .armed)
        XCTAssertEqual(timer.commands.last, "arm-once")
        XCTAssertEqual(m.flow.listenUntil, t0.addingTimeInterval(12))
        m.clock = { t0.addingTimeInterval(11.9) }
        m.listenWindowElapsed()
        XCTAssertEqual(m.flow.phase, .armed, "11.9 s: still listening")
        m.clock = { t0.addingTimeInterval(12) }
        m.listenWindowElapsed()
        XCTAssertEqual(m.flow.phase, .idle, "12 s without a shot: stop listening")
        XCTAssertEqual(timer.commands.last, "disarm")
        XCTAssertNil(m.flow.listenUntil)
        XCTAssertEqual(m.message, "No shot in 12 s. Tap 12 Seconds again.")
        XCTAssertNil(m.round.firstShot[0])

        // tap again, 1st shot at 5 s: the window no longer applies while the target is timed
        let t1 = t0.addingTimeInterval(20)
        m.clock = { t1 }
        m.armTapped()
        XCTAssertNil(m.message)
        m.clock = { t1.addingTimeInterval(5) }
        timer.send(.firstShot(ms: 590))
        XCTAssertEqual(m.flow.phase, .timing)
        XCTAssertNil(m.flow.listenUntil)
        m.clock = { t1.addingTimeInterval(30) }
        m.listenWindowElapsed()
        XCTAssertEqual(m.flow.phase, .timing, "a target being timed is not cut off")
        timer.send(.target(TimedTarget(firstMs: 590, secondMs: nil, callDb: nil)))
        XCTAssertEqual(m.round.firstShot[0], 0.59)
        XCTAssertEqual(m.flow.phase, .entry)

        // direction and result: the next target waits for its own tap
        m.record(direction: .right, result: .hitFirst)
        XCTAssertEqual(m.session.index, 1)
        XCTAssertEqual(m.flow.phase, .idle)
        XCTAssertEqual(timer.commands.last, "disarm")
    }

    /// ADR‑030: with the timer off, "12 Seconds" starts it and listens at once; no visit to the Timer screen.
    func testTwelveSecondsStartsTheTimerByItself() {
        let (m, timer, _) = makeModel(arming: .tap)
        XCTAssertFalse(m.showsTwelveSeconds, "not before the round is started")
        fillSetup(m); m.start()
        XCTAssertFalse(timer.isRunning)
        XCTAssertTrue(m.showsTwelveSeconds, "timer off, target 1 can take a time")

        m.armTapped()
        XCTAssertTrue(timer.isRunning, "the tap started the timer")
        XCTAssertEqual(m.flow.phase, .armed, "and it listens at once")
        XCTAssertEqual(timer.commands.last, "arm-once")
        XCTAssertNotNil(m.flow.listenUntil)
        XCTAssertFalse(m.showsTwelveSeconds)

        // the next target: the timer is running, the tap only arms
        timer.send(.target(TimedTarget(firstMs: 590, secondMs: nil, callDb: nil)))
        m.record(direction: .right, result: .hitFirst)
        XCTAssertEqual(m.flow.phase, .idle)
        XCTAssertTrue(m.showsTwelveSeconds)

        // stopped (as after the background): the button is still there and starts it again
        m.stopTimer()
        XCTAssertEqual(m.flow.phase, .off)
        XCTAssertTrue(m.showsTwelveSeconds)
        m.armTapped()
        XCTAssertTrue(timer.isRunning)
        XCTAssertEqual(m.flow.phase, .armed)

        // Start timer on the Timer screen does not listen by itself
        m.stopTimer()
        m.startTimer(input: .systemDefault)
        XCTAssertEqual(m.flow.phase, .idle)

        // Automatic arming: no "12 Seconds" while the timer is off
        let (a, _, _) = makeModel()
        fillSetup(a); a.start()
        XCTAssertFalse(a.showsTwelveSeconds)
    }

    /// ADR‑031: a target armed with a tap keeps the time from the tap to the call, for the 12 Seconds report.
    func testTwelveSecondsSavesTheTapToCallTime() {
        let (m, timer, _) = makeModel(arming: .tap)
        let t0 = Date(timeIntervalSince1970: 2_000)
        m.clock = { t0 }
        fillSetup(m); m.start()
        m.armTapped()                                            // the tap, at t0
        m.clock = { t0.addingTimeInterval(5.234) }               // the 1st shot is heard 5.234 s later,
        timer.send(.firstShot(ms: 612))                          // 0.612 s after the call
        timer.send(.target(TimedTarget(firstMs: 612, secondMs: nil, callDb: 91)))
        XCTAssertEqual(m.round.firstShot[0], 0.612)
        XCTAssertEqual(m.round.readyTime[0], 4.62, "5.234 − 0.612, to two decimals")
        m.record(direction: .right, result: .hitFirst)
        XCTAssertEqual(TwelveSeconds.report([m.round]).targets, 1)

        // Re-time clears it; the new tap gives a new time
        m.select(0); m.retime()
        XCTAssertNil(m.round.readyTime[0])
        m.clock = { t0.addingTimeInterval(8.0) }                 // Re-time was the tap, 5.234 s after t0
        timer.send(.firstShot(ms: 600)); timer.send(.target(TimedTarget(firstMs: 600, secondMs: nil, callDb: nil)))
        XCTAssertEqual(m.round.readyTime[0]!, 2.17, accuracy: 1e-9)

        // Automatic arming has no such time
        let (a, aTimer, _) = makeModel()
        fillSetup(a); a.start(); a.startTimer(input: .systemDefault)
        aTimer.send(.firstShot(ms: 612)); aTimer.send(.target(TimedTarget(firstMs: 612, secondMs: nil, callDb: nil)))
        XCTAssertEqual(a.round.firstShot[0], 0.612)
        XCTAssertNil(a.round.readyTime[0])
    }

    /// Automatic arming has no time limit, also for Re-time.
    func testAutomaticArmingHasNoWindow() {
        let (m, timer, _) = makeModel()
        fillSetup(m); m.start(); m.startTimer(input: .systemDefault)
        XCTAssertEqual(m.flow.phase, .armed)
        XCTAssertNil(m.flow.listenUntil)
        m.clock = { Date().addingTimeInterval(60) }
        m.listenWindowElapsed()
        XCTAssertEqual(m.flow.phase, .armed)
        XCTAssertEqual(timer.commands.last, "arm")
    }

    func testKillAndResumeReopensTheRound() {
        let repo = InMemoryRoundRepository()
        let (m, timer, d) = makeModel(repo: repo)
        fillSetup(m); m.start(); m.startTimer(input: .systemDefault)
        timer.send(.target(TimedTarget(firstMs: 590, secondMs: nil, callDb: nil)))
        m.record(direction: .right, result: .hitFirst)
        let id = m.round.id

        let (again, _, _) = makeModel(repo: repo, defaults: d)
        XCTAssertEqual(again.round.id, id)
        XCTAssertEqual(again.round.firstShot[0], 0.59)
        XCTAssertEqual(again.round.results[0], .hitFirst)
        XCTAssertEqual(again.session.index, 1)
        XCTAssertEqual(again.session.phase, .recording)
    }

    func testBackgroundStopsTheTimerAndKeepsTheRound() {
        let (m, timer, _) = makeModel()
        fillSetup(m); m.start(); m.startTimer(input: .systemDefault)
        m.enteredBackground()
        XCTAssertFalse(timer.isRunning)
        XCTAssertTrue(m.stoppedInBackground)
        XCTAssertEqual(m.flow.phase, .off)
        XCTAssertEqual(try m.repository.fetch(id: m.round.id)?.place, "Al Ain")
    }
}
