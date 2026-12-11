// A reader for the four bundled TrueType files (Inter 400/500/600, Bebas Neue): character to glyph, glyph widths,
// vertical metrics, and a copy of the file cut down to the glyphs a document uses. Pure Dart, no package: the PDF
// writer of this folder embeds what comes out of here (phase A6, owner's decision of 20 Nov 2026).

import 'dart:typed_data';

/// The file is not a TrueType font this reader understands.
final class TtfFormatError implements Exception {
  /// An error with what is missing.
  const TtfFormatError(this.what);

  /// What is missing or wrong.
  final String what;

  @override
  String toString() => 'TtfFormatError: $what';
}

/// One TrueType font file with `glyf` outlines.
final class TtfFont {
  /// Reads [bytes]; [postScriptName] is the name written into the PDF ("Inter-Regular").
  TtfFont(Uint8List bytes, {required this.postScriptName}) : _bytes = bytes, _data = ByteData.sublistView(bytes) {
    final count = _data.getUint16(4);
    for (var i = 0; i < count; i++) {
      final at = 12 + i * 16;
      final tag = String.fromCharCodes(bytes.sublist(at, at + 4));
      _tables[tag] = (offset: _data.getUint32(at + 8), length: _data.getUint32(at + 12));
    }
    for (final tag in const ['head', 'hhea', 'maxp', 'hmtx', 'cmap', 'loca', 'glyf']) {
      if (!_tables.containsKey(tag)) throw TtfFormatError('no $tag table');
    }
    final head = _tables['head']!.offset;
    unitsPerEm = _data.getUint16(head + 18);
    xMin = _data.getInt16(head + 36);
    yMin = _data.getInt16(head + 38);
    xMax = _data.getInt16(head + 40);
    yMax = _data.getInt16(head + 42);
    _longLoca = _data.getInt16(head + 50) != 0;
    final hhea = _tables['hhea']!.offset;
    ascent = _data.getInt16(hhea + 4);
    descent = -_data.getInt16(hhea + 6);
    lineGap = _data.getInt16(hhea + 8);
    _hMetrics = _data.getUint16(hhea + 34);
    glyphCount = _data.getUint16(_tables['maxp']!.offset + 4);
    final os2 = _tables['OS/2'];
    capHeight = os2 != null && _data.getUint16(os2.offset) >= 2 && os2.length >= 90
        ? _data.getInt16(os2.offset + 88)
        : (ascent * 0.72).round();
    _readCmap();
  }

  final Uint8List _bytes;
  final ByteData _data;
  final Map<String, ({int offset, int length})> _tables = {};
  final Map<int, int> _glyphs = {};
  late final bool _longLoca;
  late final int _hMetrics;

  /// The name written into the PDF.
  final String postScriptName;

  /// Font units in one em.
  late final int unitsPerEm;

  /// Height above the baseline, font units (`hhea`).
  late final int ascent;

  /// Depth below the baseline, font units, positive.
  late final int descent;

  /// Extra space between lines, font units.
  late final int lineGap;

  /// Height of a capital, font units.
  late final int capHeight;

  /// The font's bounding box, font units.
  late final int xMin, yMin, xMax, yMax;

  /// Number of glyphs in the file.
  late final int glyphCount;

  /// The tables of the file, by tag.
  Iterable<String> get tableTags => _tables.keys;

  void _readCmap() {
    final cmap = _tables['cmap']!.offset;
    final n = _data.getUint16(cmap + 2);
    int? format4, format12;
    for (var i = 0; i < n; i++) {
      final at = cmap + 4 + i * 8;
      final platform = _data.getUint16(at), encoding = _data.getUint16(at + 2);
      final sub = cmap + _data.getUint32(at + 4);
      final format = _data.getUint16(sub);
      final unicode = platform == 0 || (platform == 3 && (encoding == 1 || encoding == 10));
      if (!unicode) continue;
      if (format == 12) format12 = sub;
      if (format == 4) format4 = sub;
    }
    if (format12 != null) {
      final groups = _data.getUint32(format12 + 12);
      for (var g = 0; g < groups; g++) {
        final at = format12 + 16 + g * 12;
        final start = _data.getUint32(at), end = _data.getUint32(at + 4), glyph = _data.getUint32(at + 8);
        for (var c = start; c <= end; c++) {
          _glyphs[c] = glyph + (c - start);
        }
      }
      return;
    }
    if (format4 == null) throw const TtfFormatError('no Unicode cmap of format 4 or 12');
    final segments = _data.getUint16(format4 + 6) ~/ 2;
    final ends = format4 + 14, starts = ends + segments * 2 + 2;
    final deltas = starts + segments * 2, offsets = deltas + segments * 2;
    for (var s = 0; s < segments; s++) {
      final end = _data.getUint16(ends + s * 2), start = _data.getUint16(starts + s * 2);
      final delta = _data.getUint16(deltas + s * 2), rangeOffset = _data.getUint16(offsets + s * 2);
      for (var c = start; c <= end && c != 0xFFFF; c++) {
        int glyph;
        if (rangeOffset == 0) {
          glyph = (c + delta) & 0xFFFF;
        } else {
          final at = offsets + s * 2 + rangeOffset + (c - start) * 2;
          glyph = _data.getUint16(at);
          if (glyph != 0) glyph = (glyph + delta) & 0xFFFF;
        }
        if (glyph != 0) _glyphs[c] = glyph;
      }
    }
  }

