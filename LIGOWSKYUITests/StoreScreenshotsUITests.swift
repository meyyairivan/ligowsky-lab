import XCTest

/// The six App Store screenshots, in the order of the store page (docs/app-store.md, "Screenshots"): Timer with a
/// call-to-shot time, Record during a round, a finished round, Analysis, the scorecard, Home. Demo mode with sample
/// data, light mode, no sign-in screen. Writes `$STORE_DIR/01-timer.png` … `06-home.png` at the simulator's full
/// size; skipped unless STORE_DIR is set, so CI runs are unaffected. Run it with `Scripts/store-screenshots.sh`.
final class StoreScreenshotsUITests: XCTestCase {
    private var app: XCUIApplication!
    private var outDir: URL!

    override func setUpWithError() throws {
        guard let dir = ProcessInfo.processInfo.environment["STORE_DIR"], !dir.isEmpty else {
            throw XCTSkip("STORE_DIR not set")
        }
        outDir = URL(fileURLWithPath: dir)
        try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
    }

    /// A target timed on Record (the Timer screen is gone); the file keeps its name for the script.
    func test01Timer() {
        launch("record", scripted: true)
        let start = app.buttons["record.startTimer"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        let timing = app.descendants(matching: .any)["record.timing"].firstMatch
        _ = timing.waitForExistence(timeout: 8)
        wait(0.6)
        shot("01-timer")
    }

    func test02Record() {
        launch("record")
        shot("02-record")
    }

    /// The scorecard of a full round (Rounds → the round), then the same round in Record: "Round complete".
    /// Launched on Home and moved by the navigation: a `-state.section` launch argument would pin the section, and
    /// "Open in Record" could not leave Rounds.
    func test03FinishedRound() {
        launch(nil)
        go("Rounds")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Scheme '")).element(boundBy: 1)   // "Scheme 2", not the sidebar's "Schemes"; the second row is a full round
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap(); wait(1.5)
        shot("05-scorecard")
        let open = app.buttons["Open in Record"]
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        open.tap(); wait(2)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Round complete'")).firstMatch.waitForExistence(timeout: 5))
        shot("03-finished-round")
    }

    /// Analysis, scrolled to the "By direction" and "By station" cards.
    func test04Analysis() {
        launch("analysis")
        let card = app.staticTexts.matching(NSPredicate(format: "label ==[c] 'By direction'")).firstMatch
        let window = app.windows.firstMatch.frame
        for _ in 0..<40 {
            if card.exists, card.frame.minY < window.height * 0.2 { break }
            let far = !card.exists || card.frame.minY > window.height * 0.5
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: far ? 0.35 : 0.52)),
                       withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        wait(0.8)
        shot("04-analysis")
    }

    func test06Home() {
        launch("home")
        shot("06-home")
    }

    // MARK: helpers

    private func launch(_ section: String?, scripted: Bool = false) {
        app = XCUIApplication()
        app.launchArguments = ["-demo", "-store"] + (section.map { ["-state.section", $0] } ?? [])
            + (scripted ? ["-uitest", "-autoArm"] : [])
        app.launch()
        wait(2.5)
    }

    /// To a section by the iPhone's bottom nav or the iPad's sidebar.
    private func go(_ title: String) {
        let tab = app.buttons["nav.\(title.lowercased())"]
        if tab.waitForExistence(timeout: 3) { tab.tap() } else { app.buttons[title].firstMatch.tap() }
        wait(1.5)
    }

    private func shot(_ name: String) {
        let file = outDir.appendingPathComponent(name + ".png")
        do { try XCUIScreen.main.screenshot().pngRepresentation.write(to: file) } catch { XCTFail("\(name): \(error)") }
    }

    private func wait(_ s: Double) { Thread.sleep(forTimeInterval: s) }
}
