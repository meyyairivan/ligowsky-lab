import XCTest

/// An open round on iPad follows the layout: beside the list where the page splits, a page of its own where it does
/// not. The page splits only when the list column gets a phone's width (375 pt, `AdaptiveSplit.splits`): a 13-inch
/// iPad in landscape does, an 11-inch one does not, and no iPad does in portrait. The round stays open when the iPad
/// is turned, closes with Back, and never stays on top of another place. iPad only.
final class RoundsLayoutUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the two-column Rounds page exists on iPad only")
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
        app.launchArguments = ["-demo"]          // no `-state.section`: it would pin the place
        app.launch()
        XCTAssertTrue(app.buttons["Rounds"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["Rounds"].firstMatch.tap()
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    func testOpenRoundStaysOpenWhenTurned() {
        openSecondRound()
        XCTAssertEqual(rows.count, 0, "portrait: the round is a page of its own")

        turn(.landscapeRight)
        let split = splitsNow
        XCTAssertTrue(roundOpen, "landscape: the round is still open")
        if split {
            XCTAssertGreaterThan(rows.count, 0, "landscape, wide enough: the list is beside it")
        } else {
            XCTAssertEqual(rows.count, 0, "landscape, too narrow to split: the round is still a page of its own")
        }

        turn(.portrait)
        XCTAssertTrue(roundOpen, "portrait again: the round is still open")
        XCTAssertEqual(rows.count, 0, "portrait again: it is a page of its own")

        app.navigationBars.buttons["BackButton"].firstMatch.tap(); wait(2)
        XCTAssertFalse(roundOpen, "Back closes the round")

        turn(.landscapeRight)
        XCTAssertFalse(roundOpen, "a closed round does not come back in landscape")
        XCTAssertEqual(app.staticTexts["Pick a round"].exists, split, "the empty second column is there only when the page splits")
        XCTAssertGreaterThan(rows.count, 0, "the list is shown")
    }

    func testPushedRoundLeavesWithThePlace() {
        openSecondRound()
        app.buttons["Analysis"].firstMatch.tap(); wait(2)
        XCTAssertFalse(roundOpen, "the round's page is not left on top of Analysis")
        app.buttons["Rounds"].firstMatch.tap(); wait(2)
        XCTAssertGreaterThan(rows.count, 0, "Rounds shows its list again")
    }

    // MARK: helpers

    /// The rows of the list: "Scheme 2", with the space, is not the sidebar's "Schemes".
    private var rows: XCUIElementQuery { app.buttons.matching(NSPredicate(format: "label CONTAINS 'Scheme '")) }
    private var roundOpen: Bool { app.buttons["Open in Record"].exists }

    /// Whether the Rounds page is two columns at the window's present width: the rule of `AdaptiveSplit.splits` with
    /// the numbers of `Breakpoint` (large from 1100 pt: sidebar 220, list 35 %; below: sidebar 180, list 40 %).
    private var splitsNow: Bool {
        let w = app.windows.firstMatch.frame.width, large = w >= 1100
        return w >= 600 && (w - (large ? 220 : 180)) * (large ? 0.35 : 0.40) >= 375
    }

    private func openSecondRound() {
        let row = rows.element(boundBy: 1)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.buttons["Open in Record"].waitForExistence(timeout: 5))
    }

    private func turn(_ o: UIDeviceOrientation) { XCUIDevice.shared.orientation = o; wait(3) }
    private func wait(_ s: Double) { Thread.sleep(forTimeInterval: s) }
}

/// A saved final's page, on iPhone and iPad: its button goes to Record, and on iPad the page never stays on top of
/// another place, as a round's page does not.
final class FinalPageUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
        app.launchArguments = ["-demo"]
    }

    func testOpenOnTheRecordTabGoesToRecord() {
        openGoldFinal()
        openOnRecord.tap()
        XCTAssertTrue(app.buttons["New final"].firstMatch.appears(within: 20), "Record shows the final")
        XCTAssertTrue(app.buttons["New final"].firstMatch.isHittable, "nothing is on top of Record")
    }

    func testFinalLeavesWithThePlaceOnIPad() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "an iPhone keeps each place's pushed screens")
        openGoldFinal()
        app.buttons["Record"].firstMatch.tap()
        XCTAssertTrue(app.buttons["record.newRound"].waitForExistence(timeout: 5), "Record is shown")
        XCTAssertFalse(openOnRecord.exists, "the final's page is not left on top of Record")
        app.buttons["Rounds"].firstMatch.tap()
        XCTAssertTrue(app.buttons["All types"].waitForExistence(timeout: 5), "Rounds shows its list again")
    }

    private var openOnRecord: XCUIElement { app.buttons["Open on the Record tab"].firstMatch }

    private func openGoldFinal() {
        app.launchUntilItAnswers()
        for name in ["Rounds", "All types", "Finals"] {
            let button = app.buttons[name].firstMatch
            XCTAssertTrue(button.isTappable(within: 20), "\(name) can be tapped")
            button.tap()
        }
        let gold = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Gold · Scheme'")).firstMatch
        let menuTop = app.bottomMenuTop
        var reached = false
        for _ in 0..<12 {
            reached = gold.exists && gold.isClear(ofMenuAt: menuTop)
            if reached { break }
            app.swipeUp(velocity: .fast)
        }
        XCTAssertTrue(reached, "the Gold final is on screen, clear of the bottom menu")
        gold.tap()
        XCTAssertTrue(openOnRecord.isTappable(within: 20), "the final's page is open")
    }
}
