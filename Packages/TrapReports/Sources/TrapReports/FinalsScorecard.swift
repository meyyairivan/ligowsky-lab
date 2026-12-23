import SwiftUI
import UIKit
import TrapCore
import TrapDesign

/// A4 Finals scorecard: header band, shooter and result, details, the 30 targets in stages, footer.
public struct FinalsScorecardView: View {
    public static let pageSize = CGSize(width: 595, height: 842)
    let final: FinalsRound
    let appVersion: String
    public init(final: FinalsRound, appVersion: String) { self.final = final; self.appVersion = appVersion }

    private let ink = Color.black, muted = BW.brandGrey, line = Color(hex: 0xE2E1E1)

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                ReportLogoTile(height: 54) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AppConstants.displayName).font(BWFont.numeric(fixed: 30)).tracking(1.5)
                        Text("Ver \(appVersion)  ·  Olympic Trap").font(BWFont.inter(fixed: 9)).opacity(0.75)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("FINAL").font(BWFont.numeric(fixed: 22)).tracking(1)
                    // with the logo on the left, the version moves to the right, as on the round's scorecard
                    if ReportLogoTile<EmptyView>.available {
                        Text("Ver \(appVersion)  ·  Olympic Trap").font(BWFont.inter(fixed: 9)).opacity(0.75)
                    }
                }
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 30).frame(height: 68).frame(maxWidth: .infinity).background(BW.brandBlueDeep)

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(final.shooter.isEmpty ? "Shooter" : final.shooter).font(BWFont.numeric(fixed: 26)).foregroundStyle(ink)
                        Text(final.displayTitle).font(BWFont.inter(fixed: 10, weight: .semibold)).foregroundStyle(ink)
                        Text([final.place, final.field.map { "Field \($0)" } ?? "", "Scheme \(final.scheme)", "Starting station \(final.startPosition)"]
                            .filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(BWFont.inter(fixed: 9.5)).foregroundStyle(muted)
                        let conditions = ScorecardView.conditions(final)
                        if !conditions.isEmpty { Text(conditions).font(BWFont.inter(fixed: 9.5)).foregroundStyle(muted) }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(final.hits)/\(final.shot)").font(BWFont.numeric(fixed: 40)).foregroundStyle(ink)
                        Text(final.finish?.position ?? "In progress").font(BWFont.inter(fixed: 11, weight: .semibold)).foregroundStyle(ink)
                    }
                }
                ForEach(Array(stages.enumerated()), id: \.offset) { _, s in
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Targets \(s.lowerBound + 1)–\(s.upperBound)  ·  \(final.hits(through: s.upperBound) - final.hits(through: s.lowerBound)) hit")
                            .font(BWFont.inter(fixed: 9, weight: .semibold)).foregroundStyle(muted)
                        HStack(spacing: 4) {
                            ForEach(Array(s), id: \.self) { i in
                                VStack(spacing: 2) {
                                    Text("\(i + 1)").font(BWFont.inter(fixed: 7)).foregroundStyle(muted)
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(final.results[i].map { $0 ? BW.hitFirst.dot : BW.lost.dot } ?? Color(hex: 0xF3F3F3))
                                        .frame(width: 30, height: 18)
                                    Text("\(final.station(at: i)) \(final.direction(at: i).rawValue)").font(BWFont.inter(fixed: 7)).foregroundStyle(muted)
                                }
                            }
                        }
                    }
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(Rectangle().stroke(line, lineWidth: 1))
                }
                Text("One shot per target. Green hit, red lost. Under each box: station and direction (R right, S straight, L left).")
                    .font(BWFont.inter(fixed: 8.5)).foregroundStyle(muted)
            }
            .padding(.horizontal, 30).padding(.top, 18)
            Spacer(minLength: 0)
            Text("Created with \(AppConstants.displayName) Ver \(appVersion)  ·  \(DateText.day(Date()))")
                .font(BWFont.inter(fixed: 8)).foregroundStyle(muted).frame(maxWidth: .infinity).padding(.bottom, 10)
        }
        .frame(width: Self.pageSize.width, height: Self.pageSize.height, alignment: .top)
        .background(Color.white)
        .environment(\.colorScheme, .light)
    }

    /// Stages reached: 1–10, 11–15 … up to the last target shot (at least the first stage).
    private var stages: [Range<Int>] {
        let ends = [0] + FinalsRound.stageEnds
        let last = max(final.shot, 1)
        return (1..<ends.count).compactMap { k in ends[k - 1] < last ? ends[k - 1]..<ends[k] : nil }
    }
}

/// The Finals scorecard as a vector PDF. Call from the main actor.
public struct FinalsPDFExporter: DocumentExporter {
    public typealias Input = FinalsRound
    public let format = ExportFormat.pdf
    let appVersion: String
    public init(appVersion: String) { self.appVersion = appVersion }

    public func filename(for f: FinalsRound) -> String {
        AppConstants.exportName + "-" + (f.displayTitle.isEmpty ? f.date : f.displayTitle) + "-final.pdf"
    }

