// Controls more than one screen of phase A6 uses: two fields side by side, the filter chips of Rounds and
// Analysis, the two-or-more-way picker of Analysis and Schemes, and how a screen with a detail page takes the
// system back button before the shell does.

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:trap_core/trap_core.dart' show DisplayError;
import 'package:trap_design/trap_design.dart';

import '../app_section.dart';
import 'shared_views.dart';

/// Two form fields side by side; one above the other when the text is large.
class FieldPair extends StatelessWidget {
  /// A pair of fields.
  const FieldPair(this.first, this.second, {super.key});

  /// The left (or upper) field.
  final Widget first;

  /// The right (or lower) field.
  final Widget second;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.textScalerOf(context).scale(1) > ButtonRow.stacksFrom) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [first, Layout.gapSmall, second]);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: first),
        const SizedBox(width: BWMetrics.s3),
        Expanded(child: second),
      ],
    );
  }
}

/// The look of a filter chip: a capsule at least one touch target high, filled with the accent while its filter
/// narrows the list (Swift: `FilterChip`), or on the soft accent for a picker (Swift: `pickerLabel`).
class _ChipBody extends StatelessWidget {
  const _ChipBody({required this.title, required this.active, this.icon, this.menu = false, this.soft = false});
  final String title;
  final bool active;
  final IconData? icon;
  final bool menu;
  final bool soft;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final color = active ? BW.onAccent : bw.tint;
    final icon = this.icon;
    return Container(
      constraints: const BoxConstraints(minHeight: BWMetrics.minTapTarget),
      padding: const EdgeInsets.symmetric(horizontal: BWMetrics.s4, vertical: BWMetrics.s1),
      decoration: ShapeDecoration(
        color: active ? BW.accentFill : (soft ? bw.accentSoft : bw.glassFill),
        shape: StadiumBorder(side: active || soft ? BorderSide.none : bwHairlineSide(bw.glassBorder)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, color: color, size: BWMetrics.s5), const SizedBox(width: BWMetrics.s2)],
          Flexible(
            child: Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: BWFont.inter(BWTextSize.subheadline, FontWeight.w600).copyWith(color: color),
            ),
          ),
          if (menu) ...[const SizedBox(width: BWMetrics.s1), Icon(Icons.expand_more, color: color, size: BWMetrics.s5)],
        ],
      ),
    );
  }
}

/// A chip that opens a menu of choices. The screen reader hears [semanticLabel] with the chip's own tap action.
class MenuChip<T> extends StatelessWidget {
  /// A chip showing [title] that offers [options].
  const MenuChip({
    super.key,
    required this.title,
    required this.semanticLabel,
    required this.options,
    required this.onSelected,
    this.active = false,
    this.icon,
    this.soft = false,
  });

  /// The text on the chip: the choice in force.
  final String title;

  /// What a screen reader says: "Range: all ranges".
  final String semanticLabel;

  /// Every choice with its text.
  final List<(T, String)> options;

  /// Called with the picked value.
  final ValueChanged<T> onSelected;

  /// True while the chip's filter narrows the list.
  final bool active;

  /// An icon before the text.
  final IconData? icon;

  /// The soft accent fill of a picker that always has a value.
  final bool soft;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return PopupMenuButton<T>(
      tooltip: '',
      padding: EdgeInsets.zero,
      onSelected: onSelected,
      itemBuilder: (context) => [
        for (final (value, text) in options)
          PopupMenuItem<T>(
            value: value,
            child: Text(text, style: BWFont.body.copyWith(color: bw.text)),
          ),
      ],
      child: Semantics(
        button: true,
        label: semanticLabel,
        excludeSemantics: true,
        child: _ChipBody(title: title, active: active, icon: icon, menu: true, soft: soft),
      ),
    );
  }
}

/// A chip that is on or off.
class ToggleChip extends StatelessWidget {
  /// A chip showing [title], on when [selected].
  const ToggleChip({super.key, required this.title, required this.selected, required this.onChanged});

  /// The text on the chip.
  final String title;

  /// Whether the chip is on.
  final bool selected;

  /// Called with the new state.
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => BWPressable(
    onPressed: () => onChanged(!selected),
    semanticLabel: title,
    selected: selected,
    builder: (context, pressed) => BWPressEffect(
      pressed: pressed,
      child: _ChipBody(title: title, active: selected),
    ),
  );
}

