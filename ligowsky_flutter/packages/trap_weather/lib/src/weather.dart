// Port of Packages/TrapWeather/Sources/TrapWeather/Weather.swift. `Sky` and `Wind` live in trap_core (shared with
// Analysis and the scorecard).

import 'dart:convert';
import 'dart:typed_data';

import 'package:trap_core/trap_core.dart';

import 'http_client.dart';

/// The current conditions as Open-Meteo reports them.
final class WeatherSample {
  /// A sample; every value may be missing.
  const WeatherSample({
    this.temperatureC,
    this.humidityPct,
    this.precipitationMm,
    this.weatherCode,
    this.cloudCoverPct,
    this.windKmh,
  });

  /// Air temperature, °C.
  final double? temperatureC;

  /// Relative humidity, %.
  final double? humidityPct;

  /// Precipitation, mm.
  final double? precipitationMm;

  /// WMO weather code.
  final int? weatherCode;

  /// Cloud cover, %.
  final double? cloudCoverPct;

  /// Wind at 10 m, km/h.
  final double? windKmh;

  /// Rain when it is raining or the WMO code says drizzle, rain, snow, showers or thunder; otherwise by cloud cover.
  Sky? get sky {
    final code = weatherCode ?? -1;
    bool within(int lo, int hi) => code >= lo && code <= hi;
    final rain = (precipitationMm ?? 0) > 0 || within(51, 67) || within(71, 77) || within(80, 86) || code >= 95;
    if (rain) return Sky.rain;
    final cc = cloudCoverPct;
    if (cc == null) return null;
    return cc < 25 ? Sky.sun : (cc < 70 ? Sky.part : Sky.overcast);
  }

  /// Beaufort-ish bands in km/h: under 6 calm, under 20 light, under 39 moderate, else strong.
  Wind? get wind {
    final k = windKmh;
    if (k == null) return null;
    return k < 6 ? Wind.calm : (k < 20 ? Wind.light : (k < 39 ? Wind.moderate : Wind.strong));
  }

  @override
  bool operator ==(Object other) =>
      other is WeatherSample &&
      other.temperatureC == temperatureC &&
      other.humidityPct == humidityPct &&
      other.precipitationMm == precipitationMm &&
      other.weatherCode == weatherCode &&
      other.cloudCoverPct == cloudCoverPct &&
      other.windKmh == windKmh;

  @override
  int get hashCode => Object.hash(temperatureC, humidityPct, precipitationMm, weatherCode, cloudCoverPct, windKmh);

  @override
  String toString() =>
      'WeatherSample(t $temperatureC, h $humidityPct, p $precipitationMm, code $weatherCode, cc $cloudCoverPct, '
      'wind $windKmh)';
}

/// The four conditions a round and a final both carry, so one fill serves both.
abstract interface class Conditions {
  /// °C or null.
  abstract double? temperature;

  /// % or null.
  abstract double? humidity;

  /// A [Sky] raw value or "".
  abstract String sky;

  /// A [Wind] raw value or "".
  abstract String wind;
}

/// [Conditions] of a [Round].
final class RoundConditions implements Conditions {
  /// The conditions of [round], written into it.
  RoundConditions(this.round);

  /// The round written to.
  final Round round;

  @override
  double? get temperature => round.temperature;
  @override
  set temperature(double? v) => round.temperature = v;
  @override
  double? get humidity => round.humidity;
  @override
  set humidity(double? v) => round.humidity = v;
  @override
  String get sky => round.sky;
  @override
  set sky(String v) => round.sky = v;
  @override
  String get wind => round.wind;
  @override
  set wind(String v) => round.wind = v;
}

/// [Conditions] of a [FinalsRound].
final class FinalsConditions implements Conditions {
  /// The conditions of [round], written into it.
  FinalsConditions(this.round);

  /// The final written to.
  final FinalsRound round;

  @override
  double? get temperature => round.temperature;
  @override
  set temperature(double? v) => round.temperature = v;
  @override
  double? get humidity => round.humidity;
  @override
  set humidity(double? v) => round.humidity = v;
  @override
  String get sky => round.sky;
  @override
  set sky(String v) => round.sky = v;
  @override
  String get wind => round.wind;
  @override
  set wind(String v) => round.wind = v;
}

/// Puts a sample into a round. Manual (the shooter tapped the button) replaces every value; automatic fills empty
/// fields only.
abstract final class WeatherFill {
  /// Writes [c] into [r]; true when anything changed.
  static bool apply(WeatherSample c, Round r, {required bool manual}) => applyTo(c, RoundConditions(r), manual: manual);

  /// [apply] for anything with [Conditions].
  static bool applyTo(WeatherSample c, Conditions r, {required bool manual}) {
    var changed = false;
    final t = c.temperatureC, h = c.humidityPct, s = c.sky, w = c.wind;
    if (t != null && (manual || r.temperature == null)) {
      r.temperature = jsRound(t);
      changed = true;
    }
    if (h != null && (manual || r.humidity == null)) {
      r.humidity = jsRound(h);
      changed = true;
    }
    if (s != null && (manual || r.sky.isEmpty)) {
      r.sky = s.rawValue;
      changed = true;
    }
    if (w != null && (manual || r.wind.isEmpty)) {
      r.wind = w.rawValue;
      changed = true;
    }
    return changed;
  }

