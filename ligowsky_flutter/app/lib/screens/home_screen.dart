// Port of Packages/TrapApp/Sources/TrapApp/HomeScreen.swift. The identity card shows the optional profile (ADR-021):
// its photo or initials and the first name; with no profile, "Shooter".

import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_design/trap_design.dart';

import '../app_model.dart';
import '../app_section.dart';
import '../auth.dart';
import '../home_stats.dart';
import 'auth_screens.dart';
import 'shared_views.dart';

/// Home: the athlete dashboard (LIGOWSKY screen 06). Who shoots and the round in progress, the main actions, then
/// the latest score, best, hit rate, rolling averages, stations, schemes and recent rounds for the chosen period.
/// Loads every round like Analysis does (CLAUDE.md rule 14) and computes off the view in `HomeStats`.
class HomeScreen extends StatefulWidget {
  /// Creates the screen; [go] opens another place of the app.
  const HomeScreen({super.key, required this.go, this.now});

  /// Opens a place.
  final ValueChanged<AppSection> go;

  /// The time the period filter counts back from; tests fix it.
  final DateTime? now;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Round> _rounds = [];
  bool _loaded = false;
  AppModel? _app;
  int _libraryVersion = -1;
  int _recorded = -1;
  String _roundId = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.of(context);
    if (identical(app, _app)) return;
    _stop();
    _app = app;
    app.addListener(_changed);
    app.record.addListener(_changed);
    _changed();
  }

  void _stop() {
    _app?.removeListener(_changed);
    _app?.record.removeListener(_changed);
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  /// Reloads when rounds changed outside the Record screen, or the round on it gained or lost a target.
  void _changed() {
    final app = _app!;
    final round = app.record.round;
    if (app.libraryVersion != _libraryVersion || round.recorded != _recorded || round.id != _roundId) {
      _libraryVersion = app.libraryVersion;
      _recorded = round.recorded;
      _roundId = round.id;
      unawaited(_load());
    }
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final app = _app!;
    List<Round> rounds;
    try {
      await app.record.saved; // the entry just made is in the store before it is read
      rounds = await app.repository.fetchAll();
    } on Object {
      rounds = [];
    }
    if (!mounted) return;
    setState(() {
      _rounds = rounds;
      _loaded = true;
    });
  }

  void _start() {
    final app = _app!;
    if (app.record.round.isComplete) unawaited(app.record.newRound());
    widget.go(AppSection.record);
  }

  @override
  Widget build(BuildContext context) {
    final app = _app!;
    final bw = BW.of(context);
    final period = app.homePeriod, type = app.homeType;
    final stats = HomeStats.make(_rounds, period: period, type: type, now: widget.now);
    final round = app.record.round;
    final inProgress = round.hasData && !round.isComplete;
    return ScreenScroll(
      title: 'Home',
      children: [
        _IdentityCard(name: app.shooterName, photo: app.profilePhoto, now: widget.now),
        if (inProgress)
          Semantics(
            label: 'Round in progress, ${round.recorded} of ${Round.targetCount} targets, score ${round.score}',
            excludeSemantics: true,
            child: Row(
              children: [
                BWStatusDot(bw.warning.dot),
                Layout.gapAcross,
                Expanded(
                  child: Text(
                    'Round in progress · ${round.recorded} of ${Round.targetCount} targets · score ${round.score}',
                    style: BWFont.secondary.copyWith(color: bw.text),
                  ),
                ),
              ],
            ),
          ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BWPrimaryButton(
              key: const ValueKey('home.start'),
              label: inProgress ? 'Continue round' : 'Start training',
              icon: inProgress ? Icons.play_arrow : Icons.add,
              onPressed: _start,
            ),
            const SizedBox(height: BWMetrics.s2),
            ButtonRow(
              children: [
                BWSecondaryButton(label: 'View analytics', onPressed: () => widget.go(AppSection.analysis)),
                BWSecondaryButton(label: 'Latest session', onPressed: () => widget.go(AppSection.rounds)),
              ],
            ),
          ],
        ),
        _Filters(app: app),
        if (_loaded && stats.rounds == 0)
          BWCard(
            child: Text(
              _rounds.isEmpty
                  ? 'No rounds yet. Start training to see your scores here.'
                  : 'No rounds in the last ${period.spoken}. Choose a longer period.',
              style: BWFont.secondary.copyWith(color: bw.textSecondary),
            ),
          )
        else ...[
          _Tiles(stats: stats),
          _StationCard(lines: stats.stations, open: () => widget.go(AppSection.analysis)),
          _SchemeCard(lines: stats.schemes),
          _RecentCard(rounds: stats.recent, open: () => widget.go(AppSection.rounds)),
        ],
      ],
    );
  }
}

