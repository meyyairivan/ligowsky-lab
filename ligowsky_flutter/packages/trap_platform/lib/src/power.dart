// Port of Packages/TrapPlatform/Sources/TrapPlatform/PowerMonitor.swift. Android: battery from the sticky
// `ACTION_BATTERY_CHANGED`, battery saver from `PowerManager.isPowerSaveMode` (Swift: Low Power Mode), thermal state
// from `PowerManager.getCurrentThermalStatus` (Android 10 and later; nominal before). No permission.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'channels.dart';

/// Plugged in or not (Swift: `UIDevice.BatteryState`).
enum BatteryState {
  /// Not known.
  unknown,

  /// On battery.
  unplugged,

  /// Charging.
  charging,

  /// Plugged in and full.
  full,
}

/// How hot the phone is (Swift: `ProcessInfo.ThermalState`). Android's seven statuses fold into four:
/// none → nominal, light and moderate → fair, severe → serious, critical, emergency and shutdown → critical.
enum ThermalState {
  /// Normal.
  nominal,

  /// Warm.
  fair,

  /// Hot: the system slows things down.
  serious,

  /// Too hot.
  critical;

  /// Android's `PowerManager.THERMAL_STATUS_*` (0 none … 6 shutdown) as a state.
  static ThermalState ofAndroid(int status) => switch (status) {
    <= 0 => ThermalState.nominal,
    1 || 2 => ThermalState.fair,
    3 => ThermalState.serious,
    _ => ThermalState.critical,
  };
}

/// One piece of advice the screens act on.
sealed class PowerAdvice {
  const PowerAdvice();

  /// Nothing to say.
  static const normal = NormalPower._();

  /// Save power: slower level meter, round audio off by default.
  const factory PowerAdvice.conserve(String message) = ConservePower;

  /// Say so before Start; the shooter decides.
  const factory PowerAdvice.critical(String message) = CriticalPower;

  /// True for conserve and critical.
  bool get isConserving => this is! NormalPower;

  /// The line to show, or null.
  String? get message => switch (this) {
    NormalPower() => null,
    ConservePower(:final text) || CriticalPower(:final text) => text,
  };
}

/// [PowerAdvice.normal].
final class NormalPower extends PowerAdvice {
  const NormalPower._();
}

/// [PowerAdvice.conserve].
final class ConservePower extends PowerAdvice {
  /// With the line [text].
  const ConservePower(this.text);

  /// The line.
  final String text;

  @override
  bool operator ==(Object other) => other is ConservePower && other.text == text;

  @override
  int get hashCode => text.hashCode;
}

/// [PowerAdvice.critical].
final class CriticalPower extends PowerAdvice {
  /// With the line [text].
  const CriticalPower(this.text);

  /// The line.
  final String text;

  @override
  bool operator ==(Object other) => other is CriticalPower && other.text == text;

  @override
  int get hashCode => text.hashCode;
}

/// Battery, battery saver and thermal state, with one piece of advice the screens can act on.
///
/// What the timer costs: capture runs with small buffers and the screen stays on. That is the single biggest
/// battery draw in the app, so the advice is about the timer: **conserve** slows the level meter (5 Hz instead of 20)
/// and does not suggest round audio; **critical** says so before Start.
class PowerMonitor extends ChangeNotifier {
  /// A monitor that reads nothing: tests and demo mode set [update] themselves.
  PowerMonitor();

  /// Battery level 0–1, or -1 when unknown.
  double batteryLevel = -1;

  /// Plugged in or not.
  BatteryState batteryState = BatteryState.unknown;

  /// Battery saver (Swift: Low Power Mode).
  bool isLowPowerMode = false;

  /// How hot the phone is.
  ThermalState thermalState = ThermalState.nominal;

  /// The advice for the values above.
  PowerAdvice advice = PowerAdvice.normal;

  /// Level-meter refresh the Timer screen should use.
  double get levelMeterHz => advice.isConserving ? 5 : 20;

  /// Whether to pre-tick "Record round audio" for a new session.
  bool get suggestRoundAudio => !advice.isConserving;

  /// Takes new readings and works out the advice.
  void update({double? level, BatteryState? state, bool? lowPower, ThermalState? thermal}) {
    batteryLevel = level ?? batteryLevel;
    batteryState = state ?? batteryState;
    isLowPowerMode = lowPower ?? isLowPowerMode;
    thermalState = thermal ?? thermalState;
    final next = adviceFor(level: batteryLevel, state: batteryState, lowPower: isLowPowerMode, thermal: thermalState);
    advice = next;
    notifyListeners();
  }

  /// Pure, so it is testable (Swift: `PowerMonitor.advice`). The words name battery saver where Swift names Low
  /// Power Mode.
  static PowerAdvice adviceFor({
    required double level,
    required BatteryState state,
    required bool lowPower,
    required ThermalState thermal,
  }) {
    if (thermal == ThermalState.critical) {
      return const PowerAdvice.critical(
        'The phone is too hot. Let it cool before timing; the microphone may be throttled.',
      );
    }
    final charging = state == BatteryState.charging || state == BatteryState.full;
    if (!charging && level >= 0 && level < 0.10) {
      return const PowerAdvice.critical(
        'Battery under 10 %. Plug in, or expect timing to stop when the phone shuts down.',
      );
    }
    if (thermal == ThermalState.serious) {
      return const PowerAdvice.conserve('The phone is hot. The level meter updates less often until it cools.');
    }
    if (lowPower) {
      return const PowerAdvice.conserve(
        'Battery saver is on. The level meter updates less often; round audio is off by default.',
      );
    }
    if (!charging && level >= 0 && level < 0.20) {
      return const PowerAdvice.conserve('Battery under 20 %. Round audio is off by default.');
    }
    return PowerAdvice.normal;
  }
}

/// The phone's readings through the `ligowsky/platform` channel; updated when the battery, battery saver or the
/// thermal state changes.
final class ChannelPowerMonitor extends PowerMonitor {
  /// Starts listening.
  ChannelPowerMonitor() {
    unawaited(_read());
    _subscription = PlatformChannels.events('power').listen(_apply);
  }

  StreamSubscription<Map<Object?, Object?>>? _subscription;

  Future<void> _read() async {
    try {
      final m = await PlatformChannels.methods.invokeMapMethod<Object?, Object?>('power');
      if (m != null) _apply(m);
    } on PlatformException {
      // no readings: the advice stays normal
    } on MissingPluginException {
      // a host without the plugin (a widget test)
    }
  }

  void _apply(Map<Object?, Object?> m) {
    final level = m['level'], state = m['state'], saver = m['powerSave'], thermal = m['thermal'];
    update(
      level: level is num ? level.toDouble() : null,
      state: switch (state) {
        'charging' => BatteryState.charging,
        'full' => BatteryState.full,
        'unplugged' => BatteryState.unplugged,
        _ => BatteryState.unknown,
      },
      lowPower: saver is bool ? saver : null,
      thermal: thermal is int ? ThermalState.ofAndroid(thermal) : null,
    );
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