  /// The glyph of [codePoint]; 0 (the missing glyph) when the font has none.
  int glyph(int codePoint) => _glyphs[codePoint] ?? 0;

  /// True when the font draws [codePoint].
  bool has(int codePoint) => _glyphs.containsKey(codePoint);

  Map<int, int>? _tabular;

  /// The fixed-width form of [glyph] (the font's `tnum` feature: digits that line up in columns); [glyph] itself
  /// when the font has none. The PDF writer maps these glyphs back to their digits, so the text stays searchable.
  int tabular(int glyph) => (_tabular ??= _singleSubstitutions('tnum'))[glyph] ?? glyph;

  /// Every one-for-one glyph replacement of the GSUB feature [feature].
  Map<int, int> _singleSubstitutions(String feature) {
    final out = <int, int>{};
    final table = _tables['GSUB'];
    if (table == null) return out;
    final gsub = table.offset;
    final features = gsub + _data.getUint16(gsub + 6), lookups = gsub + _data.getUint16(gsub + 8);
    final wanted = <int>{};
    for (var i = 0; i < _data.getUint16(features); i++) {
      final at = features + 2 + i * 6;
      if (String.fromCharCodes(_bytes.sublist(at, at + 4)) != feature) continue;
      final f = features + _data.getUint16(at + 4);
      for (var k = 0; k < _data.getUint16(f + 2); k++) {
        wanted.add(_data.getUint16(f + 4 + k * 2));
      }
    }
    for (final index in wanted.toList()..sort()) {
      if (index >= _data.getUint16(lookups)) continue;
      final lookup = lookups + _data.getUint16(lookups + 2 + index * 2);
      final type = _data.getUint16(lookup);
      for (var k = 0; k < _data.getUint16(lookup + 4); k++) {
        var sub = lookup + _data.getUint16(lookup + 6 + k * 2);
        var subType = type;
        if (subType == 7) {
          // an extension: the real subtable sits behind a 32-bit offset
          subType = _data.getUint16(sub + 2);
          sub += _data.getUint32(sub + 4);
        }
        if (subType != 1) continue;
        final format = _data.getUint16(sub);
        final covered = _coverage(sub + _data.getUint16(sub + 2));
        for (final (n, g) in covered.indexed) {
          final to = format == 1 ? (g + _data.getInt16(sub + 4)) & 0xFFFF : _data.getUint16(sub + 6 + n * 2);
          out.putIfAbsent(g, () => to);
        }
      }
    }
    return out;
  }

  /// The glyphs of a coverage table, in coverage order.
  List<int> _coverage(int at) {
    final format = _data.getUint16(at), count = _data.getUint16(at + 2);
    if (format == 1) return [for (var i = 0; i < count; i++) _data.getUint16(at + 4 + i * 2)];
    final out = <int>[];
    for (var i = 0; i < count; i++) {
      final start = _data.getUint16(at + 4 + i * 6), end = _data.getUint16(at + 6 + i * 6);
      for (var g = start; g <= end; g++) {
        out.add(g);
      }
    }
    return out;
  }

  /// Advance width of [glyph], font units.
  int advance(int glyph) {
    final hmtx = _tables['hmtx']!.offset;
    final i = glyph < _hMetrics ? glyph : _hMetrics - 1;
    return _data.getUint16(hmtx + i * 4);
  }

  /// Advance width of [glyph] in thousandths of an em, the unit of a PDF's width table.
  int advance1000(int glyph) => (advance(glyph) * 1000 / unitsPerEm).round();

  /// Width of [codePoint] at [size] points.
  double charWidth(int codePoint, double size) => advance(glyph(codePoint)) * size / unitsPerEm;

  /// Distance from the top of a line to its baseline at [size] points.
  double ascentAt(double size) => ascent * size / unitsPerEm;

  /// Height of a line at [size] points: ascent, descent and line gap.
  double lineHeightAt(double size) => (ascent + descent + lineGap) * size / unitsPerEm;

