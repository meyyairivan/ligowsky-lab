// What the app asks of the phone: keep the screen on while timing, a short vibration, the folder for the app's own
// files (phase A5), the share sheet and the file picker (phase A6), and the photo picker (phase A7). Moved here from
// app/lib/platform.dart in phase A7, unchanged; the Kotlin behind them moved from the app's `MainActivity` into this
// package's plugin with the same channel names. Each is an interface with the phone's implementation beside it, so
// models and tests never touch a channel. Swift: `ScreenAwake` (TrapPlatform), haptics, `ShareLink`,
// `.fileImporter`, `PhotosPicker`.

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:trap_core/trap_core.dart' show DisplayError;
import 'package:trap_io/trap_io.dart';

import 'channels.dart';

/// Keeps the display on. Swift: `ScreenAwake.shared.hold("timer")` / `release("timer")`.
abstract interface class ScreenAwake {
  /// On while [on] is true.
  Future<void> keep({required bool on});
}

/// The system launch screen's ground (ADR-029). Android draws that screen before the app runs, light or dark by the
/// app's night mode; from Android 12 the app sets that mode from its own Dark theme setting, so the launch screen,
/// the logo animation and the app share one ground. Before Android 12 it stays light.
abstract interface class LaunchScreen {
  /// Whether the launch screen of this start was dark. Ask before [setDark].
  Future<bool> wasDark();

  /// Makes the next launch screens dark ([on]) or light.
  Future<void> setDark({required bool on});
}

/// The launch screen through the plugin's `ligowsky/screen` channel.
final class ChannelLaunchScreen implements LaunchScreen {
  /// Creates the caller.
  const ChannelLaunchScreen();

  static const _channel = MethodChannel('ligowsky/screen');

  @override
  Future<bool> wasDark() async {
    try {
      return await _channel.invokeMethod<bool>('launchIsDark') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false; // a host without the channel (a widget test)
    }
  }

  @override
  Future<void> setDark({required bool on}) async {
    try {
      await _channel.invokeMethod<void>('setLaunchDark', on);
    } on PlatformException {
      // the launch screen then keeps its ground; the animation fades from it
    } on MissingPluginException {
      // a host without the channel (a widget test)
    }
  }
}

/// A light launch screen that records what was asked: tests and demo mode.
final class NoLaunchScreen implements LaunchScreen {
  /// Creates it; [dark] is what [wasDark] answers.
  NoLaunchScreen({this.dark = false});

  /// What the launch screen of this start was.
  final bool dark;

  /// Every [setDark], in order.
  final List<bool> calls = [];

  @override
  Future<bool> wasDark() async => dark;

  @override
  Future<void> setDark({required bool on}) async => calls.add(on);
}

/// Short vibrations. Swift: `.sensoryFeedback(.impact(weight: .light))` and `.sensoryFeedback(.warning)`.
abstract interface class Haptics {
  /// A target was recorded.
  void light();

  /// A result was tapped before the direction.
  void warning();
}

/// Where the app keeps its own files.
abstract interface class AppFolders {
  /// The app's private data folder. Nothing outside the app can read it, and it is not in Android backup
  /// (gate A3 row 7).
  Future<Directory> data();
}

/// The screen flag through `MainActivity`'s `ligowsky/screen` channel.
final class ChannelScreenAwake implements ScreenAwake {
  /// Creates the caller.
  const ChannelScreenAwake();

  static const _channel = MethodChannel('ligowsky/screen');

  @override
  Future<void> keep({required bool on}) async {
    try {
      await _channel.invokeMethod<void>('keepScreenOn', on);
    } on PlatformException {
      // the screen then dims as usual; timing is not affected
    } on MissingPluginException {
      // a host without the channel (a widget test, a desktop build before phase D1)
    }
  }
}

/// Does nothing: tests and demo mode.
final class NoScreenAwake implements ScreenAwake {
  /// Creates it.
  NoScreenAwake();

