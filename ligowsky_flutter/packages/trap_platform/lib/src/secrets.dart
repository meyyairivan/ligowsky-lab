// Port of Packages/TrapPlatform/Sources/TrapPlatform/Keychain.swift.
//
// Android has no Keychain for small data: the Android Keystore holds keys, not values. `KeystoreSecretStore` keeps
// each value encrypted (AES-256-GCM) in the app's private files, under a key made in the Android Keystore that never
// leaves it. Like `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`, nothing is synced or restored to another device:
// the files are excluded from Android backup (gate A3 row 7). Unlike the iOS Keychain, uninstalling the app removes
// the key and the values with it (owner's decision, 20 Nov 2026).

import 'dart:async';

import 'package:flutter/services.dart';

import 'channels.dart';

/// A place for small secrets, keyed by name. The app uses the Keystore; tests and demo mode use memory.
abstract interface class SecretStore {
  /// The stored bytes, or null when nothing is stored under [key].
  Future<Uint8List?> data(String key);

  /// Stores [data] under [key], replacing what was there.
  Future<void> set(Uint8List data, String key);

  /// Removes [key]; no error when it was not there.
  Future<void> remove(String key);
}

/// A keystore call that failed, with Android's error code for the log. Never shown to the shooter as is.
final class SecretStoreError implements Exception {
  /// Failed with [code].
  const SecretStoreError(this.code);

  /// The channel's error code.
  final String code;

  @override
  String toString() => 'SecretStoreError($code)';
}

/// Values encrypted under an Android Keystore key, through the `ligowsky/platform` channel. The Kotlin side works
/// on its own thread.
final class KeystoreSecretStore implements SecretStore {
  /// The caller.
  const KeystoreSecretStore();

  Future<T?> _call<T>(String method, Map<String, Object?> args) async {
    try {
      return await PlatformChannels.methods.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw SecretStoreError(e.code);
    } on MissingPluginException {
      throw const SecretStoreError('no-plugin');
    }
  }

  @override
  Future<Uint8List?> data(String key) => _call<Uint8List>('secretGet', {'key': key});

  @override
  Future<void> set(Uint8List data, String key) => _call<void>('secretSet', {'key': key, 'data': data});

  @override
  Future<void> remove(String key) => _call<void>('secretRemove', {'key': key});
}

/// Secrets in memory, for tests, previews and demo mode.
final class MemorySecretStore implements SecretStore {
  /// An empty store.
  MemorySecretStore();

  final _items = <String, Uint8List>{};

  @override
  Future<Uint8List?> data(String key) async => _items[key];

  @override
  Future<void> set(Uint8List data, String key) async => _items[key] = Uint8List.fromList(data);

  @override
  Future<void> remove(String key) async => _items.remove(key);
}
