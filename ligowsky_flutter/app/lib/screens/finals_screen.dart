// Port of Packages/TrapApp/Sources/TrapApp/FinalsScreen.swift.

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_design/trap_design.dart';
import 'package:trap_reports/trap_reports.dart' show FinalsAnalysisView, FinalsScorecard;

import '../app_settings.dart';
import '../finals_model.dart';
import 'controls.dart';
import 'export_views.dart';
import 'exported_page.dart';
import 'shared_views.dart';
import 'weather_views.dart';

/// Record screen in Finals mode: range data, then up to 30 targets of one shot each. Direction and station follow
/// from the rules (`FinalsRound`), so the shooter taps only Hit or Lost; at targets 10, 15, 20 and 25 the shooter
/// says Continue or Eliminated, after 30 Gold or Silver.
class FinalsRecordView extends StatefulWidget {
  /// Creates the view.
  const FinalsRecordView({super.key});

  @override
  State<FinalsRecordView> createState() => _FinalsRecordViewState();
}

class _FinalsRecordViewState extends State<FinalsRecordView> {
  bool _editSetup = false;

  Future<void> _confirmNew(FinalsModel finals) async {
    final bw = BW.of(context);
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: bw.paper,
        title: Text('Start a new final?', style: BWFont.subheading.copyWith(color: bw.text)),
        content: Text(
          'This final stays saved in Rounds → Finals.',
          style: BWFont.secondary.copyWith(color: bw.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('Cancel', style: BWFont.body.copyWith(color: bw.tint)),
          ),
          TextButton(
            key: const ValueKey('finals.new.confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('New final', style: BWFont.body.copyWith(color: bw.tint)),
          ),
        ],
      ),
    );
    if (go != true || !mounted) return;
    setState(() => _editSetup = false);
    await finals.newFinal();
  }

  @override
  Widget build(BuildContext context) {
    final finals = AppScope.of(context).finals;
    return ListenableBuilder(
      listenable: finals,
      builder: (context, _) {
        final f = finals.current;
        final stage = f.pendingStage, finish = f.finish;
        return ScreenScroll(
          title: 'Record',
          children: [
            FinalsHeader(round: f),
            ButtonRow(
              children: [
                if (f.started)
                  BWSecondaryButton(
                    key: const ValueKey('finals.editSetup'),
                    label: _editSetup ? 'Targets' : 'Range data',
                    onPressed: () => setState(() => _editSetup = !_editSetup),
                  ),
                BWSecondaryButton(
                  key: const ValueKey('finals.new'),
                  label: 'New final',
                  onPressed: () => unawaited(_confirmNew(finals)),
                ),
              ],
            ),
            if (!f.started || _editSetup)
              _FinalsSetupForm(editing: f.started, done: () => setState(() => _editSetup = false))
            else ...[
              if (stage != null) _StageCard(round: f, stage: stage),
              if (finish != null)
                // the final is saved; one tap starts the next with the same range, field and scheme
                _FinalsDoneCard(
                  round: f,
                  finish: finish,
                  startNew: () {
                    setState(() => _editSetup = false);
                    unawaited(finals.newFinal());
                  },
                ),
              _FinalsEntryPanel(round: f),
              BWCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const BWSectionLabel('Scorecard'),
                    const SizedBox(height: BWMetrics.s2),
                    FinalsStrip(round: f),
                  ],
                ),
              ),
              if (f.shot >= 10 || f.finish != null)
                FinalsAnalysisView(FinalsAnalysis([f]), columns: Breakpoint.of(context).tileColumns),
              FinalsLedger(round: f),
            ],
          ],
        );
      },
    );
  }
}

/// Title, score out of the targets shot, stage.
class FinalsHeader extends StatelessWidget {
  /// The header of [round].
  const FinalsHeader({super.key, required this.round});

