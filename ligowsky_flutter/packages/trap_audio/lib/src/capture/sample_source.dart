// Where the timing isolate gets its samples: the C ring buffer on a phone, or a block of memory in tests.
// `capture.c` holds no detection logic (fixed decision 1); this file holds none either.
import 'dart:convert' show utf8;
import 'dart:ffi';
import 'dart:math' as math;
import 'dart:typed_data';

/// A NUL-terminated UTF-8 string from C, read without `package:ffi` (no pub.dev package, docs/android/packages.md).
String cString(Pointer<Uint8> p, {int max = 4096}) {
  if (p == nullptr) return '';
  var n = 0;
  while (n < max && p[n] != 0) {
    n++;
  }
  return utf8.decode(p.asTypedList(n), allowMalformed: true);
}

typedef _TextC = Pointer<Uint8> Function();

typedef _StartC = Int32 Function(Int32, Int32);
typedef _StartD = int Function(int, int);
typedef _VoidC = Void Function();
typedef _VoidD = void Function();
typedef _IntC = Int32 Function();
typedef _IntD = int Function();
typedef _BufC = Pointer<Float> Function();
typedef _StatC = Int64 Function(Int32);
typedef _StatD = int Function(int);
typedef _SetC = Void Function(Int32);
typedef _SetD = void Function(int);

/// Indexes of `cn_stat` (capture.c).
abstract final class CaptureStat {
  /// Frames dropped because the ring was full.
  static const lost = 0;

  /// Frames the device delivered.
  static const frames = 1;

  /// Device callbacks so far.
  static const callbacks = 2;

  /// Sample rate, Hz.
  static const rate = 3;

  /// Channel count.
  static const channels = 4;

  /// The device's own rate.
  static const internalRate = 5;

  /// The device's own channel count.
  static const internalChannels = 6;

  /// The device's own sample format (miniaudio's number).
  static const internalFormat = 7;

  /// AAudio input preset granted (9 = unprocessed, -1 unknown).
  static const grantedPreset = 8;

  /// Id of the device the stream is on.
  static const streamDevice = 9;

  /// AAudio xrun count.
  static const xruns = 10;

  /// Frames per burst.
  static const burst = 11;

  /// Largest callback block.
  static const maxBlock = 12;

  /// 1 when miniaudio is resampling (it must not).
  static const resampler = 13;

  /// The preset that was asked for.
  static const requestedPreset = 14;

  /// 1 while the device is started.
  static const running = 15;

  /// Times the stream was disconnected by the system (unplug).
  static const disconnects = 16;
}

/// The C capture library, opened once per isolate.
class CaptureLibrary {
  CaptureLibrary._(DynamicLibrary lib)
    : start = lib.lookupFunction<_StartC, _StartD>('cn_start'),
      stop = lib.lookupFunction<_VoidC, _VoidD>('cn_stop'),
      available = lib.lookupFunction<_IntC, _IntD>('cn_available'),
      read = lib.lookupFunction<_IntC, _IntD>('cn_read'),
      buffer = lib.lookupFunction<_BufC, _BufC>('cn_buffer'),
      stat = lib.lookupFunction<_StatC, _StatD>('cn_stat'),
      debugStall = lib.lookupFunction<_SetC, _SetD>('cn_debug_stall'),
      _lastLine = lib.lookupFunction<_TextC, _TextC>('cn_last_line');

  /// Opens `libtrap_audio.so`.
  factory CaptureLibrary.open() => _instance ??= CaptureLibrary._(DynamicLibrary.open(fileName));

  /// The library's file name.
  static const fileName = 'libtrap_audio.so';

  static CaptureLibrary? _instance;

  final Pointer<Uint8> Function() _lastLine;

  /// The capture's last "started:" or "stopped:" line (device, mode, rates, formats; on Android also in logcat).
  String lastLine() => cString(_lastLine());

  /// `cn_start(device_id, unprocessed)`: 0, or a miniaudio error code.
  final int Function(int deviceId, int unprocessed) start;

  /// `cn_stop()`.
  final void Function() stop;

  /// Frames waiting in the ring.
  final int Function() available;

  /// Moves up to 4096 frames into `buffer()`; returns the frame count.
  final int Function() read;

  /// The reader's buffer.
  final Pointer<Float> Function() buffer;