  /// Every call, in order.
  final List<bool> calls = [];

  @override
  Future<void> keep({required bool on}) async => calls.add(on);
}

/// The phone's own haptics, through Flutter. Follows the system setting "Touch feedback".
final class SystemHaptics implements Haptics {
  /// Creates it.
  const SystemHaptics();

  @override
  void light() => unawaited(HapticFeedback.lightImpact());

  @override
  void warning() => unawaited(HapticFeedback.heavyImpact());
}

/// Counts instead of vibrating: tests.
final class NoHaptics implements Haptics {
  /// Creates it.
  NoHaptics();

  /// Light impacts asked for.
  int lights = 0;

  /// Warnings asked for.
  int warnings = 0;

  @override
  void light() => lights += 1;

  @override
  void warning() => warnings += 1;
}

/// Android's `Context.getFilesDir()`, through `MainActivity`'s `ligowsky/folders` channel.
final class ChannelAppFolders implements AppFolders {
  /// Creates the caller.
  const ChannelAppFolders();

  static const _channel = MethodChannel('ligowsky/folders');

  @override
  Future<Directory> data() async {
    final path = await _channel.invokeMethod<String>('filesDir');
    if (path == null || path.isEmpty) throw const FileSystemException('The app has no data folder.');
    return Directory(path);
  }
}

/// The system share sheet (Swift: `UIActivityViewController`). Files made for sharing are written into [folder]
/// first; Android hands the receiving app a read-only address of that one file.
abstract interface class FileSharing {
  /// Where a file is written before it is shared. Emptied before each new export: Android does not say when the
  /// receiving app has finished reading, so the last file stays until the next one is made.
  Future<Directory> folder();

  /// Opens the share sheet for [file], announced as [mimeType], under the heading [title].
  Future<void> share(File file, {required String mimeType, required String title});
}

/// A file the shooter picked.
final class PickedFile {
  /// A picked file.
  const PickedFile({required this.name, required this.bytes, this.tooLarge = false});

  /// Its name, for messages only.
  final String name;

  /// Its content; empty when [tooLarge].
  final Uint8List bytes;

  /// True when the file is over the limit and was not read.
  final bool tooLarge;
}

/// The system file picker (Swift: `.fileImporter`). Android's Storage Access Framework: the shooter picks one
/// document, the app reads that document and nothing else, and needs no storage permission.
abstract interface class FilePicking {
  /// Lets the shooter pick a JSON or text file of at most [maxBytes]. Null when nothing was picked.
  Future<PickedFile?> pick({required int maxBytes});
}

/// The share sheet and the share folder through `MainActivity`'s `ligowsky/share` channel.
final class ChannelFileSharing implements FileSharing {
  /// Creates the caller.
  const ChannelFileSharing();

  static const _channel = MethodChannel('ligowsky/share');

  @override
  Future<Directory> folder() async {
    final path = await _channel.invokeMethod<String>('folder');
    if (path == null || path.isEmpty) throw const FileSystemException('The app has no folder for shared files.');
    return Directory(path);
  }

  @override
  Future<void> share(File file, {required String mimeType, required String title}) async {
    try {
      await _channel.invokeMethod<void>('share', {'path': file.path, 'mimeType': mimeType, 'title': title});
    } on PlatformException {
      throw const DisplayError('The share sheet could not be opened.', recovery: 'Try again.');
    } on MissingPluginException {
      throw const DisplayError('Sharing is not available on this device.');
    }
  }
}

/// The file picker through `MainActivity`'s `ligowsky/files` channel.
final class ChannelFilePicking implements FilePicking {
  /// Creates the caller.
  const ChannelFilePicking();

  static const _channel = MethodChannel('ligowsky/files');