  /// The final shown.
  final FinalsRound round;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return BWCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: BWDisplayText(
                    round.displayTitle.isEmpty ? 'New final' : round.displayTitle,
                    style: BWTextSize.title3,
                  ),
                ),
                const SizedBox(height: BWMetrics.s1),
                Text(
                  'Finals · Scheme ${round.scheme} · Starting station ${round.startPosition}',
                  style: BWFont.secondary.copyWith(color: bw.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: BWMetrics.s3),
          Semantics(
            label: '${round.hits} hit of ${round.shot}',
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('${round.hits}', style: BWFont.valueLarge.copyWith(color: bw.ink)),
                Text('of ${round.shot}', style: BWFont.note.copyWith(color: bw.textMuted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Range data for a final: the same fields as a round, Starting station 1...8.
class _FinalsSetupForm extends StatelessWidget {
  const _FinalsSetupForm({required this.editing, required this.done});
  final bool editing;
  final VoidCallback done;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final finals = app.finals;
    final f = finals.current;
    void set(void Function(FinalsRound f) change) => unawaited(finals.update(change));
    return BWCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const BWSectionLabel('Range data'),
          Layout.gapSmall,
          LabeledField(
            'Range',
            child: TextEntry(
              key: const ValueKey('finals.range'),
              label: 'Range',
              placeholder: 'Range name',
              value: f.place,
              words: true,
              onChanged: (v) => set((f) => f.place = v),
            ),
          ),
          Layout.gapSmall,
          FieldPair(
            LabeledField(
              'Field',
              child: FieldPicker<int>(
                'Field',
                key: const ValueKey('finals.field'),
                selection: f.field ?? 0,
                options: [(0, '–'), for (var n = 1; n <= 12; n++) (n, '$n')],
                onChanged: (v) => set((f) => f.field = v == 0 ? null : v),
              ),
            ),
            LabeledField(
              'Starting station',
              // 1...5 shooting stations, 6...8 waiting positions behind the line (first target from station 1)
              child: FieldPicker<int>(
                'Starting station',
                key: const ValueKey('finals.startPosition'),
                selection: f.startPosition,
                options: [
                  for (var n = FinalsRound.firstStartPosition; n <= FinalsRound.lastStartPosition; n++) (n, '$n'),
                ],
                onChanged: (v) => set((f) => f.startPosition = v),
              ),
            ),
          ),
          Layout.gapSmall,
          FieldPair(
            LabeledField(
              'Scheme',
              child: FieldPicker<int>(
                'Scheme',
                selection: f.scheme,
                options: [for (final n in Schemes.numbers) (n, '$n')],
                onChanged: (v) => set((f) => f.scheme = v),
              ),
            ),
            LabeledField(
              'Type',
              child: FieldPicker<String>(
                'Type',
                key: const ValueKey('finals.type'),
                selection: FinalsRound.type,
                enabled: f.shot <= 0,
                options: const [('Training', 'Training'), ('Competition', 'Competition'), (FinalsRound.type, 'Finals')],
                onChanged: (v) {
                  if (v == FinalsRound.type) return;
                  // back to the round; the final stays saved
                  unawaited(finals.leave());
                  unawaited(app.record.updateSetup((r) => r.type = v));
                },
              ),
            ),
          ),
          Layout.gap,
          BWSectionLabel(
            'Conditions (optional)',
            trailing: WeatherButton(
              name: 'finals',
              onPressed: () => app.weather.manualFillFinal(finals, network: app.network),
            ),
          ),
          WeatherLine(id: f.id, name: 'finals'),
          const WeatherCredit(name: 'finals'),
          Layout.gapSmall,
          FieldPair(
            LabeledField(
              'Sky',
              child: FieldPicker<String>(
                'Sky',
                selection: f.sky,
                options: [('', '–'), for (final s in Sky.values) (s.rawValue, s.displayName)],
                onChanged: (v) => set((f) => f.sky = v),
              ),
            ),
            LabeledField(
              'Wind',
              child: FieldPicker<String>(
                'Wind',
                selection: f.wind,
                options: [('', '–'), for (final w in Wind.values) (w.rawValue, w.displayName)],
                onChanged: (v) => set((f) => f.wind = v),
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
                value: f.temperature,
                onChanged: (v) => set((f) => f.temperature = v),
              ),
            ),
            LabeledField(
              'Humidity %',
              child: NumberField(
                label: 'Humidity in percent',
                placeholder: '%',
                value: f.humidity,
                onChanged: (v) => set((f) => f.humidity = v),
              ),
            ),
          ),
          Layout.gapSmall,
          LabeledField(
            'Notes',
            child: TextEntry(
              label: 'Notes',
              placeholder: 'Notes',
              value: f.notes,
              lines: 4,
              onChanged: (v) => set((f) => f.notes = v),
            ),
          ),
          Layout.gapSmall,
          Text(
            'Finals: up to 30 targets, one shot each. Directions follow the final\'s rules. Stations 6, 7 and 8 '
            'wait behind the line and shoot their first target from station 1.',
            style: BWFont.note.copyWith(color: BW.of(context).textMuted),
          ),
          if (finals.error != null) ...[Layout.gapSmall, MessageLine(error: finals.error)],
          Layout.gapSmall,
          BWPrimaryButton(
            key: const ValueKey('finals.start'),
            label: editing ? 'Back to targets' : 'Start final',
            onPressed: () {
              if (editing) {
                done();
              } else {
                unawaited(finals.start());
              }
            },
          ),
        ],
      ),
    );
  }
}