/// One of a few choices, all visible (Swift: a segmented `Picker`). The buttons share the width; when [wraps] they
/// keep a full touch target each and flow onto more lines instead (the ten schemes on a phone).
class SegmentedChoice<T> extends StatelessWidget {
  /// A picker of [options] with [selection] chosen.
  const SegmentedChoice({
    super.key,
    required this.label,
    required this.options,
    required this.selection,
    required this.onChanged,
    this.wraps = false,
    this.perRow,
    this.identifier,
  });

  /// What a screen reader says before each choice: "Scheme".
  final String label;

  /// Every choice with its text.
  final List<(T, String)> options;

  /// The chosen value.
  final T selection;

  /// Called with the picked value.
  final ValueChanged<T> onChanged;

  /// Flow onto more lines instead of sharing one.
  final bool wraps;

  /// When set, the choices sit in rows of this many, each row sharing the full width (the ten schemes: two rows
  /// of five, both exactly as wide as the table below).
  final int? perRow;

  /// Start of each button's key: `<identifier>.<value>`.
  final String? identifier;

  Widget _button(BuildContext context, T value, String text) {
    final bw = BW.of(context);
    final on = value == selection;
    return BWPressable(
      key: identifier == null ? null : ValueKey('$identifier.$value'),
      onPressed: () => onChanged(value),
      semanticLabel: '$label $text',
      selected: on,
      builder: (context, pressed) => BWPressEffect(
        pressed: pressed,
        child: Container(
          // a row of choices that fills the width may be narrower than a touch target; the height keeps the 48 dp
          constraints: BoxConstraints(
            minHeight: BWMetrics.minTapTarget,
            minWidth: perRow == null ? BWMetrics.minTapTarget : 0,
          ),
          padding: const EdgeInsets.symmetric(horizontal: BWMetrics.s2, vertical: BWMetrics.s1),
          decoration: BoxDecoration(
            color: on ? BW.accentFill : bw.glassFill,
            borderRadius: BorderRadius.circular(BWMetrics.radiusMD),
            border: on ? null : bwHairlineBorder(bw.glassBorder),
          ),
          // as wide as its text when the buttons flow (at least a touch target), the whole share when in a row
          child: Center(
            widthFactor: wraps ? 1 : null,
            heightFactor: 1,
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: BWFont.inter(BWTextSize.subheadline, FontWeight.w600).copyWith(color: on ? BW.onAccent : bw.tint),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rowSize = perRow;
    if (rowSize != null) {
      final rows = [for (var i = 0; i < options.length; i += rowSize) options.skip(i).take(rowSize).toList()];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: BWMetrics.s2,
        children: [
          for (final row in rows)
            // the stretch needs a height: the row takes its tallest button, as in the one-row picker below
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: BWMetrics.s2,
                children: [for (final (value, text) in row) Expanded(child: _button(context, value, text))],
              ),
            ),
        ],
      );
    }
    if (wraps) {
      return Wrap(
        spacing: BWMetrics.s2,
        runSpacing: BWMetrics.s2,
        children: [for (final (value, text) in options) _button(context, value, text)],
      );
    }
    final stacked = MediaQuery.textScalerOf(context).scale(1) > ButtonRow.stacksFrom;
    final buttons = [for (final (value, text) in options) _button(context, value, text)];
    if (stacked) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: BWMetrics.s2, children: buttons);
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: BWMetrics.s2,
        children: [for (final b in buttons) Expanded(child: b)],
      ),
    );
  }
}

/// Lets a place of the app answer the system back button before the shell goes Home: a place showing a detail
/// page closes that page first. The shell reads [handles] to decide whether a back press leaves the app.
class ShellBack extends ChangeNotifier {
  final Map<AppSection, bool Function()> _handlers = {};
  final Map<AppSection, bool> _open = {};
  bool _disposed = false;
  bool _telling = false;

  /// Says whether [section] has something to close, and how to close it. [close] returns true when it did.
  void set(AppSection section, {required bool open, required bool Function() close}) {
    _handlers[section] = close;
    if ((_open[section] ?? false) == open) return;
    _open[section] = open;
    _tell();
  }

