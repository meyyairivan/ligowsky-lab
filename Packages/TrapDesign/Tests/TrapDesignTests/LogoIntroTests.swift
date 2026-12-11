import XCTest
import SwiftUI
@testable import TrapDesign

/// The logo's opening animation (ADR-029), the Swift twin of trap_design/test/logo_mark_test.dart: the same timeline
/// to the third decimal, Reduce Motion, the caption and spoken label, the drawing data and the launch screen colour.
@MainActor
final class LogoIntroTests: XCTestCase {
    private func at(_ ms: Int, reduce: Bool = false) -> LogoIntroFrame {
        LogoIntroTimeline.at(Double(ms) / 1000, reduceMotion: reduce)
    }

    /// Values printed by the Dart `LogoIntroTimeline.at` (9 Dec 2026): ms, loop, flight, crosshair, burst, words,
    /// opacity, scale, ground. Both apps must time the shot alike.
    func testTimelineMatchesTheDartTwin() {
        let dart: [(Int, [Double])] = [
            (100, [0.0545, 0, 0, 0, 0, 0, 0, 1, 1, 0.3330]),
            (250, [0.5169, 0, 0, 0, 0, 0, 0, 1, 1, 1]),
            (400, [0.9601, 0.5493, 0, 0, 0, 0, 0, 1, 1, 1]),
            (650, [1, 0.9815, 0.7485, 0, 0.3082, 0, 0, 1, 1, 1]),
            (700, [1, 0.9957, 1.0187, 0, 0.5701, 0, 0, 1, 1, 1]),
            (800, [1, 1, 1.0654, 0, 0.9374, 0, 0, 1, 1, 1]),
            (950, [1, 1, 1, 0.3333, 1, 0.5701, 0, 1, 1, 1]),
            (1000, [1, 1, 1, 0.5, 1, 0.7855, 0, 1, 1, 1]),
            (1200, [1, 1, 1, 0, 1, 1, 0.4883, 1, 1, 1]),
            (2000, [1, 1, 1, 0, 1, 1, 1, 0.8438, 0.9906, 1]),
        ]
        for (ms, v) in dart {
            let f = at(ms)
            let swift = [f.loop, f.flight, f.crosshair, f.burst] + f.words + [f.opacity, f.scale, f.ground]
            for (i, (s, d)) in zip(swift, v).enumerated() {
                XCTAssertEqual(s, d, accuracy: 0.002, "\(ms) ms, value \(i)")
            }
        }
    }

    /// The shot in order; the overlay is gone at 2.2 s; the hit is at 850 ms.
    func testTheShotPlaysInOrder() {
        XCTAssertEqual(at(0).loop, 0)
        XCTAssertEqual(at(0).words, [0, 0, 0])
        XCTAssertEqual(at(500).loop, 1)
        XCTAssertEqual(at(750).flight, 1)
        XCTAssertEqual(at(850).words[0], 1)
        XCTAssertEqual(at(850).words[1], 0)
        XCTAssertEqual(at(1400).words, [1, 1, 1])
        XCTAssertEqual(at(849).burst, 0)
        XCTAssertEqual(at(1150).burst, 0)
        XCTAssertEqual(at(2200).opacity, 0)
        XCTAssertEqual(LogoIntroTimeline.full, 2.2)
        XCTAssertEqual(LogoIntroTimeline.hit, 0.85)
    }

    /// Reduce Motion: nothing moves; the mark fades in on a covering background, stays and the overlay fades out.
    func testReduceMotionOnlyFades() {
        XCTAssertEqual(LogoIntroTimeline.length(reduceMotion: true), 1.6)
        for ms in [0, 150, 300, 800, 1300, 1450, 1600] {
            let f = at(ms, reduce: true)
            XCTAssertEqual([f.loop, f.flight, f.crosshair, f.scale], [1, 1, 1, 1], "\(ms) ms")
            XCTAssertEqual(f.burst, 0)
            XCTAssertEqual(f.words, [1, 1, 1])
        }
        XCTAssertEqual(at(0, reduce: true).opacity, 1)
        XCTAssertEqual(at(0, reduce: true).mark, 0)
        XCTAssertEqual(at(300, reduce: true).mark, 1)
        XCTAssertEqual(at(1600, reduce: true).opacity, 0)
        XCTAssertEqual(at(0, reduce: true).ground, 0)
        XCTAssertEqual(at(250, reduce: true).ground, 1)
    }

