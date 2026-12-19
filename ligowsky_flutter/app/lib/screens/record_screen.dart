// Port of Packages/TrapApp/Sources/TrapApp/RecordScreen.swift, with the weather of phase A7: the Weather button
// beside Conditions, the line under it, and the automatic fill when a round is opened (`WeatherModel`).

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_design/trap_design.dart';

import '../machine_label.dart';
import '../record_model.dart';
import '../weather_model.dart';
import 'controls.dart';
import 'export_views.dart';
import 'finals_screen.dart';
import 'microphone_views.dart';
import 'shared_views.dart';

// The line after the app left the screen with the timer running; the audio plugin words its own stop the same way.
const _backgroundStop = DisplayError(
  'Timing stopped when the app left the screen.',
  recovery: 'Start the timer to go on.',
);

/// Record: range data and conditions, then the 25-target entry, the score strip, the ledger and the done card.
class RecordScreen extends StatelessWidget {
  /// Creates the screen.
  const RecordScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final model = app.record;
    return ListenableBuilder(
      listenable: Listenable.merge([model, app.finals]),
      builder: (context, _) {
        // Type → Finals: the 30-target final takes the screen; the round stays saved as it is
        if (app.finals.active) return const FinalsRecordView();
        final phase = model.session.phase;
        return ScreenScroll(
          title: 'Record',
          children: [
            _RoundHeader(model: model),
            _HeaderButtons(model: model),
            if (phase == RoundPhase.setup)
              _SetupForm(model: model)
            else ...[
              if (phase == RoundPhase.complete) _DoneCard(round: model.round),
              _EntryPanel(model: model),
              BWCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const BWSectionLabel('Scorecard'),
                    const SizedBox(height: BWMetrics.s2),
                    // two fingers enlarge the tiles, so one target is easier to see and tap
                    _ZoomStrip(
                      key: const ValueKey('record.stripZoom'),
                      height: BWMetrics.minTapTarget,
                      child: ScoreStrip(round: model.round, current: model.session.index, onSelect: model.select),
                    ),
                  ],
                ),
              ),
              _LedgerTable(model: model),
            ],
          ],
        );
      },
    );
  }
}

