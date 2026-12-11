// Port of Packages/TrapApp/Sources/TrapApp/TrapAppRoot.swift: the root, the phone shell under the bottom nav, the
// tablet shell beside the ink sidebar. The app's lifecycle reaches the model at the root, through trap_platform's
// `LifecycleCoordinator` (ADR-010).
//
// ADR-021 (26 Nov 2026): the app opens straight on the shell. The sign-in gate of ADR-018 is no longer in the
// widget tree and this file does not name it; the kept sign-in screens reach the tree only through [TrapAppRoot.gate],
// which the shipped entry point never sets (`test/gate_test.dart`). Swift follows in the Mac session.

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:trap_core/trap_core.dart' show AppConstants;
import 'package:trap_design/trap_design.dart';
import 'package:trap_platform/trap_platform.dart' show AppPhase;
import 'package:trap_reports/trap_reports.dart' show ReportAssetsScope;

import '../app_model.dart';
import '../app_section.dart';
import '../app_settings.dart';
import 'analysis_screen.dart';
import 'controls.dart';
import 'home_screen.dart';
import 'record_screen.dart';
import 'rounds_screen.dart';
import 'schemes_screen.dart';
import 'settings_screen.dart';
import 'shared_views.dart';
import 'timer_screen.dart';
import 'whats_new_screen.dart';

/// The whole app below `main`.
class TrapAppRoot extends StatelessWidget {
  /// Creates the app on [app]; the theme is the one chosen in the settings (light until the shooter turns the dark
  /// theme on) unless [themeMode] fixes it, as the tests and the demo do.
  const TrapAppRoot({super.key, required this.app, this.themeMode, this.now, this.gate, this.intro = false});

  /// The app's object graph.
  final AppModel app;

  /// Something to stand in front of the shell. Null in the shipped app, which opens on Home (ADR-021); the tests of
  /// the kept sign-in screens, and later the server release, put the sign-in gate here.
  final Widget Function(Widget shell)? gate;

  /// A fixed theme; null takes `AppSettings.darkTheme`.
  final ThemeMode? themeMode;

  /// The time Home counts back from; tests fix it.
  final DateTime? now;

  /// Whether the opening animation of the logo plays over the shell (ADR-029). The shipped entry point sets it; the
  /// tests leave it off, and demo mode turns it on with `--dart-define=INTRO=true`. It plays once per process: the
  /// root is built once, so a return from the background or Erase all data does not play it again.
  final bool intro;

  static final ThemeData _light = bwThemeData(Brightness.light);
  static final ThemeData _dark = bwThemeData(Brightness.dark);

  @override
  Widget build(BuildContext context) => LifecycleReader(
    app: app,
    child: AppScope(
      app: app,
      // the fonts and the logo the report cards and the scorecard are drawn with
      child: ReportAssetsScope(
        assets: app.reports,
        child: ListenableBuilder(
          listenable: app,
          builder: (context, _) => MaterialApp(
            title: AppConstants.displayName,
            debugShowCheckedModeBanner: false,
            theme: _light,
            darkTheme: _dark,
            themeMode: themeMode ?? (app.settings.darkTheme ? ThemeMode.dark : ThemeMode.light),
            builder: (context, child) => BreakpointReader(
              child: LogoIntro(
                enabled: intro,
                name: AppConstants.displayName,
                launchDark: app.launchWasDark,
                child: child!,
              ),
            ),
            home: gate?.call(AppShell(now: now)) ?? AppShell(now: now),
          ),
        ),
      ),
    ),
  );
}

/// Hands every change of the app's state to the coordinator (Swift: `.lifecycle(app.lifecycle)` on the root view).
class LifecycleReader extends StatefulWidget {
  /// Reads the lifecycle for [app] above [child].
  const LifecycleReader({super.key, required this.app, required this.child});

  /// Whose coordinator.
  final AppModel app;

  /// Below.
  final Widget child;

