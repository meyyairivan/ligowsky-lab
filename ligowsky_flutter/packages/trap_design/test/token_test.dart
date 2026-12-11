// Gate A1 row 4: every token in BWColor.swift, BWMetrics.swift and BWTypography.swift has a Dart twin with the same
// value. The Swift side is parsed from the Swift sources in place (test/support/swift_tokens.dart); the Dart side is
// read from the real tokens below. The table of both is written to build/token-table.md.

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trap_design/trap_design.dart';

import 'support/swift_tokens.dart';

String _c(Color c) => colour(c.toARGB32() & 0xFFFFFF, c.a);

/// A colour of the two palettes.
String _d(Color Function(BW bw) pick) => lightDark(_c(pick(BW.light)), _c(pick(BW.dark)));

/// A status set of the two palettes.
String _s(BWStatus Function(BW bw) pick) {
  String part(Color Function(BWStatus s) of) => lightDark(_c(of(pick(BW.light))), _c(of(pick(BW.dark))));
  return statusSet(part((s) => s.foreground), part((s) => s.background), part((s) => s.border), part((s) => s.dot));
}

String _shadow(BWShadow s) => shadowOf(s.opacity, s.radius, s.y);

String _cubic(BWAnimation a) {
  final c = a.curve as Cubic;
  return 'cubic(${[c.a, c.b, c.c, c.d].map(num).join(', ')}) ${a.duration.inMilliseconds} ms';
}

String _weight(FontWeight? w) => switch (w?.value ?? 400) {
  400 => 'regular',
  500 => 'medium',
  600 => 'semibold',
  final other => 'weight $other',
};

String _font(TextStyle s) => font(
  s.fontFamily!.endsWith(BWFont.interFamily) ? 'inter' : (s.fontFamily!.endsWith(BWFont.numericFamily) ? 'bebas' : '?'),
  s.fontSize!,
  _weight(s.fontWeight),
  tabular: s.fontFeatures?.contains(const FontFeature.tabularFigures()) ?? false,
);

/// The name on the type scale of a default argument, found from the size the style comes out at.
String _sizeName(double size) => BWTextSize.values.firstWhere((s) => s.size == size).name;

