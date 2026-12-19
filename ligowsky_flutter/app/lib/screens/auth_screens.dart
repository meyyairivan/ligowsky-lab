// Port of Packages/TrapApp/Sources/TrapApp/AuthScreens.swift (LIGOWSKY Phase 1, screens 01–03) and of the avatar of
// ProfilePhoto.swift: the gate, the splash, Sign in, Create account, Forgot password, the legal pages and the Profile
// page, drawn with trap_design.
//
// Android differences: the sign-in screens sit in a navigator of their own, so the system back button walks back
// through them and the whole stack goes when someone signs in; Forgot password and the legal pages are bottom
// sheets; the Profile photo is a tap on the photo (no long-press menu): the line under it offers "Remove photo".

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_design/trap_design.dart';

import '../app_model.dart';
import '../auth.dart';
import '../auth_model.dart';
import '../coach_links.dart';
import '../countries.dart';
import '../disclaimer.dart';
import '../profile_photo.dart';
import 'coach_views.dart';
import 'controls.dart';
import 'shared_views.dart';

/// Shows [child] once someone is signed in; the splash while the last session reopens; Sign in otherwise.
class AuthGate extends StatelessWidget {
  /// The gate in front of [child].
  const AuthGate({super.key, required this.child});

  /// The app.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListenableBuilder(
      listenable: app.auth,
      builder: (context, _) {
        final auth = app.auth;
        final Widget page = switch (auth.state) {
          AuthRestoring() => const _Restoring(),
          AuthSignedOut() => const _Stack(key: ValueKey('auth.signedOut'), first: SignInScreen()),
          AuthSignedIn() when auth.profileFirst => const _Stack(
            key: ValueKey('auth.profile'),
            first: ProfileScreen(firstRun: true),
          ),
          AuthSignedIn() => CoachRequestHost(key: const ValueKey('auth.app'), child: child),
        };
        final reduce = MediaQuery.of(context).disableAnimations;
        return AnimatedSwitcher(duration: reduce ? Duration.zero : BWMotion.standard.duration, child: page);
      },
    );
  }
}

/// The splash, and the call that reopens the session.
class _Restoring extends StatefulWidget {
  const _Restoring();

  @override
  State<_Restoring> createState() => _RestoringState();
}

class _RestoringState extends State<_Restoring> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(AppScope.of(context).auth.restore());
    });
  }

  @override
  Widget build(BuildContext context) => const SplashView();
}

/// A navigator of its own for the screens before the app, so the system back button walks back through them and
/// the whole stack goes when someone signs in.
class _Stack extends StatefulWidget {
  const _Stack({super.key, required this.first});
  final Widget first;

  @override
  State<_Stack> createState() => _StackState();
}

class _StackState extends State<_Stack> {
  final _navigator = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) => NavigatorPopHandler(
    onPopWithResult: (_) => _navigator.currentState?.maybePop(),
    child: Navigator(
      key: _navigator,
      onGenerateRoute: (settings) => MaterialPageRoute<void>(builder: (_) => widget.first, settings: settings),
    ),
  );
}

/// Screen 01: the mark and a spinner while the session reopens. No controls.
class SplashView extends StatelessWidget {
  /// The splash.
  const SplashView({super.key});

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return Semantics(
      label: '${AppConstants.displayName}, loading',
      excludeSemantics: true,
      child: ColoredBox(
        color: bw.surface,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: BWMetrics.s4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const BrandMark(width: Layout.splashMark),
                const SizedBox(height: BWMetrics.s4),
                CircularProgressIndicator(color: bw.tint),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The LIGOWSKY logo (name and tagline included), at most [width] wide; the dark variant in dark mode.
class BrandMark extends StatelessWidget {
  /// The logo.
  const BrandMark({super.key, this.width = Layout.brandMark});

  /// Widest it grows.
  final double width;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      header: true,
      label: AppConstants.displayName,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: Image.asset(
          dark ? 'assets/brand/ligowsky-logo-dark.png' : 'assets/brand/ligowsky-logo.png',
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}

/// Sign in with Apple and Google: the buttons only, for review, in a debug build (Swift: `SocialSignIn`, `#if DEBUG`).
/// Signing in with them needs the server, so the real flow comes in release 2.
abstract final class SocialSignIn {
  /// Drawn only in a debug build: `kDebugMode` is false in a release build, so the buttons are compiled out.
  static const isShown = kDebugMode;
}

/// The Athlete | Coach choice and the invitation code on Profile: drawn only in a debug build, like [SocialSignIn].
/// A coach code cannot be approved before the server exists, so in a release build every account is an athlete
/// account (App Store guideline 2.1, no feature that cannot work; ADR-032).
abstract final class RoleChoice {
  /// A test's answer in place of the build's.
  @visibleForTesting
  static bool? debugOverride;

  /// Whether the Role card and the "Coach pending" pill are drawn.
  static bool get isShown => debugOverride ?? kDebugMode;
}

/// The optional account's screens over the app (ADR-032), opened from Settings → Account: Sign in first, with
/// "Continue without an account", which closes them; after a sign-in or a new account the Profile page, and Save
/// or Skip closes them too.
class AccountFlow extends StatefulWidget {
  /// The flow.
  const AccountFlow({super.key});

  /// Opens the flow over everything.
  static Future<void> open(BuildContext context) => Navigator.of(
    context,
    rootNavigator: true,
  ).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => const AccountFlow()));

  @override
  State<AccountFlow> createState() => _AccountFlowState();
}

class _AccountFlowState extends State<AccountFlow> {
  bool _closing = false;

  void _close() {
    if (_closing || !mounted) return;
    _closing = true;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final bw = BW.of(context);
    return Material(
      color: bw.surface,
      child: SafeArea(
        child: ListenableBuilder(
          listenable: app.auth,
          builder: (context, _) {
            final auth = app.auth;
            if (auth.state is AuthSignedIn && !auth.profileFirst) {
              // signed in and the Profile page left: back to Settings
              WidgetsBinding.instance.addPostFrameCallback((_) => _close());
              return const SizedBox.expand();
            }
            return switch (auth.state) {
              AuthSignedIn() => const _Stack(key: ValueKey('account.profile'), first: ProfileScreen(firstRun: true)),
              _ => _Stack(
                key: const ValueKey('account.signedOut'),
                first: SignInScreen(onGuest: _close),
              ),
            };
          },
        ),
      ),
    );
  }
}

/// "or", then Continue with Apple and Continue with Google. A tap says the option comes later; nothing is sent.
class _SocialSignInButtons extends StatefulWidget {
  const _SocialSignInButtons();

  @override
  State<_SocialSignInButtons> createState() => _SocialSignInButtonsState();
}

class _SocialSignInButtonsState extends State<_SocialSignInButtons> {
  String? _note;

  Widget _button(String title, String id, IconData icon) => BWSecondaryButton(
    key: ValueKey(id),
    label: title,
    icon: icon,
    onPressed: () =>
        setState(() => _note = '${title.replaceFirst('Continue with ', 'Sign in with ')} is not available.'),
  );

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Row(
            children: [
              Expanded(
                child: Divider(color: bw.border, thickness: BWMetrics.borderRule),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: BWMetrics.s3),
                child: Text('or', style: BWFont.secondary.copyWith(color: bw.textSecondary)),
              ),
              Expanded(
                child: Divider(color: bw.border, thickness: BWMetrics.borderRule),
              ),
            ],
          ),
        ),
        Layout.gapSmall,
        _button('Continue with Apple', 'signin.apple', Icons.phone_iphone),
        const SizedBox(height: BWMetrics.s3),
        _button('Continue with Google', 'signin.google', Icons.public),
        if (_note != null) ...[Layout.gapSmall, MessageLine(note: _note)],
      ],
    );
  }
}

