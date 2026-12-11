import XCTest

/// An open round on iPad follows the layout: beside the list in landscape, a page of its own in portrait. It stays
/// open when the iPad is turned, closes with Back, and never stays on top of another place. iPad only.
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
        XCTAssertTrue(roundOpen, "landscape: the round is still open")
        XCTAssertGreaterThan(rows.count, 0, "landscape: the list is beside it")

        turn(.portrait)
        XCTAssertTrue(roundOpen, "portrait again: the round is still open")
        XCTAssertEqual(rows.count, 0, "portrait again: it is a page of its own")

        app.navigationBars.buttons["BackButton"].firstMatch.tap(); wait(2)
        XCTAssertFalse(roundOpen, "Back closes the round")

        turn(.landscapeRight)
        XCTAssertFalse(roundOpen, "a closed round does not come back in landscape")
        XCTAssertTrue(app.staticTexts["Pick a round"].exists)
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

    private func openSecondRound() {
        let row = rows.element(boundBy: 1)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.buttons["Open in Record"].waitForExistence(timeout: 5))
    }

    private func turn(_ o: UIDeviceOrientation) { XCUIDevice.shared.orientation = o; wait(3) }
    private func wait(_ s: Double) { Thread.sleep(forTimeInterval: s) }
}
