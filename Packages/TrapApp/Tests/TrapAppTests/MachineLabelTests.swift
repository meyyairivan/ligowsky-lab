import XCTest
import TrapCore
@testable import TrapApp

/// Angle and height on the Record screen's direction buttons.
final class MachineLabelTests: XCTestCase {
    private func label(_ scheme: Int, _ station: Int, _ d: Direction) -> String? {
        Schemes.machine(scheme: scheme, station: station, direction: d).map { MachineLabel.button($0, direction: d) }
    }

    /// Scheme 7, station 2: 45R 2, 5R 2.2, 45L 3.
    func testLeftAndRightShowAngleOnlyStraightNamesItsSide() {
        XCTAssertEqual(label(7, 2, .left), "45° · 3.0 m")
        XCTAssertEqual(label(7, 2, .straight), "5° R · 2.2 m")
        XCTAssertEqual(label(7, 2, .right), "45° · 2.0 m")
    }

    /// Scheme 1, station 1: straight is 10R; scheme 2, station 2: straight is a true centre machine at 2 m.
    func testStraightOffCentreAndCentre() {
        XCTAssertEqual(label(1, 1, .straight), "10° R · 1.5 m")
        XCTAssertEqual(label(1, 2, .straight), "5° L · 2.0 m")
        XCTAssertEqual(label(2, 2, .straight), "0° · 2.0 m")
    }

    /// Scheme 10 has heights with two decimals; they are not rounded away.
    func testTwoDecimalHeightsKept() {
        XCTAssertEqual(label(10, 1, .right), "45° · 2.25 m")
        XCTAssertEqual(label(10, 1, .straight), "0° · 1.75 m")
    }

    func testEveryButtonOfEverySchemeHasALabel() {
        for scheme in Schemes.numbers {
            for station in 1...5 {
                for d in Direction.allCases {
                    XCTAssertNotNil(label(scheme, station, d), "scheme \(scheme) station \(station) \(d)")
                }
            }
        }
    }

    func testSpokenText() throws {
        let straight = try XCTUnwrap(Schemes.machine(scheme: 7, station: 2, direction: .straight))
        XCTAssertEqual(MachineLabel.spoken(straight, direction: .straight), "5 degrees right, height 2.2 metres")
        let left = try XCTUnwrap(Schemes.machine(scheme: 7, station: 2, direction: .left))
        XCTAssertEqual(MachineLabel.spoken(left, direction: .left), "45 degrees, height 3.0 metres")
    }
}