/// The page every auth screen sits on: a centred column on a tablet, the gutter on a phone.
class AuthPage extends StatelessWidget {
  /// A page of [children].
  const AuthPage({super.key, required this.children});

  /// Top to bottom.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    color: BW.of(context).surface,
    child: SafeArea(
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.all(BWMetrics.gutter),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Layout.authMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, c) in children.indexed) ...[if (i > 0) Layout.gap, c],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// A text field inside a [LabeledField], with the screen reader label on the field itself.
class AuthField extends StatelessWidget {
  /// A field.
  const AuthField({
    super.key,
    required this.label,
    required this.placeholder,
    required this.controller,
    this.keyboard = TextInputType.text,
    this.capitalization = TextCapitalization.none,
    this.autofill = const [],
    this.action = TextInputAction.next,
    this.onSubmitted,
    this.obscure = false,
    this.lines = 1,
    this.formatters = const [],
  });

  /// What a screen reader says.
  final String label;

  /// Shown while empty.
  final String placeholder;

  /// The text.
  final TextEditingController controller;

  /// The keyboard.
  final TextInputType keyboard;

  /// What may be typed (the digits of a mobile number).
  final List<TextInputFormatter> formatters;

  /// Capitals.
  final TextCapitalization capitalization;

  /// Autofill hints (the password manager).
  final List<String> autofill;

  /// The keyboard's action key.
  final TextInputAction action;

  /// The action key was pressed.
  final ValueChanged<String>? onSubmitted;

  /// A password.
  final bool obscure;

  /// Most lines.
  final int lines;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return Semantics(
      label: label,
      child: TextField(
        controller: controller,
        keyboardType: lines > 1 ? TextInputType.multiline : keyboard,
        textCapitalization: capitalization,
        autocorrect: false,
        enableSuggestions: !obscure && keyboard != TextInputType.emailAddress,
        obscureText: obscure,
        autofillHints: autofill,
        inputFormatters: formatters,
        textInputAction: lines > 1 ? TextInputAction.newline : action,
        onSubmitted: onSubmitted,
        minLines: 1,
        maxLines: obscure ? 1 : lines,
        style: BWFont.body.copyWith(color: bw.text),
        cursorColor: bw.tint,
        decoration: InputDecoration(
          isCollapsed: true,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: BWMetrics.s3),
          hintText: placeholder,
          hintStyle: BWFont.body.copyWith(color: bw.textMuted),
        ),
      ),
    );
  }
}

/// The country of the mobile number: the flag and the calling code ("+91"); a tap opens the list of countries.
class DialCodePicker extends StatelessWidget {
  /// A picker with the ISO code [selection] chosen.
  const DialCodePicker({super.key, required this.selection, required this.onChanged});

  /// ISO 3166-1 alpha-2 ("IN").
  final String selection;

  /// Called with the picked country's code.
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final dial = Countries.dialCode(selection) ?? '';
    return PopupMenuButton<String>(
      tooltip: '',
      padding: EdgeInsets.zero,
      initialValue: selection,
      onSelected: onChanged,
      itemBuilder: (context) => [
        for (final c in Countries.dialing)
          PopupMenuItem<String>(
            key: ValueKey('dial.${c.code}'),
            value: c.code,
            child: Text(
              '${Countries.flag(c.code)}  ${c.name} (+${Countries.dialCode(c.code)})',
              style: BWFont.body.copyWith(color: bw.text),
            ),
          ),
      ],
      child: Semantics(
        button: true,
        label: 'Country code',
        value: '${Countries.name(selection)}, plus $dial',
        excludeSemantics: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: BWMetrics.minTapTarget, minWidth: BWMetrics.minTapTarget),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${Countries.flag(selection)} +$dial', style: BWFont.body.copyWith(color: bw.tint)),
              const SizedBox(width: BWMetrics.s1),
              Icon(Icons.unfold_more, color: bw.tint, size: BWMetrics.s5),
            ],
          ),
        ),
      ),
    );
  }
}

/// Digits only, as many as a mobile number of the country has; a leading 0 (the national prefix) does not count.
class MobileDigitsFormatter extends TextInputFormatter {
  /// At most [max] digits after any leading 0.
  const MobileDigitsFormatter(this.max);

  /// Most digits of the number.
  final int max;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp('[^0-9]'), '');
    final zeros = digits.length - digits.replaceFirst(RegExp('^0+'), '').length;
    final kept = digits.length > max + zeros ? digits.substring(0, max + zeros) : digits;
    if (kept == newValue.text) return newValue;
    return TextEditingValue(
      text: kept,
      selection: TextSelection.collapsed(offset: kept.length),
    );
  }
}

