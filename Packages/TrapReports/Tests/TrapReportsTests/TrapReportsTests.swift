import XCTest
import PDFKit
import TrapCore
import TrapDesign
@testable import TrapReports

final class TrapReportsTests: XCTestCase {
    private func round() -> Round {
        var r = Round(id: "r1", createdAt: "2026-10-22T07:00:00.000Z", date: "2026-10-22", startTime: "09:30")
        r.sessionId = "20261022-0930-MT"; r.place = "Capri Range"; r.sky = "part"; r.wind = "light"; r.temperature = 24; r.humidity = 55
        r.directions[0] = .left; r.results[0] = .hitFirst; r.firstShot[0] = 0.704
        return r
    }

    func testFilenamesAndSafety() {
        XCTAssertEqual(Exporters.safeFilename("a b/c:d.csv"), "a-b-c-d.csv")
        XCTAssertEqual(Exporters.safeFilename("///"), "-")
        XCTAssertEqual(Exporters.reportBase(for: round()), "LIGOWSKY-LAB-22-10-2026 | 09:30am | Capri Range")
        var noRange = round(); noRange.place = ""
        XCTAssertEqual(Exporters.reportBase(for: noRange), "LIGOWSKY-LAB-22-10-2026 | 09:30am | MT")
        var noSession = round(); noSession.sessionId = ""; noSession.place = ""
        XCTAssertEqual(Exporters.reportBase(for: noSession), "LIGOWSKY-LAB-22-10-2026 | 09:30am")
        XCTAssertEqual(Exporters.safeFilename("LIGOWSKY-LAB-22-10-2026 | 09:30am | KRC.csv"), "LIGOWSKY-LAB-22-10-2026-09-30am-KRC.csv")
    }

    func testCSVAndBackupExporters() throws {
        let csv = CSVRoundsExporter(breakModel: BreakDistanceModel())
        XCTAssertEqual(csv.filename(for: [round()]), "LIGOWSKY-LAB-22-10-2026 | 09:30am | Capri Range.csv")
        let text = String(decoding: try csv.data(for: [round()]), as: UTF8.self)
        XCTAssertTrue(text.hasPrefix("round_id,shooter_id,"))
        XCTAssertEqual(text.split(separator: "\n").count, 2, "header + one recorded target")
        XCTAssertThrowsError(try csv.data(for: []))
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("reports-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let result = try csv.export([round()], to: dir)
        XCTAssertEqual(result.format, .csv); XCTAssertGreaterThan(result.bytes, 100)
        XCTAssertTrue(FileManager.default.fileExists(atPath: result.url.path))
        let backup = BackupExporter(appVersion: "1.0.0")
        let data = try backup.data(for: [round()])
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("ligowsky-backup"))
    }

    func testFactoryAndConditions() {
        XCTAssertEqual(ExporterFactory.formats(for: .round), [.png, .pdf, .csv])
        XCTAssertEqual(ExporterFactory.formats(for: .library), [.json, .csv])
        XCTAssertNotNil(ExporterFactory.roundsExporter(.csv, breakModel: BreakDistanceModel(), appVersion: "1.0.0"))
        XCTAssertNil(ExporterFactory.roundsExporter(.png, breakModel: BreakDistanceModel(), appVersion: "1.0.0"))
        XCTAssertNotNil(ExporterFactory.roundExporter(.pdf, breakModel: BreakDistanceModel(), appVersion: "1.0.0"))
        XCTAssertEqual(ScorecardView.conditions(round()), "Part cloud, 24°C, 55% humidity, light wind")
    }

    /// A full scheme-1 round with every direction, both barrels, a loss on station 1 and first-shot times.
    private func fullRound(id: String, lostAt: [Int]) -> Round {
        var r = Round(id: id, createdAt: "2026-10-17T15:10:00.000Z", date: "2026-10-17", startTime: "15:10")
        r.sessionId = "20261017-1510-MT"; r.scheme = 1; r.sky = "rain"; r.wind = "light"; r.temperature = 31; r.humidity = 63
        let pattern: [Direction] = [.right, .right, .straight, .left, .left]
        for i in 0..<Round.targetCount {
            r.directions[i] = pattern[i / 5]
            r.results[i] = lostAt.contains(i) ? .lost : i % 4 == 1 ? .hitSecond : .hitFirst
            r.firstShot[i] = 0.72 + Double((i * 7) % 13) * 0.01
            if r.results[i] != .hitFirst { r.secondShot[i] = r.firstShot[i]! + 0.4 }
        }
        return r
    }