class _RoundHeader extends StatelessWidget {
  const _RoundHeader({required this.model});
  final RecordModel model;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final r = model.round;
    final title = r.displayTitle;
    return BWCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // an id never breaks mid-way: it shrinks first
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: BWDisplayText(title.isEmpty ? 'New round' : title, style: BWTextSize.title3),
                ),
                const SizedBox(height: BWMetrics.s1),
                // the title above has the date and time
                Text('Scheme ${r.scheme} · ${r.type}', style: BWFont.secondary.copyWith(color: bw.textSecondary)),
              ],
            ),
          ),
          const SizedBox(width: BWMetrics.s3),
          Semantics(
            label: 'Score ${r.score} of ${r.recorded} recorded',
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('${r.score}', style: BWFont.valueLarge.copyWith(color: bw.ink)),
                Text('of ${r.recorded}', style: BWFont.note.copyWith(color: bw.textMuted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderButtons extends StatelessWidget {
  const _HeaderButtons({required this.model});
  final RecordModel model;

  Future<void> _confirmNew(BuildContext context) async {
    final bw = BW.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: bw.paper,
        surfaceTintColor: bw.paper,
        title: Text('Start a new round?', style: BWFont.subheading.copyWith(color: bw.text)),
        // a blank round is not listed in Rounds
        content: model.round.isBlank
            ? null
            : Text('This round stays saved in Rounds.', style: BWFont.body.copyWith(color: bw.textSecondary)),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          TextButton(
            key: const ValueKey('record.newRound.confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('New round'),
          ),
        ],
      ),
    );
    if (yes ?? false) await model.newRound();
  }

  @override
  Widget build(BuildContext context) => ButtonRow(
    children: [
      if (model.session.phase != RoundPhase.setup)
        BWSecondaryButton(key: const ValueKey('record.rangeData'), label: 'Range data', onPressed: model.editSetup),
      BWSecondaryButton(
        key: const ValueKey('record.newRound'),
        label: 'New round',
        onPressed: () => unawaited(_confirmNew(context)),
      ),
    ],
  );
}

/// Range data and conditions. Range and field are required before the first target.
class _SetupForm extends StatelessWidget {
  const _SetupForm({required this.model});
  final RecordModel model;

  void _set(void Function(Round r) change) => unawaited(model.updateSetup(change));

  @override
  Widget build(BuildContext context) {
    final r = model.round;
    return BWCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const BWSectionLabel('Range data'),
          Layout.gapSmall,
          LabeledField(
            'Range',
            child: TextEntry(
              key: const ValueKey('record.range'),
              label: 'Range',
              placeholder: 'Range name',
              value: r.place,
              words: true,
              onChanged: (v) => _set((r) => r.place = v),
            ),
          ),
          Layout.gapSmall,
          FieldPair(
            LabeledField(
              'Field',
              child: FieldPicker<int>(
                'Field',
                key: const ValueKey('record.field'),
                selection: r.field ?? 0,
                options: [(0, '–'), for (var n = 1; n <= 12; n++) (n, '$n')],
                onChanged: (v) => _set((r) => r.field = v == 0 ? null : v),
              ),
            ),
            LabeledField(
              'Starting station',
              child: FieldPicker<int>(
                'Starting station',
                key: const ValueKey('record.startStation'),
                selection: r.startStation,
                options: [for (var n = 1; n <= Round.stationCount; n++) (n, '$n')],
                onChanged: (v) => _set((r) => r.startStation = v),
              ),
            ),
          ),
          Layout.gapSmall,
          FieldPair(
            LabeledField(
              'Scheme',
              child: FieldPicker<int>(
                'Scheme',
                selection: r.scheme,
                options: [for (final n in Schemes.numbers) (n, '$n')],
                onChanged: (v) => _set((r) => r.scheme = v),
              ),
            ),
            LabeledField(
              'Type',
              child: FieldPicker<String>(
                'Type',
                selection: r.type,
                key: const ValueKey('record.type'),
                options: const [('Training', 'Training'), ('Competition', 'Competition'), (FinalsRound.type, 'Finals')],
                // Finals opens the 30-target final (FinalsRecordView); this round stays saved as it is
                onChanged: (v) {
                  if (v == FinalsRound.type) {
                    unawaited(AppScope.of(context).finals.begin(model.round));
                  } else {
                    _set((r) => r.type = v);
                  }
                },
              ),
            ),
          ),
          Layout.gap,
          BWSectionLabel('Conditions (optional)', trailing: _WeatherButton(model: model)),
          _WeatherLine(model: model),
          Padding(
            padding: const EdgeInsets.only(top: BWMetrics.s2),
            child: Text(
              WeatherModel.attribution,
              key: const ValueKey('record.weatherCredit'),
              style: BWFont.note.copyWith(color: BW.of(context).textMuted),
            ),
          ),
          Layout.gapSmall,
          FieldPair(
            LabeledField(
              'Sky',
              child: FieldPicker<String>(
                'Sky',
                selection: r.sky,
                options: [('', '–'), for (final s in Sky.values) (s.rawValue, s.displayName)],
                onChanged: (v) => _set((r) => r.sky = v),
              ),
            ),
            LabeledField(
              'Wind',
              child: FieldPicker<String>(
                'Wind',
                selection: r.wind,
                options: [('', '–'), for (final w in Wind.values) (w.rawValue, w.displayName)],
                onChanged: (v) => _set((r) => r.wind = v),
              ),
            ),
          ),
          Layout.gapSmall,
          FieldPair(
            LabeledField(
              'Temperature °C',
              child: NumberField(
                label: 'Temperature in degrees Celsius',
                placeholder: '°C',
                value: r.temperature,
                onChanged: (v) => _set((r) => r.temperature = v),
              ),
            ),
            LabeledField(
              'Humidity %',
              child: NumberField(
                label: 'Humidity in percent',
                placeholder: '%',
                value: r.humidity,
                onChanged: (v) => _set((r) => r.humidity = v),
              ),
            ),
          ),
          Layout.gapSmall,
          LabeledField(
            'Notes',
            child: TextEntry(
              label: 'Notes',
              placeholder: 'Notes',
              value: r.notes,
              lines: 4,
              onChanged: (v) => _set((r) => r.notes = v),
            ),
          ),
          if (model.error != null) ...[Layout.gapSmall, MessageLine(error: model.error)],
          Layout.gapSmall,
          BWPrimaryButton(
            key: const ValueKey('record.start'),
            label: model.session.hasStarted ? 'Back to targets' : 'Start round',
            onPressed: () => unawaited(model.start()),
          ),
        ],
      ),
    );
  }
}