/// The light / dark choice as a switch (Sign in, the first screen). Saved with the settings, so it stays.
class ThemeSwitch extends StatelessWidget {
  /// The switch.
  const ThemeSwitch({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => SettingSwitch(
        key: const ValueKey('signin.darkTheme'),
        title: 'Dark theme',
        value: app.settings.darkTheme,
        onChanged: (v) => app.update((s) => s.darkTheme = v),
      ),
    );
  }
}

/// A password field with a show / hide eye; a full touch target on the eye.
class PasswordField extends StatefulWidget {
  /// A password field.
  const PasswordField({
    super.key,
    required this.label,
    required this.placeholder,
    required this.controller,
    this.newPassword = false,
    this.action = TextInputAction.next,
    this.onSubmitted,
  });

  /// What a screen reader says.
  final String label;

  /// Shown while empty.
  final String placeholder;

  /// The text.
  final TextEditingController controller;

  /// A new password (the password manager offers to make one).
  final bool newPassword;

  /// The keyboard's action key.
  final TextInputAction action;

  /// The action key was pressed.
  final ValueChanged<String>? onSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _shown = false;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return Row(
      children: [
        Expanded(
          child: AuthField(
            label: widget.label,
            placeholder: widget.placeholder,
            controller: widget.controller,
            obscure: !_shown,
            keyboard: TextInputType.visiblePassword,
            autofill: [widget.newPassword ? AutofillHints.newPassword : AutofillHints.password],
            action: widget.action,
            onSubmitted: widget.onSubmitted,
          ),
        ),
        BWPressable(
          key: ValueKey('${widget.label}.eye'),
          semanticLabel: _shown ? 'Hide password' : 'Show password',
          onPressed: () => setState(() => _shown = !_shown),
          builder: (context, pressed) => Icon(
            _shown ? Icons.visibility_off_outlined : Icons.visibility_outlined,
            color: bw.textMuted,
            size: BWMetrics.s5,
          ),
        ),
      ],
    );
  }
}

/// A full-width primary button with a spinner while the request runs.
class BusyButton extends StatelessWidget {
  /// A button titled [label].
  const BusyButton({super.key, required this.label, required this.busy, required this.onPressed});

  /// The text.
  final String label;

  /// A request runs: the button is disabled and spins.
  final bool busy;

  /// Called on tap.
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    if (!busy) return BWPrimaryButton(label: label, onPressed: onPressed);
    return Stack(
      alignment: Alignment.center,
      children: [
        BWPrimaryButton(label: label, onPressed: null),
        const Positioned(
          left: BWMetrics.s4,
          child: SizedBox.square(
            dimension: BWMetrics.s5,
            child: CircularProgressIndicator(color: BW.onAccent, strokeWidth: BWMetrics.rule),
          ),
        ),
      ],
    );
  }
}

/// A text link a full touch target high.
class TextLink extends StatelessWidget {
  /// A link titled [label].
  const TextLink({super.key, required this.label, required this.onPressed, this.small = false});

  /// The text.
  final String label;

  /// Called on tap.
  final VoidCallback onPressed;

  /// The note size (the legal links).
  final bool small;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return BWPressable(
      semanticLabel: label,
      onPressed: onPressed,
      builder: (context, pressed) => BWPressEffect(
        pressed: pressed,
        fades: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: BWMetrics.s2),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: (small ? BWFont.note : BWFont.secondary).copyWith(color: bw.tint, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}

/// Says where the account lives while there is no server.
class LocalOnlyNote extends StatelessWidget {
  /// The note.
  const LocalOnlyNote({super.key});

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // a filled lock in the tint, a step larger: the outlined phone-with-lock in the muted note colour was too faint
        // to see (owner, 11 Dec 2026)
        ExcludeSemantics(
          child: Icon(Icons.lock, color: bw.tint, size: BWMetrics.s5),
        ),
        const SizedBox(width: BWMetrics.s2),
        Expanded(
          child: Text(
            'Your account stays on this device. Nothing is sent to a server.',
            style: BWFont.note.copyWith(color: bw.textMuted),
          ),
        ),
      ],
    );
  }
}

/// Privacy policy, Terms of service and Disclaimer.
class LegalLinks extends StatelessWidget {
  /// The three links.
  const LegalLinks({super.key});

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: BWMetrics.s4,
    children: [
      TextLink(
        label: 'Privacy policy',
        small: true,
        onPressed: () => unawaited(showLegal(context, LegalDocument.privacy)),
      ),
      TextLink(
        label: 'Terms of service',
        small: true,
        onPressed: () => unawaited(showLegal(context, LegalDocument.terms)),
      ),
      TextLink(
        key: const ValueKey('legal.disclaimer'),
        label: 'Disclaimer',
        small: true,
        onPressed: () => unawaited(showLegal(context, LegalDocument.disclaimer)),
      ),
    ],
  );
}

// MARK: Sign in

/// Screen 02.
class SignInScreen extends StatefulWidget {
  /// The screen. With [onGuest] it offers "Continue without an account" (the account flow of Settings).
  const SignInScreen({super.key, this.onGuest});