  @override
  Future<PickedFile?> pick({required int maxBytes}) async {
    final Map<Object?, Object?>? picked;
    try {
      picked = await _channel.invokeMethod<Map<Object?, Object?>>('pick', {'maxBytes': maxBytes});
    } on PlatformException {
      throw const DisplayError('The file could not be opened.');
    } on MissingPluginException {
      throw const DisplayError('Picking a file is not available on this device.');
    }
    if (picked == null) return null;
    final name = picked['name'], bytes = picked['bytes'];
    return PickedFile(
      name: name is String ? name : '',
      bytes: bytes is Uint8List ? bytes : Uint8List(0),
      tooLarge: picked['tooLarge'] == true,
    );
  }
}

/// Keeps what was shared instead of opening a sheet: tests and demo mode. Files go into a temporary folder.
final class RecordingFileSharing implements FileSharing {
  /// Creates it; [directory] is used when given, else a temporary folder is made on first use.
  RecordingFileSharing([this._directory]);

  Directory? _directory;

  /// Every file shared, with the type and title it was shared under.
  final List<({File file, String mimeType, String title})> shared = [];

  /// Set to make the next [share] fail with this error.
  Exception? failWith;

  @override
  Future<Directory> folder() async => _directory ??= await Directory.systemTemp.createTemp('ligowsky-share-');

  @override
  Future<void> share(File file, {required String mimeType, required String title}) async {
    final error = failWith;
    if (error != null) {
      failWith = null;
      throw error;
    }
    shared.add((file: file, mimeType: mimeType, title: title));
  }
}

/// Hands out the files it was given instead of opening a picker: tests and demo mode.
final class ScriptedFilePicking implements FilePicking {
  /// Creates it with the files the next picks return (null: the shooter cancelled).
  ScriptedFilePicking([List<PickedFile?> next = const []]) : next = List.of(next);

  /// The answers of the next picks, in order. With none left a pick returns null.
  final List<PickedFile?> next;

  /// The limits asked for, in order.
  final List<int> asked = [];

  @override
  Future<PickedFile?> pick({required int maxBytes}) async {
    asked.add(maxBytes);
    if (next.isEmpty) return null;
    final file = next.removeAt(0);
    if (file != null && file.bytes.length > maxBytes) {
      return PickedFile(name: file.name, bytes: Uint8List(0), tooLarge: true);
    }
    return file;
  }
}

/// The system photo picker (Swift: `PhotosPicker`). Android 13 and later: the Photo Picker; before: the document
/// picker for images. The shooter picks one picture; the app gets its bytes and needs no storage or media permission.
abstract interface class PhotoPicking {
  /// One picture of at most [maxBytes], or null when nothing was picked.
  Future<PickedFile?> pickPhoto({required int maxBytes});
}

/// The photo picker through the `ligowsky/platform` channel.
final class ChannelPhotoPicking implements PhotoPicking {
  /// The caller.
  const ChannelPhotoPicking();

  @override
  Future<PickedFile?> pickPhoto({required int maxBytes}) async {
    final Map<Object?, Object?>? picked;
    try {
      picked = await PlatformChannels.methods.invokeMapMethod<Object?, Object?>('pickPhoto', {'maxBytes': maxBytes});
    } on PlatformException {
      throw const DisplayError('The photo could not be opened.', recovery: 'Choose another photo.');
    } on MissingPluginException {
      throw const DisplayError('Choosing a photo is not available on this device.');
    }
    if (picked == null) return null;
    final name = picked['name'], bytes = picked['bytes'];
    return PickedFile(
      name: name is String ? name : '',
      bytes: bytes is Uint8List ? bytes : Uint8List(0),
      tooLarge: picked['tooLarge'] == true,
    );
  }
}

/// Hands out the pictures it was given: tests and demo mode.
final class ScriptedPhotoPicking implements PhotoPicking {
  /// The answers of the next picks, in order (null: cancelled).
  ScriptedPhotoPicking([List<PickedFile?> next = const []]) : next = List.of(next);

  /// The answers left.
  final List<PickedFile?> next;

  @override
  Future<PickedFile?> pickPhoto({required int maxBytes}) async => next.isEmpty ? null : next.removeAt(0);
}
