// Reads the logo's PNG into pixels, so the PDF writer can embed it. Only what that file is: 8 bits per channel,
// RGB or RGBA, not interlaced. `dart:io` inflates; no package.

import 'dart:typed_data';

import 'package:trap_io/trap_io.dart';

/// The file is not a PNG this reader understands.
final class PngFormatError implements Exception {
  /// An error with what is wrong.
  const PngFormatError(this.what);

  /// What is wrong.
  final String what;

  @override
  String toString() => 'PngFormatError: $what';
}

/// A decoded picture: RGB rows, and the alpha channel apart (as a PDF wants them).
final class PngImage {
  const PngImage._(this.width, this.height, this.rgb, this.alpha);

  /// Decodes [bytes].
  factory PngImage.decode(Uint8List bytes) {
    const signature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
    for (var i = 0; i < signature.length; i++) {
      if (bytes.length < 8 || bytes[i] != signature[i]) throw const PngFormatError('not a PNG file');
    }
    final view = ByteData.sublistView(bytes);
    var at = 8;
    var width = 0, height = 0, channels = 0;
    final packed = BytesBuilder(copy: false);
    while (at + 8 <= bytes.length) {
      final length = view.getUint32(at);
      final type = String.fromCharCodes(bytes.sublist(at + 4, at + 8));
      final body = at + 8;
      if (type == 'IHDR') {
        width = view.getUint32(body);
        height = view.getUint32(body + 4);
        final depth = bytes[body + 8], colour = bytes[body + 9], interlace = bytes[body + 12];
        if (depth != 8 || (colour != 2 && colour != 6) || interlace != 0) {
          throw const PngFormatError('only 8-bit RGB or RGBA, not interlaced');
        }
        channels = colour == 6 ? 4 : 3;
      } else if (type == 'IDAT') {
        packed.add(Uint8List.sublistView(bytes, body, body + length));
      } else if (type == 'IEND') {
        break;
      }
      at = body + length + 4;
    }
    if (width == 0 || height == 0) throw const PngFormatError('no header');
    final raw = zlib.decode(packed.takeBytes());
    final stride = width * channels;
    if (raw.length < (stride + 1) * height) throw const PngFormatError('picture data is cut short');
    final rgb = Uint8List(width * height * 3);
    final alpha = channels == 4 ? Uint8List(width * height) : null;
    var previous = Uint8List(stride);
    for (var y = 0; y < height; y++) {
      final filter = raw[y * (stride + 1)];
      final row = Uint8List(stride);
      final from = y * (stride + 1) + 1;
      for (var i = 0; i < stride; i++) {
        final a = i >= channels ? row[i - channels] : 0;
        final b = previous[i];
        final c = i >= channels ? previous[i - channels] : 0;
        final predicted = switch (filter) {
          0 => 0,
          1 => a,
          2 => b,
          3 => (a + b) >> 1,
          4 => _paeth(a, b, c),
          _ => throw const PngFormatError('unknown row filter'),
        };
        row[i] = (raw[from + i] + predicted) & 0xFF;
      }
      for (var x = 0; x < width; x++) {
        final p = (y * width + x) * 3;
        rgb[p] = row[x * channels];
        rgb[p + 1] = row[x * channels + 1];
        rgb[p + 2] = row[x * channels + 2];
        if (alpha != null) alpha[y * width + x] = row[x * channels + 3];
      }
      previous = row;
    }
    return PngImage._(width, height, rgb, alpha);
  }

  /// Size in pixels.
  final int width, height;

  /// Three bytes a pixel, row by row.
  final Uint8List rgb;

  /// One byte a pixel, or null for a picture without transparency.
  final Uint8List? alpha;

  static int _paeth(int a, int b, int c) {
    final p = a + b - c;
    final pa = (p - a).abs(), pb = (p - b).abs(), pc = (p - c).abs();
    if (pa <= pb && pa <= pc) return a;
    return pb <= pc ? b : c;
  }
}