  /// Called by "Continue without an account"; null in the demo gate, which has no way round.
  final VoidCallback? onGuest;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _email = TextEditingController(), _password = TextEditingController();
  final _passwordFocus = FocusNode();
  DisplayError? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final e = await AppScope.of(context).auth.signIn(email: _email.text, password: _password.text);
    if (mounted) setState(() => _error = e);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return AutofillGroup(
      child: AuthPage(
        children: [
          const Padding(
            padding: EdgeInsets.only(top: BWMetrics.s8, bottom: BWMetrics.s2),
            child: Center(child: BrandMark()),
          ),
          BWCard(
            child: ListenableBuilder(
              listenable: app.auth,
              builder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LabeledField(
                    'Email',
                    child: AuthField(
                      key: const ValueKey('signin.email'),
                      label: 'Email',
                      placeholder: 'name@example.com',
                      controller: _email,
                      keyboard: TextInputType.emailAddress,
                      autofill: const [AutofillHints.email, AutofillHints.username],
                      onSubmitted: (_) => _passwordFocus.requestFocus(),
                    ),
                  ),
                  Layout.gapSmall,
                  LabeledField(
                    'Password',
                    child: Focus(
                      focusNode: _passwordFocus,
                      skipTraversal: true,
                      child: PasswordField(
                        key: const ValueKey('signin.password'),
                        label: 'Password',
                        placeholder: 'Password',
                        controller: _password,
                        action: TextInputAction.go,
                        onSubmitted: (_) => unawaited(_submit()),
                      ),
                    ),
                  ),
                  if (_error != null) ...[Layout.gapSmall, MessageLine(error: _error)],
                  Layout.gapSmall,
                  BusyButton(
                    key: const ValueKey('signin.submit'),
                    label: 'Sign in',
                    busy: app.auth.busy,
                    onPressed: () => unawaited(_submit()),
                  ),
                  TextLink(
                    key: const ValueKey('signin.forgot'),
                    label: 'Forgot password?',
                    onPressed: () => unawaited(_showForgot(context, _email.text)),
                  ),
                ],
              ),
            ),
          ),
          const BWCard(child: ThemeSwitch()),
          if (SocialSignIn.isShown) const _SocialSignInButtons(),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BWSecondaryButton(
                key: const ValueKey('signin.create'),
                label: 'Create account',
                onPressed: () => unawaited(
                  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CreateAccountScreen())),
                ),
              ),
              if (widget.onGuest != null)
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: BWMetrics.minTapTarget),
                  child: TextLink(
                    key: const ValueKey('signin.guest'),
                    label: 'Continue without an account',
                    onPressed: widget.onGuest!,
                  ),
                ),
            ],
          ),
          const LocalOnlyNote(),
          const LegalLinks(),
        ],
      ),
    );
  }
}

// MARK: Create account

/// The mobile number in two fields: the country (flag and calling code), then the number itself, as long as a mobile
/// number of that country is. One under the other when the text is large.
class _MobileFields extends StatelessWidget {
  const _MobileFields({required this.country, required this.controller, required this.onCountry});

  final String country;
  final TextEditingController controller;
  final ValueChanged<String> onCountry;

  @override
  Widget build(BuildContext context) {
    final digits = Countries.mobileDigits(country);
    final code = LabeledField(
      'Country',
      child: DialCodePicker(key: const ValueKey('register.mobileCountry'), selection: country, onChanged: onCountry),
    );
    final number = LabeledField(
      'Mobile number',
      child: AuthField(
        key: const ValueKey('register.mobile'),
        label: 'Mobile number',
        placeholder: Countries.mobileDigitsText(country),
        controller: controller,
        keyboard: TextInputType.phone,
        autofill: const [AutofillHints.telephoneNumberNational],
        formatters: [MobileDigitsFormatter(digits.max)],
      ),
    );
    if (MediaQuery.textScalerOf(context).scale(1) > ButtonRow.stacksFrom) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [code, Layout.gapSmall, number]);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IntrinsicWidth(child: code),
        const SizedBox(width: BWMetrics.s3),
        Expanded(child: number),
      ],
    );
  }
}

/// Screen 03.
class CreateAccountScreen extends StatefulWidget {
  /// The screen.
  const CreateAccountScreen({super.key});

  @override
  State<CreateAccountScreen> createState() => _CreateAccountScreenState();
}

class _CreateAccountScreenState extends State<CreateAccountScreen> {
  final _name = TextEditingController(),
      _email = TextEditingController(),
      _mobile = TextEditingController(),
      _password = TextEditingController(),
      _confirm = TextEditingController();
  bool _terms = false;
  DisplayError? _error;

  /// The country of the mobile number: the phone's own region, India when the phone names none with a code.
  late String _mobileCountry = () {
    final region = WidgetsBinding.instance.platformDispatcher.locale.countryCode ?? '';
    return Countries.dialCode(region) == null ? 'IN' : region;
  }();

  @override
  void dispose() {
    for (final c in [_name, _email, _mobile, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Registration get _form => Registration()
    ..fullName = _name.text
    ..email = _email.text
    ..mobile = AuthRules.internationalMobile(country: _mobileCountry, national: _mobile.text)
    ..password = _password.text
    ..confirmPassword = _confirm.text
    ..acceptedTerms = _terms;

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final form = _form;
    final mobile = AuthRules.nationalMobileIssue(country: _mobileCountry, national: _mobile.text);
    // the country's own rule speaks for the number, in place of the general "start with + and the country code"
    final issues = [?mobile, ...AuthRules.issues(form).where((issue) => issue != AuthProblem.invalidMobile)];
    if (issues.isNotEmpty) {
      setState(() => _error = DisplayError.any(issues.first));
      return;
    }
    final e = await AppScope.of(context).auth.register(form);
    if (mounted) setState(() => _error = e);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final bw = BW.of(context);
    return AutofillGroup(
      child: AuthPage(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(header: true, child: const BWDisplayText('Create account', style: BWTextSize.title)),
              const SizedBox(height: BWMetrics.s1),
              Text('Fields marked * are required.', style: BWFont.secondary.copyWith(color: bw.textSecondary)),
            ],
          ),
          BWCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const BWSectionLabel('Your details'),
                Layout.gapSmall,
                LabeledField(
                  'Full name *',
                  child: AuthField(
                    key: const ValueKey('register.name'),
                    label: 'Full name, required',
                    placeholder: 'First and last name',
                    controller: _name,
                    capitalization: TextCapitalization.words,
                    autofill: const [AutofillHints.name],
                  ),
                ),
                Layout.gapSmall,
                LabeledField(
                  'Email *',
                  child: AuthField(
                    key: const ValueKey('register.email'),
                    label: 'Email, required',
                    placeholder: 'name@example.com',
                    controller: _email,
                    keyboard: TextInputType.emailAddress,
                    autofill: const [AutofillHints.email],
                  ),
                ),
                Layout.gapSmall,
                _MobileFields(
                  country: _mobileCountry,
                  controller: _mobile,
                  onCountry: (code) => setState(() => _mobileCountry = code),
                ),
                Layout.gapSmall,
                Text(
                  '${Countries.name(_mobileCountry)}: ${Countries.mobileDigitsText(_mobileCountry)}.',
                  style: BWFont.note.copyWith(color: bw.textMuted),
                ),
              ],
            ),
          ),
          BWCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const BWSectionLabel('Password'),
                Layout.gapSmall,
                LabeledField(
                  'Password *',
                  child: PasswordField(
                    key: const ValueKey('register.password'),
                    label: 'Password, required',
                    placeholder: 'At least ${AuthRules.minimumPasswordLength} characters',
                    controller: _password,
                    newPassword: true,
                  ),
                ),
                Layout.gapSmall,
                LabeledField(
                  'Confirm password *',
                  child: PasswordField(
                    key: const ValueKey('register.confirm'),
                    label: 'Confirm password, required',
                    placeholder: 'Type it again',
                    controller: _confirm,
                    newPassword: true,
                    action: TextInputAction.done,
                  ),
                ),
                Layout.gapSmall,
                Text(
                  'At least ${AuthRules.minimumPasswordLength} characters, with a letter and a number.',
                  style: BWFont.note.copyWith(color: bw.textMuted),
                ),
              ],
            ),
          ),
          BWCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SettingSwitch(
                  key: const ValueKey('register.terms'),
                  title: 'I accept the Terms of service and the Privacy policy. *',
                  value: _terms,
                  onChanged: (v) => setState(() => _terms = v),
                ),
                const LegalLinks(),
              ],
            ),
          ),
          if (_error != null) MessageLine(error: _error),
          ListenableBuilder(
            listenable: app.auth,
            builder: (context, _) => BusyButton(
              key: const ValueKey('register.submit'),
              label: 'Create account',
              busy: app.auth.busy,
              onPressed: () => unawaited(_submit()),
            ),
          ),
          TextLink(label: 'Back to sign in', onPressed: () => Navigator.of(context).maybePop()),
          const LocalOnlyNote(),
        ],
      ),
    );
  }
}

