// Port of Packages/TrapApp/Sources/TrapApp/SettingsScreen.swift: Profile, Gun and ammunition, New rounds, Shot
// timer, Break distance, Weather and reminders, Data, Erase, About, and the hidden debug screen.
//
// ADR-021 (26 Nov 2026): Profile holds the optional name and photo, kept on this phone, and Erase all data removes
// everything. ADR-032 (9 Dec 2026): the Account card is back under Profile, optional: signed out it opens the
// account flow (Sign in, Create account, "Continue without an account"); signed in it has the Profile page of
// athlete details, Sign out and Delete account. Nothing is asked unless the shooter opens it. The other rows are
// those of the Swift screen, in the same order (gate A7 row 12).
//
// Android differences: each Swift `Section` is a card; a stepper is a value with − and + buttons; Erase all data
// asks in a dialog (Swift: a confirmation dialog); the debug screen opens with a long press on the
// version, as in Swift, and is a page instead of a sheet. The Data card is the "Backup, export and import" card that
// sat on Rounds in phase A6, moved here unchanged, under the storage rows of Swift's Data section.

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:trap_audio/trap_audio.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_design/trap_design.dart';
import 'package:trap_io/trap_io.dart';
import 'package:trap_platform/trap_platform.dart';
import 'package:trap_reports/trap_reports.dart' show ExportFormat;

import '../app_model.dart';
import '../app_section.dart';
import '../app_settings.dart';
import '../auth.dart' show Account;
import '../library_actions.dart';
import '../profile_photo.dart';
import '../timing_flow.dart';
import '../weather_model.dart' show WeatherModel;
import 'auth_screens.dart';
import 'controls.dart';
import 'export_views.dart';
import 'microphone_views.dart';
import 'shared_views.dart';
import 'whats_new_screen.dart';

/// Settings.
class SettingsScreen extends StatelessWidget {
  /// The screen; [go] opens another place of the app (Home, after Erase all data).
  const SettingsScreen({super.key, this.go});

  /// Opens a place.
  final ValueChanged<AppSection>? go;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => ScreenScroll(
        title: 'Settings',
        children: [
          const _ProfileCard(),
          const _AccountCard(),
          const _ShooterCard(),
          const _NewRoundCard(),
          const MicrophoneCard(),
          const _TimerCard(),
          const _BreakCard(),
          _Card(
            title: 'Appearance',
            children: [
              SettingSwitch(
                key: const ValueKey('settings.darkTheme'),
                title: 'Dark theme',
                value: app.settings.darkTheme,
                onChanged: (v) => app.update((s) => s.darkTheme = v),
              ),
            ],
          ),
          _Card(
            title: 'Weather and reminders',
            children: [
              SettingSwitch(
                key: const ValueKey('settings.weatherAutoFill'),
                title: 'Fill weather automatically',
                value: app.settings.weatherAutoFill,
                onChanged: (v) => app.update((s) => s.weatherAutoFill = v),
              ),
              const _Note(
                'Once per round, before the first target, never with Data Saver on. The values stay editable. '
                '${WeatherModel.attribution}.',
              ),
              SettingSwitch(
                key: const ValueKey('settings.unfinishedReminder'),
                title: 'Remind me of an unfinished round',
                value: app.settings.unfinishedReminder,
                onChanged: (v) => app.update((s) => s.unfinishedReminder = v),
              ),
              const _Note(
                'A quiet reminder 20 to 35 minutes after you leave a round unfinished. Permission is asked at the first '
                'target of a round.',
              ),
            ],
          ),
          const DataCard(),
          _EraseCard(go: go),
          const _AboutCard(),
        ],
      ),
    );
  }
}

/// Rebuilds [builder] whenever the settings or the profile change. The cards are const, so they listen themselves.
class _OnApp extends StatelessWidget {
  const _OnApp({required this.builder});
  final Widget Function(BuildContext context, AppModel app) builder;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListenableBuilder(listenable: app, builder: (context, _) => builder(context, app));
  }
}

