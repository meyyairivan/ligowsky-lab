// Port of Packages/TrapPlatform/Sources/TrapPlatform/NetworkMonitor.swift. Android: `ConnectivityManager`'s default
// network (ACCESS_NETWORK_STATE, owner's decision 20 Nov 2026) and Data Saver from `getRestrictBackgroundStatus`
// (Swift: Low Data Mode). Data Saver counts as on whether or not the shooter gave the app unrestricted data.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'channels.dart';

/// The network path. The app has exactly one network use, the optional weather fill, and this decides whether it
/// runs.
///
/// - [isConstrained] is Data Saver: no automatic fetches, a tap on Weather still works.
/// - [isExpensive] is a metered network (mobile data, a hotspot): automatic fetches allowed (one small request).
/// - Not reachable: the conditions stay editable and nothing is reported as an error.
class NetworkMonitor extends ChangeNotifier {
  /// A monitor with fixed values: tests and demo mode.
  NetworkMonitor({
    this.isReachable = false,
    this.isExpensive = false,
    this.isConstrained = false,
    this.interface = 'none',
  });

  /// A network that can reach the internet.
  bool isReachable;

  /// Metered.
  bool isExpensive;

  /// Data Saver on.
  bool isConstrained;

  /// "wifi", "cellular", "wired", "other" or "none".
  String interface;

  /// Automatic (unasked) fetches are allowed only on a reachable network without Data Saver.
  bool get allowsAutomaticFetch => isReachable && !isConstrained;

  /// A tap may try on any reachable network, Data Saver or not.
  bool get allowsManualFetch => isReachable;

  /// New readings.
  void update({bool? reachable, bool? expensive, bool? constrained, String? interface}) {
    isReachable = reachable ?? isReachable;
    isExpensive = expensive ?? isExpensive;
    isConstrained = constrained ?? isConstrained;
    this.interface = interface ?? this.interface;
    notifyListeners();
  }

  /// "wifi", with " (Data Saver)" when it is on: the support bundle and the debug screen.
  String get line => interface + (isConstrained ? ' (Data Saver)' : '');
}

/// The phone's readings through the `ligowsky/platform` channel, updated as the network changes.
final class ChannelNetworkMonitor extends NetworkMonitor {
  /// Starts listening.
  ChannelNetworkMonitor() {
    unawaited(_read());
    _subscription = PlatformChannels.events('network').listen(_apply);
  }

  StreamSubscription<Map<Object?, Object?>>? _subscription;

  Future<void> _read() async {
    try {
      final m = await PlatformChannels.methods.invokeMapMethod<Object?, Object?>('network');
      if (m != null) _apply(m);
    } on PlatformException {
      // unknown: treated as not reachable, so nothing is fetched by itself
    } on MissingPluginException {
      // a host without the plugin
    }
  }

  void _apply(Map<Object?, Object?> m) {
    final r = m['reachable'], e = m['metered'], c = m['dataSaver'], i = m['interface'];
    update(
      reachable: r is bool ? r : null,
      expensive: e is bool ? e : null,
      constrained: c is bool ? c : null,
      interface: i is String ? i : null,
    );
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
