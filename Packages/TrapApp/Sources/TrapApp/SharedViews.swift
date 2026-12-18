import SwiftUI
import TrapCore
import TrapDesign

extension TargetResult {
    /// Button and ledger text.
    var title: String {
        switch self { case .hitFirst: return "Hit 1st"; case .hitSecond: return "Hit 2nd"; case .lost: return "Lost" }
    }
    var status: BW.Status {
        switch self { case .hitFirst: return BW.hitFirst; case .hitSecond: return BW.hitSecond; case .lost: return BW.lost }
    }
}

/// Seconds as the page shows them: "0.613".
func secondsText(_ v: Double?) -> String { v.map { JSText.fixed($0, 3) } ?? "–" }

/// The 25 targets in one strip, coloured by result; the current target is outlined. Tap to go to a target.
@MainActor
struct ScoreStrip: View {
    let round: Round
    var current: Int?
    var onSelect: ((Int) -> Void)?
    @Environment(\.breakpoint) private var breakpoint

    /// Height of a drawn tile; the tap area around it is the full touch target.
    private let tileHeight: CGFloat = 28

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<Round.targetCount, id: \.self) { i in
                let r = round.results[i]
                Button { onSelect?(i) } label: {
                    // colour only: green 1st barrel, amber 2nd, red lost, grey not shot yet (owner's decision, 13 Nov 2026)
                    RoundedRectangle(cornerRadius: BWMetrics.radiusXS)
                        .fill(r?.status.dot ?? BW.surfaceAlt)
                        .frame(maxWidth: .infinity, minHeight: tileHeight, maxHeight: tileHeight)
                        .overlay(RoundedRectangle(cornerRadius: BWMetrics.radiusXS).stroke(i == current ? BW.accent : (r == nil ? BW.border : Color.clear), lineWidth: i == current ? BWMetrics.rule : BWMetrics.hairline))
                        .padding(.vertical, max(0, (breakpoint.minTouchTarget - tileHeight) / 2))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(onSelect == nil)
                .accessibilityLabel("Target \(i + 1), \(round.directions[i]?.name ?? "no direction"), \(r?.title ?? "no result")")
            }
        }
    }
}

/// Content that is enlarged with two fingers (1× to 4×, about the point between the fingers) and, while enlarged,
/// moved with one finger. At 1× it takes no drag, so the screen scrolls as before.
///
/// A page (`size` given) is enlarged inside its own frame. A strip (`growsTall`) keeps its width and grows taller
/// with the zoom, so nothing of it is cut off and it only moves sideways.
struct PinchZoom<Content: View>: View {
    /// The frame on the screen, when the caller fixes it; nil when the content sets its own size.
    var size: CGSize?
    /// The frame grows taller with the zoom.
    var growsTall = false
    @ViewBuilder var content: Content

    /// Where a pinch or a drag began. Keyed by the gesture's start point, so a cancelled gesture leaves nothing behind.
    private struct Start { let at: CGPoint; let zoom: CGFloat; let offset: CGSize }

    static var range: ClosedRange<CGFloat> { 1...4 }
    @State private var zoom: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var start: Start?
    /// The content's own size at 1×.
    @State private var measured: CGSize = .zero

    private var base: CGSize { size ?? measured }

    /// The height of the frame on the screen; nil leaves it to the content.
    private var frameHeight: CGFloat? {
        guard growsTall else { return size?.height }
        return base.height > 0 ? base.height * zoom : nil
    }

    var body: some View {
        content
            .onGeometryChange(for: CGSize.self) { $0.size } action: { measured = $0 }
            .scaleEffect(zoom, anchor: .topLeading)
            .offset(offset)
            .frame(width: size?.width, height: frameHeight, alignment: .topLeading)
            // at 1× nothing is cut (a selection ring may reach past the edge); enlarged, the frame is the edge
            .clipShape(Rectangle().inset(by: zoom > 1 ? 0 : -BWMetrics.s2))
            .contentShape(Rectangle())
            // before the content's own buttons: two fingers on a tile zoom, they do not press it
            .highPriorityGesture(pinch)
            .highPriorityGesture(zoom > 1 ? pan : nil)
            .accessibilityZoomAction { action in
                let centre = CGPoint(x: base.width / 2, y: base.height / 2)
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

    /// The content never leaves its frame; a frame that grows tall leaves no room to move up or down.
    private func clamped(_ o: CGSize, zoom z: CGFloat) -> CGSize {
        let lowest = growsTall ? 0 : base.height * (1 - z)
        return CGSize(width: min(0, max(base.width * (1 - z), o.width)), height: min(0, max(lowest, o.height)))
    }
}

/// A line of feedback: errors in the danger colour with their recovery, notes in secondary text. Never an alert.
@MainActor
struct MessageLine: View {
    var error: DisplayError?
    var note: String?
    var body: some View {
        if let e = error {
            Text(e.text).font(BWFont.secondary).foregroundStyle(BW.danger.foreground)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(BWMetrics.s3)
                .background(BW.danger.background, in: RoundedRectangle(cornerRadius: BWMetrics.radiusMD))
        } else if let n = note, !n.isEmpty {
            Text(n).font(BWFont.secondary).foregroundStyle(BW.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Screen background and padding shared by every place.
@MainActor
struct ScreenScroll<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BWMetrics.s4) { content }
                .padding(BWMetrics.gutter)
                .frame(maxWidth: 900)
                .frame(maxWidth: .infinity)
        }
        .background(BW.surface)
        .navigationTitle(title)
    }
}