/// A Swift `Section`: a card with its label, rows, and an optional footer.
class _Card extends StatelessWidget {
  const _Card({required this.title, required this.children, this.footer});
  final String title;
  final List<Widget> children;
  final String? footer;

  @override
  Widget build(BuildContext context) => BWCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BWSectionLabel(title),
        for (final c in children) ...[const SizedBox(height: BWMetrics.s2), c],
        if (footer != null) ...[Layout.gapSmall, _Note(footer!)],
      ],
    ),
  );
}

/// The muted line under rows.
class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: BWFont.note.copyWith(color: BW.of(context).textMuted));
}

/// A label and its value on one line (Swift: `LabeledContent`); the value goes under the label when the text is large.
class ValueRow extends StatelessWidget {
  /// [label] and [value].
  const ValueRow(this.label, this.value, {super.key, this.sub});

  /// The left side.
  final String label;

  /// The right side.
  final String value;

  /// A muted line under the value.
  final String? sub;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return MergeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: BWMetrics.minTapTarget),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: BWMetrics.s3,
          children: [
            Text(label, style: BWFont.body.copyWith(color: bw.text)),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value,
                  textAlign: TextAlign.end,
                  style: BWFont.body.copyWith(color: bw.textSecondary),
                ),
                if (sub != null) Text(sub!, style: BWFont.note.copyWith(color: bw.textMuted)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A number with − and + (Swift: `Stepper`). One node for the screen reader that can be swiped up and down, and two
/// buttons with their own labels.
class StepperRow extends StatelessWidget {
  /// A row titled [title].
  const StepperRow({
    super.key,
    required this.title,
    required this.value,
    required this.unit,
    required this.min,
    required this.max,
    required this.step,
    required this.onChanged,
    this.id,
  });

  /// The text.
  final String title;

  /// The value.
  final double value;

  /// "dB", "ms", "m/s".
  final String unit;

  /// Lowest.
  final double min;

  /// Highest.
  final double max;

  /// One step.
  final double step;

  /// Called with the new value.
  final ValueChanged<double> onChanged;

  /// Start of the keys: `<id>.minus`, `<id>.plus`.
  final String? id;

  String _text(double v) => '${JSText.number(v)} $unit';

  double _clamp(double v) => v < min ? min : (v > max ? max : v);

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final down = value > min ? () => onChanged(_clamp(value - step)) : null;
    final up = value < max ? () => onChanged(_clamp(value + step)) : null;
    return Semantics(
      label: title,
      value: _text(value),
      increasedValue: _text(_clamp(value + step)),
      decreasedValue: _text(_clamp(value - step)),
      onIncrease: up,
      onDecrease: down,
      child: Row(
        children: [
          Expanded(
            child: ExcludeSemantics(
              child: Wrap(
                spacing: BWMetrics.s2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(title, style: BWFont.body.copyWith(color: bw.text)),
                  Text(
                    _text(value),
                    style: BWFont.figures(BWTextSize.body, FontWeight.w400).copyWith(color: bw.textSecondary),
                  ),
                ],
              ),
            ),
          ),
          RowIconButton(
            key: id == null ? null : ValueKey('$id.minus'),
            icon: Icons.remove,
            semanticLabel: 'Lower $title',
            onPressed: down,
          ),
          RowIconButton(
            key: id == null ? null : ValueKey('$id.plus'),
            icon: Icons.add,
            semanticLabel: 'Raise $title',
            onPressed: up,
          ),
        ],
      ),
    );
  }
}

// MARK: Profile and Erase all data

Future<bool> _ask(BuildContext context, {required String title, required String message, required String yes}) async {
  final bw = BW.of(context);
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: bw.paper,
      surfaceTintColor: bw.paper,
      title: Text(title, style: BWFont.subheading.copyWith(color: bw.text)),
      content: Text(message, style: BWFont.body.copyWith(color: bw.textSecondary)),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        TextButton(
          key: ValueKey('settings.confirm.$yes'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(yes, style: TextStyle(color: bw.danger.foreground)),
        ),
      ],
    ),
  );
  return answer ?? false;
}

/// The optional profile: a photo and the name that is printed on the scorecard and the exports. Both stay on this
/// phone; with neither, the app works the same.
class _ProfileCard extends StatefulWidget {
  const _ProfileCard();