/// The next target: target number, station, the direction the rules give, Hit / Lost, Undo.
class _FinalsEntryPanel extends StatelessWidget {
  const _FinalsEntryPanel({required this.round});
  final FinalsRound round;

  String _machineText(int i) {
    final m = round.machine(i);
    if (m == null) return 'Scheme ${round.scheme}';
    return 'Trap ${m.number} · ${m.label} · ${JSText.number(m.height)} m';
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final finals = app.finals;
    final bw = BW.of(context);
    final i = round.current ?? (round.shot > 0 ? round.shot - 1 : 0);
    final d = round.direction(i);
    final waiting = round.current != null;
    Widget result(String title, Color dot, String id, {required bool hit}) => Expanded(
      child: Opacity(
        opacity: waiting ? 1 : Layout.mutedOpacity,
        child: BWPressable(
          key: ValueKey(id),
          semanticLabel: title,
          onPressed: waiting
              ? () {
                  app.haptics.light();
                  unawaited(finals.record(hit: hit));
                }
              : null,
          builder: (context, pressed) => BWPressEffect(
            pressed: pressed,
            child: Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: Layout.choiceHeight),
              padding: const EdgeInsets.all(BWMetrics.s2),
              decoration: BoxDecoration(
                color: bw.paper,
                borderRadius: BorderRadius.circular(BWMetrics.radiusMD),
                border: bwHairlineBorder(bw.borderStrong),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(title, style: BWFont.inter(BWTextSize.body, FontWeight.w600).copyWith(color: bw.text)),
                  const SizedBox(height: BWMetrics.s1),
                  Container(
                    width: Layout.resultDot,
                    height: Layout.resultDot,
                    decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return BWCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            label: 'Target ${i + 1}, station ${round.station(i)}',
            excludeSemantics: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text.rich(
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
                      text: 'STATION ${round.station(i)}',
                      style: TextStyle(color: bw.stationNumber),
                    ),
                  ],
                ),
                style: BWFont.display(BWTextSize.title3).copyWith(letterSpacing: BWTracking.display),
              ),
            ),
          ),
          const SizedBox(height: BWMetrics.s1),
          Text(
            _machineText(i),
            textAlign: TextAlign.center,
            style: BWFont.secondary.copyWith(color: bw.textSecondary),
          ),
          Layout.gapSmall,
          const BWLabel('Direction'),
          const SizedBox(height: BWMetrics.s1),
          Semantics(
            label: 'Direction ${d.displayName}, set by the final\'s rules',
            excludeSemantics: true,
            child: Container(
              constraints: const BoxConstraints(minHeight: BWMetrics.minTapTarget),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: BW.accentStatus.background,
                borderRadius: BorderRadius.circular(BWMetrics.radiusMD),
              ),
              child: Text(
                '${d.arrow} ${d.displayName}',
                style: BWFont.inter(BWTextSize.body, FontWeight.w600).copyWith(color: BW.accentStatus.foreground),
              ),
            ),
          ),
          Layout.gapSmall,
          const BWLabel('Result'),
          const SizedBox(height: BWMetrics.s1),
          Row(
            children: [
              result('Hit', bw.hitFirst.dot, 'finals.hit', hit: true),
              Layout.gapAcross,
              result('Lost', bw.lost.dot, 'finals.lost', hit: false),
            ],
          ),
          Layout.gapSmall,
          BWSecondaryButton(
            key: const ValueKey('finals.undo'),
            label: 'Undo',
            onPressed: round.canUndo ? () => unawaited(finals.undo()) : null,
          ),
          if (finals.error != null) ...[Layout.gapSmall, MessageLine(error: finals.error)],
        ],
      ),
    );
  }
}

