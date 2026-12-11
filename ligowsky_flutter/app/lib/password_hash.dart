// PBKDF2-HMAC-SHA256 for `DeviceAuthService` (ADR-018), written in Dart (owner's decision, 20 Nov 2026: no
// package; the same code serves the desktop app later). Swift: `CCKeyDerivationPBKDF` of CommonCrypto.
//
// SHA-256 is FIPS 180-4; HMAC is RFC 2104; PBKDF2 is RFC 8018. The inner and outer HMAC states for the password are
// computed once, so each of the 600,000 rounds costs two compressions and no allocation. Checked against the
// published PBKDF2-HMAC-SHA256 vectors (RFC 7914 section 11) in test/auth_test.dart. Pure Dart.

import 'dart:convert';
import 'dart:typed_data';

/// PBKDF2-HMAC-SHA256 with a 32-byte result.
abstract final class Pbkdf2 {
  /// The key for [password] (UTF-8, as Swift's `Data(password.utf8)`), [salt] and [iterations], [length] bytes long.
  static Uint8List deriveKey(String password, Uint8List salt, int iterations, {int length = 32}) =>
      deriveKeyBytes(Uint8List.fromList(utf8.encode(password)), salt, iterations, length: length);

  /// [deriveKey] on bytes.
  static Uint8List deriveKeyBytes(Uint8List password, Uint8List salt, int iterations, {int length = 32}) {
    if (iterations < 1 || length < 1) return Uint8List(0);
    final key = password.length > 64 ? Sha256.hash(password) : password;
    final block = Uint8List(64)..setAll(0, key);
    final ipad = Uint8List(64), opad = Uint8List(64);
    for (var i = 0; i < 64; i++) {
      ipad[i] = block[i] ^ 0x36;
      opad[i] = block[i] ^ 0x5c;
    }
    final inner = Sha256._state(ipad), outer = Sha256._state(opad);
    final out = Uint8List(length);
    final u = Uint32List(8), t = Uint32List(8), w = Uint32List(64), s = Uint32List(8);
    // a 32-byte message after a 64-byte block: one padded block, length 96 bytes = 768 bits
    final msg = Uint32List(16);
    for (var blockIndex = 1, offset = 0; offset < length; blockIndex++, offset += 32) {
      // U1 = HMAC(P, salt || INT(i))
      final first = Uint8List(salt.length + 4)
        ..setAll(0, salt)
        ..buffer.asByteData().setUint32(salt.length, blockIndex);
      final innerHash = Sha256._continue(inner, first, 64);
      final u1 = Sha256._continue(outer, innerHash, 64);
      for (var k = 0; k < 8; k++) {
        u[k] = (u1[k * 4] << 24) | (u1[k * 4 + 1] << 16) | (u1[k * 4 + 2] << 8) | u1[k * 4 + 3];
        t[k] = u[k];
      }
      for (var round = 1; round < iterations; round++) {
        // inner: H(ipad || U)
        for (var k = 0; k < 8; k++) {
          msg[k] = u[k];
        }
        msg[8] = 0x80000000;
        for (var k = 9; k < 15; k++) {
          msg[k] = 0;
        }
        msg[15] = 768;
        s.setAll(0, inner);
        Sha256._compress(s, msg, w);
        // outer: H(opad || inner)
        for (var k = 0; k < 8; k++) {
          msg[k] = s[k];
        }
        s.setAll(0, outer);
        Sha256._compress(s, msg, w);
        for (var k = 0; k < 8; k++) {
          u[k] = s[k];
          t[k] ^= s[k];
        }
      }
      for (var k = 0; k < 8 && offset + k * 4 < length; k++) {
        for (var b = 0; b < 4 && offset + k * 4 + b < length; b++) {
          out[offset + k * 4 + b] = (t[k] >> (24 - 8 * b)) & 0xff;
        }
      }
    }
    return out;
  }
}

/// SHA-256 (FIPS 180-4).
abstract final class Sha256 {
  static const _k = <int>[
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5, //
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ];

  static const _initial = <int>[
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19, //
  ];

  /// The digest of [data].
  static Uint8List hash(List<int> data) {
    final s = Uint32List.fromList(_initial);
    return _finish(s, data, 0);
  }

  /// The state after one 64-byte [block] from the initial state.
  static Uint32List _state(Uint8List block) {
    final s = Uint32List.fromList(_initial), m = Uint32List(16), w = Uint32List(64);
    for (var i = 0; i < 16; i++) {
      m[i] = (block[i * 4] << 24) | (block[i * 4 + 1] << 16) | (block[i * 4 + 2] << 8) | block[i * 4 + 3];
    }
    _compress(s, m, w);
    return s;
  }

  /// The digest of a message whose first [before] bytes are already in [state], followed by [data].
  static Uint8List _continue(Uint32List state, List<int> data, int before) =>
      _finish(Uint32List.fromList(state), data, before);

  static Uint8List _finish(Uint32List s, List<int> data, int before) {
    final total = before + data.length;
    final padded = ((data.length + 9 + 63) ~/ 64) * 64;
    final bytes = Uint8List(padded)
      ..setAll(0, data)
      ..[data.length] = 0x80;
    final bits = total * 8;
    final view = bytes.buffer.asByteData()
      ..setUint32(padded - 8, (bits ~/ 0x100000000) & 0xffffffff)
      ..setUint32(padded - 4, bits & 0xffffffff);
    final m = Uint32List(16), w = Uint32List(64);
    for (var off = 0; off < padded; off += 64) {
      for (var i = 0; i < 16; i++) {
        m[i] = view.getUint32(off + i * 4);
      }
      _compress(s, m, w);
    }
    final out = Uint8List(32);
    final o = out.buffer.asByteData();
    for (var i = 0; i < 8; i++) {
      o.setUint32(i * 4, s[i]);
    }
    return out;
  }

  static int _rotr(int x, int n) => ((x >> n) | (x << (32 - n))) & 0xffffffff;

  /// One compression of the 16 words [m] into [s]; [w] is scratch.
  static void _compress(Uint32List s, Uint32List m, Uint32List w) {
    for (var i = 0; i < 16; i++) {
      w[i] = m[i];
    }
    for (var i = 16; i < 64; i++) {
      final a = w[i - 15], b = w[i - 2];
      final s0 = _rotr(a, 7) ^ _rotr(a, 18) ^ (a >> 3);
      final s1 = _rotr(b, 17) ^ _rotr(b, 19) ^ (b >> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
    }
    var a = s[0], b = s[1], c = s[2], d = s[3], e = s[4], f = s[5], g = s[6], h = s[7];
    for (var i = 0; i < 64; i++) {
      final s1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
      final ch = (e & f) ^ ((~e & 0xffffffff) & g);
      final t1 = (h + s1 + ch + _k[i] + w[i]) & 0xffffffff;
      final s0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final t2 = (s0 + maj) & 0xffffffff;
      h = g;
      g = f;
      f = e;
      e = (d + t1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & 0xffffffff;
    }
    s[0] = (s[0] + a) & 0xffffffff;
    s[1] = (s[1] + b) & 0xffffffff;
    s[2] = (s[2] + c) & 0xffffffff;
    s[3] = (s[3] + d) & 0xffffffff;
    s[4] = (s[4] + e) & 0xffffffff;
    s[5] = (s[5] + f) & 0xffffffff;
    s[6] = (s[6] + g) & 0xffffffff;
    s[7] = (s[7] + h) & 0xffffffff;
  }
}
