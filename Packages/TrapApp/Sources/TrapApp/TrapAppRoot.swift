import SwiftUI
import UIKit
import TrapCore
import TrapDesign
import TrapPlatform

/// The whole app below the `@main` entry. The app target's only view.
@MainActor
public struct TrapAppRoot: View {
    @State private var app: AppModel
    /// Whether the logo's opening animation still stands over the shell (ADR-029).
    @State private var intro: Bool

    public init() {
        BWAppearance.install()                                       // Inter and Bebas Neue, navigation bar titles
        _app = State(initialValue: DemoMode.isOn ? DemoMode.makeApp() : AppModel())
        _intro = State(initialValue: DemoMode.playsIntro)
    }
    /// The tests' root: no opening animation unless `intro` asks for it.
    init(app: AppModel, intro: Bool = false) {
        _app = State(initialValue: app)
        _intro = State(initialValue: intro)
    }

    public var body: some View {
        BreakpointReader { root }
            .environment(app)
            .environment(app.record)
            .lifecycle(app.lifecycle)
            .tint(BW.tint)
            // the optional account (ADR-032): a signed-in session reopens under Home; nothing waits for it
            .task { await app.auth.restore() }
            .onChange(of: app.auth.account, initial: true) { _, a in
                if let a { app.fillProfile(from: a) }
            }
            // the shell is built and loads under it; once per process, as the root is built once (ADR-029)
            .overlay {
                if intro { LogoIntro(name: AppConstants.displayName) { intro = false } }
            }
    }
}

extension TrapAppRoot {
    /// True only for a debug build in demo mode with `-profile` or `-coachRequest`: then the kept sign-in gate stands
    /// in front of the shell, for screenshots of those screens. A release build never shows it (ADR-021).
    static var showsGate: Bool {
        #if DEBUG
        return DemoMode.wantsGate
        #else
        return false
        #endif
    }

    /// The app opens on Home: no gate, nothing asked at launch (ADR-021). The account is optional, in Settings (ADR-032).
    @ViewBuilder var root: some View {
        #if DEBUG
        if Self.showsGate { AuthGate { AppShell() } } else { AppShell() }
        #else
        AppShell()
        #endif
    }
}

/// The seven places of the app: the bottom nav on iPhone, sidebar rows on iPad.
public enum AppSection: String, CaseIterable, Identifiable, Sendable {
    case home, record, timer, rounds, analysis, schemes, settings
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .home: return "Home"
        case .record: return "Record"
        case .timer: return "Timer"
        case .rounds: return "Rounds"
        case .analysis: return "Analysis"
        case .schemes: return "Schemes"
        case .settings: return "Settings"
        }
    }
    public var symbol: String {
        switch self {
        case .home: return "house"
        case .record: return "square.grid.3x3"
        case .timer: return "stopwatch"
        case .rounds: return "list.bullet.rectangle"
        case .analysis: return "chart.bar"
        case .schemes: return "tablecells"
        case .settings: return "gearshape"
        }
    }
}

/// The theme's bottom nav on iPhone, `NavigationSplitView` with an ink sidebar on iPad. The selected place survives a
/// relaunch.
@MainActor
struct AppShell: View {
    @Environment(\.breakpoint) private var breakpoint
    @Environment(AppModel.self) private var app
    @AppStorage(AppState.sectionKey) private var selectedRaw = AppSection.home.rawValue
    @State private var columns = NavigationSplitViewVisibility.all
    @State private var showWhatsNew = false
    @State private var splitWidth: CGFloat = 0

    private var selection: Binding<AppSection> {
        Binding(get: { AppSection(rawValue: selectedRaw) ?? .home }, set: { selectedRaw = $0.rawValue })
    }

    var body: some View {
        Group {
            if breakpoint.isSplit {
                NavigationSplitView(columnVisibility: $columns) {
                    Sidebar(selection: selection)
                        .navigationSplitViewColumnWidth(breakpoint.sidebarWidth)
                } detail: {
                    // A stack per place: a screen pushed in one place (a round opened from Rounds) must not stay on
                    // top when the place changes ("Open in Record" showed an empty page with a warning sign).
                    NavigationStack { SectionScreen(section: selection.wrappedValue) }
                        .id(selection.wrappedValue)
                }
                .navigationSplitViewStyle(.balanced)              // sidebar stays beside the content in portrait
                // The page's width for the screens (`\.pageWidth`): the split view's width less the sidebar. Measured
                // and set here, not on the page's stack: that one is not measured again while a screen is pushed in
                // it, and a value set on it does not reach the pushed screens.
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { splitWidth = $0 }
                .environment(\.pageWidth, max(0, splitWidth - (columns == .detailOnly ? 0 : breakpoint.sidebarWidth)))
                // iPadOS 26 prints the app's name after the clock and colours the whole group from what lies under
                // its start: over the ink sidebar it turns white and runs on into the light page. A page-coloured
                // band under the status bar gives the row one background, so it reads in both appearances.
                .overlay {
                    GeometryReader { g in
                        VStack(spacing: 0) {
                            BW.surface.frame(height: g.safeAreaInsets.top)
                            Spacer(minLength: 0)
                        }
                        .ignoresSafeArea(edges: .top)
                    }
                    .allowsHitTesting(false).accessibilityHidden(true)
                }
            } else {
                PhoneShell(selection: selection)
            }
        }
        // "What's new" once after a version change, over the place the shooter left (ADR-022)
        .onAppear {
            guard app.whatsNewPending else { return }
            showWhatsNew = true
            app.whatsNewShown()
        }
        .sheet(isPresented: $showWhatsNew) { WhatsNewScreen() }
        .overlay(alignment: .top) {
            if let problem = app.storeProblem {
                Text(problem)
                    .font(BWFont.note)
                    .foregroundStyle(BW.danger.foreground)
                    .padding(BWMetrics.s3)
                    .frame(maxWidth: .infinity)
                    .background(BW.danger.background)
            }
        }
    }
}

