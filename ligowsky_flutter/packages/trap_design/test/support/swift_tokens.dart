// Reads the tokens out of the Swift design system, in place (never copied), so the Dart twins can be compared with
// them: every `static let` / `static var` of BWColor.swift, BWMetrics.swift and BWTypography.swift, the type scale
// (`case .title: return 24`) and the default arguments of the BWFont functions.
//
// Every value is normalised to a string, the same way on both sides (see the helpers at the end).

import 'dart:io';

/// The three files of gate A1 row 4, relative to the package folder (where `flutter test` runs).
const swiftDesignFolder = '../../../Packages/TrapDesign/Sources/TrapDesign';

/// The files read.
const swiftTokenFiles = ['BWColor.swift', 'BWMetrics.swift', 'BWTypography.swift'];

/// Static members that are not tokens: the font file list and the "already registered" flag.
const notTokens = {'BWFont.files', 'BWFont.registered'};

/// The parsed Swift side.
class SwiftTokens {
  /// Key (`BW.ink`, `BWMetrics.Shadow.card`, `BWFont.size.title`) to normalised value.
  final Map<String, String> values = {};

  /// Static members whose expression the parser does not understand. Must stay empty.
  final List<String> unparsed = [];

  /// Number of `static let` / `static var` declarations seen, tokens or not.
  int staticMembers = 0;
}

/// Parses the three Swift files.
SwiftTokens readSwiftTokens({String folder = swiftDesignFolder}) {
  final out = SwiftTokens();
  final raw = <String, String>{}; // key -> expression, before aliases are resolved
  for (final name in swiftTokenFiles) {
    _collect(File('$folder/$name').readAsStringSync(), raw, out);
  }
  String? eval(String scope, String expression, [Set<String> seen = const {}]) {
    final e = expression.trim();
    final number = RegExp(r'^-?\d+(\.\d+)?$').firstMatch(e);
    if (number != null) return num(double.parse(e));
    final string = RegExp(r'^"(.*)"$').firstMatch(e);
    if (string != null) return string.group(1);
    final hex = RegExp(r'^Color\(hex: 0x([0-9A-Fa-f]{6})\)$').firstMatch(e);
    if (hex != null) return colour(int.parse(hex.group(1)!, radix: 16), 1);
    final dynamic = RegExp(
      r'^(?:Color)?\.dynamic\(light: 0x([0-9A-Fa-f]{6}), dark: 0x([0-9A-Fa-f]{6})'
      r'(?:, lightOpacity: ([\d.]+))?(?:, darkOpacity: ([\d.]+))?\)$',
    ).firstMatch(e);
    if (dynamic != null) {
      return lightDark(
        colour(int.parse(dynamic.group(1)!, radix: 16), double.parse(dynamic.group(3) ?? '1')),
        colour(int.parse(dynamic.group(2)!, radix: 16), double.parse(dynamic.group(4) ?? '1')),
      );
    }
    final status = RegExp(r'^Status\(\s*foreground: (.+?), background: (.+?), border: (.+?), dot: (.+)\)$')
        .firstMatch(e);
    if (status != null) {
      final parts = [for (var i = 1; i <= 4; i++) eval(scope, status.group(i)!, seen)];
      if (parts.contains(null)) return null;
      return statusSet(parts[0]!, parts[1]!, parts[2]!, parts[3]!);
    }
    final shadow = RegExp(r'^Shadow\(opacity: ([\d.]+), radius: ([\d.]+), y: ([\d.]+)\)$').firstMatch(e);
    if (shadow != null) {
      return shadowOf(double.parse(shadow.group(1)!), double.parse(shadow.group(2)!), double.parse(shadow.group(3)!));
    }
    final curve = RegExp(r'^Animation\.timingCurve\(([\d.]+), ([\d.]+), ([\d.]+), ([\d.]+), duration: ([\d.]+)\)$')
        .firstMatch(e);
    if (curve != null) {
      return 'cubic(${[for (var i = 1; i <= 4; i++) num(double.parse(curve.group(i)!))].join(', ')}) '
          '${num(double.parse(curve.group(5)!) * 1000)} ms';
    }
    final ease = RegExp(r'^Animation\.easeInOut\(duration: ([\d.]+)\)$').firstMatch(e);
    if (ease != null) return 'easeInOut ${num(double.parse(ease.group(1)!) * 1000)} ms';
    final spring = RegExp(r'^Animation\.spring\(response: ([\d.]+), dampingFraction: ([\d.]+)\)$').firstMatch(e);
    if (spring != null) {
      return 'spring response ${num(double.parse(spring.group(1)!))} damping ${num(double.parse(spring.group(2)!))}';
    }
    final inter = RegExp(r'^inter\(\.(\w+)(?:, weight: \.(\w+))?\)$').firstMatch(e);
    if (inter != null) {
      final size = raw['BWFont.size.${inter.group(1)}'];
      if (size == null) return null;
      return font('inter', double.parse(size), inter.group(2) ?? 'regular', tabular: false);
    }
    final bebas = RegExp(
      r'^Font\.custom\(Face\.numeric, size: size\(\.(\w+)\) \* bebasScale \+ (\d+), relativeTo: \.\w+\)'
      r'(\.monospacedDigit\(\))?$',
    ).firstMatch(e);
    if (bebas != null) {
      final size = raw['BWFont.size.${bebas.group(1)}'];
      final scale = raw['BWFont.bebasScale'];
      if (size == null || scale == null) return null;
      return font(
        'bebas',
        double.parse(size) * double.parse(scale) + double.parse(bebas.group(2)!),
        'regular',
        tabular: bebas.group(3) != null,
      );
    }
    final product = RegExp(r'^(\w+) \* (\d+(?:\.\d+)?)$').firstMatch(e);
    if (product != null) {
      // a multiple of another number in the same type: `readoutLargeSize = readoutSize * 4`
      final base = double.tryParse(eval(scope, product.group(1)!, seen) ?? '');
      return base == null ? null : num(base * double.parse(product.group(2)!));
    }
    if (RegExp(r'^\w+$').hasMatch(e)) {
      // an alias of another token in the same type: `accent = brandBlue`, `hitFirst = success`
      final target = '$scope.$e';
      final next = raw[target];
      if (next == null || seen.contains(target)) return null;
      return eval(scope, next, {...seen, target});
    }
    return null;
  }

  for (final entry in raw.entries) {
    final key = entry.key;
    if (notTokens.contains(key)) continue;
    final isDefault = key.contains('(');
    final scope = isDefault ? '' : key.substring(0, key.lastIndexOf('.'));
    // a default argument that names a token of its own type (`size: CGFloat = readoutSize`) is that token's value
    final type = isDefault ? key.substring(0, key.lastIndexOf('.', key.indexOf('('))) : '';
    final value = isDefault && raw.containsKey('$type.${entry.value}')
        ? eval(type, entry.value)
        : isDefault || key.startsWith('BWFont.size.')
        ? entry.value.replaceFirst(RegExp(r'^\.'), '')
        : eval(key.startsWith('BWMetrics.Shadow.') ? 'BWMetrics.Shadow' : scope, entry.value);
    if (value == null) {
      out.unparsed.add('$key = ${entry.value}');
    } else {
      out.values[key] = value;
    }
  }
  return out;
}

