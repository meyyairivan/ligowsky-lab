// Port of Packages/TrapApp/Sources/TrapApp/AnalysisScreen.swift (its filters and scopes are
// `analysis_filters.dart`).

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_design/trap_design.dart';
import 'package:trap_reports/trap_reports.dart';

import '../analysis_filters.dart';
import '../app_model.dart';
import '../library_actions.dart';
import 'controls.dart';
import 'finals_screen.dart';
import 'shared_views.dart';

/// Analysis: the performance report (overview, results, direction, station, through the round, conditions, traps
/// lost most, hit rate by trap, findings, breaks, timing) for all rounds, the latest few, or one round, plus the
/// score trend and the dimension tables. The same sections make the Analysis PDF (Share report). Loads every round
/// (`fetchAll` is allowed here, CLAUDE.md rule 14) and computes with trap_core.
///
/// Analysis and its PDF are open to everyone: the app is free (ADR-024, which ended the Premium lock of ADR-023).
class AnalysisScreen extends StatefulWidget {
  /// Creates the screen.
  const AnalysisScreen({super.key});

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  AppModel? _app;
  List<Round> _rounds = const [];
  bool _loaded = false;
  bool _stale = true;
  int _seenLibrary = -1;
  String _seenRecord = '';
  int _request = 0;

  ReportScope _scope = ReportScope.all;
  int? _scheme;
  AnalysisKind _kind = AnalysisKind.rounds;
  // null: every range. Applies to rounds and finals alike.
  String? _range;
  // null: Training and Competition together.
  String? _type;
  bool _tablesOpen = false;

