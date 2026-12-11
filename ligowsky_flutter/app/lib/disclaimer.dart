// Twin of Packages/TrapApp/Sources/TrapApp/Disclaimer.swift: the disclaimer (ADR-034, 11 Dec 2026), the owner's
// document of 10 December 2026, word for word, with the company's full name and the contact details the owner gave.
// Built into the app, so nothing is fetched; the website is plain text, not a link. Shown from Settings → About and
// from the account pages; using the app is the acknowledgement, so nothing is asked at launch. The same words are in
// docs/disclaimer.md; test/disclaimer_test.dart keeps the copies alike.

/// One part of a legal page: a heading, when the page has parts, and its paragraphs.
final class LegalSection {
  /// A part titled [title] (null: no heading) holding [paragraphs].
  const LegalSection(this.title, this.paragraphs);

  /// The heading, or null.
  final String? title;

  /// The text, a paragraph each.
  final List<String> paragraphs;
}

/// The disclaimer's text.
abstract final class Disclaimer {
  /// The first part has no heading: the owner and the date. The last one is the acknowledgement.
  static const sections = <LegalSection>[
    LegalSection(null, ['Owned and operated by Artha Gnanam Catalysts LLP', 'Last Updated: 10 December 2026']),
    LegalSection('1. General Information', [
      ('LIGOWSKY LAB is a sports performance and training technology platform designed to support athletes, '
          'coaches and shooting sports enthusiasts through performance tracking, analytical tools, training '
          'insights and technology-assisted feedback.'),
      ('The information, tools, analytics and content provided through this application are intended for '
          'general informational, educational and sports performance development purposes only.'),
    ]),
    LegalSection('2. No Guarantee of Performance', [
      ('LIGOWSKY LAB does not guarantee any particular improvement in athletic performance, shooting scores,'
          ' competition results, rankings, qualifications, medals or other sporting achievements.'),
      ('Athletic performance depends on several factors, including individual ability, physical condition, '
          'mental preparation, training consistency, coaching, equipment and competition conditions. All '
          'performance outcomes remain the responsibility of the individual athlete.'),
    ]),
    LegalSection('3. Automated Analysis and Analytical Tools', [
      ('Certain features of LIGOWSKY LAB use algorithms, automated analysis and other computational '
          'technologies on your device.'),
      ('Automated results, timings, estimates and performance evaluations may contain inaccuracies, errors '
          'or incomplete information. They are provided as supportive information and not as definitive '
          'professional assessments.'),
      ('Automated outputs should not be considered a substitute for qualified coaching or independent '
          'professional judgment. Users should independently evaluate information before using it to make '
          'training or competition decisions.'),
    ]),
    LegalSection('4. Training and Physical Safety', [
      'LIGOWSKY LAB provides shooting performance records and analysis.',
      ('Such information does not constitute medical advice, physiotherapy, rehabilitation guidance or '
          'professional health assessment.'),
      ('Users must exercise appropriate judgment and follow applicable safety procedures, shooting range '
          'regulations and firearm handling requirements. Always follow the instructions of qualified coaches, '
          'range officers and relevant sporting authorities.'),
    ]),
    LegalSection('5. No Professional Coaching Relationship', [
      ('Use of LIGOWSKY LAB does not automatically establish a professional coaching, medical, therapeutic '
          'or advisory relationship between Artha Gnanam Catalysts LLP and any user.'),
      ('The application is intended to complement, not replace, qualified human coaching and professional '
          'supervision.'),
    ]),
    LegalSection('6. Accuracy and Availability', [
      ('Although reasonable efforts may be made to maintain the accuracy and reliability of the application,'
          ' Artha Gnanam Catalysts LLP does not warrant that all information will always be accurate, complete '
          'or current; analytical results will be error-free; the application will operate without '
          'interruption; all features will be compatible with every device or operating system; or data, '
          'calculations or results will always be available.'),
      'Features and services may be modified, suspended or discontinued as the platform develops.',
    ]),
    LegalSection('7. User Responsibility', [
      ('Users are responsible for verifying the accuracy of information entered into the application; making'
          ' independent decisions regarding training and performance; following applicable laws, regulations '
          'and sporting rules; maintaining appropriate supervision for minors; and ensuring that use of the '
          'application does not compromise personal or sporting safety.'),
    ]),
    LegalSection('8. Limitation of Liability', [
      ('To the maximum extent permitted by applicable law, Artha Gnanam Catalysts LLP, its partners, '
          'employees, representatives and affiliates shall not be liable for any direct, indirect, incidental, '
          'consequential or special loss or damage arising from use or inability to use the application; '
          'reliance on automated analysis; training decisions or competition outcomes; errors, inaccuracies or '
          'interruptions in application services; or loss or corruption of information or performance records.'),
      'Nothing in this disclaimer excludes liability that cannot legally be excluded under applicable law.',
    ]),
    LegalSection('9. Third-Party Services', [
      ('The application may integrate with or refer to third-party software, devices, platforms or services.'
          ' Such services may operate under their own terms, privacy policies and conditions. Artha Gnanam '
          'Catalysts LLP is not responsible for the independent operation, availability or policies of third-'
          'party services.'),
    ]),
    LegalSection('10. Intellectual Property', [
      ('The LIGOWSKY LAB name, branding, application design, proprietary software, original content and '
          'platform materials are owned by or licensed to Artha Gnanam Catalysts LLP, unless otherwise stated.'),
      ('Unauthorized copying, reproduction, distribution, modification or commercial exploitation of '
          'protected materials is prohibited.'),
    ]),
    LegalSection('11. Minors', [
      ('Where the application is used by individuals under the age of 18, parents or legal guardians are '
          'responsible for ensuring appropriate supervision and compliance with applicable laws and platform '
          'requirements.'),
    ]),
    LegalSection('12. Governing Law', [
      ('This disclaimer shall be governed by the laws of India, subject to applicable statutory requirements'
          ' and the jurisdiction of competent courts in India.'),
    ]),
    LegalSection('13. Contact Information', [
      'For questions concerning this disclaimer, please contact:',
      ('LIGOWSKY LAB\n'
          'Owned and operated by Artha Gnanam Catalysts LLP\n'
          'India\n'
          'Website: www.meyyairivan.com\n'
          'Email: ligowskylab@meyyairivan.com'),
    ]),
    LegalSection('Acknowledgement', [
      ('By accessing or using LIGOWSKY LAB, you acknowledge that you have read and understood this '
          'disclaimer.'),
    ]),
  ];
}
