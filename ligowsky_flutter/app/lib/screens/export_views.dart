// Port of Packages/TrapApp/Sources/TrapApp/ExportViews.swift: the share buttons. Making the file and opening the
// share sheet is `library_actions.dart`; here are the buttons and the line that says why a share failed.

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_design/trap_design.dart';
import 'package:trap_reports/trap_reports.dart';

import '../library_actions.dart';
import 'controls.dart';
import 'shared_views.dart';

/// Share one round as scorecard image, PDF or CSV: a button that opens a menu of the three.
class ShareRoundButton extends StatefulWidget {
  /// A share button for [round]; [onInk] on the black ink panel.
  const ShareRoundButton({super.key, required this.round, this.onInk = false});

  /// The round to share.
  final Round round;

  /// On the black ink panel the glass button reads as disabled; the filled accent is used there.
  final bool onInk;

  @override
  State<ShareRoundButton> createState() => _ShareRoundButtonState();
}

class _ShareRoundButtonState extends State<ShareRoundButton> {
  String? _problem;
  bool _busy = false;

  /// [format] null: the round's 12 Seconds shot record (ADR-031), a PDF of its own.
  Future<void> _export(ExportFormat? format) async {
    if (_busy) return;
    final app = AppScope.of(context);
    setState(() => _busy = true);
    String? problem;
    try {
      if (format == null) {
        await LibraryActions.shareTwelveSecondsRound(app, widget.round);
      } else {
        await LibraryActions.shareRound(app, widget.round, format);
      }
    } on Object catch (e) {
      problem = LibraryActions.problemText(e, fallback: 'The file could not be made.');
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = problem;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final problem = _problem;
    // the button is drawn by the design system; the menu around it owns the tap and the screen reader's node
    final look = widget.onInk
        ? BWPrimaryButton(label: 'Share round', icon: Icons.share, onPressed: _busy ? null : () {})
        : BWSecondaryButton(label: 'Share round', icon: Icons.share, onPressed: _busy ? null : () {});
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PopupMenuButton<Object>(
          key: const ValueKey('share.round'),
          enabled: !_busy,
          tooltip: '',
          padding: EdgeInsets.zero,
          // a format, or the word for the 12 Seconds shot record (a menu cannot carry null as a choice)
          onSelected: (v) => unawaited(_export(v is ExportFormat ? v : null)),
          itemBuilder: (context) => [
            for (final f in ExporterFactory.formats(ExportContext.round))
              PopupMenuItem<Object>(
                key: ValueKey('share.round.${f.name}'),
                value: f,
                child: Text(f.displayName, style: BWFont.body.copyWith(color: bw.text)),
              ),
            // offered when the round has such times
            if (TwelveSeconds.hasTimes(widget.round))
              PopupMenuItem<Object>(
                key: const ValueKey('share.round.twelveSeconds'),
                value: 'twelveSeconds',
                child: Text('12 Seconds shot record (PDF)', style: BWFont.body.copyWith(color: bw.text)),
              ),
          ],
          child: Semantics(
            button: true,
            enabled: !_busy,
            label: 'Share round',
            hint: 'Image, PDF or CSV',
            excludeSemantics: true,
            child: IgnorePointer(child: look),
          ),
        ),
        if (problem != null) ...[const SizedBox(height: BWMetrics.s1), ProblemLine(problem, onInk: widget.onInk)],
      ],
    );
  }
}

/// Share every round as CSV, or the whole library as a backup.
class ShareRoundsButton extends StatelessWidget {
  /// A button titled [title] that shares the library as [format].
  const ShareRoundsButton({super.key, required this.title, required this.format});

  /// The button's text.
  final String title;

  /// CSV or the backup JSON.
  final ExportFormat format;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ShareActionButton(
      label: title,
      fallback: 'The file could not be made.',
      share: () => LibraryActions.shareLibrary(app, format, title: title),
    );
  }
}

/// Finals scorecard as PDF.
class ShareFinalButton extends StatelessWidget {
  /// A share button for [round].
  const ShareFinalButton({super.key, required this.round, this.onInk = false});

  /// The final to share.
  final FinalsRound round;

  /// On the black ink panel.
  final bool onInk;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ShareActionButton(
      label: 'Share final',
      primary: onInk,
      fallback: 'The scorecard could not be made.',
      share: () => LibraryActions.shareFinal(app, round),
    );
  }
}
