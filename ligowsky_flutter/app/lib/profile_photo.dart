// Port of Packages/TrapApp/Sources/TrapApp/ProfilePhoto.swift (the store; the round avatar is `AvatarView` in
// screens/auth_screens.dart).
//
// The shooter's profile photo: one square picture in the app's private files (`profile.png` since ADR-021; one per
// account for the sign-in code that is kept), never synced, backed up or
// sent anywhere. Whatever the picker hands over is decoded and redrawn here, so only a plain image is ever stored
// (CLAUDE.md rule 12). Android stores PNG where Swift stores JPEG: `dart:ui` writes PNG only, and the photo never
// leaves the phone, so no other app or platform reads the file.

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:trap_core/trap_core.dart' show UserFacingError;
import 'package:trap_io/trap_io.dart';
import 'package:trap_platform/trap_platform.dart' show TrapLog;

/// What can go wrong with a photo.
enum ProfilePhotoProblem implements UserFacingError {
  /// The file is not a picture the app can read.
  notAnImage,

  /// It could not be written.
  notSaved;

  @override
  String get message => switch (this) {
    notAnImage => 'That file is not a photo the app can use.',
    notSaved => 'The photo could not be saved on this device.',
  };

  @override
  String? get recovery => this == notAnImage ? 'Choose another photo.' : 'Free some space, then try again.';

  @override
  String get text => '$message ${recovery!}';
}

/// The photos, one file per account, in [folder] (the app's `files/ProfilePhotos`).
final class ProfilePhotos {
  /// Photos in [folder].
  const ProfilePhotos(this.folder);

  /// Where they are.
  final Directory folder;

  /// Stored side in pixels: sharp at the 96 dp the Profile page shows on a dense screen.
  static const side = 512;

  /// Largest picture the picker may hand over.
  static const maxBytes = 30 * 1024 * 1024;

  /// The file for [accountID]; null when the id has nothing usable in it.
  File? file(String accountID) {
    final safe = accountID.replaceAll(RegExp(r'[^A-Za-z0-9-]'), '');
    if (safe.isEmpty) return null;
    return File('${folder.path}${Platform.pathSeparator}$safe.png');
  }

  /// The stored picture's bytes, or null.
  Uint8List? load(String accountID) {
    final f = file(accountID);
    if (f == null || !f.existsSync()) return null;
    try {
      return f.readAsBytesSync();
    } on FileSystemException {
      return null;
    }
  }

  /// Crops [data] to its centre square, scales it to [side] and saves it for [accountID]; returns the stored bytes.
  Future<Uint8List> save(Uint8List data, String accountID) async {
    final ui.Image picked;
    try {
      final codec = await ui.instantiateImageCodec(data);
      picked = (await codec.getNextFrame()).image;
      codec.dispose();
    } on Object {
      throw ProfilePhotoProblem.notAnImage;
    }
    if (picked.width <= 0 || picked.height <= 0) throw ProfilePhotoProblem.notAnImage;
    final edge = picked.width < picked.height ? picked.width : picked.height;
    final src = ui.Rect.fromLTWH(
      (picked.width - edge) / 2,
      (picked.height - edge) / 2,
      edge.toDouble(),
      edge.toDouble(),
    );
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawImageRect(
      picked,
      src,
      const ui.Rect.fromLTWH(0, 0, side + 0.0, side + 0.0),
      ui.Paint()..filterQuality = ui.FilterQuality.high,
    );
    final square = await recorder.endRecording().toImage(side, side);
    picked.dispose();
    final png = await square.toByteData(format: ui.ImageByteFormat.png);
    square.dispose();
    final f = file(accountID);
    if (png == null || f == null) throw ProfilePhotoProblem.notSaved;
    final bytes = png.buffer.asUint8List();
    try {
      await f.parent.create(recursive: true);
      final swap = File('${f.path}.new');
      await swap.writeAsBytes(bytes, flush: true);
      await swap.rename(f.path);
    } on FileSystemException catch (e) {
      TrapLog.auth.error('profile photo not saved', public: {'error': e.osError?.errorCode});
      throw ProfilePhotoProblem.notSaved;
    }
    return bytes;
  }

  /// Gives the photo of [from] to [to] when [to] has none (an install that had an account keeps its photo as the
  /// profile's).
  void adopt({required String from, required String to}) {
    final a = file(from), b = file(to);
    if (a == null || b == null) return;
    try {
      if (a.existsSync() && !b.existsSync()) a.renameSync(b.path);
    } on FileSystemException {
      // the profile starts without a photo
    }
  }

  /// Removes every photo (Settings → Erase all data).
  void removeAll() {
    try {
      if (!folder.existsSync()) return;
      for (final f in folder.listSync().whereType<File>()) {
        f.deleteSync();
      }
    } on FileSystemException {
      // nothing more to do
    }
  }

  /// Removes the photo of [accountID].
  void remove(String accountID) {
    final f = file(accountID);
    if (f == null) return;
    try {
      if (f.existsSync()) f.deleteSync();
    } on FileSystemException {
      // nothing more to do
    }
  }
}
