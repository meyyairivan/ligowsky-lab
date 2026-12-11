// The Android half of Packages/TrapWeather/Sources/TrapWeather/LocationOnce.swift (the interface is in
// trap_weather). Kotlin `LocationManager`, coarse location only (ACCESS_COARSE_LOCATION, owner's decision 20 Nov
// 2026: kilometre accuracy, as `kCLLocationAccuracyKilometer`). The permission is asked by the first fetch, which is
// the first weather action, never at launch.

import 'package:flutter/services.dart';
import 'package:trap_weather/trap_weather.dart';

import 'channels.dart';

/// One position through the `ligowsky/platform` channel: a recent last-known position if there is one, else one
/// fresh fix, within the time limit.
final class ChannelLocation implements LocationOnce {
  /// The caller.
  const ChannelLocation();

  @override
  Future<bool> get isDenied async {
    try {
      return await PlatformChannels.methods.invokeMethod<String>('locationStatus') == 'denied';
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<Coordinates> fetch({Duration timeout = const Duration(seconds: 25)}) async {
    final Map<Object?, Object?>? m;
    try {
      m = await PlatformChannels.methods.invokeMapMethod<Object?, Object?>('location', {
        'timeoutMs': timeout.inMilliseconds,
      });
    } on PlatformException catch (e) {
      throw switch (e.code) {
        'denied' => WeatherError.locationDenied,
        'timeout' => WeatherError.timeout,
        _ => WeatherError.locationUnavailable,
      };
    } on MissingPluginException {
      throw WeatherError.locationUnavailable;
    }
    final lat = m?['latitude'], lon = m?['longitude'];
    if (lat is! num || lon is! num) throw WeatherError.locationUnavailable;
    return Coordinates(lat.toDouble(), lon.toDouble());
  }
}

/// A fixed answer: tests and demo mode.
final class ScriptedLocation implements LocationOnce {
  /// Answers [coordinates], or throws [error] when set.
  ScriptedLocation({this.coordinates = const Coordinates(25.2, 55.3), this.error});

  /// The position given.
  Coordinates coordinates;

  /// Thrown instead, when set.
  WeatherError? error;

  /// How often [fetch] was called.
  int fetches = 0;

  @override
  Future<bool> get isDenied async => error == WeatherError.locationDenied;

  @override
  Future<Coordinates> fetch({Duration timeout = const Duration(seconds: 25)}) async {
    fetches += 1;
    final e = error;
    if (e != null) throw e;
    return coordinates;
  }
}
