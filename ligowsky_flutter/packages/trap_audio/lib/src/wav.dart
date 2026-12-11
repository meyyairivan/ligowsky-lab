// Minimal WAV reader and writer for the file runner and the tests. PCM 16/24/32-bit and IEEE float 32/64-bit.
import 'dart:typed_data';

import 'package:trap_io/trap_io.dart';

/// A decoded WAV file.
class WavAudio {
  /// Creates the value.
  WavAudio(this.sampleRate, this.channels, this.samples);

  /// Hz.
  final int sampleRate;

  /// Channel count.
  final int channels;

  /// Interleaved, -1...1.
  final Float32List samples;

  /// Frames in the file.
  int get frames => samples.length ~/ channels;
}

/// A file that is not a WAV this reader takes. The message starts with `unreadable:` or `empty:`.
class WavFormatException implements Exception {
  /// Creates the error.
  WavFormatException(this.message);

  /// What was wrong, with the path.
  final String message;
  @override
  String toString() => message;
}

/// Reads the whole file at [path].
WavAudio readWav(String path) {
  final Uint8List bytes;
  try {
    bytes = File(path).readAsBytesSync();
  } on FileSystemException {
    throw WavFormatException('unreadable: $path');
  }
  final d = ByteData.sublistView(bytes);
  String tag(int o) => String.fromCharCodes(bytes.sublist(o, o + 4));
  if (bytes.length < 12 || tag(0) != 'RIFF' || tag(8) != 'WAVE') {
    throw WavFormatException('unreadable: not a WAV file: $path');
  }
  int? format, channels, rate, bits;
  var o = 12;
  while (o + 8 <= bytes.length) {
    final id = tag(o);
    var size = d.getUint32(o + 4, Endian.little);
    final body = o + 8;
    if (id == 'fmt ') {
      format = d.getUint16(body, Endian.little);
      channels = d.getUint16(body + 2, Endian.little);
      rate = d.getUint32(body + 4, Endian.little);
      bits = d.getUint16(body + 14, Endian.little);
      if (format == 0xFFFE && size >= 26) format = d.getUint16(body + 24, Endian.little); // extensible: sub-format
    } else if (id == 'data') {
      if (format == null || channels == null || rate == null || bits == null) {
        throw WavFormatException('unreadable: data before fmt: $path');
      }
      if (body + size > bytes.length) size = bytes.length - body; // streamed files leave the size open
      final bps = bits ~/ 8;
      final n = size ~/ bps;
      if (n == 0) throw WavFormatException('empty: $path');
      final out = Float32List(n);
      for (var i = 0; i < n; i++) {
        final p = body + i * bps;
        if (format == 3 && bits == 32) {
          out[i] = d.getFloat32(p, Endian.little);
        } else if (format == 3 && bits == 64) {
          out[i] = d.getFloat64(p, Endian.little);
        } else if (format == 1 && bits == 16) {
          out[i] = d.getInt16(p, Endian.little) / 32768.0;
        } else if (format == 1 && bits == 24) {
          final v = bytes[p] | (bytes[p + 1] << 8) | (d.getInt8(p + 2) << 16);
          out[i] = v / 8388608.0;
        } else if (format == 1 && bits == 32) {
          out[i] = d.getInt32(p, Endian.little) / 2147483648.0;
        } else {
          throw WavFormatException('unreadable: WAV format $format with $bits bits is not supported: $path');
        }
      }
      return WavAudio(rate, channels, out);
    }
    o = body + size + (size & 1);
  }
  throw WavFormatException('unreadable: no data chunk: $path');
}

/// Writes interleaved [samples] as 16-bit PCM, which is what the Swift synthetic test writes.
void writeWav16(String path, int sampleRate, int channels, Float32List samples) {
  final data = ByteData(44 + samples.length * 2);
  void tag(int o, String s) {
    for (var i = 0; i < 4; i++) {
      data.setUint8(o + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  data.setUint32(4, 36 + samples.length * 2, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, channels, Endian.little);
  data.setUint32(24, sampleRate, Endian.little);
  data.setUint32(28, sampleRate * channels * 2, Endian.little);
  data.setUint16(32, channels * 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  data.setUint32(40, samples.length * 2, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    final v = (samples[i] * 32767.0).round().clamp(-32768, 32767);
    data.setInt16(44 + i * 2, v, Endian.little);
  }
  File(path).writeAsBytesSync(data.buffer.asUint8List());
}