  /// "Filled from your location at 09:41: Sun, 24°C, 55% humidity, wind 12 km/h. Change any value you like."
  static String summary(WeatherSample c, {required String at}) {
    final bits = <String>[
      if (c.sky case final s?) s.displayName,
      if (c.temperatureC case final t?) '${jsRound(t).toInt()}°C',
      if (c.humidityPct case final h?) '${jsRound(h).toInt()}% humidity',
      if (c.windKmh case final w?) 'wind ${jsRound(w).toInt()} km/h',
    ];
    return 'Filled from your location at $at: ${bits.join(', ')}. Change any value you like.';
  }

  /// The page's `autoWeather` rule plus the network policy: once per round, only before the first target, only when
  /// the conditions are still empty, never with Data Saver on (Swift: Low Data Mode).
  static bool shouldAutoFill(
    Round r, {
    required bool enabled,
    required bool started,
    required bool alreadyTried,
    required bool networkAllowsAutomatic,
  }) {
    if (!enabled || started || alreadyTried || !networkAllowsAutomatic) return false;
    return r.temperature == null && r.humidity == null && r.sky.isEmpty;
  }

  /// JavaScript `Math.round`.
  static double jsRound(double x) => JSMath.round(x);
}

/// What can go wrong getting the weather, in the 7.x page's words.
enum WeatherError implements UserFacingError {
  /// The address could not be built.
  badURL,

  /// The answer had no current conditions.
  noData,

  /// The shooter refused location for this app.
  locationDenied,

  /// The phone could not tell where it is.
  locationUnavailable,

  /// No position within the time limit.
  timeout;

  @override
  String get message => switch (this) {
    WeatherError.locationDenied => 'Location is off for this app.',
    WeatherError.locationUnavailable || WeatherError.timeout => 'Could not find your location.',
    WeatherError.badURL || WeatherError.noData => 'Could not get the weather.',
  };

  @override
  String? get recovery => switch (this) {
    WeatherError.locationDenied => 'Allow it in your phone settings, or type the values.',
    _ => 'Check your connection, or type the values.',
  };

  @override
  String get text {
    final r = recovery;
    return r == null ? message : '$message $r';
  }
}

/// Anything that can answer "what is the weather here".
abstract interface class WeatherService {
  /// The current conditions at [latitude], [longitude].
  Future<WeatherSample> current({required double latitude, required double longitude});
}

/// The credit Open-Meteo's licence (CC BY 4.0) asks for wherever its data is shown. Plain text, no link
/// (Swift: `OpenMeteoClient.attribution`).
const openMeteoAttribution = 'Weather data by Open-Meteo.com';

/// Open-Meteo, no key, one request.
final class OpenMeteoClient implements WeatherService {
  /// A client over [http] (default: dart:io with the retry).
  OpenMeteoClient({TrapHttpClient? http}) : _http = http ?? IoHttpClient();

  /// The one host the app talks to.
  static const host = 'api.open-meteo.com';

  /// The credit shown with its data ([openMeteoAttribution]).
  static const attribution = openMeteoAttribution;

  /// The forecast endpoint.
  static const endpoint = 'https://$host/v1/forecast';

  final TrapHttpClient _http;

  /// Same query as the 7.x page. The position is rounded to two places (about 1 km) before it leaves the phone
  /// (App Store handover, 10 Dec 2026); the commas of `current` stay as they are, as in the Swift URL.
  static Uri? url({required double latitude, required double longitude}) {
    if (!latitude.isFinite || !longitude.isFinite) return null;
    return Uri.tryParse(
      '$endpoint?latitude=${latitude.toStringAsFixed(2)}&longitude=${longitude.toStringAsFixed(2)}'
      '&current=temperature_2m,relative_humidity_2m,precipitation,weather_code,cloud_cover,wind_speed_10m'
      '&wind_speed_unit=kmh&timezone=auto',
    );
  }

  @override
  Future<WeatherSample> current({required double latitude, required double longitude}) async {
    final u = url(latitude: latitude, longitude: longitude);
    if (u == null) throw WeatherError.badURL;
    return parse(await _http.get(Endpoint(u)));
  }

  /// Reads the `current` object of an answer; throws [WeatherError.noData] without one.
  static WeatherSample parse(Uint8List data) {
    final Object? root;
    try {
      root = jsonDecode(utf8.decode(data));
    } on FormatException {
      throw WeatherError.noData;
    }
    final c = root is Map ? root['current'] : null;
    if (c is! Map) throw WeatherError.noData;
    double? n(String k) => c[k] is num ? (c[k] as num).toDouble() : null;
    final code = n('weather_code');
    return WeatherSample(
      temperatureC: n('temperature_2m'),
      humidityPct: n('relative_humidity_2m'),
      precipitationMm: n('precipitation'),
      weatherCode: code?.isFinite ?? false ? code!.truncate() : null,
      cloudCoverPct: n('cloud_cover'),
      windKmh: n('wind_speed_10m'),
    );
  }
}
