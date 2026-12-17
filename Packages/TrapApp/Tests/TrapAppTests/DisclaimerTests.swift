import XCTest
@testable import TrapApp

/// ADR‑034 (11 Dec 2026): the disclaimer. The owner's text is built into the app with the company's full name and the
/// contact details; Settings → About and the account pages open it; nothing is asked at launch; the Terms of service,
/// the Privacy policy and the Create account checkbox are as they were. Twins of
/// `ligowsky_flutter/app/test/disclaimer_test.dart`.
@MainActor
final class DisclaimerTests: XCTestCase {
    /// The repository root, from this file's place in it.
    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    private static let sources = root.appendingPathComponent("Packages/TrapApp/Sources/TrapApp")

    private func source(_ name: String) throws -> String {
        try String(contentsOf: Self.sources.appendingPathComponent(name), encoding: .utf8)
    }

    /// The owner and the date, sections 1 to 13 in order, then the acknowledgement; no part is empty.
    func testThirteenSectionsAndTheAcknowledgement() {
        let sections = Disclaimer.sections
        XCTAssertEqual(sections.count, 15)
        XCTAssertNil(sections[0].title)
        for n in 1...13 {
            XCTAssertTrue(sections[n].title?.hasPrefix("\(n). ") == true, "section \(n)")
        }
        XCTAssertEqual(sections[14].title, "Acknowledgement")
        XCTAssertEqual(sections[14].paragraphs,
                       ["By accessing or using LIGOWSKY LAB, you acknowledge that you have read and understood this disclaimer."])
        for s in sections {
            XCTAssertFalse(s.paragraphs.isEmpty, s.title ?? "top")
            for p in s.paragraphs { XCTAssertEqual(p.trimmingCharacters(in: .whitespacesAndNewlines), p) }
        }
        XCTAssertEqual(LegalDocument.disclaimer.title, "Disclaimer")
        XCTAssertEqual(LegalDocument.disclaimer.sections, sections)
    }

    /// The company's full name in place of the short one, the date, and the contact details; no blank is left.
    func testCompanyDateAndContact() {
        let text = LegalDocument.disclaimer.paragraphs.joined(separator: "\n")
        XCTAssertFalse(text.contains("AGS"))
        XCTAssertFalse(text.contains("[Insert"))
        XCTAssertEqual(text.components(separatedBy: "Artha Gnanam Catalysts LLP").count - 1, 7)
        XCTAssertTrue(text.contains("Last Updated: 10 December 2026"))
        XCTAssertTrue(text.contains("Website: www.meyyairivan.com"))
        XCTAssertTrue(text.contains("Email: ligowskylab@meyyairivan.com"))
        XCTAssertFalse(text.contains("http"), "plain text, not a link")
    }

    /// Owner's decision of 11 Dec 2026: the text claims only what the app does. No artificial intelligence, no
    /// exercise suggestions and no recommendations are named, so a store reviewer finds nothing that is not there.
    func testNamesOnlyWhatTheAppDoes() {
        let text = (Disclaimer.sections.compactMap(\.title) + LegalDocument.disclaimer.paragraphs).joined(separator: "\n")
        for absent in ["AI-", "artificial intelligence", "exercise suggestions", "recommendations"] {
            XCTAssertFalse(text.localizedCaseInsensitiveContains(absent), absent)
        }
        XCTAssertEqual(Disclaimer.sections[3].title, "3. Automated Analysis and Analytical Tools")
        XCTAssertTrue(text.contains("LIGOWSKY LAB provides shooting performance records and analysis."))
        XCTAssertTrue(text.contains("reliance on automated analysis;"))
    }

    /// The public page `docs/disclaimer.md` has every heading and every line of the app's text.
    func testSameWordsAsThePublicPage() throws {
        let page = try String(contentsOf: Self.root.appendingPathComponent("docs/disclaimer.md"), encoding: .utf8)
        let lines = page.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        var expected = 0
        for s in Disclaimer.sections {
            if let title = s.title {
                XCTAssertTrue(lines.contains("## \(title)"), title)
                expected += 1
            }
            for line in s.paragraphs.flatMap({ $0.components(separatedBy: "\n") }) {
                XCTAssertTrue(lines.contains(line), line)
                expected += 1
            }
        }
        // the page has nothing more: its title, and the lines above
        XCTAssertEqual(lines.filter { !$0.isEmpty }.count, expected + 1)
    }

    /// Settings → About has the row, and Sign in and Create account have the link, each opening the page.
    func testSettingsAndAccountPagesOpenIt() throws {
        let settings = try source("SettingsScreen.swift")
        XCTAssertTrue(settings.contains(#"Button("Disclaimer") { showDisclaimer = true }"#))
        XCTAssertTrue(settings.contains(#".accessibilityIdentifier("settings.disclaimer")"#))
        XCTAssertTrue(settings.contains(".sheet(isPresented: $showDisclaimer) { LegalSheet(document: .disclaimer) }"))
        let auth = try source("AuthScreens.swift")
        XCTAssertTrue(auth.contains(#"Button("Disclaimer") { legal = .disclaimer }"#))
        XCTAssertEqual(auth.components(separatedBy: "LegalLinks(legal: $legal)").count - 1, 2, "Sign in and Create account")
    }

    /// Using the app is the acknowledgement: no other file knows the disclaimer, so nothing can open it at launch.
    func testNothingAskedAtLaunch() throws {
        let files = try FileManager.default.contentsOfDirectory(atPath: Self.sources.path).filter { $0.hasSuffix(".swift") }
        let knowing = try files.filter { try source($0).localizedCaseInsensitiveContains("disclaimer") }.sorted()
        XCTAssertEqual(knowing, ["AuthScreens.swift", "Disclaimer.swift", "SettingsScreen.swift"])
    }

    /// The Terms of service, the Privacy policy and the Create account checkbox are as they were.
    func testOtherPagesUnchanged() throws {
        for d in [LegalDocument.privacy, .terms] {
            XCTAssertEqual(d.sections.count, 1)
            XCTAssertNil(d.sections[0].title)
            XCTAssertEqual(d.sections[0].paragraphs, d.paragraphs)
            XCTAssertEqual(d.paragraphs.last, "Questions: ligowskylab@meyyairivan.com")
        }
        XCTAssertEqual(LegalDocument.terms.paragraphs.count, 5)
        XCTAssertEqual(LegalDocument.terms.paragraphs[3], "Termination: you may stop using the app at any time by deleting your account, erasing the data or deleting the app. There is no fee or notice period, because nothing is sold. Your rounds and account are kept on your device, so there is no data for us to return. We may modify, suspend or discontinue the app or any feature as the platform develops (Disclaimer, section 6). The Disclaimer, including its acknowledgement, continues to apply to your earlier use of the app.")
        XCTAssertEqual(LegalDocument.privacy.paragraphs.count, 8)
        XCTAssertTrue(try source("AuthScreens.swift").contains("I accept the Terms of service and the Privacy policy. *"))
        XCTAssertEqual(AuthError.termsNotAccepted.message, "Accept the terms and the privacy policy to continue.")
    }
}
