// Port of Packages/TrapApp/Sources/TrapApp/RoundsScreen.swift (the model is `rounds_model.dart`).
//
// Android differences: a round is deleted with the button at the end of its row (Swift: a swipe), a row opens its
// page in place with "All rounds" above it and the system back button closes it (Swift pushes onto a navigation
// stack). The "Backup, export and import" card that sat on top of the list in phase A6 is in Settings → Data since
// phase A7, as in Swift.

import 'dart:async';

import 'package:flutter/gestures.dart' show DeviceGestureSettings, kTouchSlop;
import 'package:material_ui/material_ui.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_data/trap_data.dart' show RoundSummary;
import 'package:trap_design/trap_design.dart';
import 'package:trap_reports/trap_reports.dart';

import '../app_model.dart';
import '../app_section.dart';
import '../app_settings.dart';
import '../library_actions.dart';
import '../rounds_model.dart';
import 'controls.dart';
import 'export_views.dart';
import 'finals_screen.dart';
import 'shared_views.dart';

/// Rounds: the saved rounds with search and filters, a round's page with its scorecard, and the finals.
class RoundsScreen extends StatefulWidget {
  /// Creates the screen; [go] opens another place of the app.
  const RoundsScreen({super.key, required this.go});

  /// Opens a place of the app.
  final ValueChanged<AppSection> go;

  @override
  State<RoundsScreen> createState() => _RoundsScreenState();
}