  @override
  State<_ProfileCard> createState() => _ProfileCardState();
}

class _ProfileCardState extends State<_ProfileCard> {
  DisplayError? _error;

  Future<void> _pick(AppModel app, ProfilePhotos photos) async {
    try {
      final picked = await app.photoPicker.pickPhoto(maxBytes: ProfilePhotos.maxBytes);
      if (picked == null) return;
      if (picked.tooLarge) throw ProfilePhotoProblem.notAnImage;
      await photos.save(picked.bytes, AppModel.profilePhotoID);
      if (mounted) setState(() => _error = null);
      app.profileChanged();
    } on Object catch (e) {
      if (mounted) setState(() => _error = DisplayError.any(e, fallback: ProfilePhotoProblem.notAnImage.message));
    }
  }

  @override
  Widget build(BuildContext context) {
    return _OnApp(
      builder: (context, app) {
        final bw = BW.of(context);
        final name = app.settings.profile.name;
        final photo = app.profilePhoto;
        final photos = app.photos;
        final initials = Account.initialsOf(name);
        final avatar = AvatarView(photo: photo, initials: initials == '?' ? 'S' : initials, size: Layout.profilePhoto);
        return _Card(
          title: 'Profile',
          footer:
              'Optional. The name is printed on the scorecard and the exports, and its initials end every session id. '
              'Name and photo stay on this device.',
          children: [
            Row(
              children: [
                if (photos == null)
                  ExcludeSemantics(child: avatar)
                else
                  BWPressable(
                    key: const ValueKey('settings.photo'),
                    semanticLabel: photo == null ? 'Add a profile photo' : 'Change the profile photo',
                    onPressed: () => unawaited(_pick(app, photos)),
                    builder: (context, pressed) => BWPressEffect(
                      pressed: pressed,
                      child: Stack(
                        children: [
                          avatar,
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              width: Layout.photoBadge,
                              height: Layout.photoBadge,
                              decoration: BoxDecoration(
                                color: BW.accentFill,
                                shape: BoxShape.circle,
                                border: Border.all(color: bw.surface, width: BWMetrics.borderRule),
                              ),
                              child: Icon(
                                photo == null ? Icons.photo_camera : Icons.edit,
                                color: BW.onAccent,
                                size: BWMetrics.s4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(width: BWMetrics.s4),
                Expanded(
                  child: LabeledField(
                    'Name',
                    child: TextEntry(
                      key: const ValueKey('settings.name'),
                      label: 'Name',
                      placeholder: 'Name',
                      value: name,
                      words: true,
                      onChanged: (v) => app.update((s) => s.profile.name = v),
                    ),
                  ),
                ),
              ],
            ),
            if (photo != null && photos != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextLink(
                  key: const ValueKey('settings.photo.remove'),
                  label: 'Remove photo',
                  small: true,
                  onPressed: () {
                    photos.remove(AppModel.profilePhotoID);
                    app.profileChanged();
                  },
                ),
              ),
            if (_error != null) MessageLine(error: _error),
          ],
        );
      },
    );
  }
}

/// The optional account (ADR-032). Signed out: one button that opens the account flow. Signed in: the email, the
/// Profile page, Sign out and Delete account. Rounds, the profile name and the photo never depend on it.
class _AccountCard extends StatefulWidget {
  const _AccountCard();

  @override
  State<_AccountCard> createState() => _AccountCardState();
}

class _AccountCardState extends State<_AccountCard> {
  DisplayError? _error;

  Future<void> _signOut(AppModel app) async {
    final yes = await _ask(
      context,
      title: 'Sign out?',
      message: 'The account stays on this device and you can sign in again. Your rounds, name and photo stay.',
      yes: 'Sign out',
    );
    if (yes) await app.auth.signOut();
  }

  Future<void> _delete(AppModel app) async {
    final yes = await _ask(
      context,
      title: 'Delete account?',
      message: 'The account and its details are removed from this device. Your rounds, name and photo stay.',
      yes: 'Delete account',
    );
    if (!yes) return;
    final e = await app.auth.deleteAccount();
    if (mounted) setState(() => _error = e);
  }

  @override
  Widget build(BuildContext context) {
    return _OnApp(
      builder: (context, app) {
        final bw = BW.of(context);
        final account = app.auth.account;
        if (account == null) {
          return _Card(
            title: 'Account',
            footer:
                'Optional. An account stays on this device and adds your athlete details. Nothing is sent to a server.',
            children: [
              Text(
                'No account. Your rounds are kept on this device.',
                style: BWFont.body.copyWith(color: bw.textSecondary),
              ),
              BWSecondaryButton(
                key: const ValueKey('settings.account.open'),
                label: 'Sign in or create account',
                onPressed: () => unawaited(AccountFlow.open(context)),
              ),
            ],
          );
        }
        return _Card(
          title: 'Account',
          footer: 'Your account is kept on this device only.',
          children: [
            ValueRow('Email', account.email),
            BWSecondaryButton(
              key: const ValueKey('settings.account.profile'),
              label: 'Profile',
              onPressed: () =>
                  unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ProfileScreen()))),
            ),
            BWSecondaryButton(
              key: const ValueKey('settings.account.signOut'),
              label: 'Sign out',
              onPressed: () => unawaited(_signOut(app)),
            ),
            BWDestructiveButton(
              key: const ValueKey('settings.account.delete'),
              label: 'Delete account',
              onPressed: () => unawaited(_delete(app)),
            ),
            if (_error != null) MessageLine(error: _error),
          ],
        );
      },
    );
  }
}

/// Erase all data, after a question: rounds, finals, round audio, the profile and any account record go from this
/// phone, and the app is back on Home as on its first day.
class _EraseCard extends StatefulWidget {
  const _EraseCard({required this.go});
  final ValueChanged<AppSection>? go;

  @override
  State<_EraseCard> createState() => _EraseCardState();
}

class _EraseCardState extends State<_EraseCard> {
  DisplayError? _error;
  bool _busy = false;

  Future<void> _erase() async {
    final app = AppScope.of(context);
    final yes = await _ask(
      context,
      title: 'Erase all data?',
      message:
          'Every round, final and round audio file and your profile are removed from this device. This cannot be '
          'undone. Back up your rounds first if you want to keep them.',
      yes: 'Erase all data',
    );
    if (!yes || !mounted) return;
    setState(() => _busy = true);
    final e = await app.eraseAllData();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = e;
    });
    if (e == null) widget.go?.call(AppSection.home);
  }