  // the report is worked out once for a choice, not on every rebuild
  Object? _reportKey;
  AnalysisReport? _report;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.of(context);
    if (identical(app, _app)) return;
    _unlisten();
    _app = app;
    app.addListener(_changed);
    app.record.addListener(_changed);
    _stale = true;
  }

  void _unlisten() {
    _app?.removeListener(_changed);
    _app?.record.removeListener(_changed);
  }

  @override
  void dispose() {
    _unlisten();
    super.dispose();
  }

  String _stamp(AppModel app) {
    final r = app.record.round;
    return '${r.id}|${r.recorded}|${r.score}|${app.settings.breakDistance.hashCode}';
  }

  void _changed() {
    final app = _app!;
    if (app.libraryVersion == _seenLibrary && _stamp(app) == _seenRecord) return;
    setState(() => _stale = true);
  }

  Future<void> _load() async {
    final app = _app!;
    _stale = false;
    _seenLibrary = app.libraryVersion;
    _seenRecord = _stamp(app);
    final request = ++_request;
    List<Round> rounds;
    try {
      rounds = await app.repository.fetchAll();
    } on Object {
      rounds = const [];
    }
    if (!mounted || request != _request) return;
    setState(() {
      _rounds = rounds;
      _loaded = true;
      _reportKey = null;
    });
  }

  AnalysisReport _reportOf(List<Round> chosen, int scheme, BreakDistanceModel? model) {
    final offsetMs = _app!.settings.breakDistance.timingOffsetMs;
    final key = (identityHashCode(_rounds), _scope, _range, _type, scheme, model?.settings, offsetMs);
    final cached = _report;
    if (cached != null && key == _reportKey) return cached;
    _reportKey = key;
    return _report = AnalysisReport(rounds: chosen, scheme: scheme, breakModel: model, timingOffsetMs: offsetMs);
  }

  @override
  Widget build(BuildContext context) {
    final app = _app!;
    // the shell keeps every opened place alive; only the one on screen reads the store
    if (TickerMode.valuesOf(context).enabled && _stale) unawaited(_load());
    final bw = BW.of(context);
    final columns = Breakpoint.of(context).tileColumns;
    final base = AnalysisFilters.base(_rounds, range: _range, type: _type);
    final chosen = _scope.apply(base);
    final pick = AnalysisFilters.scheme(chosen, _scheme);
    final breakNote = AnalysisFilters.breakNote(app.settings);
    Widget line(String text, {String? id}) => Text(
      text,
      key: id == null ? null : ValueKey(id),
      style: BWFont.secondary.copyWith(color: bw.textSecondary),
    );

    final children = <Widget>[
      SegmentedChoice<AnalysisKind>(
        label: 'Analysis of',
        identifier: 'analysis.kind',
        options: [for (final k in AnalysisKind.values) (k, k.title)],
        selection: _kind,
        onChanged: (k) => setState(() => _kind = k),
      ),
      ListenableBuilder(listenable: app.finals, builder: (context, _) => _filters(app)),
    ];
    if (_kind == AnalysisKind.finals) {
      children.add(_FinalsAnalysisTab(range: _range));
    } else if (_loaded && _rounds.every((r) => r.recorded == 0)) {
      children.add(line('No rounds yet. Analysis appears after your first recorded round.', id: 'analysis.empty'));
    } else if (_loaded && chosen.isEmpty) {
      children
        ..add(_controls(app, base: base, chosen: chosen, pick: pick))
        ..add(
          line(
            'No rounds match ${[?_range, ?_type].join(' · ')}. Pick All ranges or All types to see more.',
            id: 'analysis.noMatch',
          ),
        );
    } else if (_loaded) {
      final report = _reportOf(chosen, pick, AnalysisFilters.breakModel(app.settings));
      children.add(_controls(app, base: base, chosen: chosen, pick: pick));
      for (final s in ReportSection.shown(report)) {
        children.add(
          ReportSectionView(
            s,
            key: ValueKey('analysis.section.${s.name}'),
            report: report,
            tileColumns: columns,
            breakNote: breakNote,
          ),
        );
        if (s == ReportSection.overview && chosen.length > 1) {
          final points = Analysis.trend(chosen);
          children.add(ReportCardView(key: const ValueKey('analysis.trend'), draw: (c) => Blocks.trend(c, points)));
        }
        if (s == ReportSection.results) {
          // compare round types and ranges when the filters leave more than one
          final byType = AnalysisFilters.split(chosen, (r) => r.type);
          if (byType.length > 1) {
            children.add(SplitCard(title: 'By round type', note: 'Hit rate for each type of round.', rows: byType));
          }
          final byRange = AnalysisFilters.split(chosen, (r) => AnalysisFilters.key(r.place));
          if (byRange.length > 1) {
            children.add(SplitCard(title: 'By range', note: 'Hit rate at each range.', rows: byRange));
          }
        }
      }
      final tables = Analysis.tables(chosen);
      if (tables.isNotEmpty) {
        children.add(
          BWSecondaryButton(
            key: const ValueKey('analysis.tables'),
            label: _tablesOpen ? 'Hide all tables' : 'All tables',
            icon: _tablesOpen ? Icons.expand_less : Icons.expand_more,
            onPressed: () => setState(() => _tablesOpen = !_tablesOpen),
          ),
        );
        if (_tablesOpen) {
          for (final t in tables) {
            children.add(ReportCardView(key: ValueKey('analysis.table.${t.title}'), draw: (c) => _table(c, t)));
          }
        }
      }
      // "12 Seconds" (ADR-031): a report of its own under the others, with its own PDF.
      final twelve = TwelveSeconds.report(chosen);
      children.add(
        ReportCardView(key: const ValueKey('analysis.twelveSeconds'), draw: (c) => TwelveSecondsBlocks.card(c, twelve)),
      );
      if (!twelve.isEmpty) {
        children.add(
          ShareActionButton(
            key: const ValueKey('analysis.twelveSeconds.share'),
            label: 'Share 12 Seconds report (PDF)',
            fallback: 'The report could not be made.',
            share: () => LibraryActions.shareTwelveSeconds(
              app,
              LibraryActions.twelveSecondsInput(
                app,
                all: _rounds,
                chosen: chosen,
                scope: _scope,
                range: _range,
                type: _type,
              ),
            ),
          ),
        );
      }
    }
    return ScreenScroll(title: 'Analysis', children: children);
  }

  /// One dimension table (angle, height, temperature, humidity, blocks …).
  static double _table(BlockCanvas c, AnalysisTable table) {
    final y = Blocks.sectionLabel(c, 0, table.title) + BWMetrics.s2;
    return y +
        Blocks.table(
          c,
          y,
          const ['', 'Targets', 'Hit', '1st barrel'],
          [
            for (final r in table.rows)
              [
                r.key,
                '${r.targets}',
                Analysis.percent(r.hits, r.targets),
                Analysis.percent(r.firstShotHits, r.targets),
              ],
          ],
          firstColumnLeading: true,
        );
  }

  /// Range for both kinds; round type for Training & Competition.
  Widget _filters(AppModel app) {
    final ranges = AnalysisFilters.ranges([for (final r in _rounds) r.place, for (final f in app.finals.list) f.place]);
    final range = _range, type = _type;
    return Wrap(
      spacing: BWMetrics.s3,
      runSpacing: BWMetrics.s2,
      children: [
        if (ranges.length > 1 || range != null)
          MenuChip<String>(
            key: const ValueKey('analysis.range'),
            soft: true,
            icon: Icons.place_outlined,
            title: range ?? 'All ranges',
            semanticLabel: 'Range: ${range ?? 'all ranges'}',
            options: [('', 'All ranges'), for (final r in ranges) (r, r)],
            onSelected: (v) => setState(() => _range = v.isEmpty ? null : v),
          ),
        if (_kind == AnalysisKind.rounds)
          MenuChip<String>(
            key: const ValueKey('analysis.type'),
            soft: true,
            icon: Icons.sell_outlined,
            title: type ?? 'All types',
            semanticLabel: 'Round type: ${type ?? 'all types'}',
            options: const [('', 'All types'), ('Training', 'Training'), ('Competition', 'Competition')],
            onSelected: (v) => setState(() => _type = v.isEmpty ? null : v),
          ),
      ],
    );
  }

  /// Which rounds, which scheme for the trap sections, and the PDF.
  Widget _controls(AppModel app, {required List<Round> base, required List<Round> chosen, required int pick}) {
    final withData = ReportScope.all.apply(base);
    final latest = withData.length > 30 ? withData.sublist(withData.length - 30) : withData;
    final schemes = Analysis.schemeCounts(chosen).keys.toList()..sort();
    final title = _scope.title(_rounds);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: BWMetrics.s3,
          runSpacing: BWMetrics.s2,
          children: [
            MenuChip<ReportScope>(
              key: const ValueKey('analysis.scope'),
              soft: true,
              icon: Icons.filter_list,
              title: title,
              semanticLabel: 'Rounds in the report: $title',
              options: [
                (ReportScope.all, 'All rounds'),
                for (final n in const [5, 10, 20]) (ReportScope.latest(n), 'Latest $n rounds'),
                // one round: the latest thirty, newest first
                for (final r in latest.reversed)
                  (
                    ReportScope.round(r.id),
                    'One round · ${r.displayTitle.isEmpty ? r.date : r.displayTitle}  ·  ${r.score}/${r.recorded}',
                  ),
              ],
              onSelected: (s) => setState(() => _scope = s),
            ),
            if (schemes.length > 1)
              MenuChip<int>(
                key: const ValueKey('analysis.scheme'),
                soft: true,
                icon: Icons.grid_on,
                title: 'Scheme $pick',
                semanticLabel: 'Scheme for the trap sections: $pick',
                options: [for (final n in schemes) (n, 'Scheme $n')],
                onSelected: (n) => setState(() => _scheme = n),
              ),
          ],
        ),
        Layout.gapSmall,
        ShareActionButton(
          key: const ValueKey('analysis.share'),
          label: 'Share report (PDF)',
          fallback: 'The report could not be made.',
          share: () => LibraryActions.shareAnalysis(
            app,
            LibraryActions.analysisInput(
              app,
              all: _rounds,
              chosen: chosen,
              scope: _scope,
              scheme: pick,
              range: _range,
              type: _type,
            ),
          ),
        ),
      ],
    );
  }
}

