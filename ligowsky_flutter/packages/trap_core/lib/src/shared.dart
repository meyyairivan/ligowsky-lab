// Port of Packages/TrapCore/Sources/TrapCore/Shared.swift, plus `JSText` from CSVExport.swift (phase A2 names it
// under Shared, because Analysis needs it before the CSV export is ported).

import 'dart:typed_data';

/// Sky as the round stores it ("sun", "part", "overcast", "rain").
enum Sky {
  /// Sun.
  sun('Sun'),

  /// Part cloud.
  part('Part cloud'),

  /// Overcast.
  overcast('Overcast'),

  /// Rain.
  rain('Rain');

  const Sky(this.displayName);

  /// The name on screen: "Sun", "Part cloud", "Overcast", "Rain".
  final String displayName;

  /// The value stored in the round document.
  String get rawValue => name;

  /// The sky stored as [raw], or null when it is none of the four.
  static Sky? fromRaw(String raw) {
    for (final s in values) {
      if (s.rawValue == raw) return s;
    }
    return null;
  }

  /// The four names in order.
  static final List<String> names = [for (final s in values) s.displayName];
}

/// Wind as the round stores it ("calm", "light", "moderate", "strong").
enum Wind {
  /// Calm.
  calm,

  /// Light.
  light,

  /// Moderate.
  moderate,

  /// Strong.
  strong;

  /// The name on screen: the stored value with a capital.
  String get displayName => name.substring(0, 1).toUpperCase() + name.substring(1);

  /// The value stored in the round document.
  String get rawValue => name;

  /// The wind stored as [raw], or null when it is none of the four.
  static Wind? fromRaw(String raw) {
    for (final w in values) {
      if (w.rawValue == raw) return w;
    }
    return null;
  }

  /// The four names in order.
  static final List<String> names = [for (final w in values) w.displayName];
}

/// Arithmetic that must match the JavaScript original.
abstract final class JSMath {
  /// 2^53: doubles below it hold every integer exactly.
  static const double maxSafe = 9007199254740992;

  /// JavaScript `Math.round`: halves go toward positive infinity.
  static double round(double x) => (x + 0.5).floorToDouble();

  /// A JSON double as an int, or null when it is not finite or not safely representable.
  static int? safeInt(double v) {
    if (!v.isFinite || v.abs() >= maxSafe) return null;
    return v.truncate();
  }

  /// Swift's `Int(exactly:)`: [v] as an int when it is a whole number an int can hold, else null.
  static int? exactInt(double v) {
    if (!v.isFinite || v != v.truncateToDouble() || v.abs() >= 9223372036854775808.0) return null;
    return v.toInt();
  }
}

/// Names shared by storage, recording and platform code. One place, so the recordings folder, the store name
/// and the display name never drift apart.
abstract final class AppConstants {
  /// The app's name on screen and in the text of reports.
  static const displayName = 'LIGOWSKY LAB';

  /// The name in export file names and in the `app` field of exported files. Fixed, with no space: files from
  /// every version must open, and the coach's tooling knows the file names.
  static const exportName = 'LIGOWSKY-LAB';

  /// Bundle id on iOS, application id on Android.
  static const bundleID = 'com.arthagnanam.ligowsky';

  /// The seller's line on Settings → About, so App Review can link the App Store seller to the brand (ADR-033).
  static const publisherLine = 'LIGOWSKY LAB is a product of Artha Gnanam Catalysts LLP.';

  /// Store name.
  static const storeName = 'LIGOWSKY';

  /// Folder under Documents that holds the recordings.
  static const recordingsFolder = 'Recordings';
}

/// Text the way the Swift app prints numbers, for exports that must match the web app byte for byte.
abstract final class JSText {
  /// A number as JavaScript's `String(number)` prints it: whole numbers without a fraction, everything else in the
  /// shortest form that reads back as the same double.
  ///
  /// Follows the Swift `JSText.number`, which differs from JavaScript outside the range a round ever holds: it
  /// switches to the exponent form above 2^53 and below 0.0001 (JavaScript: from 1e21 and below 0.000001).
  static String number(double v) {
    if (!v.isFinite) return v.isNaN ? 'NaN' : (v < 0 ? '-Infinity' : 'Infinity');
    if (v == v.roundToDouble() && v.abs() < JSMath.maxSafe) return v.toInt().toString();
    // Swift prints the shortest round-trip form; the exponent form when the value is above 2^53 or under 0.0001.
    // Dart's toStringAsExponential() gives the same digits, already as "1e-7" and "1e+19".
    if (v.abs() > JSMath.maxSafe || v.abs() < 1e-4) return v.toStringAsExponential();
    return v.toString();
  }