  @override
  Widget build(BuildContext context) => _Card(
    title: 'Erase',
    footer:
        'Removes every round, final and round audio file, your profile and any account record from this device. Timer '
        'and display settings stay.',
    children: [
      BWDestructiveButton(
        key: const ValueKey('settings.erase'),
        label: 'Erase all data',
        onPressed: _busy ? null : () => unawaited(_erase()),
      ),
      if (_error != null) MessageLine(error: _error),
    ],
  );
}

// MARK: Gun and ammunition

/// Gun and ammunition: they fill new rounds.
class _ShooterCard extends StatelessWidget {
  const _ShooterCard();

  @override
  Widget build(BuildContext context) {
    return _OnApp(
      builder: (context, app) {
        final p = app.settings.profile;
        Widget field(String key, String label, String value, void Function(Profile p, String v) set) => LabeledField(
          label,
          child: TextEntry(
            key: ValueKey('settings.$key'),
            label: label,
            placeholder: label,
            value: value,
            words: true,
            onChanged: (v) => app.update((s) => set(s.profile, v)),
          ),
        );
        return _Card(
          title: 'Gun and ammunition',
          footer: 'Gun and ammunition fill new rounds.',
          children: [
            field('gun', 'Gun', p.weapon, (p, v) => p.weapon = v),
            field('ammo', 'Ammunition', p.ammo, (p, v) => p.ammo = v),
          ],
        );
      },
    );
  }
}

// MARK: New rounds

class _NewRoundCard extends StatelessWidget {
  const _NewRoundCard();