/// Amber tip beside the RESULT label: a result was tapped before the direction.
class _DirectionFirstTip extends StatelessWidget {
  const _DirectionFirstTip();

  @override
  Widget build(BuildContext context) {
    final warning = BW.of(context).warning;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: BWMetrics.s2, vertical: BWMetrics.s1),
        decoration: ShapeDecoration(
          color: warning.background,
          shape: StadiumBorder(side: bwHairlineSide(warning.border)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.warning_amber_rounded, color: warning.foreground, size: BWMetrics.s4),
            const SizedBox(width: BWMetrics.s1),
            Flexible(
              child: Text(
                RecordModel.directionFirst,
                style: BWFont.inter(BWTextSize.footnote, FontWeight.w600).copyWith(color: warning.foreground),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The target on screen: station, machine, direction row, result row, NO TARGET, Skip, Time, Undo.
class _EntryPanel extends StatefulWidget {
  const _EntryPanel({required this.model});
  final RecordModel model;

  @override
  State<_EntryPanel> createState() => _EntryPanelState();
}

class _EntryPanelState extends State<_EntryPanel> {
  int _recorded = 0;
  int _ticket = 0;
  Timer? _hideTip;

  RecordModel get model => widget.model;

  @override
  void initState() {
    super.initState();
    _recorded = model.round.recorded;
    _ticket = model.directionHintTicket;
    // the microphone badge shows the input a tap would start on
    if (!model.timer.isRunning) unawaited(model.timer.refreshInputs());
  }

  @override
  void didUpdateWidget(_EntryPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final haptics = AppScope.of(context).haptics;
    final recorded = model.round.recorded;
    if (recorded != _recorded) {
      _recorded = recorded;
      haptics.light();
    }
    if (model.directionHintTicket != _ticket) {
      _ticket = model.directionHintTicket;
      haptics.warning();
      _hideTip?.cancel(); // a new tap restarts the 4 s
      _hideTip = Timer(const Duration(seconds: 4), model.hideDirectionHint);
    }
  }

  @override
  void dispose() {
    _hideTip?.cancel();
    super.dispose();
  }

  String _machineText(Round r, int i) {
    final n = r.noTargetCount(i);
    final noTarget = n > 0 ? ' · No target ×$n' : '';
    final m = r.machine(i);
    if (m == null) return 'Scheme ${r.scheme}$noTarget';
    return 'Trap ${m.number} · ${m.label} · ${JSText.number(m.height)} m$noTarget';
  }

  static String _resultTitle(TargetResult s) => switch (s) {
    TargetResult.hitFirst => '1st Shot',
    TargetResult.hitSecond => '2nd Shot',
    TargetResult.lost => 'Lost',
  };

  /// One of a row of three choices. [dot] is the result colour under the title.
  Widget _choice({
    required String id,
    required String title,
    required String spoken,
    required bool selected,
    required BWStatus status,
    required VoidCallback? onPressed,
    String? sub,
    Color? dot,
    bool muted = false,
    String? hint,
  }) {
    final bw = BW.of(context);
    final foreground = selected ? status.foreground : bw.text;
    return Expanded(
      child: BWPressable(
        key: ValueKey(id),
        identifier: id,
        semanticLabel: spoken,
        semanticHint: hint,
        selected: selected,
        onPressed: onPressed,
        builder: (context, pressed) => BWPressEffect(
          pressed: pressed,
          child: Opacity(
            opacity: muted || onPressed == null ? Layout.mutedOpacity : 1,
            child: Container(
              constraints: const BoxConstraints(minHeight: Layout.choiceHeight),
              padding: const EdgeInsets.symmetric(horizontal: BWMetrics.s1, vertical: BWMetrics.s2),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? status.background : bw.paper,
                borderRadius: BorderRadius.circular(BWMetrics.radiusMD),
                border: Border.all(
                  color: selected ? status.border : bw.borderStrong,
                  width: selected ? BWMetrics.borderRule : BWMetrics.borderHairline,
                ),
              ),
              // "Straight" shrinks before it breaks
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: BWFont.inter(BWTextSize.body, FontWeight.w600).copyWith(color: foreground)),
                    if (sub != null) Text(sub, style: BWFont.note.copyWith(color: foreground)),
                    if (dot != null)
                      Container(
                        width: Layout.resultDot,
                        height: Layout.resultDot,
                        margin: const EdgeInsets.only(top: BWMetrics.s1),
                        decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final r = model.round, i = model.session.index;
    final odds = r.directionOdds(i);
    final station = r.station(i);
    final first = model.shownTime(r.firstShot[i]), second = model.shownTime(r.secondShot[i]);
    final showTip = model.showsDirectionHint && !model.canEnterResult;
    final heading = BWFont.display(BWTextSize.title3).copyWith(letterSpacing: BWTracking.display);
    return BWCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              BWIconButton(
                key: const ValueKey('record.previous'),
                icon: Icons.chevron_left,
                semanticLabel: 'Previous target',
                onPressed: model.previous,
              ),
              Expanded(
                child: Column(
                  children: [
                    Semantics(
                      label: 'Target ${i + 1}, station $station',
                      excludeSemantics: true,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text.rich(
                          key: const ValueKey('record.heading'),
                          TextSpan(
                            children: [
                              TextSpan(
                                text: 'TARGET ${i + 1}',
                                style: TextStyle(color: bw.targetNumber),
                              ),
                              TextSpan(
                                text: ' · ',
                                style: TextStyle(color: bw.ink),
                              ),
                              TextSpan(
                                text: 'STATION $station',
                                style: TextStyle(color: bw.stationNumber),
                              ),
                            ],
                          ),
                          style: heading,
                        ),
                      ),
                    ),
                    Text(
                      _machineText(r, i),
                      textAlign: TextAlign.center,
                      style: BWFont.secondary.copyWith(color: bw.textSecondary),
                    ),
                  ],
                ),
              ),
              BWIconButton(
                key: const ValueKey('record.next'),
                icon: Icons.chevron_right,
                semanticLabel: 'Next target',
                onPressed: model.next,
              ),
            ],
          ),
          // The only place a target is armed (ADR-030): the timer listens after this tap, for this one target and
          // for 12 s, so the next shooter's call in between is never timed. The button comes back when the 12 s
          // pass without a shot, and for the next target once direction and result are in. With the timer off the
          // tap starts it first.
          // the audio plugin reports the same stop as an error; the line is then shown once
          if (model.stoppedInBackground && model.error?.text != _backgroundStop.text) ...[
            Layout.gapSmall,
            GestureDetector(
              onTap: model.acknowledgeBackgroundStop,
              child: const MessageLine(error: _backgroundStop),
            ),
          ],
          if (model.showsTwelveSeconds || model.showsStartTimer) ...[
            Layout.gapSmall,
            // the badge follows the inputs and the route, which change without the model changing
            ListenableBuilder(
              listenable: model.timerChanges,
              builder: (context, _) {
                final external = model.usesExternalMicrophone;
                return model.showsTwelveSeconds
                    ? BWPrimaryButton(
                        key: const ValueKey('record.arm'),
                        label: '12 Seconds',
                        leading: MicBadge(external: external),
                        semanticHint: MicBadge.spoken(external: external),
                        onPressed: model.armTapped,
                      )
                    // automatic arming: no tap per target, so the timer is started once, here
                    : BWPrimaryButton(
                        key: const ValueKey('record.startTimer'),
                        label: 'Start timer',
                        leading: MicBadge(external: external),
                        semanticHint: MicBadge.spoken(external: external),
                        onPressed: () => unawaited(model.startTimerOnChosenInput()),
                      );
              },
            ),
          ],
          Layout.gapSmall,
          const BWLabel('Direction'),
          const SizedBox(height: BWMetrics.s2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (n, d) in Direction.displayOrder.indexed) ...[
                if (n > 0) Layout.gapAcross,
                () {
                  // a direction this station has used up stays greyed out; the second line is that machine's
                  // angle and height, e.g. "45° · 3.0 m"
                  final m = Schemes.machine(scheme: r.scheme, station: station, direction: d);
                  final used = odds[d] == 0 && r.directions[i] != d;
                  return _choice(
                    id: 'record.direction.${d.displayName.toLowerCase()}',
                    title: '${d.arrow} ${d.displayName}',
                    sub: m == null ? null : MachineLabel.button(m, direction: d),
                    spoken: m == null ? d.displayName : '${d.displayName}, ${MachineLabel.spoken(m, direction: d)}',
                    selected: r.directions[i] == d,
                    status: BW.accentStatus,
                    onPressed: used ? null : () => unawaited(model.record(direction: d)),
                    hint: used ? 'This station already has its ${d.displayName.toLowerCase()} targets.' : null,
                  );
                }(),
              ],
            ],
          ),
          Layout.gapSmall,
          // the row keeps its height, so nothing jumps when the tip appears
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: BWMetrics.s6),
            child: Wrap(
              spacing: BWMetrics.s2,
              runSpacing: BWMetrics.s1,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const BWLabel('Result'),
                AnimatedOpacity(
                  key: const ValueKey('record.directionTip'),
                  opacity: showTip ? 1 : 0,
                  duration: BWMotion.reduced(context) ? Duration.zero : BWMotion.fast.duration,
                  curve: BWMotion.fast.curve,
                  child: showTip ? const _DirectionFirstTip() : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
          const SizedBox(height: BWMetrics.s2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (n, s) in TargetResult.values.indexed) ...[
                if (n > 0) Layout.gapAcross,
                // "1st Shot / 2nd Shot / Lost" over a filled dot in the result colour; muted until a direction is
                // picked, and a tap on a muted button says why
                _choice(
                  id: 'record.result.${s.name}',
                  title: _resultTitle(s),
                  dot: s.status(bw).dot,
                  spoken: s.title,
                  selected: r.results[i] == s,
                  status: s.status(bw),
                  muted: !model.canEnterResult,
                  hint: model.canEnterResult ? null : RecordModel.directionFirst,
                  onPressed: () => unawaited(model.record(result: s)),
                ),
              ],
            ],
          ),
          Layout.gapSmall,
          BWSecondaryButton(
            key: const ValueKey('record.noTarget'),
            label: 'NO TARGET',
            height: Layout.noTargetHeight,
            semanticHint: 'The clay did not come or came out broken. The target keeps its number.',
            onPressed: () => unawaited(model.noTarget()),
          ),
          const SizedBox(height: BWMetrics.s2),
          ButtonRow(
            children: [
              BWSecondaryButton(
                key: const ValueKey('record.skip'),
                label: 'Skip',
                semanticHint: 'No time for this target.',
                onPressed: model.flow.slot(model.session) == null ? null : model.skip,
              ),
              BWSecondaryButton(
                key: const ValueKey('record.undo'),
                label: 'Undo',
                onPressed: model.session.canUndo ? () => unawaited(model.undo()) : null,
              ),
            ],
          ),
          if (first != null) ...[
            Layout.gapSmall,
            Text(
              '1st ${secondsText(first)} s${second == null ? '' : ' · 2nd ${secondsText(second)} s'}',
              key: const ValueKey('record.times'),
              style: BWFont.value().copyWith(color: bw.text),
            ),
          ] else if (model.session.skipped.contains(i)) ...[
            Layout.gapSmall,
            Text('No time for this target.', style: BWFont.note.copyWith(color: bw.textMuted)),
          ],
          if (model.error != null || (model.message ?? '').isNotEmpty) ...[
            Layout.gapSmall,
            MessageLine(error: model.error, note: model.message),
          ],
        ],
      ),
    );
  }
}

