// Dart port of Packages/ShotTimer/Sources/ShotTimer/AudioDetector.swift (detection only).
//
// The Swift file is the reference (docs/android/phases.md, fixed decision 4). Every arithmetic expression below
// keeps the Swift operand order so the two detectors see the same doubles. What is NOT ported: AVAudioEngine,
// the audio session, the beep player and the lock; capture is C (miniaudio), the beep is Kotlin, and this class
// lives in one isolate so it needs no lock. Ported in A0 (spike), moved here unchanged in A4 with the `tap` added.
//
// Rules (unchanged from the Swift source):
//  1. Each shot is anchored to the LAST valid call before it (look-back).
//  2. A valid call is voice-band energy (about 150 to 1,500 Hz) lasting >= minCallMs.
//  3. A shot with no valid call 0.149 to 2.0 s before it is ignored.
//  4. Optional call gate: calls quieter than gateDb are ignored.
//  5. A 2nd shot only counts inside secondWinMs after the 1st.
//  6. A shot is confirmed over its first 5 ms: RMS at least a quarter of the shot threshold AND at least 5 % of its
//     energy above 3 kHz.
//  7. Within 0.6 s of a shot, a new shot must come at least 0.2 s later and rise 14 dB over the sound just before it.
//  8. The call onset is traced back to 6 dB over the background level.
import 'dart:math' as math;
import 'dart:typed_data';

/// `AudioDetector.Config`.
class DetectorConfig {
  /// Call threshold, dB.
  double callDb;

  /// Shot threshold, dB.
  double shotDb;

  /// Shortest gap between two shots, ms.
  double echoMs;

  /// dB SPL at digital full scale (calibration).
  double offset;

  /// Shortest call, ms.
  double minCallMs;

  /// Window for a 2nd shot after the 1st, ms.
  double secondWinMs;

  /// Shortest call-to-shot time, ms.
  double minRtMs;

  /// Longest call-to-shot time, ms.
  double maxRtMs;

  /// Calls quieter than this are ignored; null for no gate.
  double? gateDb;

  /// Least share of voice-band energy in a call; below it the sound is a click.
  double clickRatio;

  /// The Swift defaults.
  DetectorConfig({
    this.callDb = 85,
    this.shotDb = 112,
    this.echoMs = 120,
    this.offset = 120,
    this.minCallMs = 80,
    this.secondWinMs = 1000,
    this.minRtMs = 149,
    this.maxRtMs = 2000,
    this.gateDb,
    this.clickRatio = 0.2,
  });
}

/// `AudioDetector.Reject`; `wire` is the Swift raw value.
enum Reject {
  /// A shot with no call before it.
  noCall('nocall'),

  /// Too short, or not voice-shaped, for a call.
  click('click'),

  /// A call below the gate.
  quietCall('quiet'),

  /// A loud sound without shot character.
  loudVoice('loudvoice');

  const Reject(this.wire);

  /// The Swift raw value.
  final String wire;
}

class _Run {
  _Run(this.onset);
  int onset;
  int len = 0;
  double eV = 0.0;
  double eB = 0.0;
  double peakV = 0.0;
  int below = 0;
}

class _Cand {
  _Cand(this.onset, this.db);
  final int onset;
  final double db;
}

class _Pending {
  _Pending(this.idx, this.a, this.pk, this.prev);
  final int idx;
  double sum = 0.0;
  double sumH = 0.0;
  int k = 0;
  final double a;
  double pk;
  final double prev;
}

class _Open {
  _Open(this.start, this.s1, this.callDb);
  final int start;
  final int s1;
  final double callDb;
}

/// Times call-to-shot intervals from a stream of samples. Time is counted in samples.
class AudioDetector {
  // Callbacks. Swift posts them to the main queue after each buffer; here they run, in the same order, at the end
  // of each `process` call on the caller's isolate.

  /// Call to 1st shot, ms, as soon as the 1st shot is confirmed.
  void Function(double ms)? onFirstShot;

  /// Level of that 1st shot, dB (RMS of its first 5 ms), just before [onFirstShot]. Not in the Swift detector: it
  /// only reports a number the detector already has; nothing in the detection reads it (the shot gate is
  /// `ShotGate`, outside the detector).
  void Function(double shotDb)? onShotLevel;