  @override
  Widget build(BuildContext context) {
    return _OnApp(
      builder: (context, app) {
        return _Card(
          title: 'New rounds',
          children: [
            LabeledField(
              'Scheme',
              child: FieldPicker<int>(
                'Scheme',
                key: const ValueKey('settings.scheme'),
                selection: app.settings.defaultScheme,
                options: [for (final n in Schemes.numbers) (n, 'Scheme $n')],
                onChanged: (v) => app.update((s) => s.defaultScheme = v),
              ),
            ),
            LabeledField(
              'Type',
              child: FieldPicker<String>(
                'Type',
                key: const ValueKey('settings.type'),
                selection: app.settings.defaultType,
                options: const [('Training', 'Training'), ('Competition', 'Competition')],
                onChanged: (v) => app.update((s) => s.defaultType = v),
              ),
            ),
          ],
        );
      },
    );
  }
}

// MARK: Shot timer

class _TimerCard extends StatelessWidget {
  const _TimerCard();

  @override
  Widget build(BuildContext context) {
    return _OnApp(
      builder: (context, app) {
        final t = app.settings.timer, timing = app.settings.timing;
        Widget stepper(
          String id,
          String title,
          double v,
          double min,
          double max,
          double step,
          String unit,
          void Function(TimerSettings t, double v) set,
        ) => StepperRow(
          id: 'settings.$id',
          title: title,
          value: v,
          unit: unit,
          min: min,
          max: max,
          step: step,
          onChanged: (v) => app.update((s) => set(s.timer, v)),
        );
        return _Card(
          title: 'Shot timer',
          footer: !TimerTuning.isOffered
              ? null
              : 'Tuned with an external wireless microphone. Change one value at a time and check on the range. Auto call gate: '
                    'after ${CallGate.warmUp} timed targets it learns your call level and ignores quieter calls, so the next '
                    "shooter's call is not timed.",
          children: [
            LabeledField(
              'Arming',
              child: FieldPicker<Arming>(
                'Arming',
                key: const ValueKey('settings.arming'),
                selection: timing.arming,
                options: const [(Arming.tap, '12 Seconds'), (Arming.auto, 'Automatic')],
                onChanged: (v) => app.update((s) => s.timing.arming = v),
              ),
            ),
            // the tuning rows are hidden in the released app (`TimerTuning`)
            if (TimerTuning.isOffered) ...[
              stepper('callDb', 'Call threshold', t.callDb, 50, 110, 1, 'dB', (t, v) => t.callDb = v),
              stepper('shotDb', 'Shot threshold', t.shotDb, 90, 140, 1, 'dB', (t, v) => t.shotDb = v),
              stepper('echoMs', 'Echo gap', t.echoMs, 50, 400, 10, 'ms', (t, v) => t.echoMs = v),
              stepper('minCallMs', 'Shortest call', t.minCallMs, 30, 300, 10, 'ms', (t, v) => t.minCallMs = v),
              stepper(
                'secondWinMs',
                '2nd shot window',
                t.secondWinMs,
                400,
                2000,
                50,
                'ms',
                (t, v) => t.secondWinMs = v,
              ),
              stepper('offset', 'Calibration', t.offset, 90, 140, 1, 'dB at full scale', (t, v) => t.offset = v),
              LabeledField(
                'Call gate',
                child: FieldPicker<CallGateMode>(
                  'Call gate',
                  key: const ValueKey('settings.gateMode'),
                  selection: t.gateMode,
                  options: const [
                    (CallGateMode.auto, 'Auto'),
                    (CallGateMode.fixed, 'Fixed'),
                    (CallGateMode.off, 'Off'),
                  ],
                  onChanged: (mode) => app.update((s) {
                    s.timer.gateMode = mode;
                    // a fixed gate only acts above the call threshold, so it starts 10 dB over it
                    if (mode == CallGateMode.fixed && s.timer.gateDb == null) s.timer.gateDb = s.timer.callDb + 10;
                  }),
                ),
              ),
              switch (t.gateMode) {
                CallGateMode.auto => stepper(
                  'gateMargin',
                  'Gate margin',
                  t.gateMargin,
                  3,
                  15,
                  1,
                  'dB',
                  (t, v) => t.gateMargin = v,
                ),
                CallGateMode.fixed => stepper(
                  'gateDb',
                  'Gate',
                  t.gateDb ?? t.callDb + 10,
                  40,
                  120,
                  1,
                  'dB',
                  (t, v) => t.gateDb = v,
                ),
                CallGateMode.off => const SizedBox.shrink(),
              },
              LabeledField(
                'Shot gate',
                child: FieldPicker<bool>(
                  'Shot gate',
                  key: const ValueKey('settings.shotGate'),
                  selection: t.shotGate,
                  options: const [(true, 'Auto'), (false, 'Off')],
                  onChanged: (on) => app.update((s) => s.timer.shotGate = on),
                ),
              ),
              if (t.shotGate)
                stepper(
                  'shotGateMargin',
                  'Shot gate margin',
                  t.shotGateMargin,
                  3,
                  20,
                  1,
                  'dB',
                  (t, v) => t.shotGateMargin = v,
                ),
              BWSecondaryButton(
                key: const ValueKey('settings.resetTimer'),
                label: 'Reset timer settings',
                onPressed: () => app.update((s) {
                  s
                    ..timer = TimerSettings()
                    ..timing = TimingPreferences();
                }),
              ),
            ],
          ],
        );
      },
    );
  }
}