/// Analysis tab → Finals: every final, the latest few, or one final, whatever its outcome.
class _FinalsAnalysisTab extends StatefulWidget {
  const _FinalsAnalysisTab({required this.range});
  final String? range;

  @override
  State<_FinalsAnalysisTab> createState() => _FinalsAnalysisTabState();
}

class _FinalsAnalysisTabState extends State<_FinalsAnalysisTab> {
  FinalsScope _scope = FinalsScope.all;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final bw = BW.of(context);
    final range = widget.range;
    return ListenableBuilder(
      listenable: app.finals,
      builder: (context, _) {
        // newest first
        final all = [
          for (final f in app.finals.list)
            if (f.shot > 0 && (range == null || AnalysisFilters.key(f.place) == range)) f,
        ];
        if (all.isEmpty) {
          return Text(
            range == null
                ? 'No finals yet. On the Record tab choose Type → Finals. Each final, at whatever stage it ends, '
                      'is analysed here.'
                : 'No finals at $range yet.',
            key: const ValueKey('analysis.finals.empty'),
            style: BWFont.secondary.copyWith(color: bw.textSecondary),
          );
        }
        final chosen = _scope.apply(all);
        final title = _scope.title(all);
        final only = chosen.length == 1 ? chosen.first : null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: BWMetrics.s4,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: MenuChip<FinalsScope>(
                key: const ValueKey('analysis.finals.scope'),
                soft: true,
                icon: Icons.filter_list,
                title: title,
                semanticLabel: 'Finals in the report: $title',
                options: [
                  (FinalsScope.all, 'All finals'),
                  for (final n in const [3, 5, 10]) (FinalsScope.latest(n), 'Latest $n finals'),
                  for (final f in all.take(30))
                    (
                      FinalsScope.one(f.id),
                      'One final · ${f.displayTitle.isEmpty ? f.date : f.displayTitle}  ·  '
                          '${f.finish?.position ?? 'In progress'}',
                    ),
                ],
                onSelected: (s) => setState(() => _scope = s),
              ),
            ),
            ShareActionButton(
              key: const ValueKey('analysis.finals.share'),
              label: 'Share report (PDF)',
              fallback: 'The report could not be made.',
              share: () => LibraryActions.shareFinalsAnalysis(
                app,
                FinalsAnalysisPDFInput(
                  finals: chosen,
                  shooter: LibraryActions.shooter(app),
                  scopeTitle: [title, ?range].join(' · '),
                ),
              ),
            ),
            if (only != null)
              BWCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    BWSectionLabel(only.finish?.position ?? 'In progress'),
                    const SizedBox(height: BWMetrics.s2),
                    FinalsStrip(round: only),
                  ],
                ),
              ),
            FinalsAnalysisView(FinalsAnalysis(chosen), title: title, columns: Breakpoint.of(context).tileColumns),
          ],
        );
      },
    );
  }
}
