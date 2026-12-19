// Port of Packages/TrapApp/Sources/TrapApp/SharedViews.swift, with the form pieces of RecordScreen.swift that
// more than one screen uses (`LabeledField`, `FieldPicker`, `NumberField`).

import 'package:material_ui/material_ui.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_design/trap_design.dart';

import '../app_model.dart';

/// Sizes the screens share. Each is built from `BWMetrics` tokens, so nothing here is a new number of its own.
abstract final class Layout {
  /// Widest a screen's column grows (Swift: `.frame(maxWidth: 900)`).
  static const double contentMaxWidth = BWMetrics.s12 * 18.75;

  /// Height of a drawn score tile; the tap area around it is the full touch target.
  static const double scoreTile = BWMetrics.s6 + BWMetrics.s1;

  /// The filled dot under a result button.
  static const double resultDot = BWMetrics.s4;

  /// The result dot in the ledger.
  static const double ledgerDot = BWMetrics.s3 + BWMetrics.rule;

  /// Width of the ledger's one-or-two-character columns at normal text size.
  static const double ledgerNarrow = BWMetrics.s8 + BWMetrics.rule;

  /// Height of a level or station bar.
  static const double bar = BWMetrics.s2 + BWMetrics.rule;

  /// NO TARGET is taller than other buttons: gloved hands.
  static const double noTargetHeight = BWMetrics.s12 + BWMetrics.s2;

  /// A direction or result button.
  static const double choiceHeight = BWMetrics.minTapTarget + BWMetrics.s4;

  /// The avatar on Home.
  static const double avatar = BWMetrics.s12 + BWMetrics.s2;

  /// The white disc behind the microphone in the "12 Seconds" button.
  static const double micBadge = BWMetrics.s8 - BWMetrics.s1 / 2;

  /// Width of the level meter's label column at normal text size.
  static const double meterLabel = BWMetrics.s12 - BWMetrics.s1;

  /// Width of the level meter's value column at normal text size.
  static const double meterValue = BWMetrics.s12 + BWMetrics.s2;

  /// How much a muted control fades.
  static const double mutedOpacity = 0.45;

  /// Widest the logo grows on Sign in (Swift: `BrandMark(width: 320)`).
  static const double brandMark = BWMetrics.s8 * 10;

  /// Widest the logo grows on the splash (Swift: `BrandMark(width: 280)`).
  static const double splashMark = BWMetrics.s8 * 8.75;

  /// Widest the sign-in column grows on a tablet (Swift: `AuthPage`, 520).
  static const double authMaxWidth = BWMetrics.s8 * 16.25;

  /// The photo on the Profile page (Swift: 88 pt).
  static const double profilePhoto = BWMetrics.s12 + BWMetrics.s8 + BWMetrics.s2;

  /// The camera badge on the photo (Swift: 30 pt).
  static const double photoBadge = BWMetrics.s6 + BWMetrics.s1 + BWMetrics.rule;

  /// A gap between the cards of a screen.
  static const Widget gap = SizedBox(height: BWMetrics.s4);

  /// A gap inside a card.
  static const Widget gapSmall = SizedBox(height: BWMetrics.s3);

  /// A gap between two controls side by side.
  static const Widget gapAcross = SizedBox(width: BWMetrics.s2);
}

/// Hands the app model to every screen below it (Swift: `.environment(app)`). Screens listen to the model, or to
/// its Record model, with a `ListenableBuilder` where they draw from it.
class AppScope extends InheritedWidget {
  /// Puts [app] in scope.
  const AppScope({super.key, required this.app, required super.child});

  /// The app's object graph.
  final AppModel app;

  /// The app model above [context].
  static AppModel of(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'No AppScope above this widget.');
    return scope!.app;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) => !identical(oldWidget.app, app);
}

/// Button and ledger text, and the colours, of a result.
extension TargetResultViews on TargetResult {
  /// "Hit 1st", "Hit 2nd", "Lost".
  String get title => switch (this) {
    TargetResult.hitFirst => 'Hit 1st',
    TargetResult.hitSecond => 'Hit 2nd',
    TargetResult.lost => 'Lost',
  };

  /// Green for the first barrel, amber for the second, red for lost.
  BWStatus status(BW bw) => switch (this) {
    TargetResult.hitFirst => bw.hitFirst,
    TargetResult.hitSecond => bw.hitSecond,
    TargetResult.lost => bw.lost,
  };
}

/// Seconds as the page shows them: "0.613".
String secondsText(double? v) => v == null ? '–' : JSText.fixed(v, 3);

/// The 25 targets in one strip, coloured by result; the current target is outlined. Tap to go to a target.
class ScoreStrip extends StatelessWidget {
  /// Creates the strip.
  const ScoreStrip({super.key, required this.round, this.current, this.onSelect});

  /// The round shown.
  final Round round;

  /// The target being entered.
  final int? current;