/// A switch with its title, one node for the screen reader with the switch's own toggle action.
class SettingSwitch extends StatelessWidget {
  /// A switch titled [title].
  const SettingSwitch({super.key, required this.title, required this.value, required this.onChanged});

  /// The text.
  final String title;

  /// On or off.
  final bool value;

  /// Called with the new value.
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return MergeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: BWMetrics.minTapTarget),
        child: InkWell(
          onTap: () => onChanged(!value),
          borderRadius: BorderRadius.circular(BWMetrics.radiusMD),
          child: Row(
            children: [
              Expanded(
                child: Text(title, style: BWFont.body.copyWith(color: bw.text)),
              ),
              const SizedBox(width: BWMetrics.s2),
              Switch(
                value: value,
                onChanged: onChanged,
                activeTrackColor: BW.accentFill,
                activeThumbColor: BW.onAccent,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// MARK: Forgot password

Future<void> _showForgot(BuildContext context, String email) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: BW.of(context).surface,
  builder: (_) => _ForgotPasswordSheet(email: email),
);

/// With no server there is no reset email. The sign-in can be removed from this phone so a new account can be made;
/// rounds stay.
class _ForgotPasswordSheet extends StatefulWidget {
  const _ForgotPasswordSheet({required this.email});
  final String email;

  @override
  State<_ForgotPasswordSheet> createState() => _ForgotPasswordSheetState();
}

class _ForgotPasswordSheetState extends State<_ForgotPasswordSheet> {
  late final _email = TextEditingController(text: widget.email);
  DisplayError? _error;
  bool _done = false;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _reset() async {
    setState(() => _busy = true);
    final e = await AppScope.of(context).auth.resetOnDevice(_email.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = e;
      _done = e == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: AuthPage(
        children: [
          Row(
            children: [
              Expanded(child: Semantics(header: true, child: const BWDisplayText('Reset your sign-in'))),
              TextLink(label: 'Cancel', onPressed: () => Navigator.of(context).pop()),
            ],
          ),
          Text(
            '${AppConstants.displayName} has no server, so there is no reset email. You can remove the sign-in for '
            'this email from this device and create the account again. Your rounds, settings and recordings stay.',
            style: BWFont.secondary.copyWith(color: bw.textSecondary),
          ),
          LabeledField(
            'Email',
            child: ValueListenableBuilder(
              valueListenable: _email,
              builder: (context, _, _) => AuthField(
                key: const ValueKey('forgot.email'),
                label: 'Email',
                placeholder: 'name@example.com',
                controller: _email,
                keyboard: TextInputType.emailAddress,
                action: TextInputAction.done,
              ),
            ),
          ),
          if (_done)
            Semantics(
              liveRegion: true,
              child: Container(
                padding: const EdgeInsets.all(BWMetrics.s3),
                decoration: BoxDecoration(
                  color: bw.success.background,
                  borderRadius: BorderRadius.circular(BWMetrics.radiusMD),
                ),
                child: Text(
                  'The sign-in was removed. Create the account again to continue.',
                  style: BWFont.secondary.copyWith(color: bw.success.foreground),
                ),
              ),
            ),
          if (_error != null) MessageLine(error: _error),
          if (_done)
            BWPrimaryButton(label: 'Done', onPressed: () => Navigator.of(context).pop())
          else
            ValueListenableBuilder(
              valueListenable: _email,
              builder: (context, value, _) => BWDestructiveButton(
                key: const ValueKey('forgot.reset'),
                label: 'Reset on this device',
                onPressed: _busy || AuthRules.cleanEmail(value.text).isEmpty ? null : () => unawaited(_reset()),
              ),
            ),
        ],
      ),
    );
  }
}

// MARK: Legal

/// The privacy policy and the terms, as in Swift with Android's words for the phone and its keystore, and the
/// disclaimer (ADR-034), whose words are in `disclaimer.dart`.
enum LegalDocument {
  /// Privacy policy.
  privacy('Privacy policy'),

  /// Terms of service.
  terms('Terms of service'),

  /// Disclaimer.
  disclaimer('Disclaimer');

  const LegalDocument(this.title);

  /// The heading.
  final String title;

  /// The page in parts. Only the disclaimer has headings; the other two are one part without one.
  List<LegalSection> get sections => this == disclaimer ? Disclaimer.sections : [LegalSection(null, paragraphs)];

  /// The text.
  List<String> get paragraphs => switch (this) {
    disclaimer => [for (final s in Disclaimer.sections) ...s.paragraphs],
    privacy => [
      ('${AppConstants.displayName} keeps everything on your phone or tablet. There is no server, no analytics and no '
          'advertising. Nothing you enter is sent to us or to anyone else.'),
      ('No account is needed. The app opens without one, and a name and photo for your scorecard are optional '
          '(Settings → Profile).'),
      ('Account (optional): your name, email and mobile number are stored on this device only. Your password is never '
          'stored; only a salted hash is kept in the device Keystore, which is not synced or backed up to other '
          'devices.'),
      ('Athlete details (all optional, with an account): country, date of birth, shooter category, national shooter '
          'ID, ISSF ID, arms license number and type, weapon type, make, model and manufacturing details (which may '
          'include a serial number). They are stored on this device only and are never uploaded.'),
      'Rounds and settings stay on the device and leave it only when you share or export a file yourself. The app does not save audio.',
      ('Microphone: used only while the shot timer runs. Location: used only for the optional weather fill; the '
          'rounded position is sent once to Open-Meteo and not stored.'),
      ('Deleting: Settings → Account → Delete account removes the account and its details from this device. Settings '
          '→ Erase all data removes everything the app has stored. Deleting the app does the same.'),
      'Questions: ligowskylab@meyyairivan.com',
    ],
    terms => [
      ('${AppConstants.displayName} is a training tool for Olympic Trap. Scores and times recorded in the app are not '
          'official results.'),
      'You are responsible for the safe handling of firearms and for following the rules of your range and federation.',
      'Your data stays on your device. You can export or delete it at any time.',
      ('Termination: you may stop using the app at any time by deleting your account, erasing the data or '
          'deleting the app. There is no fee or notice period, because nothing is sold. Your rounds and account are'
          ' kept on your device, so there is no data for us to return. We may modify, suspend or discontinue the '
          'app or any feature as the platform develops (Disclaimer, section 6). The Disclaimer, including its '
          'acknowledgement, continues to apply to your earlier use of the app.'),
      'Questions: ligowskylab@meyyairivan.com',
    ],
  };
}

/// Opens the legal page [d] as a bottom sheet. Also called from Settings → About (the disclaimer).
Future<void> showLegal(BuildContext context, LegalDocument d) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: BW.of(context).surface,
  builder: (context) {
    final bw = BW.of(context);
    return AuthPage(
      children: [
        Row(
          children: [
            Expanded(child: Semantics(header: true, child: BWDisplayText(d.title))),
            TextLink(key: const ValueKey('legal.done'), label: 'Done', onPressed: () => Navigator.of(context).pop()),
          ],
        ),
        for (final s in d.sections) ...[
          if (s.title case final title?)
            Semantics(
              header: true,
              child: Text(title, style: BWFont.subheading.copyWith(color: bw.text)),
            ),
          for (final p in s.paragraphs) Text(p, style: BWFont.body.copyWith(color: bw.text)),
        ],
      ],
    );
  },
);

// MARK: Profile

/// The round avatar: the photo when there is one, the initials on the brand fill otherwise.
class AvatarView extends StatelessWidget {
  /// An avatar [size] wide.
  const AvatarView({super.key, required this.photo, required this.initials, this.size = Layout.avatar});

  /// The stored picture, or null.
  final Uint8List? photo;

  /// Up to two letters.
  final String initials;

  /// The diameter.
  final double size;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final p = photo;
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: BW.accentFill,
        border: Border.all(color: bw.glassBorder, width: BWMetrics.borderRule),
      ),
      alignment: Alignment.center,
      child: p != null
          ? Image.memory(p, width: size, height: size, fit: BoxFit.cover, gaplessPlayback: true)
          : BWFixedText(initials, style: BWFont.display(BWTextSize.title3).copyWith(color: BW.onAccent)),
    );
  }
}

