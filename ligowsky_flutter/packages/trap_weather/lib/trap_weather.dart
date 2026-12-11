/// Weather: Open-Meteo client, sky and wind mapping, the fill rules, and the one-shot location interface.
///
/// Mirrors the Swift package `TrapWeather` (phase A7 of `docs/android/phases.md`). Pure Dart over `dart:io`: this
/// is the only package of the app that may open a network connection, and the only host it names is
/// `api.open-meteo.com` (`app/test/gate_test.dart`, `test/gate_test.dart` here).
library;

export 'src/http_client.dart';
export 'src/location.dart';
export 'src/weather.dart';