/// A black panel with a small heading, a big figure, a line, and what the caller puts under them.
class _InkCard extends StatelessWidget {
  const _InkCard({super.key, required this.heading, required this.figure, required this.line, required this.children});
  final String heading;
  final String figure;
  final String line;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: BWInkPanel(
      child: Padding(
        padding: const EdgeInsets.all(BWMetrics.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BWLabel(heading, color: BW.onPanel),
            const SizedBox(height: BWMetrics.s2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: BWFixedText(figure, style: BWFont.readout(BWMetrics.s12).copyWith(color: BW.onPanel)),
            ),
            const SizedBox(height: BWMetrics.s2),
            Text(line, style: BWFont.secondary.copyWith(color: BW.onPanel)),
            for (final child in children) ...[Layout.gapSmall, child],
          ],
        ),
      ),
    ),
  );
}

/// End of a stage: Continue or Eliminated; after 30, Gold or Silver.
class _StageCard extends StatelessWidget {
  const _StageCard({required this.round, required this.stage});
  final FinalsRound round;
  final int stage;

  String get _question => switch (stage) {
    10 => '8 finalists → 6. Still in the final?',
    15 => '6 finalists → 4. Still in the final?',
    20 => '4 finalists → 3. Still in the final?',
    25 => '3 finalists → 2; the Bronze is decided. Still in the final?',
    _ => 'Gold or Silver?',
  };

  @override
  Widget build(BuildContext context) {
    final finals = AppScope.of(context).finals;
    final last = stage == FinalsRound.targetCount;
    return _InkCard(
      key: const ValueKey('finals.stage'),
      heading: last ? 'Final complete' : 'End of targets 1–$stage',
      figure: '${round.hits} / $stage',
      line: _question,
      children: [
        ButtonRow(
          children: last
              ? [
                  BWPrimaryButton(
                    key: const ValueKey('finals.gold'),
                    label: 'Gold',
                    onPressed: () => unawaited(finals.finish(gold: true)),
                  ),
                  BWSecondaryButton(
                    key: const ValueKey('finals.silver'),
                    label: 'Silver',
                    height: BWMetrics.controlHeight,
                    onPressed: () => unawaited(finals.finish(gold: false)),
                  ),
                ]
              : [
                  BWPrimaryButton(
                    key: const ValueKey('finals.continue'),
                    label: 'Continue',
                    onPressed: () => unawaited(finals.continueFinal()),
                  ),
                  BWSecondaryButton(
                    key: const ValueKey('finals.eliminate'),
                    label: 'Eliminated here',
                    height: BWMetrics.controlHeight,
                    onPressed: () => unawaited(finals.eliminate()),
                  ),
                ],
        ),
      ],
    );
  }
}

/// The result once the final is over, with Share.
class _FinalsDoneCard extends StatelessWidget {
  const _FinalsDoneCard({required this.round, required this.finish, required this.startNew});
  final FinalsRound round;
  final FinalsFinish finish;
  final VoidCallback startNew;

  @override
  Widget build(BuildContext context) => _InkCard(
    key: const ValueKey('finals.done'),
    heading: 'Final over',
    figure: finish.position,
    line: '${round.hits} hit · ${round.lost} lost · ${round.shot} targets',
    children: [
      ShareFinalButton(round: round, onInk: true),
      BWPrimaryButton(key: const ValueKey('finals.newAfterFinish'), label: 'Start a new final', onPressed: startNew),
      Text('This final stays saved in Rounds → Finals.', style: BWFont.note.copyWith(color: BW.onPanel)),
    ],
  );
}

/// 30 colour boxes, a gap after targets 10, 15, 20 and 25.
class FinalsStrip extends StatelessWidget {
  /// The strip of [round].
  const FinalsStrip({super.key, required this.round});