class _RoundsScreenState extends State<RoundsScreen> {
  AppModel? _app;
  RoundsModel? _model;
  ShellBack? _back;
  String? _round;
  String? _final;
  int _seenLibrary = -1;
  String _seenRecord = '';
  bool _stale = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.of(context);
    if (!identical(app, _app)) {
      _unlisten();
      _app = app;
      _model?.dispose();
      _model = RoundsModel(repository: app.repository);
      app.addListener(_changed);
      app.record.addListener(_changed);
      _stale = true;
    }
    _back = ShellBackScope.maybeOf(context);
    _tellShell();
  }

  void _unlisten() {
    final app = _app;
    if (app == null) return;
    app.removeListener(_changed);
    app.record.removeListener(_changed);
  }

  @override
  void dispose() {
    _unlisten();
    _back?.remove(AppSection.rounds);
    _model?.dispose();
    super.dispose();
  }

  /// What the list shows of the round on the Record screen: the list is read again only when one of these changes.
  String _recordStamp(Round r) => [r.id, r.recorded, r.score, r.place, r.scheme, r.type, r.sessionId, r.date].join('|');

  void _changed() {
    final app = _app!;
    final stamp = _recordStamp(app.record.round);
    if (app.libraryVersion == _seenLibrary && stamp == _seenRecord) return;
    // read again when the place is next on screen, not behind another place
    setState(() => _stale = true);
  }

  void _reloadIfStale() {
    if (!_stale) return;
    final app = _app!;
    _stale = false;
    _seenLibrary = app.libraryVersion;
    _seenRecord = _recordStamp(app.record.round);
    unawaited(_model!.reload());
  }

  bool get _detailOpen => _round != null || _final != null;

  void _tellShell() => _back?.set(
    AppSection.rounds,
    open: _detailOpen,
    close: () {
      if (!_detailOpen) return false;
      _close();
      return true;
    },
  );

  void _close() {
    setState(() {
      _round = null;
      _final = null;
    });
    _tellShell();
  }

  void _openRound(String id) {
    setState(() {
      _round = id;
      _final = null;
    });
    _tellShell();
  }

  void _openFinal(String id) {
    setState(() {
      _final = id;
      _round = null;
    });
    _tellShell();
  }

  Widget _detail({required bool split}) {
    final round = _round, f = _final;
    final onBack = split ? null : _close;
    if (f != null) {
      return FinalDetail(
        key: ValueKey('final.$f'),
        id: f,
        openRecord: () => widget.go(AppSection.record),
        onBack: onBack,
      );
    }
    if (round != null) {
      return RoundDetail(
        key: ValueKey('round.$round'),
        id: round,
        openRecord: () => widget.go(AppSection.record),
        onBack: onBack,
        stamp: '$_seenLibrary|$_seenRecord',
      );
    }
    final bw = BW.of(context);
    return ColoredBox(
      color: bw.surface,
      child: Center(
        child: Text('Pick a round', style: BWFont.secondary.copyWith(color: bw.textMuted)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // the shell keeps every opened place alive; only the one on screen reads the store
    if (TickerMode.valuesOf(context).enabled) _reloadIfStale();
    final model = _model!;
    return AdaptiveSplit(
      master: Builder(
        builder: (context) {
          final split = AdaptiveSplit.activeOf(context);
          if (!split && _detailOpen) return _detail(split: false);
          return _RoundsList(
            model: model,
            selected: split ? _round : null,
            openRound: _openRound,
            openFinal: _openFinal,
          );
        },
      ),
      detail: _detail(split: true),
    );
  }
}

/// The list: the Data card, search and filters, then the rows, loaded a page at a time as they scroll into view.
class _RoundsList extends StatelessWidget {
  const _RoundsList({required this.model, required this.selected, required this.openRound, required this.openFinal});
  final RoundsModel model;
  final String? selected;
  final ValueChanged<String> openRound;
  final ValueChanged<String> openFinal;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return ColoredBox(
      color: bw.surface,
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Layout.contentMaxWidth),
            child: ListenableBuilder(
              listenable: model,
              builder: (context, _) {
                final finals = model.type == FinalsRound.type;
                final rows = model.rows;
                return CustomScrollView(
                  key: const ValueKey('rounds.list'),
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(BWMetrics.gutter, BWMetrics.gutter, BWMetrics.gutter, 0),
                      sliver: SliverList.list(
                        children: [
                          Semantics(header: true, child: const BWDisplayText('Rounds', style: BWTextSize.title)),
                          Layout.gap,
                          LabeledField(
                            'Search',
                            child: TextEntry(
                              key: const ValueKey('rounds.search'),
                              label: 'Search rounds',
                              placeholder: 'Range or session id',
                              value: model.text,
                              onChanged: (v) => unawaited(model.setText(v)),
                            ),
                          ),
                          Layout.gapSmall,
                          _Filters(model: model),
                          if (model.error != null) ...[Layout.gapSmall, MessageLine(error: model.error)],
                          if (model.deleted != null) ...[
                            Layout.gapSmall,
                            BWSecondaryButton(
                              key: const ValueKey('rounds.undoDelete'),
                              label: 'Undo delete',
                              onPressed: () => unawaited(model.undoDelete()),
                            ),
                          ],
                          Layout.gapSmall,
                          if (finals)
                            FinalsListSection(onOpen: openFinal)
                          else ...[
                            Text(
                              '${model.total} ${model.total == 1 ? 'round' : 'rounds'}',
                              key: const ValueKey('rounds.count'),
                              style: BWFont.note.copyWith(color: bw.textMuted),
                            ),
                            Layout.gapSmall,
                            if (rows.isEmpty)
                              Text(
                                'No saved rounds yet. Record a round on the Record tab. It appears here with its '
                                'score.',
                                key: const ValueKey('rounds.empty'),
                                style: BWFont.secondary.copyWith(color: bw.textSecondary),
                              ),
                          ],
                        ],
                      ),
                    ),
                    if (!finals)
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: BWMetrics.gutter),
                        sliver: SliverList.builder(
                          itemCount: rows.length,
                          itemBuilder: (context, i) {
                            // the last row coming into view asks for the next page
                            if (i == rows.length - 1 && model.hasMore) scheduleMicrotask(model.loadMore);
                            final row = rows[i];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: BWMetrics.s2),
                              child: RoundRow(
                                key: ValueKey('rounds.row.${row.id}'),
                                row: row,
                                selected: row.id == selected,
                                onOpen: () => openRound(row.id),
                                onDelete: () => unawaited(model.delete(row.id)),
                              ),
                            );
                          },
                        ),
                      ),
                    const SliverPadding(padding: EdgeInsets.only(bottom: BWMetrics.gutter)),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// The three filters. They wrap onto a second line instead of scrolling sideways.
class _Filters extends StatelessWidget {
  const _Filters({required this.model});
  final RoundsModel model;

  @override
  Widget build(BuildContext context) {
    final scheme = model.scheme, type = model.type;
    return Wrap(
      spacing: BWMetrics.s2,
      runSpacing: BWMetrics.s2,
      children: [
        MenuChip<int>(
          key: const ValueKey('rounds.filter.scheme'),
          title: scheme == null ? 'All schemes' : 'Scheme $scheme',
          semanticLabel: 'Scheme filter: ${scheme == null ? 'all schemes' : 'scheme $scheme'}',
          active: scheme != null,
          options: [(0, 'All schemes'), for (final n in Schemes.numbers) (n, 'Scheme $n')],
          onSelected: (v) => unawaited(model.setScheme(v == 0 ? null : v)),
        ),
        MenuChip<String>(
          key: const ValueKey('rounds.filter.type'),
          title: type ?? 'All types',
          semanticLabel: 'Type filter: ${type ?? 'all types'}',
          active: type != null,
          options: const [
            ('', 'All types'),
            ('Training', 'Training'),
            ('Competition', 'Competition'),
            (FinalsRound.type, 'Finals'),
          ],
          onSelected: (v) => unawaited(model.setType(v.isEmpty ? null : v)),
        ),
        ToggleChip(
          key: const ValueKey('rounds.filter.full'),
          title: 'Full rounds',
          selected: model.fullOnly,
          onChanged: (on) => unawaited(model.setFullOnly(on: on)),
        ),
      ],
    );
  }
}

/// One round of the list: score over targets recorded, title, range · scheme · type, and "25" for a full round.
class RoundRow extends StatelessWidget {
  /// A row for [row].
  const RoundRow({super.key, required this.row, required this.selected, required this.onOpen, required this.onDelete});

  /// The round's columns.
  final RoundSummary row;

  /// True when its page is open beside the list.
  final bool selected;

  /// Opens the round's page.
  final VoidCallback onOpen;

  /// Deletes the round.
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    // the title starts with the date
    final title = row.title.isEmpty ? row.date : row.title;
    final sub = [row.place, 'Scheme ${row.scheme}', row.type].where((s) => s.isNotEmpty).join(' · ');
    return Row(
      children: [
        Expanded(
          child: BWPressable(
            onPressed: onOpen,
            selected: selected,
            semanticLabel: '$title, ${row.score} of ${row.recorded}, $sub${row.isFull ? ', full round' : ''}',
            builder: (context, pressed) => BWPressEffect(
              pressed: pressed,
              child: Container(
                constraints: const BoxConstraints(minHeight: BWMetrics.minTapTarget),
                padding: const EdgeInsets.all(BWMetrics.s3),
                decoration: BoxDecoration(
                  color: selected ? bw.surfaceAlt : bw.paper,
                  borderRadius: BorderRadius.circular(BWMetrics.radiusMD),
                  border: bwHairlineBorder(selected ? bw.borderStrong : bw.border),
                ),
                child: Row(
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: BWMetrics.s12),
                      child: Column(
                        children: [
                          Text('${row.score}', style: BWFont.valueLarge.copyWith(color: bw.ink)),
                          Text('/${row.recorded}', style: BWFont.note.copyWith(color: bw.textMuted)),
                        ],
                      ),
                    ),
                    const SizedBox(width: BWMetrics.s3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: BWFont.inter(BWTextSize.body, FontWeight.w600).copyWith(color: bw.text)),
                          Text(sub, style: BWFont.secondary.copyWith(color: bw.textSecondary)),
                        ],
                      ),
                    ),
                    if (row.isFull) ...[const SizedBox(width: BWMetrics.s2), BWPill('25', status: bw.success)],
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: BWMetrics.s2),
        RowIconButton(
          key: ValueKey('rounds.delete.${row.id}'),
          icon: Icons.delete_outline,
          semanticLabel: 'Delete round $title',
          onPressed: onDelete,
        ),
      ],
    );
  }
}

