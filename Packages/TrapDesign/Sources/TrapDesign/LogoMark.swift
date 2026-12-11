import SwiftUI
import UIKit

// The logo mark and the opening animation (ADR-029), the Swift twin of trap_design/lib/src/logo_mark.dart. The shapes
// are traced from the raster logo and generated into `LogoMarkData.generated.swift` by Tools/brand/make_logo_mark.js;
// their colours belong to the mark only, like the PNG, and are not UI tokens (design-system § 9).

// MARK: - Data types of the generated file

/// One step of a path, in source coordinates.
enum PathOp {
    case m(CGFloat, CGFloat)
    case l(CGFloat, CGFloat)
    case c(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)
    case z
}

enum LogoFill: Hashable { case blue, orange, clayFace, clayRim, clayDome, clayTop }

struct LogoGradient {
    let from: CGPoint
    let to: CGPoint
    let colours: [UInt32]
}

enum LogoGeometry {
    case ops([PathOp])
    /// Centre x, centre y, radius x, radius y, rotation in degrees.
    case ellipse(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)
}

struct LogoShape {
    let id: String
    let fill: LogoFill
    let geometry: LogoGeometry
    var groove: Bool = false

    var path: Path {
        switch geometry {
        case let .ops(ops): return Path(ops: ops)
        case let .ellipse(cx, cy, rx, ry, degrees):
            let oval = Path(ellipseIn: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2))
            return oval.applying(CGAffineTransform(rotationAngle: degrees * .pi / 180)
                .concatenating(CGAffineTransform(translationX: cx, y: cy)))
        }
    }
}

extension Path {
    init(ops: [PathOp]) {
        self.init()
        for op in ops {
            switch op {
            case let .m(x, y): move(to: CGPoint(x: x, y: y))
            case let .l(x, y): addLine(to: CGPoint(x: x, y: y))
            case let .c(x1, y1, x2, y2, x, y):
                addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: x1, y: y1), control2: CGPoint(x: x2, y: y2))
            case .z: closeSubpath()
            }
        }
    }
}

/// The paths, built once.
private enum LogoPaths {
    static let loop = LogoMarkData.loop.map { ($0, $0.path) }
    static let speedLines = LogoMarkData.speedLines.map { ($0, $0.path) }
    static let clay = LogoMarkData.clay.map { ($0, $0.path) }
    static let guideLoop = Path(ops: LogoMarkData.guideLoop)
    static let guideFlight = Path(ops: LogoMarkData.guideFlight)
    static let flightEnd = guideFlight.currentPoint ?? LogoMarkData.clayCentre
}

// MARK: - Timeline

/// A cubic-bezier easing curve, evaluated as Flutter's `Cubic` does, so both apps time the shot alike.
struct LogoCurve: Sendable {
    let a, b, c, d: Double

    static let linear = LogoCurve(a: 0, b: 0, c: 1, d: 1)
    static let easeIn = LogoCurve(a: 0.42, b: 0, c: 1, d: 1)
    static let easeOut = LogoCurve(a: 0, b: 0, c: 0.58, d: 1)
    static let easeInOut = LogoCurve(a: 0.42, b: 0, c: 0.58, d: 1)
    static let easeOutCubic = LogoCurve(a: 0.215, b: 0.61, c: 0.355, d: 1)
    static let easeInOutCubic = LogoCurve(a: 0.645, b: 0.045, c: 0.355, d: 1)
    static let easeOutBack = LogoCurve(a: 0.175, b: 0.885, c: 0.32, d: 1.275)

    private func value(_ p1: Double, _ p2: Double, _ m: Double) -> Double {
        3 * p1 * (1 - m) * (1 - m) * m + 3 * p2 * (1 - m) * m * m + m * m * m
    }

    func transform(_ t: Double) -> Double {
        if t <= 0 { return 0 }
        if t >= 1 { return 1 }
        var start = 0.0, end = 1.0
        while true {
            let mid = (start + end) / 2
            let estimate = value(a, c, mid)
            if abs(t - estimate) < 0.001 { return value(b, d, mid) }
            if estimate < t { start = mid } else { end = mid }
        }
    }
}