  /// One timed target: call to 1st shot, call to 2nd shot or null, call level or null.
  void Function(double t1, double? t2, double? callDb)? onTarget;

  /// A sound that was not counted.
  void Function(Reject reason)? onReject;

  /// Voice-band and broadband peak levels, dB, about twenty times a second.
  void Function(double voiceDb, double peakDb)? onLevel;

  /// Optional: receives every input buffer (interleaved, `frames` × `channels`) and the channel in use, before it
  /// is timed (round audio recording). The Swift `tap`.
  void Function(Float32List data, int frames, int channels, int channel)? tap;

  DetectorConfig _cfg = DetectorConfig();
  double _sr = 48000;

  /// Sample rate of the stream, Hz.
  double get sr => _sr;

  int _buffersIn = 0;
  int _inputChannels = 0;
  int _activeChannel = 0;
  List<double> _chEnergy = <double>[];

  /// Number of input buffers received so far.
  int get bufferCount => _buffersIn;

  /// Channels of the last buffer.
  int get inputChannels => _inputChannels;

  /// The channel being timed, from 0.
  int get activeChannel => _activeChannel;

  // filter and running windows
  double _b0 = 0.0, _b2 = 0.0, _a1 = 0.0, _a2 = 0.0;
  double _x1 = 0.0, _x2 = 0.0, _y1 = 0.0, _y2 = 0.0;
  // 3 kHz high-pass for the shot test
  double _hb0 = 0.0, _hb1 = 0.0, _hb2 = 0.0, _ha1 = 0.0, _ha2 = 0.0;
  double _hx1 = 0.0, _hx2 = 0.0, _hy1 = 0.0, _hy2 = 0.0;
  double _floorV = -1.0;
  int _w = 480;
  Float64List _ringV = Float64List(0), _ringB = Float64List(0);
  int _ri = 0;
  double _sumV = 0.0, _sumB = 0.0;
  int _h = 4800;
  Float64List _hist = Float64List(0);
  Float64List _medBuf = Float64List(0);
  int _hi = 0;

  // detection state
  static const int _never = -(1 << 62); // Int64.min / 2
  int _n = 0;
  _Run? _run;
  List<_Cand> _cands = <_Cand>[];
  _Pending? _pend;
  _Open? _open;
  int _callLockUntil = 0;
  int _lastShot = _never;
  int _ignoreUntil = 0;
  bool _armed = false;
  bool _firstPolicy = false; // beep mode: earliest sound after the beep is the start
  bool _disarmAfter = false;
  int _armToken = 0;
  final List<void Function()> _posts = <void Function()>[];

  double _peakB = 0.0, _peakV = 0.0;
  int _lastLevelPost = 0;

  /// Samples processed since `setup`.
  int get samplesSeen => _n;

  /// True while a call and its shots would be timed.
  bool get isArmed => _armed;

  /// Replaces the thresholds; takes effect with the next buffer.
  void setConfig(DetectorConfig c) => _cfg = c;

  /// Median of the onset history (0.3 s of 10 ms voice-band RMS). Runs once per call start; no allocation.
  double _medHist() {
    _medBuf.setRange(0, _h, _hist);
    _medBuf.sort();
    return _medBuf[_h >> 1];
  }