  @override
  State<LifecycleReader> createState() => _LifecycleReaderState();
}

class _LifecycleReaderState extends State<LifecycleReader> {
  late final AppLifecycleListener _listener = AppLifecycleListener(
    onStateChange: (state) => widget.app.lifecycle.handle(AppPhase.of(state)),
  );

  @override
  void initState() {
    super.initState();
    final now = WidgetsBinding.instance.lifecycleState;
    if (now != null) widget.app.lifecycle.handle(AppPhase.of(now));
    _listener;
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The icon of each place (filled Material icons, where Swift uses SF Symbols).
extension AppSectionIcon on AppSection {
  /// The icon on the nav.
  IconData get icon => switch (this) {
    AppSection.home => Icons.home,
    AppSection.record => Icons.grid_on,
    AppSection.timer => Icons.timer,
    AppSection.rounds => Icons.list_alt,
    AppSection.analysis => Icons.bar_chart,
    AppSection.schemes => Icons.table_chart,
    AppSection.settings => Icons.settings,
  };
}

/// The theme's bottom nav on a phone, an ink sidebar beside the content on a tablet. The selected place survives a
/// relaunch.
class AppShell extends StatefulWidget {
  /// Creates the shell.
  const AppShell({super.key, this.now});

  /// The time Home counts back from; tests fix it.
  final DateTime? now;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late AppModel _app;
  AppSection _selection = AppSection.home;
  final Set<AppSection> _opened = {};
  final ShellBack _back = ShellBack();
  bool _started = false;

  @override
  void initState() {
    super.initState();
    // a place that opens or closes a detail page changes what the back button does
    _back.addListener(_backChanged);
  }

  void _backChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _app = AppScope.of(context);
    if (_started) return;
    _started = true;
    _selection = AppSection.fromRaw(_app.defaults.string(AppState.sectionKey)) ?? AppSection.home;
    _opened.add(_selection);
    // "What's new" (ADR-022) opens over the shell once after a version change, never on a fresh install
    if (_app.whatsNewPending) WidgetsBinding.instance.addPostFrameCallback((_) => _showWhatsNew());
  }

  void _showWhatsNew() {
    if (!mounted || !_app.whatsNewPending) return;
    // the version is kept as the page opens: closing the app on it does not bring it back
    unawaited(_app.whatsNewShown());
    unawaited(WhatsNewScreen.open(context));
  }

  @override
  void dispose() {
    _back
      ..removeListener(_backChanged)
      ..dispose();
    super.dispose();
  }

  void _go(AppSection s) {
    if (s == _selection) return;
    setState(() {
      _selection = s;
      _opened.add(s);
    });
    unawaited(_app.defaults.set(AppState.sectionKey, s.rawValue));
  }

  Widget _screen(AppSection s) => switch (s) {
    AppSection.home => HomeScreen(go: _go, now: widget.now),
    AppSection.record => const AdaptiveSplit(master: RecordScreen(), detail: TimerScreen()),
    // on a tablet the Timer page has room: the bigger readout (beside Record it keeps the usual one)
    AppSection.timer => TimerScreen(large: Breakpoint.of(context).isSplit),
    AppSection.rounds => RoundsScreen(go: _go),
    AppSection.analysis => const AnalysisScreen(),
    AppSection.schemes => const SchemesScreen(),
    AppSection.settings => SettingsScreen(go: _go),
  };

  /// A place is built the first time it is opened and then kept, so each keeps its scroll position as a tab would.
  Widget _places() => Stack(
    fit: StackFit.expand,
    children: [
      for (final s in AppSection.values)
        if (_opened.contains(s))
          Offstage(
            key: ValueKey(s),
            offstage: s != _selection,
            child: TickerMode(enabled: s == _selection, child: _screen(s)),
          ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final breakpoint = Breakpoint.of(context);
    final problem = _app.storeProblem;
    final keyboardUp = MediaQuery.viewInsetsOf(context).bottom > 0;
    final Widget body;
    if (breakpoint.isSplit) {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: breakpoint.sidebarWidth,
            child: _Sidebar(selection: _selection, onSelect: _go),
          ),
          Expanded(child: _places()),
        ],
      );
    } else {
      body = Column(
        children: [
          Expanded(child: _places()),
          // the bar steps aside while the keyboard is up
          if (!keyboardUp)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(BWMetrics.gutter, BWMetrics.s1, BWMetrics.gutter, BWMetrics.s1),
                child: BWBottomNav<AppSection>(
                  items: [for (final s in AppSection.main) BWNavItem(s, title: s.title, icon: s.icon)],
                  more: [for (final s in AppSection.more) BWNavItem(s, title: s.title, icon: s.icon)],
                  selection: _selection,
                  onSelect: _go,
                ),
              ),
            ),
        ],
      );
    }
    return PopScope(
      // the system back button closes a place's detail page first, then returns to Home, then leaves the app
      canPop: _selection == AppSection.home && !_back.handles(_selection),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _back.back(_selection)) return;
        _go(AppSection.home);
      },
      child: Scaffold(
        backgroundColor: bw.surface,
        body: Column(
          children: [
            if (problem != null)
              ColoredBox(
                color: bw.danger.background,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.all(BWMetrics.s3),
                    child: SizedBox(
                      width: double.infinity,
                      child: Text(problem, style: BWFont.note.copyWith(color: bw.danger.foreground)),
                    ),
                  ),
                ),
              ),
            Expanded(
              child: ShellBackScope(
                back: _back,
                child: problem == null
                    ? body
                    : MediaQuery.removePadding(context: context, removeTop: true, child: body),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The ink sidebar on a tablet: every place, the open one on the deep-blue tile.
///
/// It starts under the status bar, not behind it: Android draws the clock and the icons of that bar in one colour,
/// dark on the light page, and behind the ink panel the clock could not be seen.
class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.selection, required this.onSelect});
  final AppSection selection;
  final ValueChanged<AppSection> onSelect;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
    child: ColoredBox(
      key: const ValueKey('nav.sidebar'),
      color: BW.panel,
      child: SafeArea(
        top: false,
        right: false,
        child: ListView(
          padding: const EdgeInsets.all(BWMetrics.s3),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(BWMetrics.s3, BWMetrics.s2, BWMetrics.s3, BWMetrics.s4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  AppConstants.displayName,
                  style: BWFont.display().copyWith(letterSpacing: BWTracking.brand, color: BW.onPanel),
                ),
              ),
            ),
            for (final s in AppSection.values)
              BWPressable(
                key: ValueKey('nav.${s.rawValue}'),
                identifier: 'nav.${s.rawValue}',
                semanticLabel: s.title,
                selected: s == selection,
                onPressed: () => onSelect(s),
                builder: (context, pressed) => BWPressEffect(
                  pressed: pressed,
                  fades: true,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: BWMetrics.controlHeight),
                    padding: const EdgeInsets.symmetric(horizontal: BWMetrics.s3, vertical: BWMetrics.s2),
                    decoration: BoxDecoration(
                      color: s == selection ? BW.accentFill : null,
                      borderRadius: BorderRadius.circular(BWMetrics.radiusMD),
                    ),
                    child: Row(
                      children: [
                        Icon(s.icon, color: s == selection ? BW.onAccent : BW.onPanel, size: BWMetrics.s5),
                        const SizedBox(width: BWMetrics.s3),
                        // a name never breaks mid-word: it shrinks to the column instead
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              s.title,
                              maxLines: 1,
                              style: BWFont.inter(
                                BWTextSize.body,
                                s == selection ? FontWeight.w600 : FontWeight.w400,
                              ).copyWith(color: s == selection ? BW.onAccent : BW.onPanel),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