  /// One counter (`CaptureStat`).
  final int Function(int which) stat;

  /// Debug only: 1 makes the capture callback drop everything uncounted, as a dead input would (gate A4 row 7).
  final void Function(int on) debugStall;
}

/// Frames per `read`, the size of the C scratch buffer.
const scratchFrames = 4096;

/// A stream of interleaved float frames, polled by the timing isolate.
abstract interface class SampleSource {
  /// Opens the stream. Returns null, or what went wrong in plain words.
  String? start();

  /// Hz.
  double get rate;

  /// Channel count.
  int get channels;

  /// Where `read` puts the frames.
  Float32List get scratch;

  /// Frames waiting.
  int available();

  /// Moves up to [scratchFrames] frames into [scratch]; returns how many.
  int read();

  /// One counter (`CaptureStat`).
  int stat(int which);

  /// Closes the stream.
  void stop();
}

/// The microphone through miniaudio and the ring buffer.
class RingSource implements SampleSource {
  /// [deviceId] is `AudioDeviceInfo.getId()` on Android; 0 for the system default.
  RingSource(this.deviceId);

  /// The device asked for.
  final int deviceId;

  late final CaptureLibrary _lib = CaptureLibrary.open();
  Float32List _scratch = Float32List(0);

  @override
  String? start() {
    // Unprocessed first: no gain control, no noise suppression. A phone without that path gives the voice
    // recognition preset, which the audio check line then names.
    var rc = _lib.start(deviceId, 1);
    if (rc != 0) rc = _lib.start(deviceId, 0);
    if (rc != 0) return 'audio system error $rc';
    if (rate <= 0 || channels <= 0) {
      _lib.stop();
      return 'No microphone input found.';
    }
    _scratch = _lib.buffer().asTypedList(scratchFrames * channels);
    return null;
  }

  @override
  double get rate => _lib.stat(CaptureStat.rate).toDouble();

  @override
  int get channels => _lib.stat(CaptureStat.channels);

  @override
  Float32List get scratch => _scratch;

  @override
  int available() => _lib.available();

  @override
  int read() => _lib.read();

  @override
  int stat(int which) => _lib.stat(which);

  @override
  void stop() => _lib.stop();
}

/// Samples from memory, for tests: delivered at [speed] times real time, then silence for ever, so an open 2nd
/// shot window closes. With [stallAfterFrames] it stops delivering there, as a dead input does.
class MemorySource implements SampleSource {
  /// [samples] are interleaved.
  MemorySource(this.samples, this._rate, this._channels, {this.speed = 10, this.stallAfterFrames});

  /// The signal.
  final Float32List samples;

  /// Times real time.
  final double speed;

  /// Deliver nothing after this many frames.
  final int? stallAfterFrames;

  final double _rate;
  final int _channels;
  late final Float32List _scratch = Float32List(scratchFrames * _channels);
  final Stopwatch _clock = Stopwatch();
  int _delivered = 0;
  int _reads = 0;

  @override
  String? start() {
    _clock.start();
    return null;
  }

  @override
  double get rate => _rate;

  @override
  int get channels => _channels;

  @override
  Float32List get scratch => _scratch;

  int get _due {
    final due = (_clock.elapsedMicroseconds / 1e6 * _rate * speed).floor();
    final stall = stallAfterFrames;
    return stall == null ? due : math.min(due, stall);
  }

  @override
  int available() => math.max(0, _due - _delivered);

  @override
  int read() {
    final n = math.min(available(), scratchFrames);
    if (n == 0) return 0;
    final total = samples.length ~/ _channels;
    for (var i = 0; i < n * _channels; i++) {
      final at = _delivered * _channels + i;
      _scratch[i] = at < total * _channels ? samples[at] : 0.0;
    }
    _delivered += n;
    _reads += 1;
    return n;
  }

  @override
  int stat(int which) => switch (which) {
    CaptureStat.frames => _delivered,
    CaptureStat.callbacks => _reads,
    CaptureStat.rate => _rate.toInt(),
    CaptureStat.channels => _channels,
    CaptureStat.grantedPreset => -1,
    CaptureStat.streamDevice => 0,
    _ => 0,
  };

  @override
  void stop() => _clock.stop();
}
