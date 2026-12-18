import Observation
import SwiftUI
import TrapCore
import TrapData
import TrapDesign
import TrapPlatform
import TrapReports

/// The Rounds list: column fetches through `fetchSummaries` with a filter, 60 rows a page (CLAUDE.md rule 14).
@MainActor
@Observable
final class RoundsModel {
    static let pageSize = 60
    // The list reloads when `filter` changes (the view watches it).
    var text = ""
    var scheme: Int?
    var type: String?
    var fullOnly = false
    private(set) var rows: [RoundSummary] = []
    private(set) var total = 0
    private(set) var error: DisplayError?
    /// The last deleted round, kept for Undo.
    private(set) var deleted: Round?

    @ObservationIgnored let repository: RoundRepository
    init(repository: RoundRepository) { self.repository = repository }

    /// A round is listed once something is entered for a target; a blank one stays out.
    var filter: RoundFilter { RoundFilter(scheme: scheme, type: type, fullOnly: fullOnly, startedOnly: true, text: text) }
    var hasMore: Bool { rows.count < total }

    func reload() {
        do {
            rows = try TrapLog.measure("rounds first page") { try repository.fetchSummaries(filter, limit: Self.pageSize, offset: 0) }
            total = try repository.count(filter)
            error = nil
        } catch { self.error = DisplayError(any: error) }
    }

    func loadMore() {
        guard hasMore else { return }
        do { rows += try repository.fetchSummaries(filter, limit: Self.pageSize, offset: rows.count) } catch { self.error = DisplayError(any: error) }
    }

    func delete(_ id: String) {
        do {
            deleted = try repository.fetch(id: id)
            try repository.delete(id: id)
            reload()
        } catch { self.error = DisplayError(any: error) }
    }

    func undoDelete() {
        guard let r = deleted else { return }
        do { try repository.save(r); deleted = nil; reload() } catch { self.error = DisplayError(any: error) }
    }
}

