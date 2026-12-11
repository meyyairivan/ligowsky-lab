import SwiftUI
import XCTest
import TrapCore
import TrapData
import TrapDesign
import TrapPlatform
@testable import TrapApp

/// Phase P2 (ADR-022): "What's new". The text is built into the app; the page opens once after a version change and
/// never on a fresh install; Settings → About opens it at any time; Erase all data does not bring it back; nothing is
/// asked and nothing reaches the network. The "Get news by email" row is not built: the address of the signup form is
/// not decided, and the last test keeps that true. Twins of `ligowsky_flutter/app/test/p2_test.dart`.
@MainActor
final class WhatsNewTests: XCTestCase {
    /// The repository root, from this file's place in it.
    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    private static let sources = root.appendingPathComponent("Packages/TrapApp/Sources/TrapApp")

    /// The app's MARKETING_VERSION, read from the project, so a version cannot ship without its text.
    private func marketingVersion() throws -> String {
        let project = try String(contentsOf: Self.root.appendingPathComponent("LIGOWSKY.xcodeproj/project.pbxproj"), encoding: .utf8)
        let versions = Set(project.matches(of: #/MARKETING_VERSION = ([0-9.]+);/#).map { String($0.1) })
        XCTAssertEqual(versions.count, 1, "one version for every configuration")
        return try XCTUnwrap(versions.first)
    }

    private func freshDefaults() -> UserDefaults {
        let name = "p2-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    /// The store of an install that last ran an earlier version.
    private func updated() -> UserDefaults {
        let d = freshDefaults()
        d.set("0.9.0", forKey: AppState.whatsNewSeenKey)
        return d
    }

    private func makeApp(defaults: UserDefaults, rounds: [Round] = [], settings: AppSettings? = nil,
                         share: URL? = nil) throws -> AppModel {
        AppModel(repository: InMemoryRoundRepository(rounds), timer: ScriptedTimer(), settings: settings, defaults: defaults,
                 secrets: MemorySecretStore(), shareFolder: share ?? FileManager.default.temporaryDirectory
                    .appendingPathComponent("p2-\(UUID().uuidString)"),
                 version: try marketingVersion())
    }

    // MARK: the text

    /// The newest entry is the running version, so a version cannot ship without its text.
    func testNewestEntryIsTheRunningVersion() throws {
        XCTAssertEqual(WhatsNew.entries.first?.version, try marketingVersion())
    }

    /// Every version is there once, newest first, each with a few short changes and no address.
    func testEveryVersionOnceNewestFirst() {
        let versions = WhatsNew.entries.map(\.version)
        XCTAssertEqual(Set(versions).count, versions.count)
        for (a, b) in zip(versions, versions.dropFirst()) {
            XCTAssertEqual(a.compare(b, options: .numeric), .orderedDescending, "newest first")
        }
        for e in WhatsNew.entries {
            XCTAssertNotNil(e.version.wholeMatch(of: #/\d+\.\d+\.\d+/#), e.version)
            XCTAssertFalse(e.changes.isEmpty, e.version)
            XCTAssertLessThanOrEqual(e.changes.count, 8, "a short list")
            for c in e.changes {
                XCTAssertEqual(c.trimmingCharacters(in: .whitespaces), c)
                XCTAssertTrue((10...120).contains(c.count), c)
                XCTAssertFalse(c.contains("http"), "the text names no address")
            }
        }
    }

    /// The rule: a fresh install keeps the version, the same version does nothing, another one (a downgrade too) shows.
    func testLaunchRule() {
        XCTAssertEqual(WhatsNew.atLaunch(seen: nil, current: "1.0.0"), .keepVersion)
        XCTAssertEqual(WhatsNew.atLaunch(seen: "1.0.0", current: "1.0.0"), .nothing)
        XCTAssertEqual(WhatsNew.atLaunch(seen: "0.9.0", current: "1.0.0"), .show)
        XCTAssertEqual(WhatsNew.atLaunch(seen: "1.1.0", current: "1.0.0"), .show)
    }

    // MARK: a fresh install

    /// A fresh install opens on Home without the page; the version is kept silently.
    func testFreshInstallShowsNothing() throws {
        let defaults = freshDefaults()
        let app = try makeApp(defaults: defaults)
        XCTAssertFalse(app.whatsNewPending)
        XCTAssertEqual(defaults.string(forKey: AppState.whatsNewSeenKey), try marketingVersion())
        XCTAssertFalse(TrapAppRoot.showsGate)
    }

    /// The next launch of the same version shows nothing either.
    func testSameVersionShowsNothing() throws {
        let defaults = freshDefaults()
        _ = try makeApp(defaults: defaults)
        XCTAssertFalse(try makeApp(defaults: defaults).whatsNewPending)
    }

    /// An install with rounds and settings but no kept version is not told anything (ADR-022, known limit).
    func testInstallWithoutKeptVersionIsNotTold() throws {
        let defaults = freshDefaults()
        var s = AppSettings(); s.profile.name = "Sm Yugan"
        AppSettings.settingsStore(in: defaults).save(s)
        let app = try makeApp(defaults: defaults, rounds: Array(DemoMode.sampleRounds().prefix(3)))
        XCTAssertFalse(app.whatsNewPending)
        XCTAssertEqual(defaults.string(forKey: AppState.whatsNewSeenKey), try marketingVersion())
    }

    // MARK: after a version change

    /// The page is due once; the version is kept as it is shown, not before, and it is not due again.
    func testShownOnceAfterUpdate() throws {
        let defaults = updated()
        let app = try makeApp(defaults: defaults, rounds: Array(DemoMode.sampleRounds().prefix(2)))
        XCTAssertTrue(app.whatsNewPending)
        XCTAssertEqual(defaults.string(forKey: AppState.whatsNewSeenKey), "0.9.0", "kept when the page is shown, not before")
        app.whatsNewShown()
        XCTAssertFalse(app.whatsNewPending)
        XCTAssertEqual(defaults.string(forKey: AppState.whatsNewSeenKey), try marketingVersion())
        app.whatsNewShown()
        XCTAssertEqual(defaults.string(forKey: AppState.whatsNewSeenKey), try marketingVersion())
        XCTAssertFalse(try makeApp(defaults: defaults).whatsNewPending)
    }

    /// The app closed while the page shows does not bring it back: the version was kept as it opened.
    func testClosedWhileShownDoesNotReturn() throws {
        let defaults = updated()
        try makeApp(defaults: defaults).whatsNewShown()
        XCTAssertFalse(try makeApp(defaults: defaults).whatsNewPending)
    }

    /// It opens over the place the shooter left, which is still selected when it closes.
    func testOpensOverThePlaceLeft() throws {
        let defaults = updated()
        defaults.set(AppSection.rounds.rawValue, forKey: AppState.sectionKey)
        let app = try makeApp(defaults: defaults)
        XCTAssertTrue(app.whatsNewPending)
        app.whatsNewShown()
        XCTAssertEqual(defaults.string(forKey: AppState.sectionKey), AppSection.rounds.rawValue)
    }

    // MARK: Settings → About → What's new

    /// Settings → About opens the page at any time; the kept version does not change.
    func testSettingsOpensTheText() throws {
        let settings = try String(contentsOf: Self.sources.appendingPathComponent("SettingsScreen.swift"), encoding: .utf8)
        XCTAssertTrue(settings.contains(#"Button("What's new") { showWhatsNew = true }"#))
        XCTAssertTrue(settings.contains(#".accessibilityIdentifier("settings.whatsNew")"#))
        XCTAssertTrue(settings.contains(".sheet(isPresented: $showWhatsNew) { WhatsNewScreen() }"))
        let defaults = freshDefaults()
        let app = try makeApp(defaults: defaults)
        app.whatsNewShown()
        XCTAssertEqual(defaults.string(forKey: AppState.whatsNewSeenKey), try marketingVersion())
    }

    /// Several versions are kept newest first, each in its own card.
    func testVersionsDrawnNewestFirst() {
        let page = WhatsNewScreen(entries: [WhatsNewEntry("1.1.0", ["A change of the later version."]),
                                            WhatsNewEntry("1.0.0", ["A change of the first version."])])
        XCTAssertEqual(page.entries.map(\.version), ["1.1.0", "1.0.0"])
        XCTAssertEqual(WhatsNewScreen().entries, WhatsNew.entries)
    }

    // MARK: layout

    /// The page draws at phone and tablet sizes, light and dark, at the default and the largest text size.
    func testLayoutAtEverySize() {
        let sizes = [CGSize(width: 320, height: 568), CGSize(width: 393, height: 852), CGSize(width: 852, height: 393),
                     CGSize(width: 1024, height: 1366)]
        for size in sizes {
            for scheme in [ColorScheme.light, .dark] {
                for type in [DynamicTypeSize.large, .accessibility3] {
                    let renderer = ImageRenderer(content: WhatsNewScreen()
                        .frame(width: size.width, height: size.height)
                        .environment(\.colorScheme, scheme)
                        .environment(\.dynamicTypeSize, type))
                    XCTAssertNotNil(renderer.uiImage, "\(size) \(scheme) \(type)")
                }
            }
        }
        XCTAssertGreaterThanOrEqual(BWMetrics.actionHeight, 44, "44 pt targets")
    }

    // MARK: Erase all data

    /// Erase all data does not bring the page back: the kept version is not data.
    func testEraseDoesNotBringItBack() async throws {
        let defaults = updated()
        var s = AppSettings(); s.profile.name = "Sm Yugan"
        let app = try makeApp(defaults: defaults, rounds: Array(DemoMode.sampleRounds().prefix(3)), settings: s)
        app.whatsNewShown()
        let problem = await app.eraseAllData()
        XCTAssertNil(problem)
        XCTAssertEqual(try app.repository.fetchAll().count, 0)
        XCTAssertEqual(app.shooterName, "")
        XCTAssertFalse(app.whatsNewPending)
        XCTAssertEqual(defaults.string(forKey: AppState.whatsNewSeenKey), try marketingVersion())
        XCTAssertFalse(try makeApp(defaults: defaults).whatsNewPending)
    }

    /// On a fresh install too.
    func testEraseOnAFreshInstall() async throws {
        let defaults = freshDefaults()
        let problem = await (try makeApp(defaults: defaults)).eraseAllData()
        XCTAssertNil(problem)
        XCTAssertEqual(defaults.string(forKey: AppState.whatsNewSeenKey), try marketingVersion())
        XCTAssertFalse(try makeApp(defaults: defaults).whatsNewPending)
    }

    // MARK: "Get news by email" is not built

    /// Settings → About has no such row, and the app opens no web address.
    func testNoNewsLink() throws {
        for name in ["SettingsScreen.swift", "WhatsNewScreen.swift", "WhatsNew.swift"] {
            let code = try String(contentsOf: Self.sources.appendingPathComponent(name), encoding: .utf8)
            XCTAssertFalse(code.localizedCaseInsensitiveContains("news by email"), name)
            XCTAssertFalse(code.contains("settings.news"), name)
            XCTAssertFalse(code.contains("openURL"), name)
            XCTAssertFalse(code.contains("UIApplication.shared.open"), name)
        }
    }
}
