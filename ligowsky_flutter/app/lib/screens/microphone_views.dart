// Port of Packages/TrapApp/Sources/TrapApp/MicrophoneViews.swift: what was the Timer screen's microphone card, now
// in Settings, and the microphone badge of the "12 Seconds" button (owner, 19 Dec 2026).

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:trap_audio/trap_audio.dart';
import 'package:trap_design/trap_design.dart';

import '../app_model.dart';
import '../app_settings.dart';
import '../library_actions.dart';
import 'controls.dart';
import 'shared_views.dart';

/// The microphone in the "12 Seconds" button on Record: a white disc with the icon green when the timer listens
/// through an external microphone and red when it does not. No text; a screen reader reads the button's hint.
class MicBadge extends StatelessWidget {
  /// Creates the badge.
  const MicBadge({super.key, required this.external});

  /// Whether the timer listens through an external microphone.
  final bool external;

  /// What a screen reader says after the button's label.
  static String spoken({required bool external}) => external ? 'External microphone' : 'No external microphone';

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return ExcludeSemantics(
      child: Container(
        key: ValueKey(external ? 'record.mic.external' : 'record.mic.none'),
        width: Layout.micBadge,
        height: Layout.micBadge,
        decoration: const BoxDecoration(color: BW.onAccent, shape: BoxShape.circle),
        child: Icon(Icons.mic, size: BWMetrics.s5, color: external ? bw.success.dot : bw.danger.dot),
      ),
    );
  }
}

/// Settings: the input, the audio check line, the live level, the call gate, sounds not counted and the switch for
/// the microphone.
class MicrophoneCard extends StatefulWidget {
  /// Creates the card.
  const MicrophoneCard({super.key});

  @override
  State<MicrophoneCard> createState() => _MicrophoneCardState();
}

class _MicrophoneCardState extends State<MicrophoneCard> {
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
        final rejected = model.rejected;
        final note = timer.lastNote ?? '';
        return BWCard(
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
                              style: BWFont.value(
                                BWTextSize.footnote,
                                FontWeight.w400,
                              ).copyWith(color: timer.diagnostics.flowing ? bw.textSecondary : bw.danger.foreground),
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
              if (advice != null) ...[
                Layout.gapSmall,
                Semantics(
                  liveRegion: true,
                  child: Text(
                    advice,
                    key: const ValueKey('timer.power'),
                    style: BWFont.note.copyWith(color: bw.warning.foreground),
                  ),
                ),
              ],
              Layout.gapSmall,
              Text(model.gateStatus, style: BWFont.note.copyWith(color: bw.textSecondary)),
              Text(model.shotGateStatus, style: BWFont.note.copyWith(color: bw.textSecondary)),
              if (note.isNotEmpty) Text(note, style: BWFont.note.copyWith(color: bw.textSecondary)),
              for (final reason in RejectReason.values)
                if (rejected[reason] != null) ...[
                  const SizedBox(height: BWMetrics.s2),
                  BWField('Not counted: ${reason.text}', value: '${rejected[reason]}', mono: true),
                ],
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
              Layout.gapSmall,
              if (timer.isRunning)
                BWSecondaryButton(
                  key: const ValueKey('settings.mic.stop'),
                  label: 'Stop microphone',
                  onPressed: () => unawaited(model.stopTimer()),
                )
              else
                BWSecondaryButton(
                  key: const ValueKey('settings.mic.start'),
                  label: 'Check microphone',
                  onPressed: () => unawaited(model.startTimerOnChosenInput()),
                ),
              Layout.gapSmall,
              Text(
                'Change the input while the microphone is off. On Record the microphone in the button is green with '
                'an external microphone and red without one.',
                style: BWFont.note.copyWith(color: bw.textMuted),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Input choice: System default (an external microphone first) or a specific input. Saved in settings.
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
