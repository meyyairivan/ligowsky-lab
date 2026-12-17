// Twins of Packages/TrapApp/Tests/TrapAppTests/DisclaimerTests.swift: the test names are the Swift ones
// (gate_test.dart), the sentence above each says what it shows.
//
// ADR-034 (11 Dec 2026): the disclaimer. The owner's text is built into the app with the company's full name and
// the contact details; Settings → About and the account pages open it; nothing is asked at launch; the Terms of
// service, the Privacy policy and the Create account checkbox are as they were.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/app_section.dart';
import 'package:ligowsky/auth.dart';
import 'package:ligowsky/disclaimer.dart';
import 'package:ligowsky/screens/auth_screens.dart';
import 'package:material_ui/material_ui.dart';

import 'a7_screens_test.dart' show a7App;
import 'support/pump.dart';

void main() {
  setUpAll(loadFonts);

  // The owner and the date, sections 1 to 13 in order, then the acknowledgement; no part is empty.
  test('testThirteenSectionsAndTheAcknowledgement', () {
    const sections = Disclaimer.sections;
    expect(sections, hasLength(15));
    expect(sections[0].title, isNull);
    for (var n = 1; n <= 13; n++) {
      expect(sections[n].title, startsWith('$n. '));
    }
    expect(sections[14].title, 'Acknowledgement');
    expect(sections[14].paragraphs, [
      'By accessing or using LIGOWSKY LAB, you acknowledge that you have read and understood this disclaimer.',
    ]);
    for (final s in sections) {
      expect(s.paragraphs, isNotEmpty, reason: s.title ?? 'top');
      for (final p in s.paragraphs) {
        expect(p.trim(), p);
      }
    }
    expect(LegalDocument.disclaimer.title, 'Disclaimer');
    expect(LegalDocument.disclaimer.sections, same(sections));
  });

  // The company's full name in place of the short one, the date, and the contact details; no blank is left.
  test('testCompanyDateAndContact', () {
    final text = LegalDocument.disclaimer.paragraphs.join('\n');
    expect(text, isNot(contains('AGS')));
    expect(text, isNot(contains('[Insert')));
    expect('Artha Gnanam Catalysts LLP'.allMatches(text), hasLength(7));
    expect(text, contains('Last Updated: 10 December 2026'));
    expect(text, contains('Website: www.meyyairivan.com'));
    expect(text, contains('Email: ligowskylab@meyyairivan.com'));
    expect(text, isNot(contains('http')), reason: 'plain text, not a link');
  });

  // Owner's decision of 11 Dec 2026: the text claims only what the app does. No artificial intelligence, no
  // exercise suggestions and no recommendations are named, so a store reviewer finds nothing that is not there.
  test('testNamesOnlyWhatTheAppDoes', () {
    final text = [for (final s in Disclaimer.sections) ?s.title, ...LegalDocument.disclaimer.paragraphs].join('\n');
    for (final absent in ['AI-', 'artificial intelligence', 'exercise suggestions', 'recommendations']) {
      expect(text.toLowerCase(), isNot(contains(absent.toLowerCase())), reason: absent);
    }
    expect(Disclaimer.sections[3].title, '3. Automated Analysis and Analytical Tools');
    expect(text, contains('LIGOWSKY LAB provides shooting performance records and analysis.'));
    expect(text, contains('reliance on automated analysis;'));
  });

  // The public page docs/disclaimer.md has every heading and every line of the app's text.
  test('testSameWordsAsThePublicPage', () {
    final page = File('../../docs/disclaimer.md').readAsStringSync();
    final lines = [for (final l in page.split('\n')) l.trim()];
    var expected = 0;
    for (final s in Disclaimer.sections) {
      if (s.title case final title?) {
        expect(lines, contains('## $title'));
        expected++;
      }
      for (final line in [for (final p in s.paragraphs) ...p.split('\n')]) {
        expect(lines, contains(line));
        expected++;
      }
    }
    // the page has nothing more: its title, and the lines above
    expect(lines.where((l) => l.isNotEmpty), hasLength(expected + 1));
  });

  // Settings → About has the row, and Sign in and Create account have the link, each opening the page.
  testWidgets('testSettingsAndAccountPagesOpenIt', (tester) async {
    Future<void> opensAndCloses(String id) async {
      expect(find.text('1. General Information'), findsNothing);
      await tapControl(tester, id);
      await tester.pumpAndSettle();
      expect(find.text('DISCLAIMER'), findsOneWidget);
      expect(find.text('1. General Information'), findsOneWidget);
      expect(find.text('Acknowledgement'), findsOneWidget);
      await tapControl(tester, 'legal.done');
      await tester.pumpAndSettle();
      expect(find.text('1. General Information'), findsNothing);
    }

    await pumpApp(tester, await a7App(), size: const Size(390, 9000), section: AppSection.settings);
    await opensAndCloses('settings.disclaimer');
    expect(find.text('SETTINGS'), findsWidgets);

    await pumpApp(tester, await a7App(), size: const Size(390, 9000), gate: true);
    await opensAndCloses('legal.disclaimer');
    await tapControl(tester, 'signin.create');
    await tester.pumpAndSettle();
    await opensAndCloses('legal.disclaimer');
  });

  // Using the app is the acknowledgement: no other file knows the disclaimer, so nothing can open it at launch.
  test('testNothingAskedAtLaunch', () {
    final knowing = [
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart') && f.readAsStringSync().toLowerCase().contains('disclaimer'))
          f.path.replaceAll(r'\', '/'),
    ]..sort();
    expect(knowing, ['lib/disclaimer.dart', 'lib/screens/auth_screens.dart', 'lib/screens/settings_screen.dart']);
  });

  // The Terms of service, the Privacy policy and the Create account checkbox are as they were.
  test('testOtherPagesUnchanged', () {
    for (final d in [LegalDocument.privacy, LegalDocument.terms]) {
      expect(d.sections, hasLength(1));
      expect(d.sections[0].title, isNull);
      expect(d.sections[0].paragraphs, d.paragraphs);
      expect(d.paragraphs.last, 'Questions: ligowskylab@meyyairivan.com');
    }
    expect(LegalDocument.terms.paragraphs, hasLength(5));
    expect(
      LegalDocument.terms.paragraphs[3],
      'Termination: you may stop using the app at any time by deleting your account, erasing the data or '
      'deleting the app. There is no fee or notice period, because nothing is sold. Your rounds and account are'
      ' kept on your device, so there is no data for us to return. We may modify, suspend or discontinue the '
      'app or any feature as the platform develops (Disclaimer, section 6). The Disclaimer, including its '
      'acknowledgement, continues to apply to your earlier use of the app.',
    );
    expect(LegalDocument.privacy.paragraphs, hasLength(8));
    expect(
      File('lib/screens/auth_screens.dart').readAsStringSync(),
      contains('I accept the Terms of service and the Privacy policy. *'),
    );
    expect(AuthProblem.termsNotAccepted.message, 'Accept the terms and the privacy policy to continue.');
  });
}