    public func data(for f: FinalsRound) throws -> Data {
        guard f.shot > 0 else { throw ExportError.nothingToExport }
        return try MainActor.assumeIsolated {
            var box = CGRect(origin: .zero, size: FinalsScorecardView.pageSize)
            let data = NSMutableData()
            guard let consumer = CGDataConsumer(data: data as CFMutableData),
                  let pdf = CGContext(consumer: consumer, mediaBox: &box, [kCGPDFContextTitle: "\(AppConstants.displayName) final \(f.displayTitle)"] as CFDictionary)
            else { throw ExportError.renderFailed }
            let renderer = ImageRenderer(content: FinalsScorecardView(final: f, appVersion: appVersion))
            renderer.proposedSize = ProposedViewSize(FinalsScorecardView.pageSize)
            renderer.render { _, draw in pdf.beginPDFPage(nil); draw(pdf); pdf.endPDFPage() }
            pdf.closePDF()
            guard data.length > 0 else { throw ExportError.renderFailed }
            return data as Data
        }
    }
}

/// What the Finals analysis PDF needs.
public struct FinalsAnalysisPDFInput {
    public let finals: [FinalsRound]
    public let shooter: String
    /// "All finals", "Finals at Kongunadu (KRC)".
    public let scopeTitle: String
    public let made: Date
    public init(finals: [FinalsRound], shooter: String, scopeTitle: String, made: Date = Date()) {
        self.finals = finals; self.shooter = shooter; self.scopeTitle = scopeTitle; self.made = made
    }
}

/// The Finals analysis (pies, stages, direction, station, trap, findings) as an A4 PDF: the on-screen view laid out
/// once at page width and cut into pages, a band on top of each page and page numbers below. Call from the main actor.
public struct FinalsAnalysisPDFExporter: DocumentExporter {
    public typealias Input = FinalsAnalysisPDFInput
    public let format = ExportFormat.pdf
    let appVersion: String
    public init(appVersion: String) { self.appVersion = appVersion }

    public func filename(for input: FinalsAnalysisPDFInput) -> String {
        "\(AppConstants.exportName)-finals-analysis-\(DateText.day(input.made)).pdf"
    }

    static let page = CGSize(width: 595, height: 842)
    static let margin: CGFloat = 30
    static let head: CGFloat = 96
    static let foot: CGFloat = 30

    public func data(for input: FinalsAnalysisPDFInput) throws -> Data {
        guard input.finals.contains(where: { $0.shot > 0 }) else { throw ExportError.nothingToExport }
        return try MainActor.assumeIsolated { try render(input) }
    }

    @MainActor private func render(_ input: FinalsAnalysisPDFInput) throws -> Data {
        let width = Self.page.width - 2 * Self.margin
        let body = FinalsAnalysisView(FinalsAnalysis(input.finals), title: input.scopeTitle, columns: 2)
            .frame(width: width).paperEnvironment()
        let host = UIHostingController(rootView: body)
        let total = ceil(host.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height)
        let slice = Self.page.height - Self.head - Self.foot - 10
        let pages = max(1, Int(ceil(total / slice)))
        var box = CGRect(origin: .zero, size: Self.page)
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let pdf = CGContext(consumer: consumer, mediaBox: &box, [kCGPDFContextTitle: "\(AppConstants.displayName) finals analysis"] as CFDictionary)
        else { throw ExportError.renderFailed }
        let subtitle = "\(input.shooter.isEmpty ? "Shooter" : input.shooter)  ·  \(input.scopeTitle)  ·  made \(DateText.day(input.made))"
        for n in 0..<pages {
            let page = VStack(spacing: 0) {
                Group { if ReportLogoTile<EmptyView>.available {
                    // the logo on the left; the line under the title sits on the right, beside it
                    HStack(spacing: 12) {
                        ReportLogoTile(height: 58) { EmptyView() }
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("FINALS ANALYSIS").font(BWFont.numeric(fixed: 18)).tracking(1).foregroundStyle(Color.white)
                            Text(subtitle)
                                .font(BWFont.inter(fixed: 9)).foregroundStyle(Color.white.opacity(0.85))
                                .lineLimit(1).minimumScaleFactor(0.6)
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(AppConstants.displayName).font(BWFont.numeric(fixed: 24)).tracking(1.5)
                            Spacer()
                            Text("FINALS ANALYSIS").font(BWFont.numeric(fixed: 18)).tracking(1)
                        }
                        .foregroundStyle(Color.white)
                        Text(subtitle)
                            .font(BWFont.inter(fixed: 9)).foregroundStyle(Color.white.opacity(0.85))
                    }
                } }
                .padding(.horizontal, Self.margin).frame(width: Self.page.width, height: Self.head - 20, alignment: .leading)
                .background(BW.brandBlueDeep)
                .padding(.bottom, 20)
                body.offset(y: -CGFloat(n) * slice)
                    .frame(width: width, height: slice, alignment: .top).clipped()
                Spacer(minLength: 0)
                Text("\(AppConstants.displayName) Ver \(appVersion)  ·  Page \(n + 1) of \(pages)")
                    .font(BWFont.inter(fixed: 8)).foregroundStyle(BW.brandGrey).padding(.bottom, 12)
            }
            .frame(width: Self.page.width, height: Self.page.height, alignment: .top)
            .background(Color.white)
            .environment(\.colorScheme, .light)
            let r = ImageRenderer(content: page)
            r.proposedSize = ProposedViewSize(Self.page)
            r.render { _, draw in pdf.beginPDFPage(nil); draw(pdf); pdf.endPDFPage() }
        }
        pdf.closePDF()
        guard data.length > 0 else { throw ExportError.renderFailed }
        return data as Data
    }
}