/// Every target in a table: station, direction, result, times, break distance.
class _LedgerTable extends StatelessWidget {
  const _LedgerTable({required this.model});
  final RecordModel model;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final r = model.round;
    final breakModel = BreakDistanceModel(settings: AppScope.of(context).settings.breakDistance);
    // #, station, direction and result hold one or two characters; capping them gives the times and the break
    // distance room on a phone instead of seven equal columns
    final narrow = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.35).scale(Layout.ledgerNarrow);
    final value = BWFont.value(BWTextSize.footnote, FontWeight.w400);
    Widget cell(String text, {Color? color, bool isNarrow = false, bool strong = false}) => BWTableCell(
      maxWidth: isNarrow ? narrow : null,
      child: Text(
        text,
        maxLines: 1,
        style: (strong ? BWFont.value(BWTextSize.footnote) : value).copyWith(color: color ?? bw.text),
      ),
    );
    return BWCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const BWSectionLabel('Targets'),
          const SizedBox(height: BWMetrics.s2),
          BWTableHeader(
            const ['#', 'Stn', 'Dir', 'Res', '1st', '2nd', 'Break'],
            maxWidths: [narrow, narrow, narrow, narrow],
          ),
          for (var i = 0; i < Round.targetCount; i++)
            BWPressable(
              key: ValueKey('record.target.${i + 1}'),
              identifier: 'record.target.${i + 1}',
              selected: i == model.session.index,
              semanticLabel:
                  'Target ${i + 1}, station ${r.station(i)}, ${r.directions[i]?.displayName ?? 'no direction'}, '
                  '${r.results[i]?.title ?? 'no result'}',
              onPressed: () => model.select(i),
              builder: (context, pressed) => BWTableRow(
                index: i,
                cells: [
                  // the target on screen is marked by its number
                  cell(
                    '${i + 1}',
                    isNarrow: true,
                    strong: i == model.session.index,
                    color: i == model.session.index ? bw.tint : null,
                  ),
                  cell('${r.station(i)}', isNarrow: true),
                  cell(r.directions[i]?.rawValue ?? '–', isNarrow: true),
                  if (r.results[i] case final res?)
                    // the result as a filled circle in its colour
                    BWTableCell(
                      maxWidth: narrow,
                      child: Container(
                        width: Layout.ledgerDot,
                        height: Layout.ledgerDot,
                        decoration: BoxDecoration(color: res.status(bw).dot, shape: BoxShape.circle),
                      ),
                    )
                  else
                    cell('–', isNarrow: true),
                  cell(secondsText(model.shownTime(r.firstShot[i]))),
                  // a 2nd shot after a hit is not averaged: shown muted
                  cell(
                    secondsText(model.shownTime(r.secondShot[i])),
                    color: r.afterHitSecondShot(i) == null ? null : bw.textMuted,
                  ),
                  cell(switch (r.breakDistance(i, breakModel)) {
                    final d? => '${JSText.fixed(d, 1)} m',
                    null => '–',
                  }),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Shown when all 25 targets are in.
class _DoneCard extends StatelessWidget {
  const _DoneCard({required this.round});
  final Round round;

  @override
  Widget build(BuildContext context) {
    final c = round.counts;
    return Semantics(
      liveRegion: true,
      child: BWInkPanel(
        key: const ValueKey('record.done'),
        child: Padding(
          padding: const EdgeInsets.all(BWMetrics.s5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const BWLabel('Round complete', color: BW.onPanel),
              const SizedBox(height: BWMetrics.s2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: BWFixedText(
                  '${round.score} / 25',
                  style: BWFont.readout(BWMetrics.s12).copyWith(color: BW.onPanel),
                ),
              ),
              const SizedBox(height: BWMetrics.s2),
              Text(
                '${c.hitFirst} first barrel · ${c.hitSecond} second barrel · ${c.lost} lost',
                style: BWFont.secondary.copyWith(color: BW.onPanel),
              ),
              const SizedBox(height: BWMetrics.s3),
              ShareRoundButton(round: round, onInk: true),
            ],
          ),
        ),
      ),
    );
  }
}

/// The Weather button: fills the conditions from the phone's position (Swift: `Label("Weather", systemImage:
/// "location")`). The first tap asks for location.
class _WeatherButton extends StatelessWidget {
  const _WeatherButton({required this.model});
  final RecordModel model;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final bw = BW.of(context);
    return ListenableBuilder(
      listenable: app.weather,
      builder: (context, _) {
        final fetching = app.weather.state is WeatherFetching;
        return BWPressable(
          key: const ValueKey('record.weather'),
          semanticLabel: 'Weather',
          semanticHint: fetching ? 'Getting the weather' : 'Fill the conditions from your location',
          onPressed: fetching ? null : () => app.weather.manualFill(model, network: app.network),
          builder: (context, pressed) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.near_me_outlined, color: fetching ? bw.textMuted : bw.tint, size: BWMetrics.s4),
              const SizedBox(width: BWMetrics.s1),
              Text(
                'Weather',
                style: BWFont.secondary.copyWith(color: fetching ? bw.textMuted : bw.tint, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// "Getting the weather…", the summary, or why it failed: a line of text, never a dialog. Also where the automatic
/// fill starts, once per round, when the form shows a round.
class _WeatherLine extends StatefulWidget {
  const _WeatherLine({required this.model});
  final RecordModel model;

  @override
  State<_WeatherLine> createState() => _WeatherLineState();
}

class _WeatherLineState extends State<_WeatherLine> {
  String? _round;

  void _auto() {
    final r = widget.model.round.id;
    if (r == _round) return;
    _round = r;
    final app = AppScope.of(context);
    app.weather.autoFill(widget.model, enabled: app.settings.weatherAutoFill, network: app.network);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _auto();
    });
  }

  @override
  void didUpdateWidget(_WeatherLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _auto();
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final bw = BW.of(context);
    return ListenableBuilder(
      listenable: app.weather,
      builder: (context, _) {
        final (text, color) = switch (app.weather.state) {
          WeatherIdle() => (null, bw.textMuted),
          WeatherFetching() => ('Getting the weather…', bw.textMuted),
          WeatherFilled(:final line) => (line, bw.textSecondary),
          WeatherFailed(:final line) => (line, bw.danger.foreground),
        };
        if (text == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: BWMetrics.s2),
          child: Semantics(
            liveRegion: true,
            child: Text(
              text,
              key: const ValueKey('record.weatherLine'),
              style: BWFont.note.copyWith(color: color),
            ),
          ),
        );
      },
    );
  }
}

/// A strip that is enlarged with two fingers (1× to 4×, about the point between the fingers): it keeps its width
/// and grows taller with the zoom, so nothing of it is cut off, and while enlarged a finger moves it sideways.
/// A drag up or down is left to the screen, which scrolls as before.
class _ZoomStrip extends StatefulWidget {
  const _ZoomStrip({super.key, required this.height, required this.child});

  /// The strip's height at 1×.
  final double height;

  /// The strip.
  final Widget child;

  @override
  State<_ZoomStrip> createState() => _ZoomStripState();
}

class _ZoomStripState extends State<_ZoomStrip> {
  static const double _maxZoom = 4;

  double _zoom = 1;

  /// How far the enlarged strip is moved to the left (0 or less).
  double _dx = 0;

  // where the running gesture began
  double _startZoom = 1;
  double _startDx = 0;
  double _startFocal = 0;

  void _update(ScaleUpdateDetails details, double width) {
    final zoom = (_startZoom * details.scale).clamp(1.0, _maxZoom);
    // the part of the strip that was under the fingers stays under them
    final under = (_startFocal - _startDx) / _startZoom;
    final dx = (details.localFocalPoint.dx - under * zoom).clamp(width * (1 - zoom), 0.0);
    if (zoom != _zoom || dx != _dx) {
      setState(() {
        _zoom = zoom;
        _dx = dx;
      });
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      return GestureDetector(
        onScaleStart: (details) {
          _startZoom = _zoom;
          _startDx = _dx;
          _startFocal = details.localFocalPoint.dx;
        },
        onScaleUpdate: (details) => _update(details, width),
        child: SizedBox(
          width: width,
          height: widget.height * _zoom,
          child: ClipRect(
            child: OverflowBox(
              alignment: Alignment.topLeft,
              minWidth: width,
              maxWidth: width,
              minHeight: widget.height,
              maxHeight: widget.height,
              child: Transform(
                transform: Matrix4.translationValues(_dx, 0, 0)..scaleByDouble(_zoom, _zoom, 1, 1),
                child: widget.child,
              ),
            ),
          ),
        ),
      );
    },
  );
}
