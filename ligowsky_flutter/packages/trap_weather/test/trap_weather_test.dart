// Twin of Packages/TrapWeather/Tests/TrapWeatherTests/TrapWeatherTests.swift (5 tests, same names).

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_weather/trap_weather.dart';

Uint8List bytes(String s) => Uint8List.fromList(utf8.encode(s));

Round round() => Round(id: 'r', createdAt: '', date: '2026-10-22', startTime: '09:00');

void main() {
  test('testSkyAndWindMatchWebApp', () {
    // skyFrom: rain by precipitation or WMO code, then cloud cover bands
    expect(const WeatherSample(precipitationMm: 0.2, cloudCoverPct: 10).sky, Sky.rain);
    for (final code in [51, 67, 71, 77, 80, 86, 95, 99]) {
      expect(WeatherSample(weatherCode: code, cloudCoverPct: 0).sky, Sky.rain, reason: 'code $code');
    }
    for (final code in [0, 3, 45, 48, 50, 68, 70, 78, 79, 87, 94]) {
      expect(WeatherSample(weatherCode: code, cloudCoverPct: 0).sky, isNot(Sky.rain), reason: 'code $code');
    }
    expect(const WeatherSample(weatherCode: 1).sky, isNull);
    expect(const WeatherSample(cloudCoverPct: 24.9).sky, Sky.sun);
    expect(const WeatherSample(cloudCoverPct: 25).sky, Sky.part);
    expect(const WeatherSample(cloudCoverPct: 69.9).sky, Sky.part);
    expect(const WeatherSample(cloudCoverPct: 70).sky, Sky.overcast);
    // windFrom
    expect(const WeatherSample().wind, isNull);
    expect(const WeatherSample(windKmh: 5.9).wind, Wind.calm);
    expect(const WeatherSample(windKmh: 6).wind, Wind.light);
    expect(const WeatherSample(windKmh: 19.9).wind, Wind.light);
    expect(const WeatherSample(windKmh: 20).wind, Wind.moderate);
    expect(const WeatherSample(windKmh: 38.9).wind, Wind.moderate);
    expect(const WeatherSample(windKmh: 39).wind, Wind.strong);
  });

  test('testFillManualAndAutomatic', () {
    final r = round()
      ..temperature = 30
      ..sky = 'sun';
    const c = WeatherSample(
      temperatureC: 23.6,
      humidityPct: 54.5,
      precipitationMm: 0,
      weatherCode: 3,
      cloudCoverPct: 80,
      windKmh: 12,
    );
    expect(WeatherFill.apply(c, r, manual: false), isTrue);
    expect(r.temperature, 30, reason: 'automatic keeps a typed value');
    expect(r.sky, 'sun');
    expect(r.humidity, 55, reason: 'JavaScript Math.round: 54.5 goes up');
    expect(r.wind, 'light');
    expect(WeatherFill.apply(c, r, manual: true), isTrue);
    expect(r.temperature, 24);
    expect(r.sky, 'overcast');
    expect(
      WeatherFill.summary(c, at: '09:41'),
      'Filled from your location at 09:41: Overcast, 24°C, 55% humidity, wind 12 km/h. Change any value you like.',
    );
    expect(WeatherFill.apply(const WeatherSample(), r, manual: true), isFalse, reason: 'nothing to fill');
  });

  test('testFillsAFinalLikeARound', () {
    final f = FinalsRound(id: 'f', createdAt: '', date: '2026-12-23', startTime: '09:00')..temperature = 30;
    const c = WeatherSample(
      temperatureC: 23.6,
      humidityPct: 54.5,
      precipitationMm: 0,
      weatherCode: 3,
      cloudCoverPct: 80,
      windKmh: 12,
    );
    expect(WeatherFill.applyTo(c, FinalsConditions(f), manual: true), isTrue);
    expect((f.temperature, f.humidity), (24, 55));
    expect((f.sky, f.wind), ('overcast', 'light'));
  });

  test('testAutoFillPolicy', () {
    final empty = round();
    expect(
      WeatherFill.shouldAutoFill(
        empty,
        enabled: true,
        started: false,
        alreadyTried: false,
        networkAllowsAutomatic: true,
      ),
      isTrue,
    );
    expect(
      WeatherFill.shouldAutoFill(
        empty,
        enabled: true,
        started: false,
        alreadyTried: false,
        networkAllowsAutomatic: false,
      ),
      isFalse,
      reason: 'Data Saver (Swift: Low Data Mode)',
    );
    expect(
      WeatherFill.shouldAutoFill(
        empty,
        enabled: true,
        started: true,
        alreadyTried: false,
        networkAllowsAutomatic: true,
      ),
      isFalse,
      reason: 'round started',
    );
    expect(
      WeatherFill.shouldAutoFill(
        empty,
        enabled: false,
        started: false,
        alreadyTried: false,
        networkAllowsAutomatic: true,
      ),
      isFalse,
    );
    final typed = round()..humidity = 40;
    expect(
      WeatherFill.shouldAutoFill(
        typed,
        enabled: true,
        started: false,
        alreadyTried: false,
        networkAllowsAutomatic: true,
      ),
      isFalse,
    );
  });

  test('testURLAndParsing', () async {
    final url = OpenMeteoClient.url(latitude: 25.123456, longitude: 55.98761);
    expect(
      url.toString(),
      'https://api.open-meteo.com/v1/forecast?latitude=25.12&longitude=55.99&current=temperature_2m,'
      'relative_humidity_2m,precipitation,weather_code,cloud_cover,wind_speed_10m&wind_speed_unit=kmh&timezone=auto',
    );
    const json =
        '{"current":{"temperature_2m":31.4,"relative_humidity_2m":48,"precipitation":0,"weather_code":1,'
        '"cloud_cover":12,"wind_speed_10m":9.7}}';
    final s = OpenMeteoClient.parse(bytes(json));
    expect(
      s,
      const WeatherSample(
        temperatureC: 31.4,
        humidityPct: 48,
        precipitationMm: 0,
        weatherCode: 1,
        cloudCoverPct: 12,
        windKmh: 9.7,
      ),
    );
    expect(s.sky, Sky.sun);
    expect(s.wind, Wind.light);
    expect(() => OpenMeteoClient.parse(bytes('{}')), throwsA(WeatherError.noData));
    // Swift checks its URLSession configuration here; the Dart twin checks the same promises of the request:
    // a 15 s limit per attempt, no waiting, nothing cached or kept between requests (a new client each time).
    expect(Endpoint(url!).timeout, const Duration(seconds: 15));
    var opened = 0;
    final client = IoHttpClient(
      transport: (url, headers, timeout) async {
        opened += 1;
        expect(timeout, const Duration(seconds: 15));
        expect(headers.keys, isNot(contains('If-None-Match')));
        expect(headers.keys, isNot(contains('If-Modified-Since')));
        return HttpReply(200, bytes(json));
      },
    );
    await client.get(Endpoint(url));
    await client.get(Endpoint(url));
    expect(opened, 2, reason: 'each request goes out; nothing is answered from a cache');
  });
}