/// What the mark shows at one moment of the opening animation. Every value runs from 0 to 1.
public struct LogoIntroFrame: Equatable, Sendable {
    /// Share of the ribbon drawn, along its guide.
    public var loop: Double
    /// The clay's way along its flight path; the speed lines follow it. 1 is home in the crosshair.
    public var flight: Double
    /// How far the crosshair has closed in and locked on.
    public var crosshair: Double
    /// The hit: chips flying out from the clay; 0 is none.
    public var burst: Double
    /// Opacity of each caption word: Precision, Performance, Intelligence.
    public var words: [Double]
    /// Opacity of the whole overlay.
    public var opacity: Double
    /// Scale of the mark (it steps back as the overlay leaves).
    public var scale: Double
    /// The background's way from the launch screen's grey (0) to the theme's own background (1). A colour change
    /// only, so Reduce Motion keeps it.
    public var ground: Double = 1
    /// Opacity of the mark and caption on their background (the Reduce Motion fade-in; 1 in the full animation).
    public var mark: Double = 1

    /// The finished mark, fully shown.
    public static let complete = LogoIntroFrame(loop: 1, flight: 1, crosshair: 1, burst: 0, words: [1, 1, 1],
                                                opacity: 1, scale: 1)
}

/// The opening animation's timing (ADR-029): about 2.2 s, or a 1.6 s fade with Reduce Motion.
public enum LogoIntroTimeline {
    /// Length of the full animation, in seconds.
    public static let full: TimeInterval = 2.2
    /// Length with Reduce Motion: fade in, hold, fade out.
    public static let reduced: TimeInterval = 1.6
    /// The moment of the hit (a light haptic tap, never with Reduce Motion).
    public static let hit: TimeInterval = 0.85

    /// The length for the motion setting.
    public static func length(reduceMotion: Bool) -> TimeInterval { reduceMotion ? reduced : full }

    static func span(_ ms: Int, _ from: Int, _ to: Int, _ curve: LogoCurve = .linear) -> Double {
        curve.transform(min(max(Double(ms - from) / Double(to - from), 0), 1))
    }

    /// The frame at `time` seconds from the start.
    public static func at(_ time: TimeInterval, reduceMotion: Bool) -> LogoIntroFrame {
        let ms = Int((time * 1000).rounded())
        if reduceMotion {
            return LogoIntroFrame(loop: 1, flight: 1, crosshair: 1, burst: 0, words: [1, 1, 1],
                                  opacity: 1 - span(ms, 1300, 1600), scale: 1,
                                  ground: span(ms, 0, 250, .easeInOut), mark: span(ms, 0, 300))
        }
        let burst = span(ms, Int(hit * 1000), 1150)
        return LogoIntroFrame(
            loop: span(ms, 0, 500, .easeInOutCubic),
            flight: span(ms, 300, 750, .easeOutCubic),
            crosshair: span(ms, 600, 850, .easeOutBack),
            burst: burst >= 1 ? 0 : burst,
            words: [span(ms, 600, 850, .easeOut), span(ms, 850, 1100, .easeOut), span(ms, 1100, 1400, .easeOut)],
            opacity: 1 - span(ms, 1900, 2200, .easeIn),
            scale: 1 - 0.06 * span(ms, 1900, 2200, .easeIn),
            ground: span(ms, 0, 250, .easeInOut))
    }
}

// MARK: - Drawing

/// The emblem (loop, speed lines, crosshair, clay) at one frame, fitted and centred in its box.
public struct LogoMark: View {
    let frame: LogoIntroFrame
    @Environment(\.colorScheme) private var scheme

    /// Creates the mark at `frame`; the finished mark by default.
    public init(frame: LogoIntroFrame = .complete) { self.frame = frame }