    @MainActor
    func testAnalysisPDFRendersEveryGroup() throws {
        BWFont.registerFonts()
        let rounds = [fullRound(id: "a", lostAt: [0, 6]), fullRound(id: "b", lostAt: [5])]
        let report = AnalysisReport(rounds: rounds, scheme: 1, breakModel: BreakDistanceModel())
        XCTAssertEqual(Set(ReportSection.shown(for: report)), Set(ReportSection.allCases))
        let input = AnalysisPDFInput(report: report, shooter: "Mohammad Tajudeen", scopeTitle: "All rounds · 2 rounds",
                                     details: ["ID 20261017-1510-MT · 2026-10-17 15:10 · Training · Scheme 1"], breakNote: "Estimates from the shot time.")
        let exporter = AnalysisPDFExporter(appVersion: "1.0.0")
        XCTAssertTrue(exporter.filename(for: input).hasPrefix("LIGOWSKY-LAB-analysis-"))
        let pdf = try exporter.data(for: input)
        XCTAssertTrue(String(decoding: pdf.prefix(5), as: UTF8.self).hasPrefix("%PDF"))
        let pages = CGPDFDocument(CGDataProvider(data: pdf as CFData)!)!.numberOfPages
        XCTAssertGreaterThanOrEqual(pages, 5)
        // every percentage in the text layer keeps its number (Inter's tabular digits used to drop out: "20 targets %")
        let text = try XCTUnwrap(PDFDocument(data: pdf)?.string)
        XCTAssertNil(text.range(of: #"(^|[^0-9.\s])\s*%"#, options: .regularExpression), "a percentage lost its digits in the PDF text")
        XCTAssertLessThanOrEqual(pages, 13)   // 13 since the "Shot time by result" card (14 Nov 2026)
        // every block fits on a page
        for (k, b) in AnalysisPDFExporter.blocks(input).enumerated() { XCTAssertLessThan(b.height, 700, "block \(k)") }
        if let dir = ProcessInfo.processInfo.environment["REPORT_PREVIEW_DIR"] {
            try pdf.write(to: URL(fileURLWithPath: dir).appendingPathComponent("analysis-preview.pdf"))
        }
        let empty = AnalysisPDFInput(report: AnalysisReport(rounds: [], scheme: 1, breakModel: nil), shooter: "", scopeTitle: "All rounds")
        XCTAssertThrowsError(try exporter.data(for: empty))
    }

    /// The 12 Seconds report (ADR‑031): one page of its own, with the best second and every percentage in its text.
    @MainActor
    func testTwelveSecondsPDFRenders() throws {
        BWFont.registerFonts()
        var rounds = [fullRound(id: "a", lostAt: [0, 6]), fullRound(id: "b", lostAt: [5])]
        for k in rounds.indices { for i in 0..<Round.targetCount { rounds[k].readyTime[i] = 2.5 + Double((i * 5 + k * 3) % 11) * 0.5 } }
        let report = TwelveSeconds.report(rounds)
        XCTAssertEqual(report.targets, 50)
        XCTAssertNotNil(report.best)
        let input = TwelveSecondsPDFInput(report: report, shooter: "Mohammad Tajudeen", scopeTitle: "All rounds · 2 rounds")
        let exporter = TwelveSecondsPDFExporter(appVersion: "1.0.0")
        XCTAssertTrue(exporter.filename(for: input).hasPrefix("LIGOWSKY-LAB-12-seconds-"))
        XCTAssertTrue(exporter.filename(for: input).hasSuffix(".pdf"))
        let pdf = try exporter.data(for: input)
        XCTAssertTrue(String(decoding: pdf.prefix(5), as: UTF8.self).hasPrefix("%PDF"))
        XCTAssertEqual(CGPDFDocument(CGDataProvider(data: pdf as CFData)!)!.numberOfPages, 1)
        let text = try XCTUnwrap(PDFDocument(data: pdf)?.string)
        XCTAssertTrue(text.contains("12 SECONDS"))
        XCTAssertTrue(text.contains(report.summary[2]), "the Best line is in the text layer")
        XCTAssertNil(text.range(of: #"(^|[^0-9.\s])\s*%"#, options: .regularExpression), "a percentage lost its digits in the PDF text")
        if let dir = ProcessInfo.processInfo.environment["REPORT_PREVIEW_DIR"] {
            try pdf.write(to: URL(fileURLWithPath: dir).appendingPathComponent("twelve-seconds.pdf"))
        }
        // nothing to export without 12 Seconds times
        let empty = TwelveSecondsPDFInput(report: TwelveSeconds.report([fullRound(id: "c", lostAt: [])]), shooter: "", scopeTitle: "All rounds")
        XCTAssertThrowsError(try exporter.data(for: empty))
    }

    /// One round's 12 Seconds shot record (ADR‑031): one page of its own with a line per target.
    @MainActor
    func testTwelveSecondsRoundPDFRenders() throws {
        BWFont.registerFonts()
        var r = fullRound(id: "a", lostAt: [0, 6])
        r.shooter = "Mohammad Tajudeen"; r.place = "Kongunadu (KRC)"
        for i in 0..<Round.targetCount where i != 4 { r.readyTime[i] = 2.5 + Double((i * 5) % 11) * 0.5 }
        let exporter = TwelveSecondsRoundPDFExporter(appVersion: "1.0.0")
        XCTAssertTrue(exporter.filename(for: r).hasPrefix("LIGOWSKY-LAB-"))
        XCTAssertTrue(exporter.filename(for: r).hasSuffix("-12-seconds.pdf"))
        let pdf = try exporter.data(for: r)
        XCTAssertTrue(String(decoding: pdf.prefix(5), as: UTF8.self).hasPrefix("%PDF"))
        XCTAssertEqual(CGPDFDocument(CGDataProvider(data: pdf as CFData)!)!.numberOfPages, 1)
        let text = try XCTUnwrap(PDFDocument(data: pdf)?.string)
        XCTAssertTrue(text.contains("12 SECONDS"))
        XCTAssertTrue(text.contains("Shot record"))
        XCTAssertTrue(text.contains(TwelveSeconds.lines(r)[0].cells[3]), "the call of target 1 is in the text layer")
        XCTAssertTrue(text.contains(TwelveSeconds.report([r]).summary[0]))
        if let dir = ProcessInfo.processInfo.environment["REPORT_PREVIEW_DIR"] {
            try pdf.write(to: URL(fileURLWithPath: dir).appendingPathComponent("twelve-seconds-round.pdf"))
        }
        // nothing to export for a round without 12 Seconds times
        XCTAssertThrowsError(try exporter.data(for: fullRound(id: "c", lostAt: [])))
    }

    @MainActor
    func testFinalsScorecardRenders() throws {
        var f = FinalsRound(id: "f", createdAt: "2026-11-13T10:00:00.000Z", date: "2026-11-13", startTime: "10:00")
        f.place = "Kongunadu (KRC)"; f.startPosition = 7; f.started = true
        for k in 0..<12 { f.record(hit: k != 4); if f.shot == 10 { f.continueFinal() } }
        let exporter = FinalsPDFExporter(appVersion: "1.0.0")
        let pdf = try exporter.data(for: f)
        XCTAssertTrue(String(decoding: pdf.prefix(5), as: UTF8.self).hasPrefix("%PDF"))
        XCTAssertTrue(exporter.filename(for: f).hasSuffix("-final.pdf"))
        if let dir = ProcessInfo.processInfo.environment["REPORT_PREVIEW_DIR"] {
            var gold = FinalsRound(id: "g", createdAt: "2026-11-12T15:28:00.000Z", date: "2026-11-12", startTime: "20:58")
            gold.place = "Kongunadu (KRC)"; gold.field = 1; gold.scheme = 7; gold.startPosition = 3; gold.started = true
            gold.shooter = "Mohammad Tajudeen"; gold.sessionId = "20261112-2058-MT"
            while gold.shot < 30 { gold.record(hit: gold.shot != 12); if gold.pendingStage != nil, gold.shot < 30 { gold.continueFinal() } }
            gold.finishFinal(gold: true)
            try exporter.data(for: gold).write(to: URL(fileURLWithPath: dir).appendingPathComponent("finals-scorecard.pdf"))
        }
        XCTAssertThrowsError(try exporter.data(for: FinalsRound(id: "e", createdAt: "", date: "2026-11-13", startTime: "")))
    }

    /// The final's scorecard carries the same conditions line as a round's (owner, 23 Dec 2026).
    @MainActor
    func testFinalsScorecardShowsTheWeather() throws {
        BWFont.registerFonts()
        var f = FinalsRound(id: "f", createdAt: "2026-12-23T10:00:00.000Z", date: "2026-12-23", startTime: "10:00")
        f.place = "Capri Range"; f.started = true
        for k in 0..<10 { f.record(hit: k != 4) }
        func text(_ f: FinalsRound) throws -> String {
            try XCTUnwrap(PDFDocument(data: FinalsPDFExporter(appVersion: "1.0.1").data(for: f))?.page(at: 0)?.string)
        }
        XCTAssertFalse(try text(f).contains("humidity"), "no line without conditions")
        f.sky = "part"; f.wind = "light"; f.temperature = 24; f.humidity = 55
        let filled = try text(f)
        XCTAssertTrue(filled.contains("Part cloud, 24°C, 55% humidity, light wind"), filled)
        if let dir = ProcessInfo.processInfo.environment["REPORT_PREVIEW_DIR"] {
            try FinalsPDFExporter(appVersion: "1.0.1").data(for: f).write(to: URL(fileURLWithPath: dir).appendingPathComponent("finals-weather.pdf"))
        }
    }

    @MainActor
    func testScorecardRenders() throws {
        let png = try ScorecardImageExporter(breakModel: BreakDistanceModel(), appVersion: "1.0.0").data(for: round())
        XCTAssertGreaterThan(png.count, 10_000)
        let pdf = try ScorecardPDFExporter(breakModel: BreakDistanceModel(), appVersion: "1.0.0").data(for: round())
        XCTAssertTrue(String(decoding: pdf.prefix(5), as: UTF8.self).hasPrefix("%PDF"))
        if let dir = ProcessInfo.processInfo.environment["REPORT_PREVIEW_DIR"] {
            BWFont.registerFonts()
            var preview = fullRound(id: "t", lostAt: [0, 6])
            preview.secondShot[3] = 1.322; preview.secondShot[7] = 1.241   // 2nd shots after a 1st-barrel hit (field trial)
            let timed = try ScorecardImageExporter(breakModel: BreakDistanceModel(), appVersion: "1.0.0").data(for: preview)
            try timed.write(to: URL(fileURLWithPath: dir).appendingPathComponent("scorecard-preview.png"))
            let timedPDF = try ScorecardPDFExporter(breakModel: BreakDistanceModel(), appVersion: "1.0.0").data(for: preview)
            try timedPDF.write(to: URL(fileURLWithPath: dir).appendingPathComponent("scorecard-preview.pdf"))
        }
    }

    /// The PDF's text layer must keep digits, "-" and ":" so a coach can copy, search or read it with VoiceOver.
    /// Inter's tabular digits and its contextual "-"/":" are glyphs with no character, and they dropped out.
    @MainActor
    func testScorecardPDFTextKeepsDigitsDashesAndColons() throws {
        BWFont.registerFonts()
        let pdf = try ScorecardPDFExporter(breakModel: BreakDistanceModel(), appVersion: "1.0.0").data(for: fullRound(id: "t", lostAt: [0, 6]))
        let text = try XCTUnwrap(PDFDocument(data: pdf)?.page(at: 0)?.string)
        // shot times less the timing offset: 0.720 s after the call shows as 0.571 with the 149 ms default (ADR-026)
        for expected in ["17-10-2026 | 03:10pm", "2026-10-17", "0.571", "T1", "2.50 m", "Ver 1.0.0",
                         "Shot times: call to shot less 149 ms offset"] {
            XCTAssertTrue(text.contains(expected), "\"\(expected)\" missing from the PDF text")
        }
        XCTAssertNotNil(text.range(of: #"\d+%"#, options: .regularExpression), "the result percentages lost their digits")
        // the average rows carry a break distance (owner, 15 Nov 2026); misses have none; the after-hit note is gone
        XCTAssertNotNil(text.range(of: #"AVERAGE \d\.\d{3} \d\.\d{3} \d+\.\d"#, options: .regularExpression), "no break average")
        XCTAssertNotNil(text.range(of: #"Miss · 2 \d\.\d{3} \d\.\d{3}\s*–"#, options: .regularExpression), "misses have no break average")
        XCTAssertFalse(text.contains("not in the averages"))
    }

    func testScorecardCarriesTheLIGOWSKYLogo() {
        XCTAssertNotNil(ScorecardView.logo, "ligowsky-logo.png must ship in the TrapReports bundle")
    }
}