  /// The final shown.
  final FinalsRound round;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final finish = round.finish;
    final reached = finish != null && finish.kind == FinalsFinishKind.eliminated ? finish.after! : 30;
    return Semantics(
      label: '${round.hits} hit and ${round.lost} lost in ${round.shot} targets',
      excludeSemantics: true,
      child: Row(
        children: [
          for (var i = 0; i < FinalsRound.targetCount; i++) ...[
            Expanded(
              child: Opacity(
                opacity: i >= reached ? Layout.mutedOpacity : 1,
                child: Container(
                  height: Layout.scoreTile,
                  margin: const EdgeInsets.symmetric(horizontal: BWMetrics.hairline),
                  decoration: BoxDecoration(
                    color: switch (round.results[i]) {
                      true => bw.hitFirst.dot,
                      false => bw.lost.dot,
                      null => bw.surfaceAlt,
                    },
                    borderRadius: BorderRadius.circular(BWMetrics.radiusXS),
                    border: i == round.current
                        ? Border.all(color: BW.accent, width: BWMetrics.borderRule)
                        : (round.results[i] == null ? bwHairlineBorder(bw.border) : null),
                  ),
                ),
              ),
            ),
            if (const [9, 14, 19, 24].contains(i)) const SizedBox(width: BWMetrics.s1),
          ],
        ],
      ),
    );
  }
}

/// Every target: station, direction, result.
class FinalsLedger extends StatelessWidget {
  /// The ledger of [round].
  const FinalsLedger({super.key, required this.round});

  /// The final shown.
  final FinalsRound round;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    Widget cell(String t) => BWTableCell(
      child: Text(t, style: BWFont.value(BWTextSize.footnote, FontWeight.w400).copyWith(color: bw.text)),
    );
    return BWCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const BWSectionLabel('Targets'),
          const SizedBox(height: BWMetrics.s2),
          const BWTableHeader(['#', 'Stn', 'Dir', 'Res']),
          for (var i = 0; i < (round.shot < 1 ? 1 : round.shot); i++)
            Semantics(
              label:
                  'Target ${i + 1}, station ${round.station(i)}, ${round.direction(i).displayName}, '
                  '${switch (round.results[i]) {
                    true => 'hit',
                    false => 'lost',
                    null => 'not shot',
                  }}',
              excludeSemantics: true,
              child: BWTableRow(
                index: i,
                cells: [
                  cell('${i + 1}'),
                  cell('${round.station(i)}'),
                  cell(round.direction(i).rawValue),
                  if (round.results[i] case final r?)
                    BWTableCell(
                      child: Container(
                        width: Layout.ledgerDot,
                        height: Layout.ledgerDot,
                        decoration: BoxDecoration(color: r ? bw.hitFirst.dot : bw.lost.dot, shape: BoxShape.circle),
                      ),
                    )
                  else
                    cell('–'),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Rounds → Finals: saved finals, newest first. Kept apart from the rounds list and its queries.
class FinalsListSection extends StatelessWidget {
  /// The list; [onOpen] is called with the tapped final's id.
  const FinalsListSection({super.key, required this.onOpen});

  /// Opens a final's page.
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final finals = AppScope.of(context).finals;
    final bw = BW.of(context);
    return ListenableBuilder(
      listenable: finals,
      builder: (context, _) {
        final list = finals.list;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (finals.error != null) ...[MessageLine(error: finals.error), Layout.gapSmall],
            if (list.length > 1) ...[
              Text('All finals', style: BWFont.note.copyWith(color: bw.textMuted)),
              Layout.gapSmall,
              FinalsAnalysisView(
                FinalsAnalysis(list),
                title: 'All finals',
                columns: Breakpoint.of(context).tileColumns,
              ),
              Layout.gap,
            ],
            Text(
              '${list.length} ${list.length == 1 ? 'final' : 'finals'}',
              key: const ValueKey('rounds.finals.count'),
              style: BWFont.note.copyWith(color: bw.textMuted),
            ),
            Layout.gapSmall,
            if (list.isEmpty)
              Text(
                'No finals yet. On the Record tab choose Type → Finals.',
                style: BWFont.secondary.copyWith(color: bw.textSecondary),
              ),
            for (final f in list) ...[
              _FinalRow(round: f, onOpen: () => onOpen(f.id), onDelete: () => unawaited(finals.delete(f.id))),
              const SizedBox(height: BWMetrics.s2),
            ],
          ],
        );
      },
    );
  }
}