  /// Called with the tapped target; null makes the strip read-only.
  final ValueChanged<int>? onSelect;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final select = onSelect;
    return Row(
      children: [
        for (var i = 0; i < Round.targetCount; i++)
          Expanded(
            child: Semantics(
              button: select != null,
              selected: i == current,
              label:
                  'Target ${i + 1}, ${round.directions[i]?.displayName ?? 'no direction'}, '
                  '${round.results[i]?.title ?? 'no result'}',
              // the tile is drawn only: the tap is given to the screen reader here
              onTap: select == null ? null : () => select(i),
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: select == null ? null : () => select(i),
                child: SizedBox(
                  height: BWMetrics.minTapTarget,
                  child: Center(
                    // colour only: green 1st barrel, amber 2nd, red lost, grey not shot yet
                    child: Container(
                      height: Layout.scoreTile,
                      margin: const EdgeInsets.symmetric(horizontal: BWMetrics.hairline),
                      decoration: BoxDecoration(
                        color: round.results[i]?.status(bw).dot ?? bw.surfaceAlt,
                        borderRadius: BorderRadius.circular(BWMetrics.radiusXS),
                        border: i == current
                            ? Border.all(color: BW.accent, width: BWMetrics.borderRule)
                            : (round.results[i] == null ? bwHairlineBorder(bw.border) : null),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A line of feedback: errors in the danger colour with their recovery, notes in secondary text. Never a dialog.
class MessageLine extends StatelessWidget {
  /// Creates the line; with neither an [error] nor a [note] it takes no room.
  const MessageLine({super.key, this.error, this.note});

  /// What went wrong.
  final UserFacingError? error;

  /// Something to tell the shooter.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final e = error, n = note;
    if (e != null) {
      return Semantics(
        liveRegion: true,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(BWMetrics.s3),
          decoration: BoxDecoration(
            color: bw.danger.background,
            borderRadius: BorderRadius.circular(BWMetrics.radiusMD),
          ),
          child: Text(e.text, style: BWFont.secondary.copyWith(color: bw.danger.foreground)),
        ),
      );
    }
    if (n != null && n.isNotEmpty) {
      return Semantics(
        liveRegion: true,
        child: SizedBox(
          width: double.infinity,
          child: Text(n, style: BWFont.secondary.copyWith(color: bw.textSecondary)),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

/// Screen background, title and padding shared by every place. The children are the screen's cards, top to bottom.
class ScreenScroll extends StatelessWidget {
  /// Creates the screen body.
  const ScreenScroll({super.key, required this.title, required this.children});

  /// The screen's name, shown as its heading.
  final String title;

  /// The cards.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: BW.of(context).surface,
    child: SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.all(BWMetrics.gutter),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Layout.contentMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(header: true, child: BWDisplayText(title, style: BWTextSize.title)),
                for (final child in children) ...[Layout.gap, child],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Label above a control, the design system's form layout.
class LabeledField extends StatelessWidget {
  /// Creates the field.
  const LabeledField(this.label, {super.key, required this.child});

  /// The label, shown in capitals.
  final String label;

  /// The control.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BWLabel(label),
        const SizedBox(height: BWMetrics.s1),
        Container(
          constraints: const BoxConstraints(minHeight: BWMetrics.minTapTarget),
          padding: const EdgeInsets.symmetric(horizontal: BWMetrics.s3),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: bw.paper,
            borderRadius: BorderRadius.circular(BWMetrics.radiusMD),
            border: bwHairlineBorder(bw.border),
          ),
          child: child,
        ),
      ],
    );
  }
}

/// A line of text typed by the shooter, inside a [LabeledField]. Keeps what is typed while the model holds a
/// sanitised copy; takes the model's value when it changes from outside (a new round).
class TextEntry extends StatefulWidget {
  /// Creates the field.
  const TextEntry({
    super.key,
    required this.label,
    required this.placeholder,
    required this.value,
    required this.onChanged,
    this.words = false,
    this.lines = 1,
    this.keyboard = TextInputType.text,
    this.parse,
  });

  /// What a screen reader says.
  final String label;

  /// Shown while empty.
  final String placeholder;

  /// The model's value.
  final String value;

  /// Called with every change.
  final ValueChanged<String> onChanged;

  /// Capitalise each word (a range name).
  final bool words;

  /// Most lines the field grows to.
  final int lines;

  /// The keyboard.
  final TextInputType keyboard;

  /// Turns the typed text into the model's form before comparing; the text stays as typed while they agree.
  final String Function(String typed)? parse;

  @override
  State<TextEntry> createState() => _TextEntryState();
}

class _TextEntryState extends State<TextEntry> {
  late final TextEditingController _controller = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(TextEntry oldWidget) {
    super.didUpdateWidget(oldWidget);
    final typed = widget.parse?.call(_controller.text) ?? _controller.text;
    if (typed != widget.value) _controller.text = widget.value;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return Semantics(
      // a placeholder that says the same is not read twice
      label: widget.label == widget.placeholder ? null : widget.label,
      child: TextField(
        controller: _controller,
        onChanged: widget.onChanged,
        keyboardType: widget.lines > 1 ? TextInputType.multiline : widget.keyboard,
        textCapitalization: widget.words ? TextCapitalization.words : TextCapitalization.sentences,
        minLines: 1,
        maxLines: widget.lines,
        style: BWFont.body.copyWith(color: bw.text),
        cursorColor: bw.tint,
        decoration: InputDecoration(
          isCollapsed: true,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: BWMetrics.s3),
          hintText: widget.placeholder,
          hintStyle: BWFont.body.copyWith(color: bw.textMuted),
        ),
      ),
    );
  }
}

/// A number typed as text. Keeps what the shooter types ("2." stays "2.") and hands the model a value only when it
/// parses; empty means no value. A comma is read as a decimal point.
class NumberField extends StatelessWidget {
  /// Creates the field.
  const NumberField({
    super.key,
    required this.label,
    required this.placeholder,
    required this.value,
    required this.onChanged,
  });

  /// What a screen reader says.
  final String label;

  /// Shown while empty.
  final String placeholder;

  /// The model's value.
  final double? value;

  /// Called with the parsed value, or null for an empty field.
  final ValueChanged<double?> onChanged;

  /// The number in [text], or null.
  static double? parsed(String text) {
    final v = double.tryParse(text.trim().replaceAll(',', '.'));
    return v != null && v.isFinite ? v : null;
  }

  static String _text(double? v) => v == null ? '' : JSText.number(v);

  @override
  Widget build(BuildContext context) => TextEntry(
    label: label,
    placeholder: placeholder,
    value: _text(value),
    keyboard: const TextInputType.numberWithOptions(decimal: true, signed: true),
    parse: (typed) => typed.trim().isEmpty ? '' : _text(parsed(typed) ?? value),
    onChanged: (text) {
      if (text.trim().isEmpty) {
        if (value != null) onChanged(null);
      } else {
        final d = parsed(text);
        if (d != null && d != value) onChanged(d);
      }
    },
  );
}

/// A choice inside a [LabeledField]: the chosen value on the left, the up-down arrows on the right edge, the whole
/// box tappable; it opens a menu of the options.
class FieldPicker<T> extends StatelessWidget {
  /// Creates the picker.
  const FieldPicker(
    this.title, {
    super.key,
    required this.selection,
    required this.options,
    required this.onChanged,
    this.enabled = true,
  });

  /// What a screen reader says before the value.
  final String title;

  /// The chosen value.
  final T selection;

  /// Every value with its text.
  final List<(T, String)> options;

  /// Called with the picked value.
  final ValueChanged<T> onChanged;

  /// False while the choice is fixed (the input while timing).
  final bool enabled;

  String get _current {
    for (final (value, text) in options) {
      if (value == selection) return text;
    }
    return '–';
  }

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final color = enabled ? bw.tint : bw.textMuted;
    // the label and the value are spoken with the menu button's own tap action
    return PopupMenuButton<T>(
      enabled: enabled,
      tooltip: '',
      padding: EdgeInsets.zero,
      initialValue: selection,
      onSelected: onChanged,
      itemBuilder: (context) => [
        for (final (value, text) in options)
          PopupMenuItem<T>(
            value: value,
            child: Text(text, style: BWFont.body.copyWith(color: bw.text)),
          ),
      ],
      child: Semantics(
        button: true,
        enabled: enabled,
        label: title,
        value: _current,
        excludeSemantics: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: BWMetrics.minTapTarget),
          child: Row(
            children: [
              Expanded(
                child: Text(_current, style: BWFont.body.copyWith(color: color)),
              ),
              Icon(Icons.unfold_more, color: color, size: BWMetrics.s5),
            ],
          ),
        ),
      ),
    );
  }
}

/// Buttons side by side, sharing the width; one under the other when the text is large.
class ButtonRow extends StatelessWidget {
  /// Creates the row.
  const ButtonRow({super.key, required this.children});

  /// The buttons.
  final List<Widget> children;

  /// The text scale from which the buttons stack.
  static const double stacksFrom = 1.5;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.textScalerOf(context).scale(1) > stacksFrom) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (n, child) in children.indexed) ...[if (n > 0) const SizedBox(height: BWMetrics.s2), child],
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (n, child) in children.indexed) ...[if (n > 0) Layout.gapAcross, Expanded(child: child)],
      ],
    );
  }
}

/// A place of the app whose screens come in a later phase.
class ComingScreen extends StatelessWidget {
  /// Creates the placeholder.
  const ComingScreen({super.key, required this.title, required this.note});

  /// The place's name.
  final String title;

  /// What will be here.
  final String note;

  @override
  Widget build(BuildContext context) => ScreenScroll(
    title: title,
    children: [
      BWCard(
        child: Text(note, style: BWFont.secondary.copyWith(color: BW.of(context).textSecondary)),
      ),
    ],
  );
}
