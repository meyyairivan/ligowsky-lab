// Twin of Packages/TrapApp/Tests/TrapAppTests/FinalsWeatherTests.swift (3 tests, same names): the Weather button on
// a final (owner, 23 Dec 2026) is the same fill as on a round. Below them, the button and the scorecard on screen.

import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/app_section.dart';
import 'package:ligowsky/finals_model.dart';
import 'package:ligowsky/weather_model.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_data/trap_data.dart';
import 'package:trap_platform/trap_platform.dart';
import 'package:trap_weather/trap_weather.dart';

import 'a7_screens_test.dart' show a7App;
import 'support/pump.dart';

/// Always the same weather, or no data.
final class _Service implements WeatherService {
  const _Service({this.fails = false});
  final bool fails;

  @override
  Future<WeatherSample> current({required double latitude, required double longitude}) async {
    if (fails) throw WeatherError.noData;
    return const WeatherSample(
      temperatureC: 24,
      humidityPct: 55,
      precipitationMm: 0,
      weatherCode: 1,
      cloudCoverPct: 40,
      windKmh: 12,
    );
  }
}

/// A position that does [before] first.
final class _Location implements LocationOnce {
  _Location(this.before);
  final Future<void> Function() before;

  @override
  Future<bool> get isDenied async => false;

  @override
  Future<Coordinates> fetch({Duration timeout = const Duration(seconds: 25)}) async {
    await before();
    return const Coordinates(1, 2);
  }
}

Future<(FinalsModel, InMemoryFinalsStore)> openFinals() async {
  final store = InMemoryFinalsStore();
  final model = await FinalsModel.open(store: store, defaults: MemoryKeyValueStore());
  await model.newFinal();
  return (model, store);
}

void main() {
  test('testFillsAndSavesTheFinal', () async {
    final (finals, store) = await openFinals();
    final weather = WeatherModel(service: const _Service(), location: ScriptedLocation());
    await weather.fillFinal(finals);
    final saved = (await store.all()).single;
    expect((saved.sky, saved.wind), ('part', 'light'));
    expect((saved.temperature, saved.humidity), (24, 55));
    expect(weather.stateFor(finals.current.id), isA<WeatherFilled>());
    // the message belongs to this final only
    expect(weather.stateFor('another'), isA<WeatherIdle>());
    await finals.newFinal();
    expect(weather.stateFor(finals.current.id), isA<WeatherIdle>());
  });

  test('testAFinalLeftMeanwhileIsNotFilled', () async {
    final (finals, _) = await openFinals();
    final weather = WeatherModel(service: const _Service(), location: _Location(finals.newFinal));
    await weather.fillFinal(finals);
    expect(finals.current.sky, '');
    expect(finals.current.temperature, isNull);
    expect(weather.state, isA<WeatherIdle>());
  });

  test('testAFailureKeepsWhatWasTyped', () async {
    final (finals, _) = await openFinals();
    await finals.update((f) => f.temperature = 30);
    final weather = WeatherModel(service: const _Service(fails: true), location: ScriptedLocation());
    await weather.fillFinal(finals);
    expect(finals.current.temperature, 30);
    expect(weather.stateFor(finals.current.id), isA<WeatherFailed>());
  });

  for (final size in const [Size(360, 800), Size(800, 1280), Size(1280, 800)]) {
    testWidgets('the Weather button on a final fills it at ${size.width.toInt()} × ${size.height.toInt()}', (
      tester,
    ) async {
      final app = await a7App(
        weather: const _Service(),
        location: ScriptedLocation(),
        network: NetworkMonitor(isReachable: true),
      );
      await app.finals.newFinal();
      await app.finals.openFinal(app.finals.current);
      await pumpApp(tester, app, size: size, section: AppSection.record);
      expect(control('finals.weatherLine'), findsNothing);
      expect(tester.widget<Text>(control('finals.weatherCredit')).data, WeatherModel.attribution);
      await tapControl(tester, 'finals.weather');
      await tester.runAsync(() => app.weather.running);
      await tester.pumpAndSettle();
      expect((app.finals.current.sky, app.finals.current.temperature), ('part', 24));
      expect(tester.widget<Text>(control('finals.weatherLine')).data, startsWith('Filled from your location at '));
      expect(app.record.round.sky, '', reason: 'the round behind the final keeps its own conditions');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets("without a connection a final says so, and the round's form does not", (tester) async {
    final app = await a7App(
      weather: const _Service(),
      location: ScriptedLocation(),
      network: NetworkMonitor(), // not reachable until the phone says so
    );
    await app.finals.openFinal(FinalsRound.create());
    await pumpApp(tester, app, section: AppSection.record);
    await tapControl(tester, 'finals.weather');
    await tester.pumpAndSettle();
    expect(find.text('No connection. Type the values.'), findsOneWidget);
    await app.finals.leave();
    await tester.pumpAndSettle();
    expect(control('record.weather'), findsOneWidget);
    expect(find.text('No connection. Type the values.'), findsNothing);
  });
}