class _FinalRow extends StatelessWidget {
  const _FinalRow({required this.round, required this.onOpen, required this.onDelete});
  final FinalsRound round;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final title = round.displayTitle.isEmpty ? round.date : round.displayTitle;
    final sub = ['Finals', round.finish?.position ?? 'In progress', 'Scheme ${round.scheme}'].join(' · ');
    return Row(
      children: [
        Expanded(
          child: BWPressable(
            key: ValueKey('rounds.final.${round.id}'),
            onPressed: onOpen,
            semanticLabel: '$title, ${round.hits} of ${round.shot}, $sub',
            builder: (context, pressed) => BWPressEffect(
              pressed: pressed,
              child: Container(
                constraints: const BoxConstraints(minHeight: BWMetrics.minTapTarget),
                padding: const EdgeInsets.all(BWMetrics.s3),
                decoration: BoxDecoration(
                  color: bw.paper,
                  borderRadius: BorderRadius.circular(BWMetrics.radiusMD),
                  border: bwHairlineBorder(bw.border),
                ),
                child: Row(
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: BWMetrics.s12),
                      child: Column(
                        children: [
                          Text('${round.hits}', style: BWFont.valueLarge.copyWith(color: bw.ink)),
                          Text('/${round.shot}', style: BWFont.note.copyWith(color: bw.textMuted)),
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
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: BWMetrics.s2),
        RowIconButton(
          key: ValueKey('rounds.final.delete.${round.id}'),
          icon: Icons.delete_outline,
          semanticLabel: 'Delete final $title',
          onPressed: onDelete,
        ),
      ],
    );
  }
}

/// One saved final: result, strip, targets, share, and open it on the Record tab.
class FinalDetail extends StatelessWidget {
  /// The page of the final with [id]; [onBack] closes it (null beside the list on a tablet), [openRecord] shows
  /// the Record tab.
  const FinalDetail({super.key, required this.id, required this.openRecord, this.onBack});

  /// The final's id.
  final String id;

  /// Shows the Record tab.
  final VoidCallback openRecord;

  /// Closes the page; null when it sits beside the list.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final finals = app.finals;
    final bw = BW.of(context);
    final onBack = this.onBack;
    return ListenableBuilder(
      listenable: finals,
      builder: (context, _) {
        FinalsRound? f;
        for (final other in finals.list) {
          if (other.id == id) f = other;
        }
        final back = onBack == null
            ? null
            : BWSecondaryButton(
                key: const ValueKey('rounds.back'),
                label: 'All rounds',
                icon: Icons.arrow_back,
                onPressed: onBack,
              );
        if (f == null) {
          return ScreenScroll(
            title: 'Final',
            children: [
              ?back,
              Text('This final was deleted.', style: BWFont.secondary.copyWith(color: bw.textMuted)),
            ],
          );
        }
        final round = f;
        return ScreenScroll(
          title: round.displayTitle.isEmpty ? 'Final' : round.displayTitle,
          children: [
            ?back,
            FinalsHeader(round: round),
            // actions first, so the bottom nav never covers them
            ButtonRow(
              children: [
                BWPrimaryButton(
                  key: const ValueKey('rounds.final.open'),
                  label: 'Open on the Record tab',
                  height: BWMetrics.actionHeight,
                  onPressed: () {
                    unawaited(finals.openFinal(round));
                    openRecord();
                  },
                ),
                if (round.shot > 0) ShareFinalButton(round: round),
              ],
            ),
            // the scorecard as it is exported, as on a round's page
            if (round.shot > 0)
              ExportedPage(
                name: 'finals.scorecard',
                id: round.id,
                page: FinalsScorecard.page(f: round, appVersion: AppInfo.version, assets: app.reports),
                semanticLabel: 'Scorecard, ${round.hits} of ${round.shot}',
              ),
            BWCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  BWSectionLabel(round.finish?.position ?? 'In progress'),
                  const SizedBox(height: BWMetrics.s2),
                  FinalsStrip(round: round),
                ],
              ),
            ),
            FinalsAnalysisView(FinalsAnalysis([round]), columns: Breakpoint.of(context).tileColumns),
            FinalsLedger(round: round),
          ],
        );
      },
    );
  }
}