// MARK: Break distance

class _BreakCard extends StatelessWidget {
  const _BreakCard();

  @override
  Widget build(BuildContext context) {
    return _OnApp(
      builder: (context, app) {
        final b = app.settings.breakDistance;
        return _Card(
          title: 'Break distance',
          footer:
              'Timing offset is a fixed figure you choose; it is taken off every call-to-shot time. Break distances '
              'are estimated from the shot time, the trap angle and these speeds. The range machine releases the '
              'clay; LIGOWSKY LAB does not detect, time or control it.',
          children: [
            SettingSwitch(
              key: const ValueKey('settings.breakEnabled'),
              title: 'Show break distance',
              value: b.enabled,
              onChanged: (v) => app.update((s) => s.breakDistance.enabled = v),
            ),
            StepperRow(
              id: 'settings.timingOffset',
              title: 'Timing offset',
              value: b.timingOffsetMs,
              unit: 'ms',
              min: 0,
              max: 200,
              step: 1,
              onChanged: (v) => app.update((s) => s.breakDistance.timingOffsetMs = v),
            ),
            StepperRow(
              id: 'settings.claySpeed',
              title: 'Clay speed',
              value: b.claySpeed,
              unit: 'm/s',
              min: 20,
              max: 40,
              step: 0.5,
              onChanged: (v) => app.update((s) => s.breakDistance.claySpeed = v),
            ),
            StepperRow(
              id: 'settings.shotSpeed',
              title: 'Shot speed',
              value: b.shotSpeed,
              unit: 'm/s',
              min: 330,
              max: 500,
              step: 5,
              onChanged: (v) => app.update((s) => s.breakDistance.shotSpeed = v),
            ),
            LabeledField(
              'Shot size',
              child: FieldPicker<ShotSize>(
                'Shot size',
                key: const ValueKey('settings.shotSize'),
                selection: b.shotSize,
                options: [for (final z in ShotSize.values) (z, z.rawValue)],
                onChanged: (v) => app.update((s) => s.breakDistance.shotSize = v),
              ),
            ),
          ],
        );
      },
    );
  }
}

// MARK: Data

/// Storage, round audio, and the "Backup, export and import" card of phase A6 (Swift: Settings → Data).
class DataCard extends StatefulWidget {
  /// The card.
  const DataCard({super.key});

  @override
  State<DataCard> createState() => _DataCardState();
}