/// The Dart twins, under the Swift names.
Map<String, String> dartTokens() => {
  // BWColor.swift
  'BW.black': _c(BW.black),
  'BW.white': _c(BW.white),
  'BW.brandBlue': _c(BW.brandBlue),
  'BW.brandBlueDeep': _c(BW.brandBlueDeep),
  'BW.brandGrey': _c(BW.brandGrey),
  'BW.brandLight': _c(BW.brandLight),
  'BW.ink': _d((bw) => bw.ink),
  'BW.paper': _d((bw) => bw.paper),
  'BW.surface': _d((bw) => bw.surface),
  'BW.surfaceAlt': _d((bw) => bw.surfaceAlt),
  'BW.border': _d((bw) => bw.border),
  'BW.borderStrong': _d((bw) => bw.borderStrong),
  'BW.glassFill': _d((bw) => bw.glassFill),
  'BW.glassBorder': _d((bw) => bw.glassBorder),
  'BW.text': _d((bw) => bw.text),
  'BW.textSecondary': _d((bw) => bw.textSecondary),
  'BW.textMuted': _d((bw) => bw.textMuted),
  'BW.onInk': _d((bw) => bw.onInk),
  'BW.accent': _c(BW.accent),
  'BW.accentFill': _c(BW.accentFill),
  'BW.onAccent': _c(BW.onAccent),
  'BW.accentSoft': _d((bw) => bw.accentSoft),
  'BW.tint': _d((bw) => bw.tint),
  'BW.navFill': _d((bw) => bw.navFill),
  'BW.panel': _c(BW.panel),
  'BW.onPanel': _c(BW.onPanel),
  'BW.panelBorder': _d((bw) => bw.panelBorder),
  'BW.success': _s((bw) => bw.success),
  'BW.warning': _s((bw) => bw.warning),
  'BW.danger': _s((bw) => bw.danger),
  'BW.neutral': _s((bw) => bw.neutral),
  'BW.accentStatus': _s((bw) => BW.accentStatus),
  'BW.hitFirst': _s((bw) => bw.hitFirst),
  'BW.hitSecond': _s((bw) => bw.hitSecond),
  'BW.lost': _s((bw) => bw.lost),
  'BW.targetNumber': _d((bw) => bw.targetNumber),
  'BW.stationNumber': _d((bw) => bw.stationNumber),
  'BW.destructive': _d((bw) => bw.destructive),
  'BW.onDestructive': _c(BW.onDestructive),
  // BWMetrics.swift
  'BWMetrics.s1': num(BWMetrics.s1),
  'BWMetrics.s2': num(BWMetrics.s2),
  'BWMetrics.s3': num(BWMetrics.s3),
  'BWMetrics.s4': num(BWMetrics.s4),
  'BWMetrics.s5': num(BWMetrics.s5),
  'BWMetrics.s6': num(BWMetrics.s6),
  'BWMetrics.s8': num(BWMetrics.s8),
  'BWMetrics.s12': num(BWMetrics.s12),
  'BWMetrics.gutter': num(BWMetrics.gutter),
  'BWMetrics.radiusXS': num(BWMetrics.radiusXS),
  'BWMetrics.radiusSM': num(BWMetrics.radiusSM),
  'BWMetrics.radiusMD': num(BWMetrics.radiusMD),
  'BWMetrics.radiusItem': num(BWMetrics.radiusItem),
  'BWMetrics.radiusLG': num(BWMetrics.radiusLG),
  'BWMetrics.radiusXL': num(BWMetrics.radiusXL),
  'BWMetrics.hairline': num(BWMetrics.hairline),
  'BWMetrics.stroke': num(BWMetrics.stroke),
  'BWMetrics.rule': num(BWMetrics.rule),
  'BWMetrics.controlHeight': num(BWMetrics.controlHeight),
  'BWMetrics.actionHeight': num(BWMetrics.actionHeight),
  'BWMetrics.iconButton': num(BWMetrics.iconButton),
  'BWMetrics.statusDot': num(BWMetrics.statusDot),
  'BWMetrics.featureBullet': num(BWMetrics.featureBullet),
  'BWMetrics.Shadow.control': _shadow(BWShadow.control),
  'BWMetrics.Shadow.card': _shadow(BWShadow.card),
  'BWMetrics.Shadow.raised': _shadow(BWShadow.raised),
  'BWMetrics.Shadow.sheet': _shadow(BWShadow.sheet),
  'BWMetrics.Shadow.none': _shadow(BWShadow.none),
  'BWMetrics.shadowTint': _c(BWMetrics.shadowTint),
  'BWMotion.fast': _cubic(BWMotion.fast),
  'BWMotion.standard':
      '${BWMotion.standard.curve == Curves.easeInOut ? 'easeInOut' : '?'} '
      '${BWMotion.standard.duration.inMilliseconds} ms',
  'BWMotion.layout': _cubic(BWMotion.layout),
  'BWMotion.appear': 'spring response ${num(BWMotion.appearResponse)} damping ${num(BWMotion.appearDampingFraction)}',
  'BWMotion.pressedScale': num(BWMotion.pressedScale),
  'BWMotion.pressedOpacity': num(BWMotion.pressedOpacity),
  // BWTypography.swift
  'BWFont.Face.regular': BWFace.regular,
  'BWFont.Face.medium': BWFace.medium,
  'BWFont.Face.semibold': BWFace.semibold,
  'BWFont.Face.numeric': BWFace.numeric,
  for (final s in BWTextSize.values) 'BWFont.size.${s.name}': num(s.size),
  'BWFont.inter(_).style': _sizeName(BWFont.inter().fontSize!),
  'BWFont.inter(_).weight': _weight(BWFont.inter().fontWeight),
  'BWFont.inter(fixed).weight': _weight(BWFont.interFixed(10).fontWeight),
  'BWFont.figures(fixed).weight': _weight(BWFont.figuresFixed(10).fontWeight),
  'BWFont.figures(_).weight': _weight(BWFont.figures(BWTextSize.body).fontWeight),
  'BWFont.bebasScale': num(BWFont.bebasScale),
  'BWFont.display(_).style': _sizeName(BWFont.display().fontSize! / BWFont.bebasScale),
  'BWFont.heading': _font(BWFont.heading),
  'BWFont.subheading': _font(BWFont.subheading),
  'BWFont.body': _font(BWFont.body),
  'BWFont.secondary': _font(BWFont.secondary),
  'BWFont.note': _font(BWFont.note),
  'BWFont.label': _font(BWFont.label),
  'BWFont.value(_).style': _sizeName(BWFont.value().fontSize!),
  'BWFont.value(_).weight': _weight(BWFont.value().fontWeight),
  'BWFont.valueLarge': _font(BWFont.valueLarge),
  'BWFont.readoutSize': num(BWFont.readoutSize),
  'BWFont.readoutLargeSize': num(BWFont.readoutLargeSize),
  'BWFont.readout(size).size': num(BWFont.readout().fontSize! / BWFont.bebasScale),
  'BWTracking.display': num(BWTracking.display),
  'BWTracking.brand': num(BWTracking.brand),
  'BWTracking.label': num(BWTracking.label),
  'BWTracking.section': num(BWTracking.section),
  'BWTracking.heading': num(BWTracking.heading),
};