    /// Width over height of the drawing.
    public static var aspectRatio: CGFloat { LogoMarkData.frame.width / LogoMarkData.frame.height }

    /// Width of the stroke along the loop's guide that reveals the ribbon; covers both faces of the left lobe.
    static let revealWidth: CGFloat = 190

    public var body: some View {
        Canvas { context, size in
            LogoMark.draw(frame, dark: scheme == .dark, in: &context, size: size)
        }
        .aspectRatio(LogoMark.aspectRatio, contentMode: .fit)
        .accessibilityHidden(true)
    }

    static func shading(_ fill: LogoFill) -> GraphicsContext.Shading {
        let g = LogoMarkData.gradients[fill]!   // every fill has a gradient (generated together)
        return .linearGradient(Gradient(colors: g.colours.map { Color(hex: $0) }), startPoint: g.from, endPoint: g.to)
    }

    static func draw(_ frame: LogoIntroFrame, dark: Bool, in context: inout GraphicsContext, size: CGSize) {
        let box = LogoMarkData.frame
        let fit = min(size.width / box.width, size.height / box.height) * frame.scale
        context.translateBy(x: size.width / 2, y: size.height / 2)
        context.scaleBy(x: fit, y: fit)
        context.translateBy(x: -box.midX, y: -box.midY)

        // the loop, drawn on along its guide
        if frame.loop > 0 {
            var loop = context
            if frame.loop < 1 {
                let drawn = LogoPaths.guideLoop.trimmedPath(from: 0, to: frame.loop)
                loop.clipToLayer { mask in
                    mask.stroke(drawn, with: .color(.black),
                                style: StrokeStyle(lineWidth: revealWidth, lineCap: .round, lineJoin: .round))
                }
            }
            for (shape, path) in LogoPaths.loop { loop.fill(path, with: shading(shape.fill)) }
        }

        // where the clay is now
        let clay: CGPoint = frame.flight >= 1
            ? LogoPaths.flightEnd
            : (LogoPaths.guideFlight.trimmedPath(from: 0, to: max(frame.flight, 0.0001)).currentPoint ?? LogoPaths.flightEnd)

        // speed lines stream out behind the clay: nothing ahead of it
        if frame.flight > 0 {
            var lines = context
            lines.clip(to: Path(CGRect(x: box.minX, y: box.minY, width: max(clay.x - box.minX, 0), height: box.height)))
            for (shape, path) in LogoPaths.speedLines { lines.fill(path, with: shading(shape.fill)) }
        }

        // crosshair closes in and locks on
        if frame.crosshair > 0 {
            let t = frame.crosshair
            var ring = context
            let centre = LogoMarkData.ringCentre
            ring.translateBy(x: centre.x, y: centre.y)
            ring.rotate(by: .radians((1 - t) * .pi / 6))
            ring.scaleBy(x: 1 + (1 - t) * 0.5, y: 1 + (1 - t) * 0.5)
            ring.translateBy(x: -centre.x, y: -centre.y)
            let ink = Color(hex: dark ? LogoMarkData.crosshairDark : LogoMarkData.crosshairLight).opacity(min(max(t, 0), 1))
            for a in LogoMarkData.ringArcs {
                var arc = Path()
                arc.addArc(center: CGPoint(x: a[0], y: a[1]), radius: a[2],
                           startAngle: .degrees(a[3]), endAngle: .degrees(a[4]), clockwise: false)
                ring.stroke(arc, with: .color(ink), lineWidth: LogoMarkData.ringWidth)
            }
            for l in LogoMarkData.ticks {
                var tick = Path()
                tick.move(to: CGPoint(x: l[0], y: l[1]))
                tick.addLine(to: CGPoint(x: l[2], y: l[3]))
                ring.stroke(tick, with: .color(ink), lineWidth: LogoMarkData.tickWidth)
            }
        }

        // the clay on its flight path, pulsing at the hit
        if frame.flight > 0 {
            var disc = context
            let home = LogoPaths.flightEnd
            let centre = LogoMarkData.clayCentre
            let grow = 0.35 + 0.65 * frame.flight
            let pulse = 1 + 0.08 * sin(.pi * frame.burst)
            disc.translateBy(x: clay.x - home.x + centre.x, y: clay.y - home.y + centre.y)
            disc.scaleBy(x: grow * pulse, y: grow * pulse)
            disc.translateBy(x: -centre.x, y: -centre.y)
            for (shape, path) in LogoPaths.clay {
                disc.fill(path, with: shading(shape.fill))
                if shape.groove { disc.stroke(path, with: .color(Color(hex: LogoMarkData.grooveColour)), lineWidth: 3) }
            }
        }

        // the hit: chips fly out from the clay and fade
        let b = frame.burst
        if b > 0 {
            let chips = 10
            let colour = Color(hex: LogoMarkData.gradients[.orange]!.colours[1]).opacity(1 - b * b)
            for i in 0..<chips {
                let angle = Double(i) * 2 * .pi / Double(chips) + 0.3
                let reach = 90 + 150 * LogoCurve.easeOut.transform(b) + (i.isMultiple(of: 2) ? 0 : 25)
                let centre = CGPoint(x: LogoMarkData.clayCentre.x + cos(angle) * reach,
                                     y: LogoMarkData.clayCentre.y + sin(angle) * reach * 0.7)
                let side = 26 * (1 - b * 0.4)
                var chip = context
                chip.translateBy(x: centre.x, y: centre.y)
                chip.rotate(by: .radians(angle + b * .pi))
                var p = Path()
                p.move(to: CGPoint(x: -side, y: -side * 0.4))
                p.addLine(to: CGPoint(x: side, y: 0))
                p.addLine(to: CGPoint(x: -side * 0.6, y: side * 0.5))
                p.closeSubpath()
                chip.fill(p, with: .color(colour))
            }
        }
    }
}