/// The Profile page: photo, greeting, name and role on top, then Role and the details. Opens first after Sign in or
/// Create account ([firstRun]), and from Settings → Account → Profile. Everything on it is optional; Skip goes Home.
class ProfileScreen extends StatefulWidget {
  /// The page.
  const ProfileScreen({super.key, this.firstRun = false});

  /// Right after Sign in or Create account: Save and continue, and Skip for now.
  final bool firstRun;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  RoleDetails _details = RoleDetails();
  DisplayError? _error;
  Uint8List? _photo;
  final Map<String, TextEditingController> _text = {};
  bool _started = false;

  TextEditingController _field(String key, String value) =>
      _text.putIfAbsent(key, () => TextEditingController(text: value));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final app = AppScope.of(context);
    final a = app.auth.account;
    if (a != null) {
      _details = RoleDetails.forProfilePage(a, roleChoice: RoleChoice.isShown);
      // one photo for the app: the profile's, which Settings and Home show (ADR-021)
      _photo = app.profilePhoto;
    }
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _readText() {
    String t(String k) => _text[k]?.text ?? '';
    _details
      ..invitationCode = t('code')
      ..shooterCategoryOther = t('categoryOther')
      ..nationalShooterID = t('nationalID')
      ..issfID = t('issfID')
      ..armsLicenseNumber = t('licenseNumber')
      ..armsLicenseType = t('licenseType')
      ..weaponType = t('weaponType')
      ..weaponModel = t('weaponModel')
      ..weaponMake = t('weaponMake')
      ..weaponMfgDetails = t('weaponMfg');
  }

  Future<void> _pickPhoto() async {
    final app = AppScope.of(context);
    final photos = app.photos;
    if (app.auth.account == null || photos == null) return;
    try {
      final picked = await app.photoPicker.pickPhoto(maxBytes: ProfilePhotos.maxBytes);
      if (picked == null) return;
      if (picked.tooLarge) throw ProfilePhotoProblem.notAnImage;
      final saved = await photos.save(picked.bytes, AppModel.profilePhotoID);
      if (!mounted) return;
      setState(() {
        _photo = saved;
        _error = null;
      });
      app.profileChanged(); // Home and Settings show the new photo
    } on Object catch (e) {
      if (mounted) setState(() => _error = DisplayError.any(e, fallback: ProfilePhotoProblem.notAnImage.message));
    }
  }

  void _removePhoto() {
    final app = AppScope.of(context);
    if (app.auth.account == null) return;
    app.photos?.remove(AppModel.profilePhotoID);
    setState(() => _photo = null);
    app.profileChanged();
  }