void main() {
  final swift = readSwiftTokens();
  final dart = dartTokens();

  test('the parser understands every static member of the three Swift files', () {
    expect(swift.unparsed, isEmpty, reason: 'teach test/support/swift_tokens.dart these expressions');
    expect(swift.values, isNotEmpty);
  });

  test('every Swift token has a Dart twin, and no Dart twin is invented', () {
    expect(swift.values.keys.toSet().difference(dart.keys.toSet()), isEmpty, reason: 'Swift tokens with no Dart twin');
    expect(dart.keys.toSet().difference(swift.values.keys.toSet()), isEmpty, reason: 'Dart rows with no Swift token');
  });

  test('every Dart twin has the Swift value', () {
    final different = <String>[
      for (final key in swift.values.keys)
        if (dart[key] != swift.values[key]) '$key: Swift ${swift.values[key]} · Dart ${dart[key]}',
    ];
    expect(different, isEmpty);
  });

  test('a Swift value that changes is caught (the comparison can fail)', () {
    final copy = Directory.systemTemp.createTempSync('swift_tokens');
    addTearDown(() => copy.deleteSync(recursive: true));
    for (final name in swiftTokenFiles) {
      final source = File('$swiftDesignFolder/$name').readAsStringSync();
      File('${copy.path}/$name').writeAsStringSync(
        source
            .replaceFirst('brandBlue = Color(hex: 0x2596BE)', 'brandBlue = Color(hex: 0x2596BF)')
            .replaceFirst('radiusMD: CGFloat = 12', 'radiusMD: CGFloat = 13')
            .replaceFirst('case .body: return 15', 'case .body: return 16'),
      );
    }
    final changed = readSwiftTokens(folder: copy.path).values;
    final different = [
      for (final key in changed.keys)
        if (dart[key] != changed[key]) key,
    ];
    expect(
      different,
      containsAll(['BW.brandBlue', 'BW.accent', 'BWMetrics.radiusMD', 'BWFont.size.body', 'BWFont.body']),
    );
  });

  test('the table is written to build/token-table.md', () {
    final keys = swift.values.keys.toList();
    final same = keys.where((k) => dart[k] == swift.values[k]).length;
    final out = StringBuffer()
      ..writeln('# Token table: Swift (parsed from the sources) beside Dart (read from trap_design)')
      ..writeln()
      ..writeln('Generated by `flutter test test/token_test.dart` in `ligowsky_flutter/packages/trap_design`.')
      ..writeln(
        'Swift files: ${swiftTokenFiles.join(', ')} · static members seen: ${swift.staticMembers} '
        '(not tokens: ${notTokens.join(', ')}) · tokens: ${keys.length} · same value: $same · '
        'different: ${keys.length - same} · not parsed: ${swift.unparsed.length}',
      )
      ..writeln()
      ..writeln('| Token | Swift | Dart | Same |')
      ..writeln('|---|---|---|---|');
    for (final k in keys) {
      out.writeln(
        '| `$k` | ${swift.values[k]} | ${dart[k] ?? 'missing'} | ${dart[k] == swift.values[k] ? 'yes' : 'NO'} |',
      );
    }
    File('build/token-table.md')
      ..createSync(recursive: true)
      ..writeAsStringSync(out.toString());
    // ignore: avoid_print
    print('tokens ${keys.length}, same value $same, different ${keys.length - same}');
  });
}