    /// A stalled frame (the app loading under the overlay) pauses the shot instead of skipping it.
    func testAStallPausesTheShot() {
        let clock = LogoIntro.IntroClock()
        let t0 = Date()
        XCTAssertEqual(clock.advance(to: t0), 0)
        XCTAssertEqual(clock.advance(to: t0.addingTimeInterval(1 / 60)), 1 / 60, accuracy: 1e-6)
        // three seconds without a frame
        XCTAssertEqual(clock.advance(to: t0.addingTimeInterval(3)), 1 / 60 + LogoIntro.IntroClock.maxStep, accuracy: 1e-6)
        XCTAssertLessThan(clock.elapsed, LogoIntroTimeline.hit, "the hit is still to come")
    }

    /// The caption and what VoiceOver says once.
    func testCaptionAndSpokenLabel() {
        XCTAssertEqual(LogoIntro.words, ["Precision", "Performance", "Intelligence"])
        XCTAssertEqual(LogoIntro.spokenLabel("LIGOWSKY LAB"), "LIGOWSKY LAB. Precision, Performance, Intelligence.")
    }

    /// The generated drawing: every layer, every fill with a gradient, the paths inside the frame.
    func testDrawingData() {
        XCTAssertEqual(LogoMarkData.loop.count, 4)
        XCTAssertEqual(LogoMarkData.speedLines.count, 3)
        XCTAssertEqual(LogoMarkData.clay.count, 4)
        XCTAssertEqual(LogoMarkData.ringArcs.count, 4)
        XCTAssertEqual(LogoMarkData.ticks.count, 3)
        for shape in LogoMarkData.loop + LogoMarkData.speedLines + LogoMarkData.clay {
            XCTAssertNotNil(LogoMarkData.gradients[shape.fill], shape.id)
            XCTAssertTrue(LogoMarkData.frame.insetBy(dx: -20, dy: -20).contains(shape.path.boundingRect), shape.id)
        }
    }

    /// The system launch screen is the app's light surface, so it flows into the animation (light and dark mode).
    func testLaunchScreenIsTheLightSurface() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let plist = try String(contentsOf: root.appendingPathComponent("LIGOWSKY/Info.plist"), encoding: .utf8)
        XCTAssertTrue(plist.contains("<key>UIColorName</key>\n\t\t<string>LaunchBackground</string>"))
        let asset = try String(contentsOf: root.appendingPathComponent(
            "LIGOWSKY/Assets.xcassets/LaunchBackground.colorset/Contents.json"), encoding: .utf8)
        let hex = String(format: "\"blue\" : \"0x%02X\", \"green\" : \"0x%02X\", \"red\" : \"0x%02X\"",
                         LogoIntro.launchGround & 0xFF, (LogoIntro.launchGround >> 8) & 0xFF, (LogoIntro.launchGround >> 16) & 0xFF)
        XCTAssertTrue(asset.contains(hex), asset)
        XCTAssertFalse(asset.contains("appearances"), "one colour for light and dark")
        let light = UIColor(BW.surface).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        XCTAssertEqual(light, UIColor(hex: LogoIntro.launchGround))
    }

    /// The mark fills a phone and grows with an iPad, between 460 and 720 pt (Dart: the same numbers).
    func testMarkWidthFollowsTheScreen() {
        XCTAssertEqual(LogoIntro.markWidth(in: CGSize(width: 390, height: 844)), 460)
        XCTAssertEqual(LogoIntro.markWidth(in: CGSize(width: 744, height: 1133)), 460)
        XCTAssertEqual(LogoIntro.markWidth(in: CGSize(width: 834, height: 1210)), 500.4, accuracy: 0.01)
        XCTAssertEqual(LogoIntro.markWidth(in: CGSize(width: 1032, height: 1376)), 619.2, accuracy: 0.01)
        XCTAssertEqual(LogoIntro.markWidth(in: CGSize(width: 1376, height: 1032)), 619.2, accuracy: 0.01, "landscape alike")
        XCTAssertEqual(LogoIntro.markWidth(in: CGSize(width: 1600, height: 2560)), 720)
    }

    /// The mark draws at every moment of the shot, light and dark, without trapping.
    func testDrawsEveryMoment() {
        for scheme in [ColorScheme.light, .dark] {
            for ms in [0, 100, 300, 500, 700, 900, 1000, 1400, 2000, 2200] {
                let renderer = ImageRenderer(content: LogoMark(frame: at(ms)).frame(width: 390, height: 154)
                    .environment(\.colorScheme, scheme))
                XCTAssertNotNil(renderer.uiImage, "\(scheme) \(ms) ms")
            }
        }
    }
}