@MainActor
struct RoundsScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.breakpoint) private var breakpoint
    @State private var model: RoundsModel?
    /// The open round: shown beside the list when the page is split, and pushed over it (`pushed`) when it is
    /// not. One value for both, so the round stays open when an iPad is turned.
    @State private var selected: String?
    @AppStorage(AppState.sectionKey) private var section = AppSection.rounds.rawValue
    /// The round pushed over the list; nil while the page is split.
    @State private var pushed: String?
    /// The page's width as the shell measures it (`\.pageWidth`). Kept in state and also reported by the pushed
    /// round: the list under a pushed round is neither laid out nor updated when the device turns.
    @State private var width: CGFloat = 0

    private var isSplit: Bool { AdaptiveSplit<EmptyView, EmptyView>.splits(width: width, breakpoint: breakpoint) }

    /// `pushed`, but on iPad nothing once the place is no longer Rounds (the sidebar, "Open in Record"): left
    /// pushed, the round's page stayed on top of the next place. An iPhone keeps each place's pushed screens.
    private var pushedHere: Binding<String?> {
        Binding(get: { breakpoint.isSplit && section != AppSection.rounds.rawValue ? nil : pushed }, set: { pushed = $0 })
    }

    private func open(_ id: String) {
        selected = id
        if !isSplit { pushed = id }
    }

    /// The device was turned (or the window resized): move the open round between the two layouts.
    private func widthChanged(_ w: CGFloat) {
        let wasSplit = isSplit
        width = w
        if isSplit { pushed = nil } else if wasSplit, pushed == nil { pushed = selected }
    }

    var body: some View {
        Group {
            if let model {
                AdaptiveSplit {
                    RoundsList(model: model, selected: selected, open: open)
                } detail: {
                    if let id = selected { RoundDetail(id: id, rounds: model) } else {
                        Text("Pick a round").font(BWFont.secondary).foregroundStyle(BW.textMuted)
                            .frame(maxWidth: .infinity, maxHeight: .infinity).background(BW.surface)
                    }
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle("Rounds")
        .modifier(PageWidthReport(report: widthChanged))
        .navigationDestination(item: pushedHere) { id in
            if let model {
                RoundDetail(id: id, rounds: model).bottomNavClearance().modifier(PageWidthReport(report: widthChanged))
            }
        }
        // Back from a pushed round closes it; a round that moved beside the list (the page split) stays open
        .onChange(of: pushed) { _, p in if p == nil, !isSplit { selected = nil } }
        .task(id: app.libraryVersion) {
            let m = model ?? RoundsModel(repository: app.repository)
            m.reload()
            model = m
        }
        .onChange(of: app.record.round) { _, _ in model?.reload() }
    }
}

/// Reports the shell's page width from wherever it is attached, at once and on every change.
private struct PageWidthReport: ViewModifier {
    @Environment(\.pageWidth) private var pageWidth
    let report: (CGFloat) -> Void
    func body(content: Content) -> some View {
        content.onChange(of: pageWidth, initial: true) { _, w in report(w) }
    }
}

@MainActor
private struct RoundsList: View {
    @Bindable var model: RoundsModel
    let selected: String?
    let open: (String) -> Void
    @Environment(\.splitActive) private var splitActive
    @Environment(AppModel.self) private var app

    var body: some View {
        List {
            Section {
                filters
                if let e = model.error { MessageLine(error: e, note: nil) }
                if model.deleted != nil {
                    Button("Undo delete") { model.undoDelete() }.buttonStyle(.bwSecondary)
                }
                if model.type != FinalsRound.type {
                    Text("\(model.total) " + (model.total == 1 ? "round" : "rounds")).font(BWFont.note).foregroundStyle(BW.textMuted)
                }
            }
            .listRowBackground(Color.clear)
            if model.type == FinalsRound.type {
                FinalsListSection()
            } else {
            Section {
                if model.rows.isEmpty {
                    Text("No saved rounds yet. Record a round on the Record tab. It appears here with its score.")
                        .font(BWFont.secondary).foregroundStyle(BW.textSecondary)
                }
                ForEach(model.rows) { row in
                    rowLink(row)
                        .swipeActions { Button("Delete", role: .destructive) { model.delete(row.id) } }
                        .onAppear { if row.id == model.rows.last?.id { model.loadMore() } }
                }
            }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(BW.surface)
        // in the navigation bar: iOS 26 otherwise puts the field at the bottom, under the bottom nav
        .searchable(text: $model.text, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Range or session id")
        .onChange(of: model.filter) { _, _ in model.reload() }
    }

    @ViewBuilder private func rowLink(_ row: RoundSummary) -> some View {
        // A button in both layouts: the screen shows the round beside the list or pushes it (`RoundsScreen.open`).
        Button { open(row.id) } label: {
            RoundRow(row: row, selected: splitActive && selected == row.id, chevron: !splitActive)
        }
        .buttonStyle(.plain)
    }

    /// The three filters on one line without scrolling: the widest look that fits the row (a phone takes the tighter
    /// ones), and a sideways scroll only when even that is too wide (accessibility text sizes).
    private var filters: some View {
        ViewThatFits(in: .horizontal) {
            filterRow(.regular)
            filterRow(.compact)
            filterRow(.tight)
            ScrollView(.horizontal, showsIndicators: false) { filterRow(.tight) }
        }
    }

    private func filterRow(_ fit: FilterChip.Fit) -> some View {
        HStack(spacing: BWMetrics.s2) {
            Menu {
                Button("All schemes") { model.scheme = nil }
                ForEach(Array(Schemes.numbers), id: \.self) { n in Button("Scheme \(n)") { model.scheme = n } }
            } label: {
                FilterChip(title: model.scheme.map { "Scheme \($0)" } ?? "All schemes", active: model.scheme != nil, menu: true, fit: fit)
            }
            Menu {
                Button("All types") { model.type = nil }
                Button("Training") { model.type = "Training" }
                Button("Competition") { model.type = "Competition" }
                Button("Finals") { model.type = "Finals" }
            } label: {
                FilterChip(title: model.type ?? "All types", active: model.type != nil, menu: true, fit: fit)
            }
            Button { model.fullOnly.toggle() } label: {
                FilterChip(title: "Full rounds", active: model.fullOnly, menu: false, fit: fit)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(model.fullOnly ? .isSelected : [])
        }
        .fixedSize(horizontal: true, vertical: false)
        .padding(.vertical, BWMetrics.s1)   // room for the chips' edge
    }
}

/// One filter of the Rounds list: a 44 pt glass chip, filled with the accent while the filter narrows the list.
@MainActor
private struct FilterChip: View {
    let title: String
    let active: Bool
    let menu: Bool
    var fit: Fit = .regular

    /// How much room a chip takes: `regular` with a menu chevron and wide padding, `compact` with narrower padding,
    /// `tight` without the chevron (the menus still open on tap). Height stays 44 pt in all three.
    enum Fit { case regular, compact, tight }

    var body: some View {
        let shape = Capsule(style: .continuous)
        HStack(spacing: BWMetrics.s1) {
            Text(title).lineLimit(1)
            if menu && fit != .tight {
                Image(systemName: "chevron.down").font(BWFont.note.weight(.semibold)).accessibilityHidden(true)
            }
        }
        .font(BWFont.secondary.weight(.semibold))
        .foregroundStyle(active ? BW.onAccent : BW.tint)
        .padding(.horizontal, fit == .regular ? BWMetrics.s4 : BWMetrics.s3)
        .frame(minHeight: BWMetrics.actionHeight)
        .background(active ? BW.accentFill : BW.glassFill, in: shape)
        .overlay(shape.strokeBorder(active ? Color.clear : BW.glassBorder, lineWidth: BWMetrics.hairline))
        .contentShape(shape)
    }
}

@MainActor
private struct RoundRow: View {
    let row: RoundSummary
    let selected: Bool
    /// The mark of a row that opens a page of its own (the list is not split).
    var chevron = false
    var body: some View {
        HStack(spacing: BWMetrics.s3) {
            VStack(spacing: 0) {
                Text("\(row.score)").font(BWFont.valueLarge)
                Text("/\(row.recorded)").font(BWFont.note).foregroundStyle(BW.textMuted)
            }
            .frame(minWidth: 52)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title.isEmpty ? row.date : row.title).font(BWFont.body.weight(.semibold))   // the title starts with the date
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text([row.place, "Scheme \(row.scheme)", row.type].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(BWFont.secondary).foregroundStyle(BW.textSecondary)
            }
            Spacer()
            if row.isFull { BWPill("25", status: BW.success) }
            if chevron {
                Image(systemName: "chevron.right").font(BWFont.note.weight(.semibold)).foregroundStyle(BW.textMuted)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, BWMetrics.s1)
        .contentShape(Rectangle())
        .listRowBackground(selected ? BW.surfaceAlt : BW.paper)
        .accessibilityElement(children: .combine)
    }
}

/// One round: the scorecard drawn live and, when the round has 12 Seconds times, its shot record under it
/// (ADR‑031); open in Record, share.
@MainActor
struct RoundDetail: View {
    let id: String
    let rounds: RoundsModel
    @Environment(AppModel.self) private var app
    @AppStorage(AppState.sectionKey) private var section = AppSection.record.rawValue
    @State private var round: Round?
    /// When the page was opened: the "Made" line of the shot record.
    @State private var opened = Date()
    @Environment(\.breakpoint) private var breakpoint
    @State private var width: CGFloat = 0
    @Environment(\.splitActive) private var splitActive

    /// Beside the list (iPad in landscape) the page is still Rounds: the bar's title stands over the list, and the
    /// round's name is on the scorecard. Pushed on its own, the page is named after the round.
    private var title: String {
        if splitActive { return "Rounds" }
        return round.map { $0.displayTitle.isEmpty ? "Round" : $0.displayTitle } ?? "Round"
    }

    /// The scorecard's scale on the page: 0.6 on a phone, as wide as the page on a tablet (up to 1.4, where the
    /// A4 page is still sharp and most of it shows without scrolling).
    private var scale: CGFloat {
        guard breakpoint.isSplit, width > 0 else { return 0.6 }
        return min(1.4, max(0.6, width / ScorecardView.pageSize.width))
    }

    var body: some View {
        ScreenScroll(title: title) {
            if let r = round {
                HStack(spacing: BWMetrics.s2) {
                    Button("Open in Record") { app.record.open(id: r.id); section = AppSection.record.rawValue }
                        .buttonStyle(.bwPrimary)
                    ShareRoundButton(round: r)
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                sheet(ScorecardView.pageSize, zoomable: true) {
                    ScorecardView(round: r, breakModel: BreakDistanceModel(settings: app.settings.breakDistance), appVersion: AppInfo.version)
                }
                .accessibilityLabel("Scorecard, \(r.score) of \(r.recorded)")
                if TwelveSeconds.hasTimes(r) {
                    sheet(TwelveSecondsRoundPage.pageSize, zoomable: true) {
                        TwelveSecondsRoundPage(round: r, appVersion: AppInfo.version, made: opened)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("12 Seconds shot record, a line for each target")
                    .accessibilityIdentifier("rounds.shotRecord")
                }
            } else {
                Text("This round is no longer saved.").font(BWFont.secondary).foregroundStyle(BW.textMuted)
            }
        }
        .task(id: id) { round = try? app.repository.fetch(id: id) }
    }

    /// A page as it is exported, at the page's scale: white paper in light and dark, with the raised shadow.
    /// A zoomable page is enlarged with two fingers inside its own frame.
    private func sheet<Page: View>(_ size: CGSize, zoomable: Bool = false, @ViewBuilder page: () -> Page) -> some View {
        let frame = CGSize(width: size.width * scale, height: size.height * scale)
        let paper = page()
            .frame(width: size.width, height: size.height)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: frame.width, height: frame.height, alignment: .topLeading)
        return Group {
            if zoomable { PinchZoom(size: frame) { paper }.id(id) } else { paper }
        }
        .environment(\.colorScheme, .light)
        .bwShadow(.raised)
    }
}

/// A page that is enlarged with two fingers inside its own frame (1× to 4×, about the point between the fingers)
/// and, while enlarged, moved with one finger. At 1× the frame takes no drag, so the screen scrolls as before.
private struct PinchZoom<Content: View>: View {
    /// The frame on the screen; the content is laid out at this size.
    let size: CGSize
    @ViewBuilder var content: Content

    /// Where a pinch or a drag began. Keyed by the gesture's start point, so a cancelled gesture leaves nothing behind.
    private struct Start { let at: CGPoint; let zoom: CGFloat; let offset: CGSize }

    static var range: ClosedRange<CGFloat> { 1...4 }
    @State private var zoom: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var start: Start?

    var body: some View {
        content
            .scaleEffect(zoom, anchor: .topLeading)
            .offset(offset)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .clipped()
            .contentShape(Rectangle())
            .gesture(pinch)
            .highPriorityGesture(zoom > 1 ? pan : nil)
            .accessibilityZoomAction { action in
                let centre = CGPoint(x: size.width / 2, y: size.height / 2)
                set(zoom: action.direction == .zoomIn ? zoom * 2 : zoom / 2, about: centre, from: Start(at: centre, zoom: zoom, offset: offset))
            }
    }

    private var pinch: some Gesture {
        MagnifyGesture().onChanged { value in
            let from = began(at: value.startLocation)
            set(zoom: from.zoom * value.magnification, about: value.startLocation, from: from)
        }
    }

    private var pan: some Gesture {
        DragGesture().onChanged { value in
            let from = began(at: value.startLocation)
            offset = clamped(CGSize(width: from.offset.width + value.translation.width,
                                    height: from.offset.height + value.translation.height), zoom: zoom)
        }
    }

    /// The state the running gesture started from.
    private func began(at point: CGPoint) -> Start {
        if let start, start.at == point { return start }
        let new = Start(at: point, zoom: zoom, offset: offset)
        start = new
        return new
    }

    /// Zooms so that the content under `point` stays under it.
    private func set(zoom wanted: CGFloat, about point: CGPoint, from: Start) {
        let z = min(Self.range.upperBound, max(Self.range.lowerBound, wanted))
        let k = z / from.zoom
        offset = clamped(CGSize(width: point.x - (point.x - from.offset.width) * k,
                                height: point.y - (point.y - from.offset.height) * k), zoom: z)
        zoom = z
    }

    /// The paper never leaves its frame.
    private func clamped(_ o: CGSize, zoom z: CGFloat) -> CGSize {
        CGSize(width: min(0, max(size.width * (1 - z), o.width)), height: min(0, max(size.height * (1 - z), o.height)))
    }
}
