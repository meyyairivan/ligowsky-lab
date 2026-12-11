// A small reader for the PDFs this package writes, for the tests: objects by number, inflated streams, the text of
// each page through the fonts' ToUnicode tables. It reads the file from its cross-reference table, so a wrong
// offset there fails the test. Independent tools (poppler, Ghostscript) are run for the gate record, not here.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// One PDF file, read from its bytes.
final class PdfReader {
  /// Reads [bytes]; throws a [FormatException] when the cross-reference table does not lead to the objects.
  PdfReader(this.bytes) : _text = latin1.decode(bytes) {
    final start = RegExp(r'startxref\s+(\d+)\s+%%EOF\s*$').firstMatch(_text);
    if (start == null) throw const FormatException('no startxref');
    final xref = int.parse(start.group(1)!);
    final head = RegExp(r'xref\s+0 (\d+)\s').matchAsPrefix(_text, xref);
    if (head == null) throw const FormatException('startxref does not point at the table');
    var at = head.end;
    final count = int.parse(head.group(1)!);
    for (var n = 0; n < count; n++) {
      final line = _text.substring(at, at + 20);
      if (!RegExp(r'^\d{10} \d{5} [nf] \n$').hasMatch(line)) throw FormatException('bad xref line "$line"');
      if (n > 0) {
        final offset = int.parse(line.substring(0, 10));
        if (!_text.startsWith('$n 0 obj\n', offset)) throw FormatException('object $n is not at $offset');
        _offsets[n] = offset;
      }
      at += 20;
    }
    trailer = _text.substring(at, start.start);
  }

  /// The file.
  final Uint8List bytes;
  final String _text;
  final Map<int, int> _offsets = {};

  /// The trailer dictionary's text.
  late final String trailer;

  /// Number of objects.
  int get objectCount => _offsets.length;

  /// The text of object [n] up to its stream or its end.
  String dictionary(int n) {
    final from = _offsets[n]! + '$n 0 obj\n'.length;
    final stream = _text.indexOf('stream\n', from), end = _text.indexOf('endobj', from);
    return _text.substring(from, stream >= 0 && stream < end ? stream : end);
  }

  /// The inflated stream of object [n].
  Uint8List stream(int n) {
    final dict = dictionary(n);
    final length = int.parse(RegExp(r'/Length (\d+)').firstMatch(dict)!.group(1)!);
    final from = _offsets[n]! + '$n 0 obj\n'.length + dict.length + 'stream\n'.length;
    final raw = Uint8List.sublistView(bytes, from, from + length);
    return dict.contains('/FlateDecode') ? Uint8List.fromList(zlib.decode(raw)) : raw;
  }

  int _ref(String dict, String key) => int.parse(RegExp('/$key (\\d+) 0 R').firstMatch(dict)!.group(1)!);

  /// The page objects, in order.
  List<int> get pages {
    final root = _ref(trailer, 'Root');
    final tree = dictionary(_ref(dictionary(root), 'Pages'));
    final kids = RegExp(r'/Kids \[([^\]]*)\]').firstMatch(tree)!.group(1)!;
    return [for (final m in RegExp(r'(\d+) 0 R').allMatches(kids)) int.parse(m.group(1)!)];
  }

  /// "/MediaBox [0 0 595 842]" of page object [page] as numbers.
  List<double> mediaBox(int page) => [
    for (final v in RegExp(r'/MediaBox \[([^\]]*)\]').firstMatch(dictionary(page))!.group(1)!.trim().split(' '))
      double.parse(v),
  ];

  /// The fonts of page object [page]: resource name to font object.
  Map<String, int> fonts(int page) {
    final resources = RegExp(r'/Font << ([^>]*) >>').firstMatch(dictionary(page))!.group(1)!;
    return {for (final m in RegExp(r'/(\w+) (\d+) 0 R').allMatches(resources)) m.group(1)!: int.parse(m.group(2)!)};
  }

  /// "/BaseFont /ABCDEF+Inter-Regular" of font object [font].
  String baseFont(int font) => RegExp(r'/BaseFont /(\S+)').firstMatch(dictionary(font))!.group(1)!;

  /// The embedded TrueType program of font object [font].
  Uint8List fontProgram(int font) {
    final descendant = int.parse(RegExp(r'/DescendantFonts \[(\d+) 0 R\]').firstMatch(dictionary(font))!.group(1)!);
    final descriptor = _ref(dictionary(descendant), 'FontDescriptor');
    return stream(_ref(dictionary(descriptor), 'FontFile2'));
  }

  /// Glyph to character of font object [font], from its ToUnicode table.
  Map<int, String> toUnicode(int font) {
    final cmap = latin1.decode(stream(_ref(dictionary(font), 'ToUnicode')));
    return {
      for (final m in RegExp(r'<([0-9A-F]{4})> <([0-9A-F]{4})>\n').allMatches(cmap))
        int.parse(m.group(1)!, radix: 16): String.fromCharCode(int.parse(m.group(2)!, radix: 16)),
    };
  }

  /// The text runs of page object [page], in drawing order. A glyph with no character in its font's ToUnicode table
  /// comes out as U+FFFD, so a test sees it.
  List<String> textRuns(int page) {
    final content = latin1.decode(stream(_ref(dictionary(page), 'Contents')));
    final maps = {for (final e in fonts(page).entries) e.key: toUnicode(e.value)};
    final runs = <String>[];
    var current = <int, String>{};
    for (final m in RegExp(r'/(\w+) [\d.]+ Tf|<([0-9a-f]*)> Tj').allMatches(content)) {
      final font = m.group(1), hex = m.group(2);
      if (font != null) {
        current = maps[font] ?? const {};
      } else if (hex != null) {
        final out = StringBuffer();
        for (var i = 0; i + 4 <= hex.length; i += 4) {
          out.write(current[int.parse(hex.substring(i, i + 4), radix: 16)] ?? '\u{FFFD}');
        }
        runs.add(out.toString());
      }
    }
    return runs;
  }

  /// The whole document's text: runs joined by a space, pages by a line break.
  String get text => [for (final p in pages) textRuns(p).join(' ')].join('\n');
}
