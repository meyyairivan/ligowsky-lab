import XCTest

/// Three full rounds on screen, one after the other, with the scripted demo timer (`-demo -uitest -autoArm`): each
/// round keeps its range data and all 25 targets with direction, result and both times, on Record and in Rounds.
/// A new round starts with the scheme and type of the round before it (owner's decision, 21 Dec 2026).
/// Screenshots go to the folder in `THREE_ROUNDS_DIR` when it is set (pass `TEST_RUNNER_THREE_ROUNDS_DIR` to xcodebuild).
final class ThreeRoundsUITests: XCTestCase {
    private var app: XCUIApplication!

    private struct Plan {
        let range: String, field: String
        /// Scheme and type the round opens with (taken from the round before it).
        let opensWith: String
        /// A change made in Range data, or nil to keep what the round opened with.
        let scheme: String?, type: String?
        let sky: String, wind: String, temperature: String, humidity: String, notes: String
        /// One letter per target: G hit 1st, Y hit 2nd, R lost.
        let results: String
        /// Scheme and type the round is saved with.
        let savedAs: String
    }

    private let plans = [
        // the demo's newest round is Scheme 7, Training
        Plan(range: "Test Range One", field: "2", opensWith: "Scheme 7 · Training", scheme: nil, type: nil,
             sky: "Sun", wind: "Light", temperature: "28", humidity: "55", notes: "Round one test",
             results: "GGYRGGYGRGGGYGRGGYGGRGYGG", savedAs: "Scheme 7 · Training"),
        Plan(range: "Test Range Two", field: "3", opensWith: "Scheme 7 · Training", scheme: "3", type: "Competition",
             sky: "Overcast", wind: "Calm", temperature: "19", humidity: "70", notes: "Round two test",
             results: "GGGGGGGGGGGGYGGGGGGGGGGGG", savedAs: "Scheme 3 · Competition"),
        Plan(range: "Test Range Three", field: "1", opensWith: "Scheme 3 · Competition", scheme: nil, type: nil,
             sky: "Part cloud", wind: "Strong", temperature: "33", humidity: "40", notes: "Round three test",
             results: "RGGYGGRGGGYGGRGGGGYGGGRGG", savedAs: "Scheme 3 · Competition"),
    ]

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-demo", "-uitest", "-autoArm"]      // no `-state.section`: it would pin the place
        app.launchUntilItAnswers()
    }

    func testThreeRoundsRecordAllData() {
        app.buttons["Record"].firstMatch.tap(); wait(1)
        for (n, plan) in plans.enumerated() {
            record(plan, number: n + 1)
        }
        // Rounds: the three rounds are saved with their score, range, scheme and type
        app.buttons["Rounds"].firstMatch.tap(); wait(1.5)
        for (n, plan) in plans.enumerated() {
            let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@",
                                                       "\(score(plan)), /25", "\(plan.range) · \(plan.savedAs)")).firstMatch
            XCTAssertTrue(row.appears(within: 5), "round \(n + 1) is in Rounds: \(plan.range) · \(plan.savedAs)")
            row.tap(); wait(1.5)
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", plan.range)).firstMatch.exists,
                          "the round's page shows its range")
            shot("round-\(n + 1)-page")
            app.swipeUp(); wait(0.6)
            shot("round-\(n + 1)-page-2")
            app.navigationBars.buttons.firstMatch.tap(); wait(1)
        }
    }

    // MARK: one round

    private func record(_ plan: Plan, number: Int) {
        // New round, which opens with the scheme and type of the round before it
        scrollToTop()
        tap("record.newRound")
        let confirm = app.buttons.matching(NSPredicate(format: "label == 'New round' AND identifier != 'record.newRound'")).firstMatch
        XCTAssertTrue(confirm.appears(within: 3), "the New round confirmation")
        confirm.tap(); wait(1.5)
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow While Using App"]
        if allow.appears(within: 2) { allow.tap(); wait(2) }
        XCTAssertTrue(app.staticTexts[plan.opensWith].appears(within: 3), "round \(number) opens with \(plan.opensWith)")

        // Range data
        type(plan.range, into: app.textFields["Range name"])
        choose("Field", plan.field)
        if let scheme = plan.scheme { choose("Scheme", scheme) }
        if let type = plan.type { choose("Type", type) }
        XCTAssertTrue(app.staticTexts[plan.savedAs].exists, "round \(number) is \(plan.savedAs)")
        choose("Sky", plan.sky)
        choose("Wind", plan.wind)
        type(plan.temperature, into: app.textFields["°C"])
        type(plan.humidity, into: app.textFields["%"])
        type(plan.notes, into: app.textFields["Notes"])
        shot("round-\(number)-range-data")
        tap("record.start"); wait(1)
        scrollToTop()                // or the direction buttons can sit under the title bar, where a tap does not reach them
        if app.buttons["record.startTimer"].exists { tap("record.startTimer") }

        // 25 targets: the scripted timer times each one, then direction and result
        let timing = app.descendants(matching: .any)["record.timing"].firstMatch
        let results = Array(plan.results)
        XCTAssertEqual(results.count, 25)
        for i in 0..<25 {
            place = "round \(number), target \(i + 1)"
            wait(0.2)
            XCTAssertTrue(timing.appears(within: 6), "round \(number), target \(i + 1) has its time")
            tap("record.direction.\(direction(i).lowercased())")
            tap("record.result.\(resultID(results[i]))")
        }

        // the round is complete with the score entered
        let g = results.filter { $0 == "G" }.count, y = results.filter { $0 == "Y" }.count, r = results.filter { $0 == "R" }.count
        XCTAssertTrue(app.staticTexts["\(g + y) / 25"].appears(within: 5), "round \(number) ends \(g + y) / 25")
        XCTAssertTrue(app.staticTexts["\(g) first barrel · \(y) second barrel · \(r) lost"].exists)
        shot("round-\(number)-complete")

        // every row of the targets table has its station, direction and result
        for i in 0..<25 {
            let row = app.buttons["record.target.\(i + 1)"]
            XCTAssertEqual(row.label, "Target \(i + 1), station \(i % 5 + 1), \(direction(i)), \(resultTitle(results[i]))")
        }
        // every target has both times: step back from target 25 to target 1
        scrollToTop()
        for i in stride(from: 24, through: 0, by: -1) {
            XCTAssertTrue(timing.appears(within: 3), "round \(number), target \(i + 1) kept its time")
            let times = timing.label
            XCTAssertTrue(times.contains("1st 0.463 s") && times.contains("2nd 0.885 s"), "round \(number), target \(i + 1): \(times)")
            if i > 0 { tap("record.previous") }
        }
        app.swipeUp(); app.swipeUp(); wait(0.6)
        shot("round-\(number)-targets")
    }

    /// Two right, one straight, two left for every station: targets 1–10 right, 11–15 straight, 16–25 left.
    private func direction(_ i: Int) -> String {
        switch i / 5 { case 0, 1: return "Right"; case 2: return "Straight"; default: return "Left" }
    }

    private func resultID(_ c: Character) -> String {
        switch c { case "G": return "hitFirst"; case "Y": return "hitSecond"; default: return "lost" }
    }

    private func resultTitle(_ c: Character) -> String {
        switch c { case "G": return "Hit 1st"; case "Y": return "Hit 2nd"; default: return "Lost" }
    }

    private func score(_ plan: Plan) -> Int { plan.results.filter { $0 != "R" }.count }

    // MARK: helpers

    private func wait(_ s: Double) { Thread.sleep(forTimeInterval: s) }

    /// Swipes down until the page no longer moves (`New round` is the page's first button).
    private func scrollToTop() {
        let first = app.buttons["record.newRound"]
        var y: CGFloat?
        for _ in 0..<6 {
            app.swipeDown()
            let now = first.exists ? first.frame.minY : nil
            if now != nil, now == y { break }
            y = now
        }
        wait(0.4)
    }

    /// Taps a button, scrolling down the screen until it can be tapped.
    private func tap(_ id: String) {
        let b = app.buttons[id]
        XCTAssertTrue(b.appears(within: 5), "\(id) exists")
        let onScreen = bring(b), enabled = b.isEnabled
        if !onScreen || !enabled { shot("failed-\(id)") }
        XCTAssertTrue(onScreen, "\(id) is on screen (\(place))")
        XCTAssertTrue(enabled, "\(id) is enabled (\(place))")
        b.tap()
    }

    /// Scrolls until `e` can be tapped: down from here, then once more from the top. Returns whether it can.
    @discardableResult
    private func bring(_ e: XCUIElement) -> Bool {
        if e.isClear(ofMenuAt: menuTop) { return true }
        for _ in 0..<6 { app.swipeUp(velocity: .slow); if e.isClear(ofMenuAt: menuTop) { return true } }
        scrollToTop()
        if e.isClear(ofMenuAt: menuTop) { return true }
        for _ in 0..<10 { app.swipeUp(velocity: .slow); if e.isClear(ofMenuAt: menuTop) { return true } }
        return false
    }

    /// Read once: the menu stays where it is.
    private lazy var menuTop = app.bottomMenuTop

    private func type(_ text: String, into field: XCUIElement) {
        XCTAssertTrue(field.appears(within: 3), "a field for \(text)")
        bring(field)
        field.tap(); wait(0.8)
        for a in [app!, XCUIApplication(bundleIdentifier: "com.apple.springboard")] where a.buttons["Continue"].exists {
            a.buttons["Continue"].tap(); wait(0.8)                  // the first-run keyboard tip
        }
        field.typeText(text)
        app.typeText("\n"); wait(0.5)
        if app.keyboards.count > 0, app.keyboards.buttons["Return"].isHittable {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.2)).tap(); wait(0.5)
        }
    }

    /// Picks a value in a menu-style picker whose label starts with `label`.
    private func choose(_ label: String, _ value: String) {
        let picker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
        XCTAssertTrue(picker.appears(within: 3), "the \(label) picker")
        bring(picker)
        picker.tap(); wait(0.8)
        let option = app.buttons[value].firstMatch
        XCTAssertTrue(option.appears(within: 3), "\(label) offers \(value)")
        option.tap(); wait(0.6)
    }

    /// Where the test is, for failure messages.
    private var place = ""
    private var shots = 0
    private func shot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["THREE_ROUNDS_DIR"], !dir.isEmpty else { return }
        shots += 1
        let folder = URL(fileURLWithPath: dir)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent(String(format: "%02d-%@.png", shots, name)))
    }
}

