import SwiftUI
import UIKit
import TrapCore
import TrapDesign

/// What the Analysis PDF needs besides the figures: who, which rounds, and the lines under the name.
public struct AnalysisPDFInput {
    public let report: AnalysisReport
    public let shooter: String
    /// "All rounds", "Latest 5 rounds", "One round · 20261017-1510-MT".
    public let scopeTitle: String
    /// Lines under the scope: round id, date, type, weather … for one round.
    public let details: [String]
    /// How break distances are estimated (Timer → Break distance settings).
    public let breakNote: String?
    public let made: Date
    public init(report: AnalysisReport, shooter: String, scopeTitle: String, details: [String] = [], breakNote: String? = nil, made: Date = Date()) {
        self.report = report; self.shooter = shooter; self.scopeTitle = scopeTitle; self.details = details; self.breakNote = breakNote; self.made = made
    }
}

/// The performance report as an A4 PDF with vector text: the same sections as the Analysis screen, packed onto pages
/// in report order, a band at the start of each group (Overview, Traps, Breaks, Timing), page numbers in the footer.
/// Call from the main actor (exports start from screens).
public struct AnalysisPDFExporter: DocumentExporter {
    public typealias Input = AnalysisPDFInput
    public let format = ExportFormat.pdf
    let appVersion: String
    public init(appVersion: String) { self.appVersion = appVersion }

    public func filename(for input: AnalysisPDFInput) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyyMMdd-HHmm"
        return "\(AppConstants.exportName)-analysis-\(f.string(from: input.made)).pdf"
    }

    public func data(for input: AnalysisPDFInput) throws -> Data {
        guard input.report.results.targets > 0 else { throw ExportError.nothingToExport }
        return try MainActor.assumeIsolated { try render(input) }
    }

    static let page = CGSize(width: 595, height: 842)
    static let margin: CGFloat = 30
    static let width = page.width - 2 * margin
    static let gap: CGFloat = 10
    static let footer: CGFloat = 34

    @MainActor private func render(_ input: AnalysisPDFInput) throws -> Data {
        let blocks = Self.blocks(input)
        let firstHead = Self.measure(AnalysisPDFTitle(input: input, appVersion: appVersion))
        let laterHead = Self.measure(AnalysisPDFRunningHead())
        // pack the blocks: keep a band with the block that follows it, start a new page when the next one does not fit
        var pages: [[Int]] = [[]]
        var room = Self.page.height - firstHead - Self.footer - Self.gap
        var k = 0
        while k < blocks.count {
            let keep = blocks[k].isBand && k + 1 < blocks.count ? [k, k + 1] : [k]
            let need = keep.reduce(0) { $0 + blocks[$1].height + Self.gap }
            if need > room, !pages[pages.count - 1].isEmpty {
                pages.append([])
                room = Self.page.height - laterHead - Self.footer - Self.gap
            }
            pages[pages.count - 1].append(contentsOf: keep)
            room -= need
            k += keep.count
        }

        var box = CGRect(origin: .zero, size: Self.page)
        let data = NSMutableData()
        let info: [CFString: Any] = [kCGPDFContextTitle: "\(AppConstants.displayName) analysis \(input.shooter)",
                                     kCGPDFContextCreator: "\(AppConstants.displayName) \(appVersion)"]
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let pdf = CGContext(consumer: consumer, mediaBox: &box, info as CFDictionary) else { throw ExportError.renderFailed }
        for (n, list) in pages.enumerated() {
            let page = AnalysisPDFPage(input: input, appVersion: appVersion, number: n + 1, of: pages.count,
                                       blocks: list.map { blocks[$0].view })
            let renderer = ImageRenderer(content: page)
            renderer.proposedSize = ProposedViewSize(Self.page)
            renderer.render { _, draw in
                pdf.beginPDFPage(nil)
                draw(pdf)
                pdf.endPDFPage()
            }
        }
        pdf.closePDF()
        guard data.length > 0 else { throw ExportError.renderFailed }
        return data as Data
    }

    struct Block {
        let view: AnyView
        let height: CGFloat
        let isBand: Bool
    }

    @MainActor static func blocks(_ input: AnalysisPDFInput) -> [Block] {
        var out: [Block] = []
        for s in ReportSection.shown(for: input.report) {
            if let band = s.band {
                let v = AnyView(AnalysisPDFBand(title: band))
                out.append(Block(view: v, height: measure(v), isBand: true))
            }
            // long sections go in page-sized pieces so a page is not left half empty
            let views: [AnyView]
            switch s {
            case .conditions:
                let g = input.report.conditions
                views = stride(from: 0, to: g.count, by: 2).map { k in
                    AnyView(ConditionBars(groups: Array(g[k..<min(k + 2, g.count)]), head: k == 0).reportCard())
                }
            case .trapBars:
                let n = input.report.trap.traps.count
                views = stride(from: 0, to: n, by: 8).map { k in AnyView(TrapBars(trap: input.report.trap, range: k..<min(k + 8, n)).reportCard()) }
            case .trapTable:
                let n = input.report.trap.traps.count
                views = stride(from: 0, to: n, by: 10).map { k in AnyView(TrapTable(trap: input.report.trap, range: k..<min(k + 10, n)).reportCard()) }
            default:
                views = [AnyView(ReportSectionView(s, report: input.report, tileColumns: 4, breakNote: input.breakNote))]
            }
            for v in views { out.append(Block(view: v, height: measure(v), isBand: false)) }
        }
        return out
    }

    /// Height of a view laid out at the page's content width in the page's environment, plus a little slack.
    @MainActor static func measure<V: View>(_ v: V) -> CGFloat {
        let host = UIHostingController(rootView: v.frame(width: width).paperEnvironment())
        let h = host.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height
        return ceil(h * 1.03) + 2
    }
}