  /// Resets filters and detection state for a stream at `sampleRate`.
  void setup(double sampleRate) {
    _sr = sampleRate;
    _w = math.max(1, (_sr * 0.010).toInt());
    _ringV = Float64List(_w);
    _ringB = Float64List(_w);
    _ri = 0;
    _sumV = 0;
    _sumB = 0;
    _h = math.max(3, (_sr * 0.3).toInt());
    _hist = Float64List(_h);
    _medBuf = Float64List(_h);
    _hi = 0;
    // RBJ band-pass, centre 550 Hz, Q 0.6
    final w0 = 2 * math.pi * 550 / _sr, alpha = math.sin(w0) / (2 * 0.6), a0 = 1 + alpha;
    _b0 = alpha / a0;
    _b2 = -alpha / a0;
    _a1 = -2 * math.cos(w0) / a0;
    _a2 = (1 - alpha) / a0;
    _x1 = 0;
    _x2 = 0;
    _y1 = 0;
    _y2 = 0;
    // RBJ high-pass 3 kHz, Q 0.707
    final hw0 = 2 * math.pi * math.min(3000, _sr * 0.45) / _sr,
        hal = math.sin(hw0) / (2 * 0.7071),
        ha0 = 1 + hal,
        hc = math.cos(hw0);
    _hb0 = (1 + hc) / 2 / ha0;
    _hb1 = -(1 + hc) / ha0;
    _hb2 = (1 + hc) / 2 / ha0;
    _ha1 = -2 * hc / ha0;
    _ha2 = (1 - hal) / ha0;
    _hx1 = 0;
    _hx2 = 0;
    _hy1 = 0;
    _hy2 = 0;
    _floorV = -1;
    _n = 0;
    _run = null;
    _cands = <_Cand>[];
    _pend = null;
    _open = null;
    _callLockUntil = 0;
    _lastShot = _never;
    _ignoreUntil = 0;
    _peakB = 0;
    _peakV = 0;
    _lastLevelPost = 0;
    // Swift's startEngine also resets these beside setup().
    _armed = false;
    _armToken += 1;
    _inputChannels = 0;
    _activeChannel = 0;
    _chEnergy = <double>[];
  }

  // MARK: Arming

  /// once: disarm after one target (tap mode). beep: stays disarmed until `beepFired(token)`; the caller plays
  /// the beep after 1.5 to 3.5 s (the Swift detector schedules it itself). Returns the arm token.
  int arm({required bool beep, required bool once}) {
    _armToken += 1;
    _armed = !beep;
    _cands = <_Cand>[];
    _run = null;
    _open = null;
    _firstPolicy = beep;
    _disarmAfter = once || beep;
    _ignoreUntil = 0;
    return _armToken;
  }

  /// Stops timing targets; the stream keeps flowing.
  void disarm() {
    _armToken += 1;
    _armed = false;
    _cands = <_Cand>[];
    _run = null;
    _open = null;
  }

  /// The Swift `fireBeep`, minus playing the sound. False when the token is stale.
  bool beepFired(int token) {
    if (token != _armToken) return false;
    _armed = true;
    _cands = <_Cand>[];
    _run = null;
    _open = null;
    _ignoreUntil = _n; // the beep reaches the mic after this point
    return true;
  }

  // MARK: Detection

  double _lin(double db) => math.min(math.pow(10, (db - _cfg.offset) / 20).toDouble(), 0.995);
  double _toDb(double l) => l > 0 ? 20 * (math.log(l) / math.ln10) + _cfg.offset : double.negativeInfinity;
  void _post(void Function() f) => _posts.add(f);

  void _endRun({required bool force}) {
    final r = _run;
    if (r == null) return;
    _run = null;
    final dur = r.len - r.below;
    final ratio = r.eB > 0 ? r.eV / r.eB : 0.0;
    final minLen = (_cfg.minCallMs / 1000 * _sr).toInt();
    final okShape = _firstPolicy || ratio >= _cfg.clickRatio;
    if (dur >= minLen && okShape) {
      final db = _toDb(r.peakV);
      final g = _cfg.gateDb;
      if (g != null && !_firstPolicy && db < g) {
        final cb = onReject;
        _post(() => cb?.call(Reject.quietCall));
        return;
      }
      _cands.add(_Cand(r.onset, db));
    } else if (!force) {
      final cb = onReject;
      _post(() => cb?.call(Reject.click));
    }
  }

  void _finalize(int? s2) {
    final o = _open;
    if (o == null) return;
    _open = null;
    final t1 = (o.s1 - o.start) / _sr * 1000;
    final t2 = s2 == null ? null : (s2 - o.start) / _sr * 1000;
    final db = o.callDb.isFinite ? o.callDb : null;
    final cb = onTarget;
    _post(() => cb?.call(t1, t2, db));
    if (_disarmAfter) _armed = false;
  }