// MARK: - The opening overlay

/// The opening animation (ADR-029), to be laid over the app's root: the mark plays one shot and the caption appears
/// word by word, then the overlay fades and calls `onDone`. The app is built and working under it from the first
/// frame. A tap skips it. With Reduce Motion the mark and caption only fade in and out.
public struct LogoIntro: View {
    let name: String
    let onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var clock = IntroClock()
    @State private var skipped: Date?
    @State private var finished = false

    /// Creates the overlay; `name` starts the spoken label ("LIGOWSKY LAB. Precision, …").
    public init(name: String, onDone: @escaping () -> Void) {
        self.name = name
        self.onDone = onDone
    }

    /// The caption words, in the order they appear.
    public static var words: [String] { LogoMarkData.captionWords }

    /// What VoiceOver says once: the name, then the caption.
    public static func spokenLabel(_ name: String) -> String { "\(name). \(LogoMarkData.captionWords.joined(separator: ", "))." }

    /// The ground of the system launch screen: the light surface in light and dark mode alike (the app target's
    /// `LaunchBackground` colour, ADR-029). The overlay starts on it.
    public static let launchGround: UInt32 = 0xEBEAEA

    /// Widest the mark is drawn on a screen of `size`: 60 % of its shorter side, at least 460 pt and at most 720 pt.
    /// A phone is narrower than 460 pt and gives the mark its whole width; an iPad gets a mark in proportion to its
    /// screen (13-inch: 619 pt), not a phone-sized one. Dart twin: `LogoIntro.markWidth`.
    static func markWidth(in size: CGSize) -> CGFloat {
        min(max(min(size.width, size.height) * 0.6, 460), 720)
    }

    /// Time the skip fade takes.
    static let skipFade: TimeInterval = 0.2

    /// The animation's own clock. It moves at most `maxStep` per drawn frame, so a stalled main thread (the app
    /// loading under the overlay at a cold start) pauses the shot instead of skipping it. A reference type: reading
    /// it in `body` does not redraw anything.
    final class IntroClock {
        static let maxStep: TimeInterval = 1.0 / 20
        private var last: Date?
        private(set) var elapsed: TimeInterval = 0

