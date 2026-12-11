import XCTest
import TrapCore
import TrapDesign
import TrapReports
import TrapPlatform
@testable import TrapApp

/// Writes every analysis PDF made from the demo data into REPORT_EXPORT_DIR. Skipped unless that is set.
@MainActor
final class ReportExportRun: XCTestCase {
    func testWriteAllAnalysisPDFs() throws {
        guard let dir = ProcessInfo.processInfo.environment["REPORT_EXPORT_DIR"] else { throw XCTSkip("REPORT_EXPORT_DIR not set") }
        BWFont.registerFonts()
        let out = URL(fileURLWithPath: dir)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let rounds = DemoMode.sampleRounds()
        let finals = DemoMode.sampleFinals()
        let shooter = "Mohammad Tajudeen"
        let model = BreakDistanceModel()
        let made = Date()
        var n = 0
        func write(_ name: String, _ data: Data) throws {
            n += 1
            try data.write(to: out.appendingPathComponent(String(format: "%02d ", n) + name + ".pdf"))
        }
        func roundsPDF(_ list: [Round], _ title: String) throws {
            let scheme = Analysis.dominantScheme(list) ?? Schemes.defaultScheme
            let input = AnalysisPDFInput(report: AnalysisReport(rounds: list, scheme: scheme, breakModel: model), shooter: shooter,
                                         scopeTitle: "\(title) · \(list.count) round\(list.count == 1 ? "" : "s")", made: made)
            try write("Training & Competition - \(title)", AnalysisPDFExporter(appVersion: AppInfo.version).data(for: input))
        }
        // Training & Competition
        try roundsPDF(rounds, "All ranges, all types")
        for t in ["Training", "Competition"] { try roundsPDF(rounds.filter { $0.type == t }, "\(t) only") }
        for r in DemoMode.ranges { try roundsPDF(rounds.filter { $0.place == r }, r) }
        // Finals analysis
        let finalsExporter = FinalsAnalysisPDFExporter(appVersion: AppInfo.version)
        try write("Finals analysis - All finals", finalsExporter.data(for: FinalsAnalysisPDFInput(finals: finals, shooter: shooter, scopeTitle: "All finals · \(finals.count)", made: made)))
        for r in DemoMode.ranges {
            let at = finals.filter { $0.place == r }
            guard !at.isEmpty else { continue }
            try write("Finals analysis - \(r)", finalsExporter.data(for: FinalsAnalysisPDFInput(finals: at, shooter: shooter, scopeTitle: "Finals at \(r) · \(at.count)", made: made)))
        }
        // Each final's scorecard
        for f in finals.sorted(by: { $0.createdAt < $1.createdAt }) {
            try write("Final scorecard - \(f.date) - \(f.finish?.position ?? "In progress")", FinalsPDFExporter(appVersion: AppInfo.version).data(for: f))
        }
        // 12 Seconds (ADR‑031): a report of its own
        try write("12 Seconds - All rounds", TwelveSecondsPDFExporter(appVersion: AppInfo.version).data(for: TwelveSecondsPDFInput(
            report: TwelveSeconds.report(rounds), shooter: shooter, scopeTitle: "All rounds · \(rounds.count) rounds", made: made)))
        if let full = rounds.first(where: { $0.isComplete }) {
            var r = full; r.shooter = shooter
            try write("12 Seconds shot record - \(r.date)", TwelveSecondsRoundPDFExporter(appVersion: AppInfo.version, made: made).data(for: r))
        }
        XCTAssertGreaterThan(n, 10)
    }
}
