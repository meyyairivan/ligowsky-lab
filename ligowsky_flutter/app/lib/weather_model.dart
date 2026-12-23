// Port of Packages/TrapApp/Sources/TrapApp/WeatherModel.swift: the optional weather fill, the app's only network
// call. Expected failures are states with a line of text, never dialogs (CLAUDE.md rule 11); the conditions stay
// editable whatever happens.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_platform/trap_platform.dart' show NetworkMonitor, TrapLog;
import 'package:trap_weather/trap_weather.dart';

import 'finals_model.dart';
import 'record_model.dart';

/// Idle, fetching, filled or failed.
sealed class WeatherState {
  const WeatherState();
}

/// Nothing to show.
final class WeatherIdle extends WeatherState {
  /// The state.
  const WeatherIdle();
}

/// "Getting the weather…"
final class WeatherFetching extends WeatherState {
  /// The state.
  const WeatherFetching();
}

/// The summary line.
final class WeatherFilled extends WeatherState {
  /// With [line].
  const WeatherFilled(this.line);

  /// "Filled from your location at 09:41: …"
  final String line;
}

/// The failure line.
final class WeatherFailed extends WeatherState {
  /// With [line].
  const WeatherFailed(this.line);

  /// "Could not get the weather. …"
  final String line;
}

/// The weather fill for the Record screen.
class WeatherModel extends ChangeNotifier {
  /// A model over [service] and [location].
  WeatherModel({required this._service, required this._location, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  /// "Weather data by Open-Meteo.com", shown with the weather on Record and in Settings (licence requirement).
  static const attribution = openMeteoAttribution;

  final WeatherService _service;
  final LocationOnce _location;
  final DateTime Function() _clock;

  /// Round ids the automatic fill already tried, so it runs once per round.
  final Set<String> _tried = {};

  WeatherState _state = const WeatherIdle();

  /// The round or final [state] is about.
  String _target = '';
  Future<void> _running = Future.value();

  /// What the fill is doing.
  WeatherState get state => _state;

  /// What the line under the conditions of the round or final [id] says: one's message never shows on another.
  WeatherState stateFor(String id) => id == _target ? _state : const WeatherIdle();

  /// The fill in progress, for tests.
  Future<void> get running => _running;

  void _set(WeatherState s) {
    _state = s;
    notifyListeners();
  }

  /// Automatic fill when a round is opened: once, before the first target, empty conditions, a network without
  /// Data Saver.
  void autoFill(RecordModel record, {required bool enabled, required NetworkMonitor network}) {
    final r = record.round;
    if (!WeatherFill.shouldAutoFill(
      r,
      enabled: enabled,
      started: r.hasData,
      alreadyTried: _tried.contains(r.id),
      networkAllowsAutomatic: network.allowsAutomaticFetch,
    )) {
      return;
    }
    _tried.add(r.id);
    _running = _fillRound(record, manual: false);
    unawaited(_running);
  }

  /// The Weather button on a round. Overwrites the conditions with what the service reports.
  void manualFill(RecordModel record, {required NetworkMonitor network}) =>
      _manual(record.round.id, network, () => _fillRound(record, manual: true));

  /// The Weather button on a final, as on a round (Swift: `manualFill(_ finals:)`).
  void manualFillFinal(FinalsModel finals, {required NetworkMonitor network}) =>
      _manual(finals.current.id, network, () => fillFinal(finals));

  void _manual(String id, NetworkMonitor network, Future<void> Function() fill) {
    if (_state is WeatherFetching) return;
    if (!network.allowsManualFetch) {
      _target = id;
      _set(const WeatherFailed('No connection. Type the values.'));
      return;
    }
    _running = fill();
    unawaited(_running);
  }

  Future<void> _fillRound(RecordModel record, {required bool manual}) => _fill(
    manual: manual,
    current: () => record.round.id,
    apply: (sample) => record.updateSetup((r) => WeatherFill.apply(sample, r, manual: manual)),
  );

  /// Fills the final on the Record screen (Swift: `fill(_ finals:)`).
  Future<void> fillFinal(FinalsModel finals) => _fill(
    manual: true,
    current: () => finals.current.id,
    apply: (sample) => finals.update((f) => WeatherFill.applyTo(sample, FinalsConditions(f), manual: true)),
  );

  /// [current] is asked again after the wait: a round or final left in the meantime is not filled.
  Future<void> _fill({
    required bool manual,
    required String Function() current,
    required Future<void> Function(WeatherSample sample) apply,
  }) async {
    final id = current();
    _target = id;
    _set(const WeatherFetching());
    try {
      final here = await _location.fetch();
      final sample = await _service.current(latitude: here.latitude, longitude: here.longitude);
      if (current() != id) {
        _set(const WeatherIdle());
        return;
      }
      await apply(sample);
      _set(WeatherFilled(WeatherFill.summary(sample, at: DateText.hourMinute(_clock()))));
    } on Object catch (e) {
      TrapLog.network.info('weather fill failed', public: {'error': e is UserFacingError ? e.message : e.runtimeType});
      final line = DisplayError.any(e, fallback: 'Could not get the weather.').text;
      _set(manual ? WeatherFailed(line) : const WeatherIdle());
    }
  }
}