/// One round: open in Record (where it is edited), share, and the scorecard as it is exported.
class RoundDetail extends StatefulWidget {
  /// The page of the round with [id]. [onBack] closes it (null beside the list on a tablet), [openRecord] shows
  /// the Record tab; a new [stamp] reads the round again.
  const RoundDetail({super.key, required this.id, required this.openRecord, this.onBack, this.stamp = ''});

  /// The round's id.
  final String id;

  /// Shows the Record tab.
  final VoidCallback openRecord;

  /// Closes the page; null when it sits beside the list.
  final VoidCallback? onBack;

  /// Changes when the library changed.
  final String stamp;

  @override
  State<RoundDetail> createState() => _RoundDetailState();
}

class _RoundDetailState extends State<RoundDetail> {
  Round? _round;
  bool _loaded = false;
  ReportPage? _page;

  /// The round's 12 Seconds shot record (ADR-031), when the round has such times: the sheet under the scorecard.
  ReportPage? _record;
  int _request = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) unawaited(_load());
  }

  @override
  void didUpdateWidget(RoundDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id || oldWidget.stamp != widget.stamp) unawaited(_load());
  }

  Future<void> _load() async {
    final app = AppScope.of(context);
    final request = ++_request;
    Round? round;
    try {
      round = await app.repository.fetch(widget.id);
    } on Object {
      round = null;
    }
    if (!mounted || request != _request) return;
    setState(() {
      _round = round;
      _loaded = true;
      _page = round == null
          ? null
          : Scorecard.page(
              round: round,
              breakModel: LibraryActions.breakModel(app),
              appVersion: AppInfo.version,
              assets: app.reports,
            );
      _record = round != null && TwelveSeconds.hasTimes(round)
          ? TwelveSecondsRoundPDFExporter(appVersion: AppInfo.version, assets: app.reports).pages(round).first
          : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final bw = BW.of(context);
    final r = _round, page = _page, record = _record;
    final onBack = widget.onBack;
    final back = onBack == null
        ? null
        : BWSecondaryButton(
            key: const ValueKey('rounds.back'),
            label: 'All rounds',
            icon: Icons.arrow_back,
            onPressed: onBack,
          );
    if (r == null || page == null) {
      return ScreenScroll(
        title: 'Round',
        children: [
          ?back,
          if (_loaded)
            Text(
              'This round is no longer saved.',
              key: const ValueKey('rounds.detail.gone'),
              style: BWFont.secondary.copyWith(color: bw.textMuted),
            ),
        ],
      );
    }
    return ScreenScroll(
      title: r.displayTitle.isEmpty ? 'Round' : r.displayTitle,
      children: [
        ?back,
        ButtonRow(
          children: [
            BWPrimaryButton(
              key: const ValueKey('rounds.openInRecord'),
              label: 'Open in Record',
              height: BWMetrics.actionHeight,
              onPressed: () {
                unawaited(app.record.openRound(r.id));
                widget.openRecord();
              },
            ),
            ShareRoundButton(round: r),
          ],
        ),
        // the pages as they are exported: white paper in light and dark
        _sheet(
          page,
          _PinchZoom(
            key: ValueKey('rounds.scorecardZoom.${r.id}'),
            child: ReportPageView(
              key: const ValueKey('rounds.scorecard'),
              page: page,
              semanticLabel: 'Scorecard, ${r.score} of ${r.recorded}',
            ),
          ),
        ),
        if (record != null)
          _sheet(
            record,
            _PinchZoom(
              key: ValueKey('rounds.shotRecordZoom.${r.id}'),
              child: ReportPageView(
                key: const ValueKey('rounds.shotRecord'),
                page: record,
                semanticLabel: '12 Seconds shot record, a line for each target',
              ),
            ),
          ),
      ],
    );
  }

  /// A sheet of paper at its own width at most, with the raised shadow.
  Widget _sheet(ReportPage page, Widget view) => Align(
    alignment: Alignment.topLeft,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: page.width),
      child: DecoratedBox(
        decoration: BoxDecoration(boxShadow: BWShadow.raised.boxShadows),
        child: view,
      ),
    ),
  );
}