  void _handleShot(int idx, double level) {
    _lastShot = idx;
    final r = _run;
    if (r != null && r.len >= (_cfg.minCallMs / 1000 * _sr).toInt()) {
      _endRun(force: true);
    } else {
      _run = null;
    }
    _callLockUntil = idx + (0.25 * _sr).toInt();
    if (_armed) {
      if (_open != null) {
        _finalize(idx);
      } else {
        final minRT = (_cfg.minRtMs / 1000 * _sr).toInt(), maxRT = (_cfg.maxRtMs / 1000 * _sr).toInt();
        _Cand? best;
        for (final c in _cands) {
          final dt = idx - c.onset;
          if (!(dt >= minRT && dt <= maxRT && c.onset >= _ignoreUntil)) continue;
          final b = best;
          if (b != null) {
            if (_firstPolicy ? c.onset < b.onset : c.onset > b.onset) best = c;
          } else {
            best = c;
          }
        }
        final b = best;
        if (b != null) {
          _open = _Open(b.onset, idx, b.db);
          final ms = (idx - b.onset) / _sr * 1000;
          final lv = onShotLevel;
          _post(() => lv?.call(_toDb(level)));
          final cb = onFirstShot;
          _post(() => cb?.call(ms));
        } else {
          final cb = onReject;
          _post(() => cb?.call(Reject.noCall));
        }
      }
    }
    _cands = <_Cand>[];
  }