extension XCUIApplication {
    /// Launches and waits until the app's screen can be read. Just after a simulator starts, a slow machine cannot read
    /// it yet, and a question about a button then fails the test; `snapshot()` only throws, so it can be tried again.
    func launchUntilItAnswers(within seconds: TimeInterval = 90) {
        launch()
        let end = Date(timeIntervalSinceNow: seconds)
        while (try? snapshot()) == nil, Date() < end { Thread.sleep(forTimeInterval: 1) }
    }

    /// The top edge of the app's bottom menu on iPhone; nil on iPad, which has a sidebar.
    var bottomMenuTop: CGFloat? {
        let home = buttons["nav.home"].firstMatch
        return home.exists ? home.frame.minY : nil
    }
}

extension XCUIElement {
    /// `waitForExistence` waits a second before its first look; this looks at once and waits only when it has to.
    func appears(within seconds: TimeInterval) -> Bool { exists || waitForExistence(timeout: seconds) }

    /// Whether a tap reaches the element. XCTest calls a row that lies under the bottom menu hittable, but the tap (at
    /// the row's middle) then lands on the menu. The menu's glass reaches a little above its buttons.
    func isClear(ofMenuAt top: CGFloat?) -> Bool {
        guard isHittable else { return false }
        guard let top else { return true }
        return frame.midY < top - 8
    }

    /// Waits until the element is on screen and can be tapped: a page that is still moving has buttons that cannot.
    func isTappable(within seconds: TimeInterval) -> Bool {
        let end = Date(timeIntervalSinceNow: seconds)
        while !(exists && isHittable) {
            if Date() >= end { return false }
            Thread.sleep(forTimeInterval: 0.25)
        }
        return true
    }
}