/// iPhone: one navigation stack per place under `BWBottomNav`. A place is built the first time it is opened and then
/// kept, so each keeps its scroll position and pushed screens as a tab would. Analysis, Schemes and Settings share the
/// More slot.
/// The bar steps aside while the keyboard is up.
@MainActor
private struct PhoneShell: View {
    @Binding var selection: AppSection
    @State private var opened: Set<AppSection> = []
    @State private var keyboardUp = false
    @State private var navHeight: CGFloat = 0

    private static let main: [AppSection] = [.home, .record, .timer, .rounds]
    private static let more: [AppSection] = [.analysis, .schemes, .settings]

    var body: some View {
        ZStack {
            ForEach(AppSection.allCases) { s in
                if opened.contains(s) || s == selection {
                    let on = s == selection
                    NavigationStack { SectionScreen(section: s).bottomNavClearance() }
                    .environment(\.bottomNavHeight, keyboardUp ? 0 : navHeight)
                    .opacity(on ? 1 : 0)
                    .allowsHitTesting(on)
                    .accessibilityHidden(!on)
                }
            }
        }
        .overlay(alignment: .bottom) {
            if !keyboardUp {
                BWBottomNav(items: Self.main.map(item), more: Self.more.map(item), selection: $selection)
                    .padding(.horizontal, BWMetrics.gutter)
                    .padding(.bottom, BWMetrics.s1)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { navHeight = $0 }
            }
        }
        .onChange(of: selection, initial: true) { _, s in opened.insert(s) }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardUp = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardUp = false }
    }

    private func item(_ s: AppSection) -> BWNavItem<AppSection> { BWNavItem(s, title: s.title, symbol: s.symbol) }
}

/// The ink sidebar on iPad.
@MainActor
private struct Sidebar: View {
    @Binding var selection: AppSection
    var body: some View {
        List {
            // The app's name as the first row, not as the bar's title: the bar shares its width with the sidebar
            // button, which cut "LIGOWSKY LAB" to "LIGOWSK…".
            Text(AppConstants.displayName)
                .font(BWFont.display(.title)).tracking(BWTracking.brand)
                .lineLimit(1).minimumScaleFactor(0.5)
                .foregroundStyle(BW.onPanel)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, BWMetrics.s3)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .accessibilityAddTraits(.isHeader)
            ForEach(AppSection.allCases) { s in
                Button { selection = s } label: {
                    Label(s.title, systemImage: s.symbol)
                        .font(BWFont.body.weight(selection == s ? .bold : .regular))
                        .foregroundStyle(selection == s ? BW.onAccent : BW.onPanel)
                        .frame(maxWidth: .infinity, minHeight: BWMetrics.controlHeight, alignment: .leading)
                        .padding(.horizontal, BWMetrics.s3)
                        .background(selection == s ? BW.accentFill : Color.clear, in: RoundedRectangle(cornerRadius: BWMetrics.radiusMD))
                }
                .buttonStyle(.plain)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .accessibilityAddTraits(selection == s ? .isSelected : [])
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(BW.panel)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        // the sidebar is ink in both modes; its bar must be too, or the button is white on the light system bar
        .toolbarBackground(BW.panel, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }
}

/// One place of the app.
@MainActor
struct SectionScreen: View {
    let section: AppSection
    @Environment(\.breakpoint) private var breakpoint

    var body: some View {
        switch section {
        case .home: HomeScreen()
        case .record: AdaptiveSplit { RecordScreen() } detail: { TimerScreen() }
        // on an iPad the Timer page has room: the bigger readout (beside Record it keeps the usual one)
        case .timer: TimerScreen(large: breakpoint.isSplit)
        case .rounds: RoundsScreen()
        case .analysis: AnalysisScreen()
        case .schemes: SchemesScreen()
        case .settings: SettingsScreen()
        }
    }
}

// MARK: Page width

private struct PageWidthKey: EnvironmentKey { static let defaultValue: CGFloat = 0 }
extension EnvironmentValues {
    /// Width of the place beside the iPad sidebar, so a screen can tell whether its `AdaptiveSplit` is side by side
    /// even while another screen is pushed over it. 0 on iPhone.
    var pageWidth: CGFloat {
        get { self[PageWidthKey.self] }
        set { self[PageWidthKey.self] = newValue }
    }
}

// MARK: Bottom bar clearance

private struct BottomNavHeightKey: EnvironmentKey { static let defaultValue: CGFloat = 0 }
extension EnvironmentValues {
    /// Height of the floating `BWBottomNav` on iPhone; 0 on iPad and while the keyboard is up.
    var bottomNavHeight: CGFloat {
        get { self[BottomNavHeightKey.self] }
        set { self[BottomNavHeightKey.self] = newValue }
    }
}

/// Reserves the floating bar's height at the bottom of a screen so its last rows can scroll clear of the bar.
/// An inset outside a `NavigationStack` does not reach the scroll views inside it, so each root screen and each
/// pushed screen applies this itself.
private struct BottomNavClearance: ViewModifier {
    @Environment(\.bottomNavHeight) private var height
    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: height) }
    }
}

extension View {
    /// Keeps the end of this screen clear of the iPhone bottom bar. No effect on iPad.
    func bottomNavClearance() -> some View { modifier(BottomNavClearance()) }
}
