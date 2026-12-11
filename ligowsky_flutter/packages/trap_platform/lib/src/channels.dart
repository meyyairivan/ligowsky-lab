// The two channels of trap_platform's Kotlin plugin (`TrapPlatformPlugin.kt`) that are new in phase A7. The four
// channels of phases A5 and A6 (`ligowsky/screen`, `ligowsky/folders`, `ligowsky/share`, `ligowsky/files`) keep their
// names and moved into the same plugin.

import 'package:flutter/services.dart';

/// The method and event channels of the phone's platform services.
abstract final class PlatformChannels {
  /// Calls: device facts, power, network, notifications, location, the keystore, the owner check, the photo picker.
  static const methods = MethodChannel('ligowsky/platform');

  static const _events = EventChannel('ligowsky/platform/events');
  static Stream<Map<Object?, Object?>>? _stream;

  /// Changes the phone reports, of one [kind] ("power", "network").
  static Stream<Map<Object?, Object?>> events(String kind) {
    final all = _stream ??= _events
        .receiveBroadcastStream()
        .where((e) => e is Map)
        .map((e) => e as Map<Object?, Object?>)
        .handleError((Object _) {}, test: (e) => e is PlatformException || e is MissingPluginException)
        .asBroadcastStream();
    return all.where((m) => m['kind'] == kind);
  }
}