void _collect(String source, Map<String, String> raw, SwiftTokens out) {
  final lines = source.split('\n').map((l) => l.replaceFirst(RegExp(r'\s+$'), '')).toList();
  final scopes = <(int, String)>[]; // (brace depth the scope opened at, name)
  var depth = 0;
  String strip(String line) => line.replaceFirst(RegExp(r'\s*//.*$'), '');
  for (var i = 0; i < lines.length; i++) {
    final line = strip(lines[i]);
    final type = RegExp(r'^\s*(?:public |private )?(?:enum|struct|extension) (\w+)').firstMatch(line);
    if (type != null) scopes.add((depth, type.group(1)!));
    final scope = scopes.map((s) => s.$2).join('.');

    final member = RegExp(r'^\s*(?:@MainActor )?(?:public |private )?static (?:let|var) (\w+)(?:: [\w.]+)? = (.*)$')
        .firstMatch(line);
    if (member != null) {
      out.staticMembers++;
      var expression = member.group(2)!;
      var j = i;
      while ('('.allMatches(expression).length > ')'.allMatches(expression).length && j + 1 < lines.length) {
        j++;
        expression = '$expression ${strip(lines[j]).trim()}';
      }
      raw['$scope.${member.group(1)}'] = expression.replaceAll(RegExp(r'\s+'), ' ').replaceAll('( ', '(').trim();
    } else if (RegExp(r'\bstatic (?:let|var) ').hasMatch(line)) {
      out.staticMembers++;
      out.unparsed.add('$scope: ${line.trim()}');
    }

    if (scope == 'BWFont') {
      final size = RegExp(r'^\s*case \.(\w+): return (\d+)$').firstMatch(line);
      if (size != null) raw['BWFont.size.${size.group(1)}'] = size.group(2)!;
    }
    if (scope.startsWith('BW')) {
      final function = RegExp(r'static func (\w+)\(([^)]*)\)').firstMatch(line);
      if (function != null) {
        final parameters = function.group(2)!.split(',').map((p) => p.trim()).toList();
        final first = parameters.first.split(RegExp(r'[ :]')).first;
        for (final p in parameters) {
          final d = RegExp(r'^(?:\w+ )?(\w+): [\w.]+ = (.+)$').firstMatch(p);
          if (d != null) raw['$scope.${function.group(1)}($first).${d.group(1)}'] = d.group(2)!;
        }
      }
    }

    depth += '{'.allMatches(line).length - '}'.allMatches(line).length;
    while (scopes.isNotEmpty && depth <= scopes.last.$1) {
      scopes.removeLast();
    }
  }
}

// ---- normalised values, used by both sides

/// A number without a trailing ".0", to at most 4 decimals.
String num(double v) {
  final s = v.toStringAsFixed(4).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  return s == '-0' ? '0' : s;
}

/// `#RRGGBB`, with `@opacity` when not opaque.
String colour(int rgb, double opacity) =>
    '#${rgb.toRadixString(16).toUpperCase().padLeft(6, '0')}${opacity == 1 ? '' : '@${num(opacity)}'}';

/// A colour that follows the appearance; one value when both are the same.
String lightDark(String light, String dark) => light == dark ? light : 'light $light / dark $dark';

/// A status set.
String statusSet(String foreground, String background, String border, String dot) =>
    'fg $foreground; bg $background; border $border; dot $dot';

/// A shadow.
String shadowOf(double opacity, double radius, double y) => 'opacity ${num(opacity)} radius ${num(radius)} y ${num(y)}';

/// A text style: face, size before scaling, weight, tabular digits.
String font(String face, double size, String weight, {required bool tabular}) =>
    '$face ${num(size)} $weight${tabular ? ' tabular' : ''}';