/// Greeting, initials and the shooter's first name.
class _IdentityCard extends StatelessWidget {
  const _IdentityCard({required this.name, this.photo, this.now});
  final String name;
  final Uint8List? photo;
  final DateTime? now;

  /// The first word of the Settings name, or "Shooter" when there is none.
  static String firstWord(String name) {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return words.isEmpty ? 'Shooter' : words.first;
  }

  static String greeting(DateTime now) {
    final h = now.toLocal().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final initials = Account.initialsOf(name);
    return BWCard(
      child: Row(
        children: [
          ExcludeSemantics(
            child: AvatarView(photo: photo, initials: initials == '?' ? 'S' : initials),
          ),
          const SizedBox(width: BWMetrics.s4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(greeting(now ?? DateTime.now()), style: BWFont.secondary.copyWith(color: bw.textSecondary)),
                const SizedBox(height: BWMetrics.s1),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: BWDisplayText(firstWord(name), style: BWTextSize.title, color: bw.text),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The type menu and the period control.
class _Filters extends StatelessWidget {
  const _Filters({required this.app});
  final AppModel app;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final period = app.homePeriod, type = app.homeType;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BWSectionLabel(
          'Performance',
          trailing: PopupMenuButton<HomeTypeFilter>(
            key: const ValueKey('home.type'),
            tooltip: '',
            padding: EdgeInsets.zero,
            initialValue: type,
            onSelected: (t) => app.homeType = t,
            itemBuilder: (context) => [
              for (final t in HomeTypeFilter.values)
                PopupMenuItem(
                  value: t,
                  child: Text(t.rawValue, style: BWFont.body.copyWith(color: bw.text)),
                ),
            ],
            child: Semantics(
              button: true,
              label: 'Round type, ${type.rawValue}',
              excludeSemantics: true,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: BWMetrics.minTapTarget, minWidth: BWMetrics.minTapTarget),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.filter_list, color: bw.tint, size: BWMetrics.s5),
                    const SizedBox(width: BWMetrics.s1),
                    Text(
                      type.rawValue,
                      style: BWFont.inter(BWTextSize.subheadline, FontWeight.w600).copyWith(color: bw.tint),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: BWMetrics.s2),
        Container(
          padding: const EdgeInsets.all(BWMetrics.s1 / 2),
          decoration: BoxDecoration(color: bw.surfaceAlt, borderRadius: BorderRadius.circular(BWMetrics.radiusMD)),
          child: Row(
            children: [
              for (final p in HomePeriod.values)
                Expanded(
                  child: BWPressable(
                    key: ValueKey('home.period.${p.rawValue}'),
                    semanticLabel: p.spoken,
                    selected: p == period,
                    onPressed: () => app.homePeriod = p,
                    builder: (context, pressed) => Container(
                      constraints: const BoxConstraints(minHeight: BWMetrics.actionHeight),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: p == period ? bw.paper : null,
                        borderRadius: BorderRadius.circular(BWMetrics.radiusSM),
                        boxShadow: p == period ? BWShadow.control.boxShadows : null,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          p.rawValue,
                          style: BWFont.inter(
                            BWTextSize.subheadline,
                            p == period ? FontWeight.w600 : FontWeight.w400,
                          ).copyWith(color: bw.text),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The six figures: two, three or four across by the width of the window.
class _Tiles extends StatelessWidget {
  const _Tiles({required this.stats});
  final HomeStats stats;

  @override
  Widget build(BuildContext context) {
    final tiles = [
      BWKPITile('Latest', value: stats.latestScore?.toString() ?? '–', sub: stats.latestDate ?? 'no full round'),
      BWKPITile('Personal best', value: stats.personalBest?.toString() ?? '–', sub: 'of 25'),
      BWKPITile('Hit rate', value: stats.hitRateText, sub: '${stats.targets} targets'),
      for (final n in HomeStats.windows)
        BWKPITile(
          'Last $n',
          value: switch (stats.lastAverages[n]) {
            final a? => JSText.fixed(a, 1),
            null => '–',
          },
          sub: stats.lastAverages[n] == null ? 'needs $n rounds' : 'average of 25',
        ),
    ];
    final columns = Breakpoint.of(context).tileColumns;
    return Column(
      children: [
        for (var row = 0; row * columns < tiles.length; row++) ...[
          if (row > 0) Layout.gapSmall,
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var k = 0; k < columns; k++) ...[
                  if (k > 0) const SizedBox(width: BWMetrics.s3),
                  Expanded(
                    child: row * columns + k < tiles.length ? tiles[row * columns + k] : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Hit rate per station as bars, the weakest marked.
class _StationCard extends StatelessWidget {
  const _StationCard({required this.lines, required this.open});
  final List<StationLine> lines;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    // the weakest station is marked only when there is more than one to compare
    final rated = [
      for (final l in lines)
        if (l.targets > 0) l,
    ];
    final weakest = rated.length > 1 ? rated.reduce((a, b) => b.rate < a.rate ? b : a).station : null;
    final scaler = MediaQuery.textScalerOf(context);
    return BWCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BWSectionLabel('Stations', trailing: _TextAction('Details', onPressed: open)),
          for (final l in lines)
            Semantics(
              label:
                  'Station ${l.station}: ${Analysis.percent(l.hits, l.targets)} of ${l.targets} targets'
                  '${l.station == weakest ? ', weakest' : ''}',
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.only(top: BWMetrics.s3),
                child: Row(
                  children: [
                    SizedBox(
                      width: scaler.scale(BWMetrics.s5),
                      child: Text('${l.station}', style: BWFont.value().copyWith(color: bw.text)),
                    ),
                    const SizedBox(width: BWMetrics.s3),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(BWMetrics.radiusXS),
                        child: SizedBox(
                          height: Layout.bar,
                          child: ColoredBox(
                            color: bw.surfaceAlt,
                            child: FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: l.rate.clamp(0, 1).toDouble(),
                              child: ColoredBox(color: l.station == weakest ? bw.warning.dot : BW.accent),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: BWMetrics.s3),
                    SizedBox(
                      width: scaler.scale(Layout.meterValue),
                      child: Text(
                        Analysis.percent(l.hits, l.targets),
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        softWrap: false,
                        style: BWFont.value(BWTextSize.footnote, FontWeight.w400).copyWith(color: bw.textSecondary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A text button at the end of a section label ("Details", "View all").
class _TextAction extends StatelessWidget {
  const _TextAction(this.label, {required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => BWPressable(
    onPressed: onPressed,
    builder: (context, pressed) => BWPressEffect(
      pressed: pressed,
      fades: true,
      child: Text(
        label,
        style: BWFont.inter(BWTextSize.subheadline, FontWeight.w600).copyWith(color: BW.of(context).tint),
      ),
    ),
  );
}

/// Rounds, average and hit rate per scheme.
class _SchemeCard extends StatelessWidget {
  const _SchemeCard({required this.lines});
  final List<SchemeLine> lines;

  @override
  Widget build(BuildContext context) {
    final style = BWFont.value(BWTextSize.footnote, FontWeight.w400).copyWith(color: BW.of(context).text);
    Widget cell(String text) => BWTableCell(child: Text(text, maxLines: 1, style: style));
    return BWCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const BWSectionLabel('Schemes'),
          const SizedBox(height: BWMetrics.s2),
          const BWTableHeader(['Scheme', 'Rounds', 'Avg', 'Hit']),
          for (final (k, l) in lines.indexed)
            MergeSemantics(
              child: BWTableRow(
                index: k,
                cells: [
                  cell('${l.scheme}'),
                  cell('${l.rounds}'),
                  cell(switch (l.averageScore) {
                    final a? => JSText.fixed(a, 1),
                    null => '–',
                  }),
                  cell(Analysis.percent(l.hits, l.targets)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The five newest rounds.
class _RecentCard extends StatelessWidget {
  const _RecentCard({required this.rounds, required this.open});
  final List<Round> rounds;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return BWCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BWSectionLabel('Recent rounds', trailing: _TextAction('View all', onPressed: open)),
          for (final (k, r) in rounds.indexed) ...[
            if (k > 0) Divider(height: BWMetrics.borderHairline, thickness: BWMetrics.borderHairline, color: bw.border),
            MergeSemantics(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: BWMetrics.minTapTarget),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: BWMetrics.s2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.place.isEmpty ? 'Round' : r.place,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: BWFont.inter(BWTextSize.body, FontWeight.w600).copyWith(color: bw.text),
                            ),
                            Text(
                              '${r.date} · Scheme ${r.scheme} · ${r.type}',
                              style: BWFont.note.copyWith(color: bw.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: BWMetrics.s2),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('${r.score}', style: BWFont.value(BWTextSize.title2).copyWith(color: bw.ink)),
                          Text(
                            r.recorded == Round.targetCount ? 'of 25' : '${r.recorded} of 25',
                            style: BWFont.note.copyWith(color: bw.textMuted),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