  /// Feeds `frames` frames of interleaved float samples with `channels` channels.
  void process(Float32List data, int frames, int channels) {
    final count = frames;
    final nch = channels;
    if (nch < 1) return;

    _buffersIn += 1;
    _inputChannels = nch;
    // A receiver can deliver 2 channels with the transmitter on only one. Follow the channel that
    // carries sound: switch when another channel is 10 dB stronger over about 1 s.
    if (nch > 1 && count > 0) {
      if (_chEnergy.length != nch) {
        _chEnergy = List<double>.filled(nch, 0.0);
        _activeChannel = 0;
      }
      for (var c = 0; c < nch; c++) {
        var e = 0.0;
        var i = 0;
        while (i < count) {
          final v = data[i * nch + c];
          e += v * v;
          i += 8;
        }
        _chEnergy[c] += (e / ((count + 7) ~/ 8) - _chEnergy[c]) * 0.05;
      }
      // Swift's `indices.max(by: <)` keeps the last of equal maxima.
      var best = 0;
      for (var c = 1; c < nch; c++) {
        if (!(_chEnergy[c] < _chEnergy[best])) best = c;
      }
      if (best != _activeChannel && _chEnergy[best] > _chEnergy[_activeChannel] * 10) {
        _activeChannel = best;
      }
    } else {
      _activeChannel = 0;
    }
    final useCh = math.min(_activeChannel, math.max(nch - 1, 0));

    tap?.call(data, count, nch, useCh);

    final callL = _lin(_cfg.callDb), shotL = _lin(_cfg.shotDb), lowL = callL * 0.25;
    final echo = (_cfg.echoMs / 1000 * _sr).toInt();
    final secWin = (_cfg.secondWinMs / 1000 * _sr).toInt();
    final maxRT = (_cfg.maxRtMs / 1000 * _sr).toInt();
    final confirmN = math.max(1, (0.005 * _sr).toInt());
    final below20 = (0.02 * _sr).toInt(), maxRun = (1.5 * _sr).toInt();
    final tailN = (0.6 * _sr).toInt(), minSplitN = (0.2 * _sr).toInt();
    final riseMin = math.pow(10, 14.0 / 20).toDouble();
    final floorFast = 1 / (0.05 * _sr), floorSlow = 1 / (3 * _sr), settleN = (0.5 * _sr).toInt();
    final wd = _w.toDouble();

    for (var i = 0; i < count; i++) {
      final v = data[i * nch + useCh];
      final a = v.abs();
      final idx = _n;

      final y = _b0 * v + _b2 * _x2 - _a1 * _y1 - _a2 * _y2;
      _x2 = _x1;
      _x1 = v;
      _y2 = _y1;
      _y1 = y;
      final h = _hb0 * v + _hb1 * _hx1 + _hb2 * _hx2 - _ha1 * _hy1 - _ha2 * _hy2;
      _hx2 = _hx1;
      _hx1 = v;
      _hy2 = _hy1;
      _hy1 = h;
      final prevB = math.sqrt(math.max(_sumB, 0.0) / wd);
      final vb = v * v, yv = y * y;
      _sumB += vb - _ringB[_ri];
      _ringB[_ri] = vb;
      _sumV += yv - _ringV[_ri];
      _ringV[_ri] = yv;
      _ri = (_ri + 1) % _w;
      final rmsV = math.sqrt(math.max(_sumV, 0.0) / wd);
      _hist[_hi] = rmsV;
      _hi = (_hi + 1) % _h;
      // background level: follows drops at once, rises over about 3 s (fast during the first 0.5 s)
      if (_floorV < 0 || rmsV < _floorV) {
        _floorV = rmsV;
      } else {
        _floorV += (rmsV - _floorV) * (idx < settleN ? floorFast : floorSlow);
      }
      if (a > _peakB) _peakB = a;
      if (rmsV > _peakV) _peakV = rmsV;

      final o = _open;
      if (o != null && idx - o.s1 > secWin) _finalize(null);

      // Shot: sudden rise from a quieter background that stays loud for 5 ms.
      if (_pend == null && a >= shotL && prevB < shotL * 0.5 && idx - _lastShot > echo) {
        _pend = _Pending(idx, a, a, prevB);
      }
      var shotNow = false;
      final p = _pend;
      if (p != null) {
        p.sum += vb;
        p.sumH += h * h;
        p.k += 1;
        if (a > p.pk) p.pk = a;
        if (p.k >= confirmN) {
          _pend = null;
          final inTail = p.idx - _lastShot < tailN;
          final tailOk = !inTail || (p.idx - _lastShot >= minSplitN && p.pk >= p.prev * riseMin);
          if (math.sqrt(p.sum / p.k) >= shotL * 0.25 && p.sumH >= p.sum * 0.05 && tailOk) {
            _handleShot(p.idx, math.sqrt(p.sum / p.k));
            shotNow = true;
          } else {
            final cb = onReject;
            _post(() => cb?.call(Reject.loudVoice));
          }
        }
      }

      if (!shotNow && idx >= _callLockUntil && idx >= _ignoreUntil) {
        if (rmsV >= callL) {
          if (_run == null) {
            // Back-track to where the voice level first rose: stop 6 dB above the typical background of the
            // last 0.3 s (its median), not only 6 dB above the quietest dips.
            var j = 1;
            final backL = math.min(lowL, math.max(math.max(_floorV * 2, _medHist() * 2), callL * 0.01));
            while (j < _h - 1 && _hist[(_hi - 1 - j + _h) % _h] >= backL) {
              j += 1;
            }
            _run = _Run(math.max(idx - j + 1, _callLockUntil));
          }
          _run!.below = 0;
        }
        final r = _run;
        if (r != null) {
          r.len += 1;
          if (_pend == null) {
            r.eV += yv;
            r.eB += vb;
          }
          if (rmsV > r.peakV) r.peakV = rmsV;
          if (rmsV < callL * 0.5) r.below += 1;
          if (r.below > below20) {
            _endRun(force: false);
          } else if (r.len > maxRun) {
            _run = null;
          }
        }
      }
      if (_cands.isNotEmpty && idx - _cands.first.onset > maxRT) {
        _cands.removeWhere((c) => idx - c.onset > maxRT);
      }
      _n += 1;
    }

    if (_n - _lastLevelPost > (0.05 * _sr).toInt()) {
      final vDb = _toDb(_peakV), pDb = _toDb(_peakB);
      _peakV = 0;
      _peakB = 0;
      _lastLevelPost = _n;
      final cb = onLevel;
      _post(() => cb?.call(vDb, pDb));
    }
    if (_posts.isNotEmpty) {
      final out = List<void Function()>.of(_posts);
      _posts.clear();
      for (final f in out) {
        f();
      }
    }
  }
}