  /// JavaScript `toFixed`: the exact binary value rounded to [digits] places, an exact tie going away from zero.
  /// Dart's `toStringAsFixed` is not used: the port keeps the Swift steps (print the exact value, cut, carry).
  static String fixed(double v, int digits) {
    if (!v.isFinite || v.abs() >= 1e21 || digits < 0) return number(v);
    // The exact decimal expansion of |v|: a double is m × 2^e, so it has at most 1074 fractional digits.
    final (whole0, frac) = _exactDecimal(v.abs(), digits + 1);
    final kept = (whole0 + frac.substring(0, digits)).codeUnits.toList();
    const zero = 0x30, nine = 0x39, five = 0x35;
    if (frac.codeUnitAt(digits) >= five) {
      var i = kept.length - 1;
      while (i >= 0 && kept[i] == nine) {
        kept[i] = zero;
        i -= 1;
      }
      if (i >= 0) {
        kept[i] += 1;
      } else {
        kept.insert(0, zero + 1);
      }
    }
    final text = String.fromCharCodes(kept);
    final whole = text.substring(0, text.length - digits), places = text.substring(text.length - digits);
    return (v < 0 ? '-' : '') + whole + (digits > 0 ? '.$places' : '');
  }

  /// The digits of the non-negative double [a] before and after the decimal point, exact, the fraction padded with
  /// zeros to at least [minFraction] digits.
  static (String, String) _exactDecimal(double a, int minFraction) {
    // The 64 bits as two 32-bit halves, combined by multiplication: a shift of 32 or more is not exact on the web
    // (dart2js), and a 64-bit integer is not either, but this 52-bit mantissa is.
    final data = ByteData(8)..setFloat64(0, a);
    final high = data.getUint32(0), lowWord = data.getUint32(4);
    final biased = (high ~/ 1048576) & 0x7FF;
    final fraction = (high % 1048576) * 4294967296 + lowWord;
    // value = mantissa × 2^exponent
    final mantissa = BigInt.from(biased == 0 ? fraction : fraction + 4503599627370496); // 2^52
    final exponent = (biased == 0 ? 1 : biased) - 1075;
    if (exponent >= 0) return ((mantissa << exponent).toString(), '0' * minFraction);
    final k = -exponent;
    final whole = mantissa >> k;
    final rest = mantissa - (whole << k);
    // rest / 2^k = rest × 5^k / 10^k: exactly k decimal digits
    final frac = (rest * BigInt.from(5).pow(k)).toString().padLeft(k, '0');
    return (whole.toString(), frac.padRight(minFraction, '0'));
  }
}

/// True when [a] and [b] hold equal elements in the same order.
bool listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// A sorted copy of [list]; [before] says whether its first argument must come before its second (Swift's
/// `sorted(by:)`). Stable: elements that are neither before nor after each other keep their order, which
/// `List.sort` does not promise.
List<T> stableSorted<T>(Iterable<T> list, bool Function(T a, T b) before) {
  final out = list.toList();
  if (out.length < 2) return out;
  final buffer = List<T>.of(out);
  void merge(int lo, int mid, int hi) {
    var i = lo, j = mid, k = lo;
    while (i < mid && j < hi) {
      buffer[k++] = before(out[j], out[i]) ? out[j++] : out[i++];
    }
    while (i < mid) {
      buffer[k++] = out[i++];
    }
    while (j < hi) {
      buffer[k++] = out[j++];
    }
    out.setRange(lo, hi, buffer, lo);
  }

  void sort(int lo, int hi) {
    if (hi - lo < 2) return;
    final mid = (lo + hi) >> 1;
    sort(lo, mid);
    sort(mid, hi);
    merge(lo, mid, hi);
  }

  sort(0, out.length);
  return out;
}

/// Text helpers that follow Swift's `String` where Dart's differ.
abstract final class SwiftText {
  static final RegExp _leading = RegExp(r'^[\t    -   　]+');
  static final RegExp _trailing = RegExp(r'[\t    -   　]+$');
  static final RegExp _integer = RegExp(r'^[+-]?[0-9]+$');

  /// `trimmingCharacters(in: .whitespaces)`: spaces and tabs off both ends, line breaks kept.
  static String trimSpaces(String s) => s.replaceFirst(_leading, '').replaceFirst(_trailing, '');

  /// Swift's `Int(text)`: digits with an optional sign, nothing else (no spaces, no "0x").
  static int? integer(String s) => _integer.hasMatch(s) ? int.tryParse(s) : null;

  /// Number of characters, counted as Unicode code points (Swift counts grapheme clusters; the two agree except
  /// for combined emoji and combining marks).
  static int count(String s) => s.runes.length;

  /// The first [n] characters (code points).
  static String prefix(String s, int n) => s.length <= n ? s : String.fromCharCodes(s.runes.take(n));
}