  /// Forgets [section]'s handler.
  void remove(AppSection section) {
    _handlers.remove(section);
    if (_open.remove(section) ?? false) _tell();
  }

  /// A place may say this while it is being built or taken down, when the shell cannot be rebuilt: the shell hears
  /// it right after.
  void _tell() {
    if (_telling || _disposed) return;
    _telling = true;
    scheduleMicrotask(() {
      _telling = false;
      if (!_disposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// True when [section] has something to close.
  bool handles(AppSection section) => _open[section] ?? false;

  /// Closes what [section] has open; true when something was closed.
  bool back(AppSection section) => handles(section) && (_handlers[section]?.call() ?? false);
}

/// Hands the shell's [ShellBack] to the places below it.
class ShellBackScope extends InheritedWidget {
  /// Puts [back] in scope.
  const ShellBackScope({super.key, required this.back, required super.child});

  /// The shell's back handlers.
  final ShellBack back;

  /// The handlers above [context], or null outside a shell (a screen shown alone in a test).
  static ShellBack? maybeOf(BuildContext context) => context.getInheritedWidgetOfExactType<ShellBackScope>()?.back;

  @override
  bool updateShouldNotify(ShellBackScope oldWidget) => !identical(oldWidget.back, back);
}

/// A button that makes something and shares it, with the line that says why it failed. While it works it is
/// disabled, so a second tap does not make a second file.
class ShareActionButton extends StatefulWidget {
  /// A button titled [label] that runs [share].
  const ShareActionButton({
    super.key,
    required this.label,
    required this.share,
    required this.fallback,
    this.primary = false,
  });

  /// The button's text.
  final String label;

  /// Makes the file and opens the share sheet. Throwing shows the error's text, or [fallback].
  final Future<void> Function() share;

  /// The line when the error is not one the shooter can read.
  final String fallback;

  /// The filled accent look (on the black ink panel the glass button reads as disabled).
  final bool primary;

  @override
  State<ShareActionButton> createState() => _ShareActionButtonState();
}

class _ShareActionButtonState extends State<ShareActionButton> {
  String? _problem;
  bool _busy = false;

  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    String? problem;
    try {
      await widget.share();
    } on Object catch (e) {
      // the error's own words when it is one the shooter can read (UserFacingError), else the fallback
      problem = DisplayError.any(e, fallback: widget.fallback).text;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = problem;
    });
  }

  @override
  Widget build(BuildContext context) {
    final problem = _problem;
    final onPressed = _busy ? null : _run;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.primary)
          BWPrimaryButton(label: widget.label, icon: Icons.share, onPressed: onPressed)
        else
          BWSecondaryButton(label: widget.label, icon: Icons.share, onPressed: onPressed),
        if (problem != null) ...[const SizedBox(height: BWMetrics.s1), ProblemLine(problem)],
      ],
    );
  }
}

/// An icon alone as a button, a full touch target wide and high (the design system's icon button is 44 dp, the
/// iOS size).
class RowIconButton extends StatelessWidget {
  /// A button showing [icon], read as [semanticLabel].
  const RowIconButton({super.key, required this.icon, required this.semanticLabel, required this.onPressed});

  /// The icon.
  final IconData icon;

  /// What a screen reader says.
  final String semanticLabel;

  /// Called on a tap.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return BWPressable(
      onPressed: onPressed,
      semanticLabel: semanticLabel,
      builder: (context, pressed) => BWPressEffect(
        pressed: pressed,
        fades: true,
        child: Container(
          width: BWMetrics.minTapTarget,
          height: BWMetrics.minTapTarget,
          decoration: BoxDecoration(
            color: bw.glassFill,
            borderRadius: BorderRadius.circular(BWMetrics.radiusMD),
            border: bwHairlineBorder(bw.glassBorder),
          ),
          child: Icon(icon, size: BWMetrics.s5, color: bw.ink),
        ),
      ),
    );
  }
}

/// A short line in the danger colour under a control.
class ProblemLine extends StatelessWidget {
  /// The line [text].
  const ProblemLine(this.text, {super.key, this.onInk = false});

  /// What went wrong.
  final String text;

  /// True on the black ink panel.
  final bool onInk;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(text, style: BWFont.note.copyWith(color: onInk ? BW.onPanel : BW.of(context).danger.foreground)),
  );
}