  Future<void> _save() async {
    _readText();
    final issues = AuthRules.roleIssues(_details);
    if (issues.isNotEmpty) {
      setState(() => _error = DisplayError.any(issues.first));
      return;
    }
    final app = AppScope.of(context);
    final e = await app.auth.updateRole(_details);
    if (!mounted) return;
    setState(() => _error = e);
    if (e != null) return;
    // Weapon make and model become the Gun that fills new rounds (Settings → Shooter)
    final gun = app.auth.account?.gunLine;
    if (gun != null) app.update((s) => s.profile.weapon = gun);
    if (widget.firstRun) {
      app.auth.finishProfile();
    } else {
      await Navigator.of(context).maybePop();
    }
  }

  Widget _textField(String key, String label, String placeholder, String value, {bool words = false, int lines = 1}) =>
      LabeledField(
        label,
        child: AuthField(
          key: ValueKey('profile.$key'),
          label: label.replaceAll(' *', ', required'),
          placeholder: placeholder,
          controller: _field(key, value),
          capitalization: words ? TextCapitalization.words : TextCapitalization.characters,
          lines: lines,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final bw = BW.of(context);
    final d = _details;
    Widget hint(String s) => Text(s, style: BWFont.note.copyWith(color: bw.textMuted));
    return Material(
      color: bw.surface,
      child: ListenableBuilder(
        listenable: app.auth,
        builder: (context, _) => ScreenScroll(
          title: 'Profile',
          children: [
            if (!widget.firstRun)
              Align(
                alignment: Alignment.centerLeft,
                child: BWSecondaryButton(
                  key: const ValueKey('profile.back'),
                  label: 'Settings',
                  icon: Icons.arrow_back,
                  onPressed: () => unawaited(Navigator.of(context).maybePop()),
                ),
              ),
            _profileCard(app),
            if (_error != null) MessageLine(error: _error),
            if (RoleChoice.isShown)
              BWCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const BWSectionLabel('Role'),
                    Layout.gapSmall,
                    SegmentedRole(
                      coach: d.wantsCoachRole,
                      onChanged: (v) => setState(() {
                        _readText();
                        d.wantsCoachRole = v;
                      }),
                    ),
                    Layout.gapSmall,
                    _textField(
                      'code',
                      d.wantsCoachRole ? 'Invitation code *' : 'Invitation code',
                      'From your club or organisation',
                      d.invitationCode,
                    ),
                    Layout.gapSmall,
                    hint(
                      d.wantsCoachRole
                          ? 'Coach access starts once your organisation approves the code. Until then the account works '
                                'as an athlete account.'
                          : 'Optional. Links you to a club or coach once approved.',
                    ),
                  ],
                ),
              ),
            if (d.wantsCoachRole) ...[
              BWCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const BWSectionLabel('Coach details'),
                    Layout.gapSmall,
                    LabeledField(
                      'Coach class',
                      child: FieldPicker<CoachClass?>(
                        'Coach class',
                        key: const ValueKey('coach.class'),
                        selection: d.coachClass,
                        options: [(null, 'Not set'), for (final c in CoachClass.values) (c, c.title)],
                        onChanged: (v) => setState(() => d.coachClass = v),
                      ),
                    ),
                    if (d.coachClass == CoachClass.certified) ...[
                      Layout.gapSmall,
                      LabeledField(
                        'Certification',
                        child: FieldPicker<CoachCertification?>(
                          'Certification',
                          key: const ValueKey('coach.certification'),
                          selection: d.coachCertification,
                          options: [(null, 'Not set'), for (final c in CoachCertification.values) (c, c.title)],
                          onChanged: (v) => setState(() => d.coachCertification = v),
                        ),
                      ),
                    ],
                    Layout.gapSmall,
                    LabeledField(
                      'Grade',
                      child: FieldPicker<CoachGrade?>(
                        'Grade',
                        key: const ValueKey('coach.grade'),
                        selection: d.coachGrade,
                        options: [(null, 'Not set'), for (final c in CoachGrade.values) (c, c.title)],
                        onChanged: (v) => setState(() => d.coachGrade = v),
                      ),
                    ),
                    Layout.gapSmall,
                    LabeledField(
                      'ISSF Coach',
                      child: FieldPicker<bool?>(
                        'ISSF Coach',
                        key: const ValueKey('coach.issf'),
                        selection: d.issfCoach,
                        options: const [(null, 'Not set'), (true, 'Yes'), (false, 'No')],
                        onChanged: (v) => setState(() => d.issfCoach = v),
                      ),
                    ),
                    Layout.gapSmall,
                    hint('Optional. Certification applies to certified coaches only.'),
                  ],
                ),
              ),
              if (CoachLinks.isShown) const MapAthleteCard(),
            ] else ...[
              BWCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const BWSectionLabel('Athlete details'),
                    Layout.gapSmall,
                    LabeledField(
                      'Shooter category',
                      child: FieldPicker<ShooterCategory?>(
                        'Shooter category',
                        key: const ValueKey('athlete.category'),
                        selection: d.shooterCategory,
                        options: [(null, 'Not set'), for (final c in ShooterCategory.values) (c, c.title)],
                        onChanged: (v) => setState(() {
                          _readText();
                          d.shooterCategory = v;
                        }),
                      ),
                    ),
                    if (d.shooterCategory == ShooterCategory.other) ...[
                      Layout.gapSmall,
                      _textField(
                        'categoryOther',
                        'Category name *',
                        'For example Para, Masters, Ladies',
                        d.shooterCategoryOther,
                        words: true,
                      ),
                    ],
                    Layout.gapSmall,
                    _textField(
                      'nationalID',
                      'Shooter ID (National)',
                      'From your national federation',
                      d.nationalShooterID,
                    ),
                    Layout.gapSmall,
                    _textField('issfID', 'ISSF ID', 'From your ISSF athlete profile', d.issfID),
                    Layout.gapSmall,
                    hint('Optional. Used for competition entries and results.'),
                  ],
                ),
              ),
              BWCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const BWSectionLabel('Arms License details'),
                    Layout.gapSmall,
                    _textField('licenseNumber', 'Arms License no', 'As printed on the license', d.armsLicenseNumber),
                    Layout.gapSmall,
                    _textField(
                      'licenseType',
                      'Type',
                      'For example Sports, Target shooting',
                      d.armsLicenseType,
                      words: true,
                    ),
                    Layout.gapSmall,
                    hint('Optional. Kept on this device only.'),
                  ],
                ),
              ),
              BWCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const BWSectionLabel('Weapon details'),
                    Layout.gapSmall,
                    _textField('weaponType', 'Type', 'For example Over-and-under shotgun', d.weaponType, words: true),
                    Layout.gapSmall,
                    _textField('weaponModel', 'Model', 'For example MX8', d.weaponModel),
                    Layout.gapSmall,
                    _textField('weaponMake', 'Make', 'For example Perazzi', d.weaponMake, words: true),
                    Layout.gapSmall,
                    _textField(
                      'weaponMfg',
                      'Mfg Details',
                      'Year, serial number, country',
                      d.weaponMfgDetails,
                      words: true,
                      lines: 3,
                    ),
                    Layout.gapSmall,
                    hint('Optional. Kept on this device only.'),
                  ],
                ),
              ),
              if (CoachLinks.isShown) const CoachAccessCard(),
            ],
            BWCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const BWSectionLabel('Your details'),
                  Layout.gapSmall,
                  LabeledField(
                    'Country',
                    child: FieldPicker<String>(
                      'Country',
                      key: const ValueKey('role.country'),
                      selection: d.country,
                      options: [('', 'Not set'), for (final c in Countries.all) (c.code, c.name)],
                      onChanged: (v) => setState(() => d.country = v),
                    ),
                  ),
                  Layout.gapSmall,
                  LabeledField('Date of birth', child: _dateOfBirth(context)),
                  Layout.gapSmall,
                  hint('Used for age categories and safeguarding. You must be ${AuthRules.minimumAge} or older.'),
                ],
              ),
            ),
            BusyButton(
              key: const ValueKey('profile.save'),
              label: widget.firstRun ? 'Save and continue' : 'Save',
              busy: app.auth.busy,
              onPressed: () => unawaited(_save()),
            ),
            if (widget.firstRun) ...[
              BWSecondaryButton(
                key: const ValueKey('profile.skip'),
                label: 'Skip for now',
                onPressed: app.auth.finishProfile,
              ),
              hint('Everything here is optional. You can change it later in Settings → Account → Profile.'),
            ],
          ],
        ),
      ),
    );
  }

  Widget _dateOfBirth(BuildContext context) {
    final bw = BW.of(context);
    final dob = _details.dateOfBirth;
    Future<void> pick() async {
      final now = DateTime.now();
      final picked = await showDatePicker(
        context: context,
        initialDate: dob ?? DateTime(now.year - 25, now.month, now.day),
        firstDate: DateTime(now.year - 120),
        lastDate: now,
        helpText: 'Date of birth',
      );
      if (picked != null) setState(() => _details.dateOfBirth = DateTime(picked.year, picked.month, picked.day));
    }

    if (dob == null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TextLink(
          key: const ValueKey('profile.dob.add'),
          label: 'Add date of birth',
          onPressed: () => unawaited(pick()),
        ),
      );
    }
    return Row(
      children: [
        Expanded(
          child: BWPressable(
            key: const ValueKey('profile.dob'),
            semanticLabel: 'Date of birth, ${DateText.day(dob)}',
            semanticHint: 'Change',
            onPressed: () => unawaited(pick()),
            builder: (context, pressed) => Align(
              alignment: Alignment.centerLeft,
              child: Text(DateText.day(dob), style: BWFont.body.copyWith(color: bw.tint)),
            ),
          ),
        ),
        TextLink(
          key: const ValueKey('profile.dob.clear'),
          label: 'Clear',
          onPressed: () => setState(() => _details.dateOfBirth = null),
        ),
      ],
    );
  }

  /// The Home identity card with the photo in place of the initials; tap the photo to choose one.
  Widget _profileCard(AppModel app) {
    final bw = BW.of(context);
    final account = app.auth.account;
    final photo = _photo;
    return BWCard(
      child: Row(
        children: [
          BWPressable(
            key: const ValueKey('profile.photo'),
            semanticLabel: photo == null ? 'Add a profile photo' : 'Change the profile photo',
            onPressed: () => unawaited(_pickPhoto()),
            builder: (context, pressed) => BWPressEffect(
              pressed: pressed,
              child: Stack(
                children: [
                  AvatarView(photo: photo, initials: account?.initials ?? '?', size: Layout.profilePhoto),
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(greeting(DateTime.now()), style: BWFont.secondary.copyWith(color: bw.textSecondary)),
                const SizedBox(height: BWMetrics.s1),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: BWDisplayText(account?.firstName ?? 'Shooter', style: BWTextSize.title, color: bw.text),
                ),
                const SizedBox(height: BWMetrics.s1),
                RolePills(account: account),
                if (photo != null)
                  TextLink(
                    key: const ValueKey('profile.photo.remove'),
                    label: 'Remove photo',
                    small: true,
                    onPressed: _removePhoto,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Good morning", "Good afternoon" or "Good evening".
String greeting(DateTime now) {
  final h = now.toLocal().hour;
  if (h < 12) return 'Good morning';
  if (h < 17) return 'Good afternoon';
  return 'Good evening';
}

/// The role pill and, when one waits, the requested role.
class RolePills extends StatelessWidget {
  /// The pills of [account].
  const RolePills({super.key, required this.account});

  /// Whose.
  final Account? account;

  @override
  Widget build(BuildContext context) {
    final a = account;
    if (a == null) return const SizedBox.shrink();
    final bw = BW.of(context);
    final requested = a.requestedRole;
    return Wrap(
      spacing: BWMetrics.s2,
      runSpacing: BWMetrics.s1,
      children: [
        BWPill(a.role.title, status: BW.accentStatus, uppercase: true),
        if (requested != null && RoleChoice.isShown)
          BWPill('${requested.title} pending', status: bw.warning, dot: true),
      ],
    );
  }
}

/// Athlete or Coach.
class SegmentedRole extends StatelessWidget {
  /// The control.
  const SegmentedRole({super.key, required this.coach, required this.onChanged});

  /// Coach chosen.
  final bool coach;

  /// Called with the new choice.
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedChoice<bool>(
    label: 'Role',
    identifier: 'role.picker',
    options: const [(false, 'Athlete'), (true, 'Coach')],
    selection: coach,
    onChanged: onChanged,
  );
}
