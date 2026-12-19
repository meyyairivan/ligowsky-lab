// Port of Packages/TrapApp/Sources/TrapApp/TimerScreen.swift, with the power advice line of phase A7 (battery,
// battery saver, heat; trap_platform's `PowerMonitor`).

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:trap_audio/trap_audio.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_design/trap_design.dart';

import '../app_model.dart';
import '../app_settings.dart';
import '../library_actions.dart';
import '../record_model.dart';
import '../timing_flow.dart';
import 'controls.dart';
import 'shared_views.dart';

/// Timer: the 0.000 readout, Start/Stop, the status line, input, audio check line, live level, call gate, round
/// audio and the rejected sounds.
class TimerScreen extends StatefulWidget {
  /// Creates the screen; [large] for the Timer page of a tablet.
  const TimerScreen({super.key, this.large = false});

  /// Shows the call-to-shot time at [BWFont.readoutLargeSize], as wide as the panel allows.
  final bool large;

  @override
  State<TimerScreen> createState() => _TimerScreenState();
}

class _TimerScreenState extends State<TimerScreen> {
  bool _asked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    final timer = AppScope.of(context).timer;
    if (!timer.isRunning) unawaited(timer.refreshInputs());
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final model = app.record;
    return ListenableBuilder(
      listenable: Listenable.merge([app, model, app.power]),
      builder: (context, _) {
        final bw = BW.of(context);
        final timer = model.timer;
        final advice = app.power.advice.message;
        const background = DisplayError(
          'Timing stopped when the app left the screen.',
          recovery: 'Tap Start timer to go on.',
        );
        final rejected = model.rejected;
        return ScreenScroll(
          title: 'Timer',
          children: [
            // the audio plugin reports the same stop as an error; the line is then shown once
            if (model.stoppedInBackground && model.error?.text != background.text)
              GestureDetector(
                onTap: model.acknowledgeBackgroundStop,
                child: const MessageLine(error: background),
              ),
            if (advice != null)
              Semantics(
                liveRegion: true,
                child: Container(
                  key: const ValueKey('timer.power'),
                  padding: const EdgeInsets.all(BWMetrics.s3),
                  decoration: BoxDecoration(
                    color: bw.warning.background,
                    borderRadius: BorderRadius.circular(BWMetrics.radiusMD),
                  ),
                  child: Text(advice, style: BWFont.secondary.copyWith(color: bw.warning.foreground)),
                ),
              ),
            _Readout(model: model, large: widget.large),
            _MainButtons(app: app),
            Semantics(
              liveRegion: true,
              child: Text(
                model.flow.status,
                key: const ValueKey('timer.status'),
                style: BWFont.secondary.copyWith(color: bw.textSecondary),
              ),
            ),
            if (model.error != null || (timer.lastNote ?? '').isNotEmpty)
              MessageLine(error: model.error, note: timer.lastNote),
            BWCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const BWSectionLabel('Microphone'),
                  Layout.gapSmall,
                  _InputPicker(app: app),
                  ListenableBuilder(
                    listenable: model.timerChanges,
                    builder: (context, _) => timer.isRunning
                        ? Padding(
                            padding: const EdgeInsets.only(top: BWMetrics.s3),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'In use: ${timer.route.displayName}',
                                  style: BWFont.note.copyWith(color: bw.textSecondary),
                                ),
                                Layout.gapSmall,
                                Text(
                                  timer.diagnostics.line,
                                  key: const ValueKey('timer.audioCheck'),
                                  style: BWFont.value(BWTextSize.footnote, FontWeight.w400).copyWith(
                                    color: timer.diagnostics.flowing ? bw.textSecondary : bw.danger.foreground,
                                  ),
                                ),
                                Layout.gapSmall,
                                RepaintBoundary(
                                  child: LevelMeter(
                                    voice: timer.voiceDb,
                                    peak: timer.peakDb,
                                    callDb: timer.settings.callDb,
                                    shotDb: timer.settings.shotDb,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                  Layout.gapSmall,
                  Text(model.gateStatus, style: BWFont.note.copyWith(color: bw.textSecondary)),
                  Text(model.shotGateStatus, style: BWFont.note.copyWith(color: bw.textSecondary)),
                  // hidden in the released app, which never saves audio (`RoundAudio`)
                  if (RoundAudio.isOffered)
                    MergeSemantics(
                      child: Row(
                        children: [
                          Expanded(
                            child: Text('Round audio', style: BWFont.body.copyWith(color: bw.text)),
                          ),
                          Switch(
                            key: const ValueKey('timer.roundAudio'),
                            value: app.settings.roundAudio,
                            onChanged: timer.isRunning ? null : (v) => app.update((s) => s.roundAudio = v),
                          ),
                        ],
                      ),
                    ),
                  if (RoundAudio.isOffered && timer.lastRecordingPath != null)
                    if (timer.recordingToShare() case final path?) ...[
                      Layout.gapSmall,
                      ShareActionButton(
                        key: const ValueKey('timer.shareAudio'),
                        label: 'Share round audio',
                        fallback: 'The audio could not be shared.',
                        share: () => LibraryActions.shareRecording(app, path),
                      ),
                    ],
                ],
              ),
            ),
            if (rejected.isNotEmpty)
              BWCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const BWSectionLabel('Not counted'),
                    for (final reason in RejectReason.values)
                      if (rejected[reason] != null) ...[
                        const SizedBox(height: BWMetrics.s2),
                        BWField(reason.text, value: '${rejected[reason]}', mono: true),
                      ],
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _MainButtons extends StatelessWidget {
  const _MainButtons({required this.app});
  final AppModel app;

  @override
  Widget build(BuildContext context) {
    final model = app.record, timer = model.timer;
    if (!timer.isRunning) {
      final inSetup = model.session.phase == RoundPhase.setup;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BWPrimaryButton(
            key: const ValueKey('timer.start'),
            label: 'Start timer',
            onPressed: inSetup
                ? null
                : () {
                    final id = app.settings.preferredInputID;
                    final input = timer.inputs.where((i) => i.id == id).firstOrNull ?? AudioInput.systemDefault;
                    unawaited(model.startTimer(input: input));
                  },
          ),
          if (inSetup) ...[
            const SizedBox(height: BWMetrics.s2),
            Text('Start the round on Record first.', style: BWFont.note.copyWith(color: BW.of(context).textMuted)),
          ],
        ],
      );
    }
    // The timer is started once here; each target is armed with "12 Seconds" on Record (ADR-030).
    return BWSecondaryButton(
      key: const ValueKey('timer.stop'),
      label: 'Stop timer',
      onPressed: () => unawaited(model.stopTimer()),
    );
  }
}

/// The big call-to-shot figure.
class _Readout extends StatelessWidget {
  const _Readout({required this.model, required this.large});
  final RecordModel model;
  final bool large;

  String get _phaseText => switch (model.flow.phase) {
    TimingPhase.off => 'Timer off',
    TimingPhase.wait => 'Waiting for the round',
    TimingPhase.idle => 'Tap 12 Seconds on Record',
    TimingPhase.armed => 'Listening',
    TimingPhase.timing => 'Timing',
    TimingPhase.entry => 'Enter result',
    TimingPhase.review => 'Target complete',
    TimingPhase.done => 'Round done',
  };

  @override
  Widget build(BuildContext context) {
    final first = model.readout?.first, second = model.readout?.second;
    return Semantics(
      identifier: 'timer.readout',
      label: first == null
          ? '$_phaseText. No time yet'
          : '$_phaseText. First shot ${JSText.fixed(first, 3)} seconds'
                '${second == null ? '' : ', second ${JSText.fixed(second, 3)}'}',
      excludeSemantics: true,
      child: BWInkPanel(
        child: Padding(
          padding: const EdgeInsets.all(BWMetrics.s5),
          child: SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BWLabel(_phaseText, color: BW.onPanel),
                const SizedBox(height: BWMetrics.s1),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: BWFixedText(
                    first == null ? '0.000' : JSText.fixed(first, 3),
                    key: const ValueKey('timer.readout'),
                    style: BWFont.readout(large ? BWFont.readoutLargeSize : BWFont.readoutSize)
                        .copyWith(color: BW.onPanel),
                  ),
                ),
                const SizedBox(height: BWMetrics.s1),
                Text(
                  second == null ? ' ' : '2nd ${JSText.fixed(second, 3)} s',
                  style: BWFont.value(large ? BWTextSize.largeTitle : BWTextSize.title3).copyWith(color: BW.onPanel),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Input choice: System default (DJI receiver first) or a specific input. Saved in settings.
class _InputPicker extends StatelessWidget {
  const _InputPicker({required this.app});
  final AppModel app;

  @override
  Widget build(BuildContext context) {
    final timer = app.timer;
    return ListenableBuilder(
      listenable: app.record.timerChanges,
      builder: (context, _) {
        // no maker's name: a second external input is told apart by its number
        final externals = [
          for (final i in timer.inputs)
            if (i.isExternal) i.id,
        ];
        String title(AudioInput i) {
          final n = externals.indexOf(i.id) + 1;
          return n > 1 ? '${i.displayName} $n' : i.displayName;
        }

        final options = [
          ('', externals.isEmpty ? 'System default' : 'System default (external microphone)'),
          for (final i in timer.inputs) (i.id, title(i)),
        ];
        final chosen = app.settings.preferredInputID;
        return LabeledField(
          'Input',
          child: FieldPicker<String>(
            'Input',
            key: const ValueKey('timer.input'),
            // an input that is no longer plugged in reads as System default, and is used as such
            selection: options.any((o) => o.$1 == chosen) ? chosen : '',
            options: options,
            enabled: !timer.isRunning,
            onChanged: (v) => app.update((s) => s.preferredInputID = v),
          ),
        );
      },
    );
  }
}

/// Voice and peak level against the call and shot thresholds. Painted, so an update costs one repaint of the two
/// bars and nothing is laid out again.
class LevelMeter extends StatelessWidget {
  /// Creates the meter.
  const LevelMeter({super.key, required this.voice, required this.peak, required this.callDb, required this.shotDb});

  /// Voice-band level, dB; null in silence.
  final double? voice;

  /// Broadband peak, dB; null in silence.
  final double? peak;

  /// Call threshold, dB.
  final double callDb;

  /// Shot threshold, dB.
  final double shotDb;

  /// The level that fills none of the bar.
  static const double low = 40;

  /// The level that fills all of it.
  static const double high = 140;

  /// Where [db] sits on the bar, 0 to 1.
  static double fraction(double db) => ((db - low) / (high - low)).clamp(0, 1).toDouble();

  Widget _bar(BuildContext context, String label, double? v, double mark) {
    final bw = BW.of(context);
    // the label and dB columns grow with the text size, so "PEAK" and "-100 dB" never clip; both rows share them
    final scaler = MediaQuery.textScalerOf(context);
    return Semantics(
      label: '$label level ${v == null ? 'none' : '${v.truncate()} decibels'}',
      excludeSemantics: true,
      child: Row(
        children: [
          SizedBox(width: scaler.scale(Layout.meterLabel), child: BWLabel(label)),
          Layout.gapAcross,
          Expanded(
            child: SizedBox(
              height: Layout.bar,
              child: CustomPaint(
                painter: _BarPainter(
                  level: v == null ? 0 : fraction(v),
                  mark: fraction(mark),
                  track: bw.surfaceAlt,
                  fill: (v ?? 0) >= mark ? BW.accent : bw.textMuted,
                  markColor: bw.danger.dot,
                ),
              ),
            ),
          ),
          Layout.gapAcross,
          SizedBox(
            width: scaler.scale(Layout.meterValue),
            child: Text(
              v == null ? '–' : '${v.truncate()} dB',
              textAlign: TextAlign.right,
              maxLines: 1,
              softWrap: false,
              style: BWFont.value(BWTextSize.caption, FontWeight.w400).copyWith(color: bw.text),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      _bar(context, 'Voice', voice, callDb),
      const SizedBox(height: BWMetrics.s1),
      _bar(context, 'Peak', peak, shotDb),
    ],
  );
}

class _BarPainter extends CustomPainter {
  const _BarPainter({
    required this.level,
    required this.mark,
    required this.track,
    required this.fill,
    required this.markColor,
  });

  final double level;
  final double mark;
  final Color track;
  final Color fill;
  final Color markColor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = track)
      ..drawRect(Offset.zero & Size(size.width * level, size.height), Paint()..color = fill);
    final x = (size.width * mark).clamp(0, size.width - BWMetrics.rule).toDouble();
    canvas.drawRect(Rect.fromLTWH(x, 0, BWMetrics.rule, size.height), Paint()..color = markColor);
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.level != level || old.mark != mark || old.track != track || old.fill != fill || old.markColor != markColor;
}