        func advance(to now: Date) -> TimeInterval {
            if let last { elapsed += min(max(now.timeIntervalSince(last), 0), Self.maxStep) }
            last = now
            return elapsed
        }
    }

    public var body: some View {
        GeometryReader { screen in
        TimelineView(.animation(paused: finished)) { timeline in
            let now = timeline.date
            let elapsed = clock.advance(to: now)
            let frame = LogoIntroTimeline.at(elapsed, reduceMotion: reduceMotion)
            let skip = skipped.map { min(now.timeIntervalSince($0) / Self.skipFade, 1) } ?? 0
            ZStack {
                ground(frame.ground)
                VStack(spacing: BWMetrics.s5) {
                    LogoMark(frame: frame)
                    LogoCaption(words: frame.words, dark: scheme == .dark)
                }
                .opacity(frame.mark)
                .frame(maxWidth: Self.markWidth(in: screen.size))
                .padding(BWMetrics.gutter)
            }
            .frame(width: screen.size.width, height: screen.size.height)
            .opacity(frame.opacity * (1 - skip))
            .onChange(of: elapsed >= LogoIntroTimeline.hit) { _, hit in
                if hit, !reduceMotion, skipped == nil { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            }
            .onChange(of: elapsed >= LogoIntroTimeline.length(reduceMotion: reduceMotion)) { _, over in
                if over { finish() }
            }
        }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture(perform: skipNow)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.spokenLabel(name))
        .accessibilityAddTraits(.isStaticText)
        .onAppear { UIAccessibility.post(notification: .announcement, argument: Self.spokenLabel(name)) }
    }

    /// The background, from the launch grey to this theme's surface.
    private func ground(_ t: Double) -> Color {
        let target = UIColor(BW.surface).resolvedColor(with: UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light))
        let from = UIColor(hex: Self.launchGround)
        var r0: CGFloat = 0, g0: CGFloat = 0, b0: CGFloat = 0, a0: CGFloat = 0
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        from.getRed(&r0, green: &g0, blue: &b0, alpha: &a0)
        target.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        let k = CGFloat(t)
        return Color(red: Double(r0 + (r1 - r0) * k), green: Double(g0 + (g1 - g0) * k), blue: Double(b0 + (b1 - b0) * k))
    }

    private func skipNow() {
        guard skipped == nil, !finished else { return }
        skipped = .now
        Task {
            try? await Task.sleep(for: .seconds(Self.skipFade))
            finish()
        }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        onDone()
    }
}

/// "PRECISION · PERFORMANCE · INTELLIGENCE", each word at its own opacity, rising as it appears. On one line when it
/// fits at the shooter's text size, otherwise one word per line.
struct LogoCaption: View {
    let words: [Double]
    let dark: Bool

    private var font: Font { BWFont.inter(.caption, weight: .semibold) }
    private var tracking: CGFloat { BWFont.size(.caption) * LogoMarkData.captionTracking }
    private var ink: Color { Color(hex: dark ? LogoMarkData.captionDark : LogoMarkData.captionLight) }
    private var texts: [String] { LogoMarkData.captionWords.map { $0.uppercased() } }

    private func word(_ i: Int) -> some View {
        Text(texts[i])
            .font(font)
            .tracking(tracking)
            .foregroundStyle(ink)
            .lineLimit(1)
            .fixedSize()
            .opacity(words[i])
            .offset(y: (1 - words[i]) * BWMetrics.s2)
    }

    private func separator(_ i: Int) -> some View {
        Text(" • ").font(font).foregroundStyle(Color(hex: LogoMarkData.captionDot)).opacity(words[i]).fixedSize()
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) { word(0); separator(1); word(1); separator(2); word(2) }
            VStack(spacing: BWMetrics.s1) { word(0); word(1); word(2) }
        }
    }
}
