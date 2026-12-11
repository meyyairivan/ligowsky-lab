// The mobile number of Create account as two fields (country with flag and calling code, then the number at the
// country's own length), and the light / dark choice: light by default, a switch on Sign in and in Settings.

import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/app_settings.dart';
import 'package:ligowsky/auth.dart';
import 'package:ligowsky/countries.dart';
import 'package:ligowsky/screens/app_shell.dart';
import 'package:ligowsky/screens/auth_screens.dart';
import 'package:material_ui/material_ui.dart';

import 'a7_screens_test.dart' show a7App, type;
import 'support/pump.dart';

Brightness _theme(WidgetTester tester, String id) => Theme.of(tester.element(control(id))).brightness;

Future<void> _pumpAsThePhoneDoes(WidgetTester tester, Widget app) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(360, 800);
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(app);
  await tester.pumpAndSettle();
}

/// The sign-in gate of ADR-018, which only these tests put in front of the shell (ADR-021).
Widget _gate(Widget shell) => AuthGate(child: shell);

void main() {
  setUpAll(loadFonts);

  group('countries: calling code, flag, mobile number length', () {
    test('India is +91 with 10 digits; the +1 countries have 10', () {
      expect(Countries.dialCode('IN'), '91');
      expect(Countries.mobileDigits('IN'), (min: 10, max: 10));
      expect(Countries.mobileDigitsText('IN'), '10 digits');
      expect(Countries.flag('IN'), '\u{1F1EE}\u{1F1F3}');
      for (final code in ['US', 'CA', 'JM']) {
        expect(Countries.dialCode(code), '1');
        expect(Countries.mobileDigits(code), (min: 10, max: 10), reason: code);
      }
      expect(Countries.mobileDigitsText('DE'), '10 to 11 digits');
    });

    test('every country of the list has a calling code of 1 to 3 digits and a length E.164 allows', () {
      expect(Countries.dialing.length, greaterThan(230));
      for (final c in Countries.dialing) {
        final dial = Countries.dialCode(c.code)!;
        expect(RegExp(r'^[1-9][0-9]{0,2}$').hasMatch(dial), isTrue, reason: c.code);
        final d = Countries.mobileDigits(c.code);
        expect(d.min, lessThanOrEqualTo(d.max), reason: c.code);
        expect(
          dial.length + d.min,
          greaterThanOrEqualTo(8),
          reason: '${c.code}: the stored number is 8 digits or more',
        );
        expect(dial.length + d.max, lessThanOrEqualTo(15), reason: '${c.code}: E.164 is 15 digits at most');
        expect(Countries.flag(c.code).runes.length, 2, reason: c.code);
      }
      expect(Countries.dialCode('BV'), isNull, reason: 'an uninhabited territory has no code of its own');
    });

    test('the number and its country become the stored value; a wrong length is named', () {
      expect(AuthRules.internationalMobile(country: 'IN', national: '98765 43210'), '+919876543210');
      expect(AuthRules.internationalMobile(country: 'GB', national: '07911 123456'), '+447911123456');
      expect(AuthRules.internationalMobile(country: 'IN', national: ''), '');
      expect(AuthRules.isMobile(AuthRules.internationalMobile(country: 'IN', national: '9876543210')), isTrue);
      expect(
        AuthRules.nationalMobileIssue(country: 'IN', national: ''),
        isNull,
        reason: 'optional',
      );
      expect(AuthRules.nationalMobileIssue(country: 'IN', national: '9876543210'), isNull);
      expect(
        AuthRules.nationalMobileIssue(country: 'IN', national: '09876543210'),
        isNull,
        reason: 'the leading 0',
      );
      final short = AuthRules.nationalMobileIssue(country: 'IN', national: '98765');
      expect(short?.message, 'A mobile number in India has 10 digits.');
      expect(AuthRules.nationalMobileIssue(country: 'IN', national: '98765432101'), isNotNull);
      expect(AuthRules.nationalMobileIssue(country: 'BV', national: '12345678'), AuthProblem.invalidCountry);
    });

    test('the field keeps digits only, as many as the country has, a leading 0 aside', () {
      const f = MobileDigitsFormatter(10);
      String typed(String text) => f.formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: text)).text;
      expect(typed('98765 43210'), '9876543210');
      expect(typed('987654321099'), '9876543210');
      expect(typed('+91-98765'), '9198765');
      expect(typed('098765432109'), '09876543210');
    });
  });

  group('Create account: the mobile number in two fields', () {
    testWidgets('the country with its flag and code, then a number of that country\'s length', (tester) async {
      final handle = tester.ensureSemantics();
      tester.platformDispatcher.localeTestValue = const Locale('en', 'IN');
      final app = await a7App();
      await pumpApp(tester, app, gate: true);
      await tapControl(tester, 'signin.create');
      await tester.pumpAndSettle();

      expect(control('register.mobileCountry'), findsOneWidget);
      expect(find.text('${Countries.flag('IN')} +91'), findsOneWidget);
      expect(find.bySemanticsLabel('Country code'), findsOneWidget);
      expect(find.textContaining('India: 10 digits.'), findsOneWidget);
      final country = tester.getRect(control('register.mobileCountry')),
          number = tester.getRect(control('register.mobile'));
      expect(country.right, lessThan(number.left), reason: 'side by side, the country first');
      expect(country.height, greaterThanOrEqualTo(48));
      expect(country.width, greaterThanOrEqualTo(48));

      // no more than ten digits go in
      await type(tester, 'register.mobile', '98765 432109999');
      expect(find.text('9876543210'), findsOneWidget);

      // too few: the country's rule, in words
      await type(tester, 'register.name', 'Sm Yugan');
      await type(tester, 'register.email', 'sm@example.com');
      await type(tester, 'register.mobile', '98765');
      await type(tester, 'register.password', 'trap2026');
      await type(tester, 'register.confirm', 'trap2026');
      await tapControl(tester, 'register.terms');
      await tapControl(tester, 'register.submit');
      await tester.pumpAndSettle();
      expect(find.textContaining('A mobile number in India has 10 digits.'), findsOneWidget);
      expect(app.auth.account, isNull);

      // another country: its code and its length
      await tapControl(tester, 'register.mobileCountry');
      await tester.pumpAndSettle();
      final australia = find.byKey(const ValueKey('dial.AU'));
      expect(find.descendant(of: australia, matching: find.textContaining('Australia (+61)')), findsOneWidget);
      await tester.ensureVisible(australia);
      await tester.pumpAndSettle();
      await tester.tap(australia);
      await tester.pumpAndSettle();
      expect(find.text('${Countries.flag('AU')} +61'), findsOneWidget);
      expect(find.textContaining('Australia: 9 digits.'), findsOneWidget);

      // the account stores one number, with the country code
      await type(tester, 'register.mobile', '412345678');
      await tapControl(tester, 'register.submit');
      await tester.pumpAndSettle();
      expect(app.auth.account?.mobile, '+61412345678');
      handle.dispose();
    });

    testWidgets('a phone with no region of the list starts on India; the number stays optional', (tester) async {
      tester.platformDispatcher.localeTestValue = const Locale('en');
      final app = await a7App();
      await pumpApp(tester, app, gate: true);
      await tapControl(tester, 'signin.create');
      await tester.pumpAndSettle();
      expect(find.text('${Countries.flag('IN')} +91'), findsOneWidget);
      await type(tester, 'register.name', 'Sm Yugan');
      await type(tester, 'register.email', 'sm@example.com');
      await type(tester, 'register.password', 'trap2026');
      await type(tester, 'register.confirm', 'trap2026');
      await tapControl(tester, 'register.terms');
      await tapControl(tester, 'register.submit');
      await tester.pumpAndSettle();
      expect(app.auth.account?.mobile, '');
    });

    testWidgets('at 200 % text the two fields stand one under the other, nothing overflows', (tester) async {
      final app = await a7App();
      await pumpApp(tester, app, textScale: 2, gate: true);
      await tapControl(tester, 'signin.create');
      await tester.pumpAndSettle();
      final country = tester.getRect(control('register.mobileCountry')),
          number = tester.getRect(control('register.mobile'));
      expect(country.bottom, lessThanOrEqualTo(number.top));
      expect(tester.takeException(), isNull);
    });
  });

  group('the theme: light by default, a switch on the first screen', () {
    test('the setting is off by default and survives a save', () {
      expect(AppSettings().darkTheme, isFalse);
      expect(AppSettings.fromJson(const {}).darkTheme, isFalse, reason: 'settings saved before the switch existed');
      final s = AppSettings()..darkTheme = true;
      expect(AppSettings.fromJson(s.toJson()).darkTheme, isTrue);
      expect(s.copy(), s);
    });

    testWidgets('light even on a phone set to dark; the switch on Sign in changes it and it stays', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      final defaults = MemoryKeyValueStore();
      final app = await a7App(defaults: defaults);
      await _pumpAsThePhoneDoes(tester, TrapAppRoot(app: app, gate: _gate));
      expect(_theme(tester, 'signin.submit'), Brightness.light);
      expect(control('signin.darkTheme'), findsOneWidget);
      expect(find.text('Dark theme'), findsOneWidget);
      expect(
        tester.getRect(control('signin.darkTheme')).bottom,
        lessThan(800),
        reason: 'on the first screen, unscrolled',
      );

      await tapControl(tester, 'signin.darkTheme');
      await tester.pumpAndSettle();
      expect(_theme(tester, 'signin.submit'), Brightness.dark);
      expect(app.settings.darkTheme, isTrue);

      // the next launch reads the saved choice
      final again = await a7App(defaults: defaults);
      await _pumpAsThePhoneDoes(tester, TrapAppRoot(key: UniqueKey(), app: again, gate: _gate));
      expect(_theme(tester, 'signin.submit'), Brightness.dark);
      await tapControl(tester, 'signin.darkTheme');
      await tester.pumpAndSettle();
      expect(_theme(tester, 'signin.submit'), Brightness.light);
    });
  });
}
