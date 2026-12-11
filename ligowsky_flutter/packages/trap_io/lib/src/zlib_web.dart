/// zlib for the web stand-in, in Dart (RFC 1950 and RFC 1951), so the PNG reader and the PDF writer work on the web
/// without `dart:io`.
///
/// [ZLibCodec.decode] inflates any stream (fixed and dynamic Huffman codes). [ZLibCodec.encode] writes stored
/// (uncompressed) blocks: valid zlib that every reader accepts, a little larger than a compressed stream. The web
/// demo writes a few small reports, so the size does not matter there.
library;

import 'dart:typed_data';

/// The zlib codec, as `dart:io` has it.
class ZLibCodec {
  /// A codec.
  const ZLibCodec();

  /// Packs [data] as a zlib stream of stored blocks.
  List<int> encode(List<int> data) {
    final out = BytesBuilder(copy: false)..add(const [0x78, 0x01]);
    final bytes = Uint8List.fromList(data);
    var offset = 0;
    do {
      final size = (bytes.length - offset) > 0xffff ? 0xffff : bytes.length - offset;
      final last = offset + size >= bytes.length;
      out.addByte(last ? 1 : 0);
      out.add([size & 0xff, size >> 8, (~size) & 0xff, ((~size) >> 8) & 0xff]);
      out.add(Uint8List.sublistView(bytes, offset, offset + size));
      offset += size;
    } while (offset < bytes.length);
    final check = _adler32(bytes);
    out.add([check >> 24, (check >> 16) & 0xff, (check >> 8) & 0xff, check & 0xff]);
    return out.takeBytes();
  }

  /// Unpacks a zlib stream.
  List<int> decode(List<int> data) {
    final input = Uint8List.fromList(data);
    if (input.length < 6) throw const FormatException('zlib stream too short');
    if ((input[0] & 0x0f) != 8 || ((input[0] << 8) | input[1]) % 31 != 0) {
      throw const FormatException('not a zlib stream');
    }
    return _Inflater(input, 2).run();
  }
}

/// The zlib codec.
const ZLibCodec zlib = ZLibCodec();

int _adler32(Uint8List bytes) {
  var a = 1, b = 0;
  for (final byte in bytes) {
    a = (a + byte) % 65521;
    b = (b + a) % 65521;
  }
  return (b << 16) | a;
}

const _lengthBase = [
  3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258, //
];
const _lengthExtra = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0];
const _distBase = [
  1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, //
  8193, 12289, 16385, 24577, //
];
const _distExtra = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13];
const _codeLengthOrder = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15];

/// A canonical Huffman code: how many codes have each length, and the symbols in code order.
final class _Huffman {
  _Huffman(List<int> lengths) : count = List<int>.filled(16, 0), symbol = List<int>.filled(lengths.length, 0) {
    for (final len in lengths) {
      count[len]++;
    }
    final offs = List<int>.filled(16, 0);
    for (var len = 1; len < 15; len++) {
      offs[len + 1] = offs[len] + count[len];
    }
    for (var sym = 0; sym < lengths.length; sym++) {
      if (lengths[sym] != 0) symbol[offs[lengths[sym]]++] = sym;
    }
  }

  final List<int> count;
  final List<int> symbol;
}

/// Reads bits least significant first and decodes one stream.
final class _Inflater {
  _Inflater(this._in, this._pos);

  final Uint8List _in;
  int _pos;
  int _bitBuf = 0;
  int _bitCount = 0;
  final BytesBuilder _out = BytesBuilder(copy: false);
  final List<int> _window = [];

  int _bits(int need) {
    var value = _bitBuf;
    while (_bitCount < need) {
      if (_pos >= _in.length) throw const FormatException('zlib stream cut short');
      value |= _in[_pos++] << _bitCount;
      _bitCount += 8;
    }
    _bitBuf = value >> need;
    _bitCount -= need;
    return value & ((1 << need) - 1);
  }

  int _decode(_Huffman h) {
    var code = 0, first = 0, index = 0;
    for (var len = 1; len <= 15; len++) {
      code |= _bits(1);
      final count = h.count[len];
      if (code - count < first) return h.symbol[index + (code - first)];
      index += count;
      first += count;
      first <<= 1;
      code <<= 1;
    }
    throw const FormatException('bad Huffman code');
  }

  void _emit(int byte) {
    _out.addByte(byte);
    _window.add(byte);
  }

  void _codes(_Huffman lit, _Huffman dist) {
    while (true) {
      final sym = _decode(lit);
      if (sym < 256) {
        _emit(sym);
      } else if (sym == 256) {
        return;
      } else {
        final li = sym - 257;
        if (li >= _lengthBase.length) throw const FormatException('bad length code');
        final len = _lengthBase[li] + _bits(_lengthExtra[li]);
        final di = _decode(dist);
        if (di >= _distBase.length) throw const FormatException('bad distance code');
        final d = _distBase[di] + _bits(_distExtra[di]);
        if (d > _window.length) throw const FormatException('distance too far back');
        for (var i = 0; i < len; i++) {
          _emit(_window[_window.length - d]);
        }
      }
    }
  }

  void _stored() {
    _bitBuf = 0;
    _bitCount = 0;
    if (_pos + 4 > _in.length) throw const FormatException('zlib stream cut short');
    final len = _in[_pos] | (_in[_pos + 1] << 8);
    _pos += 4;
    if (_pos + len > _in.length) throw const FormatException('zlib stream cut short');
    for (var i = 0; i < len; i++) {
      _emit(_in[_pos + i]);
    }
    _pos += len;
  }

  void _fixed() {
    final lengths = List<int>.filled(288, 0);
    for (var i = 0; i < 144; i++) {
      lengths[i] = 8;
    }
    for (var i = 144; i < 256; i++) {
      lengths[i] = 9;
    }
    for (var i = 256; i < 280; i++) {
      lengths[i] = 7;
    }
    for (var i = 280; i < 288; i++) {
      lengths[i] = 8;
    }
    _codes(_Huffman(lengths), _Huffman(List<int>.filled(30, 5)));
  }

  void _dynamic() {
    final nlen = _bits(5) + 257, ndist = _bits(5) + 1, ncode = _bits(4) + 4;
    final lengths = List<int>.filled(19, 0);
    for (var i = 0; i < ncode; i++) {
      lengths[_codeLengthOrder[i]] = _bits(3);
    }
    final lencode = _Huffman(lengths);
    final all = <int>[];
    while (all.length < nlen + ndist) {
      final sym = _decode(lencode);
      if (sym < 16) {
        all.add(sym);
      } else if (sym == 16) {
        if (all.isEmpty) throw const FormatException('repeat with no length');
        final prev = all.last;
        for (var r = _bits(2) + 3; r > 0; r--) {
          all.add(prev);
        }
      } else if (sym == 17) {
        for (var r = _bits(3) + 3; r > 0; r--) {
          all.add(0);
        }
      } else {
        for (var r = _bits(7) + 11; r > 0; r--) {
          all.add(0);
        }
      }
    }
    _codes(_Huffman(all.sublist(0, nlen)), _Huffman(all.sublist(nlen, nlen + ndist)));
  }

  /// Inflates every block and returns the bytes.
  List<int> run() {
    var last = 0;
    do {
      last = _bits(1);
      switch (_bits(2)) {
        case 0:
          _stored();
        case 1:
          _fixed();
        case 2:
          _dynamic();
        default:
          throw const FormatException('bad block type');
      }
    } while (last == 0);
    return _out.takeBytes();
  }
}