class _DataCardState extends State<DataCard> {
  ImportOutcome? _outcome;
  bool _busy = false;
  StorageReport? _report;
  int _recordings = 0;
  AppModel? _app;
  int _libraryVersion = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.of(context);
    if (!identical(app, _app)) {
      _app?.removeListener(_libraryMayHaveChanged);
      _app = app..addListener(_libraryMayHaveChanged);
      _libraryVersion = app.libraryVersion;
    }
    unawaited(_refresh());
  }

  @override
  void dispose() {
    _app?.removeListener(_libraryMayHaveChanged);
    super.dispose();
  }

  /// Rounds or round audio changed outside this card (Erase all data): the sizes are measured again.
  void _libraryMayHaveChanged() {
    final version = _app?.libraryVersion ?? 0;
    if (version == _libraryVersion) return;
    _libraryVersion = version;
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    final app = AppScope.of(context);
    final facts = await app.deviceFacts();
    if (!mounted) return;
    setState(() {
      _report = StorageReport.measure(store: app.storeFile, recordings: app.recordings, freeBytes: facts.freeBytes);
      _recordings = app.recordings?.list().length ?? 0;
    });
  }

  Future<void> _import() async {
    if (_busy) return;
    final app = AppScope.of(context);
    setState(() => _busy = true);
    final outcome = await LibraryActions.importBackup(app);
    if (!mounted) return;
    setState(() {
      _busy = false;
      // nothing picked: the last result stays
      if (outcome != null) _outcome = outcome;
    });
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final app = AppScope.of(context);
    final outcome = _outcome;
    final r = _report;
    return BWCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const BWSectionLabel('Data'),
          Layout.gapSmall,
          if (r != null) ...[
            ValueRow('Rounds store', StorageReport.text(r.storeBytes)),
            // the app no longer saves audio (`RoundAudio`): the line and the note are for files an older version left
            if (r.recordingsCount > 0 || RoundAudio.isOffered)
              ValueRow('Round audio', '${r.recordingsCount} files · ${StorageReport.text(r.recordingsBytes)}'),
            if (r.freeBytes != null) ValueRow('Free on this device', StorageReport.text(r.freeBytes!)),
            if (r.lowOnSpace && (r.recordingsCount > 0 || RoundAudio.isOffered))
              Text(
                'Space is low. Delete old round audio or move it to your files.',
                style: BWFont.note.copyWith(color: bw.warning.foreground),
              ),
            if (_recordings > 0) ...[
              const SizedBox(height: BWMetrics.s2),
              BWSecondaryButton(
                key: const ValueKey('data.deleteOldAudio'),
                label: 'Delete round audio older than 30 days',
                onPressed: () {
                  final n = app.recordings?.deleteOlder(30) ?? 0;
                  TrapLog.data.info('old round audio deleted', public: {'files': n});
                  unawaited(_refresh());
                },
              ),
            ],
            const SizedBox(height: BWMetrics.s2),
          ],
          const ShareRoundsButton(key: ValueKey('data.backup'), title: 'Back up all rounds', format: ExportFormat.json),
          const SizedBox(height: BWMetrics.s2),
          const ShareRoundsButton(
            key: ValueKey('data.csv'),
            title: 'Export all rounds as CSV',
            format: ExportFormat.csv,
          ),
          const SizedBox(height: BWMetrics.s2),
          BWSecondaryButton(
            key: const ValueKey('data.import'),
            label: 'Restore or import a backup',
            icon: Icons.file_open_outlined,
            onPressed: _busy ? null : () => unawaited(_import()),
          ),
          if (outcome != null) ...[
            const SizedBox(height: BWMetrics.s2),
            Semantics(
              liveRegion: true,
              child: Text(
                outcome.text,
                key: const ValueKey('data.importResult'),
                style: BWFont.note.copyWith(color: outcome.failed ? bw.danger.foreground : bw.textSecondary),
              ),
            ),
          ],
          Layout.gapSmall,
          Text(
            'Everything stays on this device. A backup is one file you keep in your files or your own cloud drive. '
            'Importing never replaces a round you already have.',
            style: BWFont.note.copyWith(color: bw.textMuted),
          ),
        ],
      ),
    );
  }
}

// MARK: About

/// Version, channel, "What's new" (phase P2), the disclaimer (ADR-034), diagnostics. A long press on the version opens the debug screen.
class _AboutCard extends StatefulWidget {
  const _AboutCard();

  @override
  State<_AboutCard> createState() => _AboutCardState();
}