/// A page that is enlarged with two fingers inside its own frame (1× to 4×) and, while enlarged, moved with one
/// finger. At 1× the frame takes no drag, so the screen scrolls as before.
class _PinchZoom extends StatefulWidget {
  const _PinchZoom({super.key, required this.child});

  /// The page.
  final Widget child;

  @override
  State<_PinchZoom> createState() => _PinchZoomState();
}

class _PinchZoomState extends State<_PinchZoom> {
  static const double _maxZoom = 4;

  /// Above this the page counts as enlarged (a pinch back rarely lands on exactly 1).
  static const double _zoomedFrom = 1.001;

  /// While enlarged, a drag belongs to the page after a quarter of the usual distance, so it starts before the
  /// screen's own scroll does.
  static const double _slopDivisor = 4;

  final TransformationController _controller = TransformationController();
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_changed);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _changed() {
    final zoomed = _controller.value.getMaxScaleOnAxis() > _zoomedFrom;
    if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final slop = media.gestureSettings.touchSlop ?? kTouchSlop;
    return MediaQuery(
      data: media.copyWith(gestureSettings: DeviceGestureSettings(touchSlop: _zoomed ? slop / _slopDivisor : slop)),
      child: InteractiveViewer(
        transformationController: _controller,
        maxScale: _maxZoom,
        panEnabled: _zoomed,
        child: widget.child,
      ),
    );
  }
}