  ({int offset, int length}) _glyphRange(int glyph) {
    final loca = _tables['loca']!.offset, glyf = _tables['glyf']!.offset;
    final from = _longLoca ? _data.getUint32(loca + glyph * 4) : _data.getUint16(loca + glyph * 2) * 2;
    final to = _longLoca ? _data.getUint32(loca + glyph * 4 + 4) : _data.getUint16(loca + glyph * 2 + 2) * 2;
    return (offset: glyf + from, length: to - from);
  }

  /// [glyphs] with the glyphs their composite glyphs are built from.
  Set<int> withComponents(Iterable<int> glyphs) {
    final out = <int>{0};
    final queue = [...glyphs];
    while (queue.isNotEmpty) {
      final g = queue.removeLast();
      if (g < 0 || g >= glyphCount || !out.add(g) && g != 0) continue;
      final range = _glyphRange(g);
      if (range.length < 10 || _data.getInt16(range.offset) >= 0) continue;
      var at = range.offset + 10;
      while (true) {
        final flags = _data.getUint16(at);
        queue.add(_data.getUint16(at + 2));
        at += 4 + ((flags & 0x0001) != 0 ? 4 : 2);
        if ((flags & 0x0008) != 0) {
          at += 2;
        } else if ((flags & 0x0040) != 0) {
          at += 4;
        } else if ((flags & 0x0080) != 0) {
          at += 8;
        }
        if ((flags & 0x0020) == 0) break;
      }
    }
    return out;
  }

  /// A TrueType file with the outlines of [glyphs] only (and what they are built from). Glyph numbers stay as they
  /// are, so text written with the whole font's numbers still fits; every other outline is empty. Only the tables a
  /// PDF viewer draws from are kept.
  Uint8List subset(Iterable<int> glyphs) {
    final keep = withComponents(glyphs);
    final glyf = BytesBuilder(copy: false);
    final loca = ByteData((glyphCount + 1) * 4);
    for (var g = 0; g < glyphCount; g++) {
      loca.setUint32(g * 4, glyf.length);
      if (!keep.contains(g)) continue;
      final range = _glyphRange(g);
      glyf.add(Uint8List.sublistView(_bytes, range.offset, range.offset + range.length));
      while (glyf.length % 4 != 0) {
        glyf.addByte(0);
      }
    }
    loca.setUint32(glyphCount * 4, glyf.length);

    Uint8List copy(String tag) {
      final t = _tables[tag]!;
      return Uint8List.fromList(Uint8List.sublistView(_bytes, t.offset, t.offset + t.length));
    }

    final head = copy('head');
    ByteData.sublistView(head)
      ..setUint32(8, 0) // checkSumAdjustment, written below
      ..setInt16(50, 1); // long loca
    final tables = <String, Uint8List>{
      for (final tag in const ['cvt ', 'fpgm', 'prep'])
        if (_tables.containsKey(tag)) tag: copy(tag),
      'head': head,
      'hhea': copy('hhea'),
      'maxp': copy('maxp'),
      'hmtx': copy('hmtx'),
      'loca': loca.buffer.asUint8List(),
      'glyf': glyf.takeBytes(),
    };
    final tags = tables.keys.toList()..sort();
    var entrySelector = 0;
    while ((1 << (entrySelector + 1)) <= tags.length) {
      entrySelector++;
    }
    final searchRange = (1 << entrySelector) * 16;
    final headerLength = 12 + tags.length * 16;
    var total = headerLength;
    for (final tag in tags) {
      total += (tables[tag]!.length + 3) & ~3;
    }
    final out = Uint8List(total);
    final view = ByteData.sublistView(out)
      ..setUint32(0, 0x00010000)
      ..setUint16(4, tags.length)
      ..setUint16(6, searchRange)
      ..setUint16(8, entrySelector)
      ..setUint16(10, tags.length * 16 - searchRange);
    var offset = headerLength;
    var headOffset = 0;
    for (final (i, tag) in tags.indexed) {
      final table = tables[tag]!;
      out.setRange(offset, offset + table.length, table);
      final at = 12 + i * 16;
      out.setRange(at, at + 4, tag.codeUnits);
      view
        ..setUint32(at + 4, _checksum(out, offset, (table.length + 3) & ~3))
        ..setUint32(at + 8, offset)
        ..setUint32(at + 12, table.length);
      if (tag == 'head') headOffset = offset;
      offset += (table.length + 3) & ~3;
    }
    view.setUint32(headOffset + 8, (0xB1B0AFBA - _checksum(out, 0, total)) & 0xFFFFFFFF);
    return out;
  }

  static int _checksum(Uint8List bytes, int from, int length) {
    final view = ByteData.sublistView(bytes);
    var sum = 0;
    for (var i = from; i + 4 <= from + length; i += 4) {
      sum = (sum + view.getUint32(i)) & 0xFFFFFFFF;
    }
    return sum;
  }
}