class _AboutCardState extends State<_AboutCard> {
  String? _problem;
  bool _busy = false;

  Future<void> _send() async {
    final app = AppScope.of(context);
    setState(() => _busy = true);
    try {
      final file = await makeSupportBundle(app);
      await app.sharing.share(file, mimeType: 'text/plain', title: 'Send diagnostics');
      if (mounted) setState(() => _problem = null);
    } on Object {
      if (mounted) setState(() => _problem = 'The diagnostics file could not be made.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return _Card(
      title: 'About',
      children: [
        GestureDetector(
          key: const ValueKey('settings.version'),
          behavior: HitTestBehavior.opaque,
          onLongPress: () =>
              unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const DebugScreen()))),
          child: ValueRow(AppConstants.displayName, '${AppInfo.version} (${AppInfo.build}) · $buildChannel'),
        ),
        Text(
          AppConstants.publisherLine,
          key: const ValueKey('settings.publisher'),
          style: BWFont.secondary.copyWith(color: bw.textSecondary),
        ),
        BWSecondaryButton(
          key: const ValueKey('settings.whatsNew'),
          label: "What's new",
          icon: Icons.new_releases_outlined,
          onPressed: () => unawaited(WhatsNewScreen.open(context)),
        ),
        BWSecondaryButton(
          key: const ValueKey('settings.disclaimer'),
          label: 'Disclaimer',
          icon: Icons.gavel_outlined,
          onPressed: () => unawaited(showLegal(context, LegalDocument.disclaimer)),
        ),
        BWSecondaryButton(
          key: const ValueKey('settings.diagnostics'),
          label: 'Send diagnostics',
          icon: Icons.ios_share,
          onPressed: _busy ? null : () => unawaited(_send()),
        ),
        if (_problem != null) ProblemLine(_problem!),
        Text(
          'No server and no analytics. Diagnostics hold app and device facts and recent log lines, never your rounds or '
          'your profile, and leave the device only if you send them.',
          style: BWFont.note.copyWith(color: bw.textMuted),
        ),
      ],
    );
  }
}

/// Writes the support bundle into the share folder and returns the file.
Future<File> makeSupportBundle(AppModel app) async {
  final facts = await app.deviceFacts();
  final text = SupportBundle.make(
    appName: AppConstants.displayName,
    appVersion: AppInfo.version,
    device: facts,
    audioLine: app.timer.diagnostics.line,
    storage: StorageReport.measure(store: app.storeFile, recordings: app.recordings, freeBytes: facts.freeBytes),
    extra: {'Network': app.network.line, 'Power': app.power.advice.message ?? 'normal'},
  );
  final folder = await app.sharing.folder();
  await folder.create(recursive: true);
  final file = File('${folder.path}${Platform.pathSeparator}${SupportBundle.fileName}');
  await file.writeAsString(text, flush: true);
  return file;
}

/// Hidden debug screen: audio check line, network, power, store and the last hour of log lines.
class DebugScreen extends StatelessWidget {
  /// The screen.
  const DebugScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final bw = BW.of(context);
    final lines = TrapLog.recentEntries();
    return Material(
      color: bw.surface,
      child: ScreenScroll(
        title: 'Debug',
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: BWSecondaryButton(
              label: 'Settings',
              icon: Icons.arrow_back,
              onPressed: () => unawaited(Navigator.of(context).maybePop()),
            ),
          ),
          _Card(
            title: 'Now',
            children: [
              Text(app.timer.diagnostics.line, style: BWFont.figures(BWTextSize.footnote, FontWeight.w400)),
              ValueRow('Network', app.network.line),
              ValueRow('Power', app.power.advice.message ?? 'normal'),
              ValueRow('Store', app.storeProblem == null ? 'open' : 'in memory'),
            ],
          ),
          _Card(
            title: 'Log, last 60 minutes',
            children: [
              if (lines.isEmpty) const _Note('No lines yet.'),
              for (final l in lines) Text(l, style: BWFont.figures(BWTextSize.caption2, FontWeight.w400)),
            ],
          ),
        ],
      ),
    );
  }
}