extension View {
    /// White paper, light appearance, standard text size, fixed layout.
    func paperEnvironment() -> some View {
        self.environment(\.colorScheme, .light)
            .environment(\.reportMedium, .paper)
            .environment(\.dynamicTypeSize, .medium)
    }
}

private let deep = BW.brandBlueDeep

/// Page 1 header: brand band, shooter, rounds covered, details, date made.
struct AnalysisPDFTitle: View {
    let input: AnalysisPDFInput
    let appVersion: String
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                ReportLogoTile(height: 56) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AppConstants.displayName).font(BWFont.numeric(fixed: 30)).tracking(1.5)
                        Text("Ver \(appVersion)  ·  Olympic Trap").font(BWFont.inter(fixed: 9)).opacity(0.75)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("ANALYSIS").font(BWFont.numeric(fixed: 22)).tracking(1)
                    // with the logo on the left, the version moves to the right
                    Text(ReportLogoTile<EmptyView>.available ? "Performance report  ·  Ver \(appVersion)" : "Performance report")
                        .font(BWFont.inter(fixed: 9)).opacity(0.75)
                }
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, AnalysisPDFExporter.margin).frame(height: 70)
            .frame(maxWidth: .infinity).background(deep)
            VStack(alignment: .leading, spacing: 3) {
                Text(input.shooter.isEmpty ? "Shooter" : input.shooter).font(BWFont.numeric(fixed: 26)).foregroundStyle(Color.black)
                Text(input.scopeTitle).font(BWFont.inter(fixed: 11, weight: .semibold)).foregroundStyle(Color.black)
                ForEach(input.details, id: \.self) { Text($0).font(BWFont.inter(fixed: 9.5)).foregroundStyle(BW.brandGrey) }
                Text("Made " + input.made.formatted(date: .abbreviated, time: .shortened)).font(BWFont.inter(fixed: 9.5)).foregroundStyle(BW.brandGrey)
            }
            .padding(.horizontal, AnalysisPDFExporter.margin).padding(.top, 14).padding(.bottom, 4)
        }
        .frame(width: AnalysisPDFExporter.page.width, alignment: .leading)
    }
}

/// Band at the top of pages 2 onwards.
struct AnalysisPDFRunningHead: View {
    var body: some View {
        HStack {
            if ReportLogoTile<EmptyView>.available {
                ReportLogoTile(height: 30) { EmptyView() }
                Spacer()
                Text("ANALYSIS").font(BWFont.numeric(fixed: 18)).tracking(1)
            } else {
                Text("\(AppConstants.displayName)  ·  ANALYSIS").font(BWFont.numeric(fixed: 18)).tracking(1)
            }
        }
            .foregroundStyle(Color.white)
            .padding(.horizontal, AnalysisPDFExporter.margin)
            .frame(width: AnalysisPDFExporter.page.width, height: 40, alignment: .leading)
            .background(deep)
            .padding(.bottom, 12)
    }
}

/// Group heading inside the page (Overview, Traps, Breaks, Timing).
struct AnalysisPDFBand: View {
    let title: String
    var body: some View {
        Text(title.uppercased()).font(BWFont.numeric(fixed: 17)).tracking(1).foregroundStyle(Color.white)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(deep)
    }
}

struct AnalysisPDFPage: View {
    let input: AnalysisPDFInput
    let appVersion: String
    let number: Int
    let of: Int
    let blocks: [AnyView]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if number == 1 { AnalysisPDFTitle(input: input, appVersion: appVersion) } else { AnalysisPDFRunningHead() }
            VStack(alignment: .leading, spacing: AnalysisPDFExporter.gap) {
                ForEach(Array(blocks.enumerated()), id: \.offset) { _, b in b }
            }
            .frame(width: AnalysisPDFExporter.width, alignment: .leading)
            .padding(.horizontal, AnalysisPDFExporter.margin)
            .padding(.top, AnalysisPDFExporter.gap)
            Spacer(minLength: 0)
            Text("\(AppConstants.displayName) Ver \(appVersion)  ·  Page \(number) of \(of)")
                .font(BWFont.inter(fixed: 8)).foregroundStyle(BW.brandGrey)
                .frame(maxWidth: .infinity).padding(.bottom, 12)
        }
        .frame(width: AnalysisPDFExporter.page.width, height: AnalysisPDFExporter.page.height, alignment: .top)
        .background(Color.white)
        .paperEnvironment()
    }
}
