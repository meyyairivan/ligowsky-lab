// Writes pages as a PDF 1.4 file: vector text in the embedded Inter and Bebas Neue (cut down to the glyphs used),
// shapes as paths, the logo as a picture. No package (phase A6, owner's decision of 20 Nov 2026): the file is built
// here, object by object.
//
// Text is selectable and searchable: every font carries a ToUnicode table from glyph to character.

import 'dart:convert';
import 'dart:typed_data';

import 'package:trap_io/trap_io.dart';

import 'page.dart';
import 'ttf.dart';

/// Title and maker written into the file.
final class PdfInfo {
  /// The file's own description.
  const PdfInfo({required this.title, required this.creator, this.created});

  /// "LIGOWSKY scorecard 22-10-2026 | 09:30am | KRC".
  final String title;

  /// "LIGOWSKY 1.0.0".
  final String creator;

  /// When it was made; left out of the file when null, so two runs give the same bytes.
  final DateTime? created;
}

/// Turns [ReportPage]s into the bytes of a PDF.
abstract final class PdfRenderer {
  /// The PDF of [pages], drawn with [assets].
  static Uint8List render(List<ReportPage> pages, ReportAssets assets, PdfInfo info) {
    final file = _PdfFile();
    final catalog = file.reserve(), tree = file.reserve();
    final used = <Face, Set<int>>{};
    final fontRefs = <Face, int>{};
    int? logoRef;
    final pageRefs = <int>[];

    for (final page in pages) {
      final content = StringBuffer()
        // points from the top left, y down, as the layouts count
        ..writeln('1 0 0 -1 0 ${_n(page.height)} cm');
      for (final op in page.ops) {
        switch (op) {
          case FillRect():
            content
              ..writeln('${_rgb(op.color)} rg')
              ..writeln('${_box(op.x, op.y, op.w, op.h, op.corner)} f');
          case StrokeRect():
            content
              ..writeln('${_rgb(op.color)} RG ${_n(op.stroke)} w')
              ..writeln('${_box(op.x, op.y, op.w, op.h, op.corner)} S');
          case PathOp():
            final stroke = op.stroke;
            content.writeln(
              stroke == null
                  ? '${_rgb(op.color)} rg ${_path(op.steps)} f'
                  : '${_rgb(op.color)} RG ${_n(stroke)} w 1 J 1 j ${_path(op.steps)} S',
            );
          case ClipBegin():
            content.writeln('q ${_box(op.x, op.y, op.w, op.h, op.corner)} W n');
          case ClipEnd():
            content.writeln('Q');
          case LogoOp():
            if (assets.logo == null) continue;
            logoRef ??= file.reserve();
            // a picture is drawn in a unit square with y up: flip it back
            content.writeln('q ${_n(op.w)} 0 0 ${_n(-op.h)} ${_n(op.x)} ${_n(op.y + op.h)} cm /Logo Do Q');
          case TextOp():
            final font = assets.font(op.face);
            fontRefs.putIfAbsent(op.face, file.reserve);
            final glyphs = used.putIfAbsent(op.face, () => <int>{});
            final line = StringBuffer('<');
            for (final rune in op.text.runes) {
              var glyph = font.glyph(rune);
              if (op.figures && rune >= 0x30 && rune <= 0x39) glyph = font.tabular(glyph);
              glyphs.add(glyph);
              line.write(glyph.toRadixString(16).padLeft(4, '0'));
            }
            line.write('>');
            content
              ..writeln('BT /${_fontName(op.face)} ${_n(op.size)} Tf ${_rgb(op.color)} rg ${_n(op.tracking)} Tc')
              ..writeln('1 0 0 -1 ${_n(op.x)} ${_n(op.baseline)} Tm $line Tj ET');
        }
      }
      final stream = file.addStream('', utf8.encode(content.toString()));
      final resources = StringBuffer('<< /ProcSet [/PDF /Text /ImageC]');
      // every page names every font of the document: the fonts are few and shared
      resources.write(' /Font << ${[for (final f in Face.values) '/${_fontName(f)} %F${f.index}%'].join(' ')} >>');
      if (assets.logo != null) resources.write(' /XObject << /Logo %LOGO% >>');
      resources.write(' >>');
      pageRefs.add(
        file.addLate(
          () =>
              '<< /Type /Page /Parent $tree 0 R /MediaBox [0 0 ${_n(page.width)} ${_n(page.height)}] '
              '/Resources ${_fill(resources.toString(), fontRefs, logoRef)} /Contents $stream 0 R >>',
        ),
      );
    }

    for (final MapEntry(key: face, value: ref) in fontRefs.entries) {
      _writeFont(file, ref, assets.font(face), used[face]!);
    }
    final logo = assets.logo;
    if (logoRef != null && logo != null) {
      int? mask;
      final alpha = logo.alpha;
      if (alpha != null) {
        mask = file.addStream(
          '/Type /XObject /Subtype /Image /Width ${logo.width} /Height ${logo.height} '
          '/ColorSpace /DeviceGray /BitsPerComponent 8',
          alpha,
        );
      }
      file.setStream(
        logoRef,
        '/Type /XObject /Subtype /Image /Width ${logo.width} /Height ${logo.height} '
        '/ColorSpace /DeviceRGB /BitsPerComponent 8${mask == null ? '' : ' /SMask $mask 0 R'}',
        logo.rgb,
      );
    }
    file
      ..set(catalog, '<< /Type /Catalog /Pages $tree 0 R >>')
      ..set(tree, '<< /Type /Pages /Kids [${pageRefs.map((r) => '$r 0 R').join(' ')}] /Count ${pageRefs.length} >>');
    final created = info.created;
    final infoRef = file.add(
      '<< /Title ${_text(info.title)} /Creator ${_text(info.creator)} /Producer ${_text(info.creator)}'
      '${created == null ? '' : ' /CreationDate (${_date(created)})'} >>',
    );
    return file.bytes(root: catalog, info: infoRef);
  }

  static String _fontName(Face face) => 'F${face.index}';

  /// Pages are written before the fonts are known, with place holders for the references.
  static String _fill(String resources, Map<Face, int> fonts, int? logo) {
    var out = resources;
    for (final f in Face.values) {
      final ref = fonts[f];
      out = ref == null
          ? out.replaceAll('/${_fontName(f)} %F${f.index}%', '')
          : out.replaceAll('%F${f.index}%', '$ref 0 R');
    }
    return logo == null ? out.replaceAll(' /XObject << /Logo %LOGO% >>', '') : out.replaceAll('%LOGO%', '$logo 0 R');
  }

  static void _writeFont(_PdfFile file, int ref, TtfFont font, Set<int> glyphs) {
    final sorted = glyphs.toList()..sort();
    // six letters before the name mark a font that holds only part of its glyphs
    var seed = [...font.postScriptName.codeUnits, ...sorted].fold<int>(7, (a, g) => (a * 31 + g) & 0x7FFFFFFF);
    final tag = StringBuffer();
    for (var i = 0; i < 6; i++) {
      tag.writeCharCode(0x41 + seed % 26);
      seed ~/= 26;
    }
    final name = '$tag+${font.postScriptName}';
    final program = font.subset(sorted);
    final fontFile = file.addStream('/Length1 ${program.length}', program);
    int scale(int v) => (v * 1000 / font.unitsPerEm).round();
    final descriptor = file.add(
      '<< /Type /FontDescriptor /FontName /$name /Flags 4 '
      '/FontBBox [${scale(font.xMin)} ${scale(font.yMin)} ${scale(font.xMax)} ${scale(font.yMax)}] '
      '/ItalicAngle 0 /Ascent ${scale(font.ascent)} /Descent ${-scale(font.descent)} '
      '/CapHeight ${scale(font.capHeight)} /StemV 80 /FontFile2 $fontFile 0 R >>',
    );
    final widths = sorted.map((g) => '$g [${font.advance1000(g)}]').join(' ');
    final descendant = file.add(
      '<< /Type /Font /Subtype /CIDFontType2 /BaseFont /$name '
      '/CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >> '
      '/FontDescriptor $descriptor 0 R /DW 1000 /W [$widths] /CIDToGIDMap /Identity >>',
    );
    // glyph to character, for copy, search and screen readers
    final byGlyph = <int, int>{};
    for (var c = 0x20; c < 0x3000; c++) {
      final g = font.glyph(c);
      if (g != 0 && glyphs.contains(g)) byGlyph.putIfAbsent(g, () => c);
    }
    // the fixed-width digits have no character of their own in the font: they read as their digits
    for (var c = 0x30; c <= 0x39; c++) {
      final g = font.tabular(font.glyph(c));
      if (g != 0 && glyphs.contains(g)) byGlyph.putIfAbsent(g, () => c);
    }
    final entries = byGlyph.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
    final cmap = StringBuffer()
      ..writeln('/CIDInit /ProcSet findresource begin')
      ..writeln('12 dict begin')
      ..writeln('begincmap')
      ..writeln('/CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def')
      ..writeln('/CMapName /Adobe-Identity-UCS def')
      ..writeln('/CMapType 2 def')
      ..writeln('1 begincodespacerange')
      ..writeln('<0000> <FFFF>')
      ..writeln('endcodespacerange');
    for (var i = 0; i < entries.length; i += 100) {
      final chunk = entries.sublist(i, i + 100 > entries.length ? entries.length : i + 100);
      cmap.writeln('${chunk.length} beginbfchar');
      for (final e in chunk) {
        cmap.writeln('<${_hex4(e.key)}> <${_hex4(e.value)}>');
      }
      cmap.writeln('endbfchar');
    }
    cmap
      ..writeln('endcmap')
      ..writeln('CMapName currentdict /CMap defineresource pop')
      ..writeln('end')
      ..writeln('end');
    final toUnicode = file.addStream('', utf8.encode(cmap.toString()));
    file.set(
      ref,
      '<< /Type /Font /Subtype /Type0 /BaseFont /$name /Encoding /Identity-H '
      '/DescendantFonts [$descendant 0 R] /ToUnicode $toUnicode 0 R >>',
    );
  }

  static String _hex4(int v) => v.toRadixString(16).toUpperCase().padLeft(4, '0');

  /// A number as PDF writes it: no exponent, at most three decimals.
  static String _n(double v) {
    if (v == v.roundToDouble()) return v.round().toString();
    var s = v.toStringAsFixed(3);
    while (s.endsWith('0')) {
      s = s.substring(0, s.length - 1);
    }
    return s == '-0.' || s == '0.' ? '0' : (s.endsWith('.') ? s.substring(0, s.length - 1) : s);
  }

  static String _rgb(PaperColor c) => '${_n(c.r / 255)} ${_n(c.g / 255)} ${_n(c.b / 255)}';

  static String _path(List<PathStep> steps) => [
    for (final s in steps)
      switch (s.kind) {
        0 => '${_n(s.x)} ${_n(s.y)} m',
        1 => '${_n(s.x)} ${_n(s.y)} l',
        2 => '${_n(s.x1)} ${_n(s.y1)} ${_n(s.x2)} ${_n(s.y2)} ${_n(s.x)} ${_n(s.y)} c',
        _ => 'h',
      },
  ].join(' ');

  /// A rectangle, with quarter circles at the corners when [corner] is above 0.
  static String _box(double x, double y, double w, double h, double corner) {
    final r = corner > w / 2 ? w / 2 : (corner > h / 2 ? h / 2 : corner);
    if (r <= 0) return '${_n(x)} ${_n(y)} ${_n(w)} ${_n(h)} re';
    const k = 0.5522847498;
    final c = r * (1 - k);
    return _path([
      PathStep.move(x + r, y),
      PathStep.line(x + w - r, y),
      PathStep.cubic(x + w - c, y, x + w, y + c, x + w, y + r),
      PathStep.line(x + w, y + h - r),
      PathStep.cubic(x + w, y + h - c, x + w - c, y + h, x + w - r, y + h),
      PathStep.line(x + r, y + h),
      PathStep.cubic(x + c, y + h, x, y + h - c, x, y + h - r),
      PathStep.line(x, y + r),
      PathStep.cubic(x, y + c, x + c, y, x + r, y),
      const PathStep.close(),
    ]);
  }

  /// A text string: plain when it is ASCII, UTF-16 with a byte order mark otherwise.
  static String _text(String s) {
    if (s.codeUnits.every((c) => c >= 0x20 && c < 0x7F)) {
      return '(${s.replaceAllMapped(RegExp(r'[\\()]'), (m) => '\\${m[0]}')})';
    }
    return '<FEFF${s.codeUnits.map(_hex4).join()}>';
  }

  static String _date(DateTime t) {
    final u = t.toUtc();
    String two(int v) => v.toString().padLeft(2, '0');
    return 'D:${u.year}${two(u.month)}${two(u.day)}${two(u.hour)}${two(u.minute)}${two(u.second)}Z';
  }
}

/// The objects of a PDF file and its cross-reference table.
final class _PdfFile {
  final List<Object?> _objects = []; // String, (String, List<int>), String Function(), or null while reserved

  int reserve() {
    _objects.add(null);
    return _objects.length;
  }

  int add(String dictionary) {
    _objects.add(dictionary);
    return _objects.length;
  }

  int addLate(String Function() dictionary) {
    _objects.add(dictionary);
    return _objects.length;
  }

  void set(int ref, String dictionary) => _objects[ref - 1] = dictionary;

  int addStream(String entries, List<int> data) {
    _objects.add((entries, data));
    return _objects.length;
  }

  void setStream(int ref, String entries, List<int> data) => _objects[ref - 1] = (entries, data);

  Uint8List bytes({required int root, required int info}) {
    final out = BytesBuilder(copy: false);
    void write(String s) => out.add(latin1.encode(s));
    write('%PDF-1.4\n');
    out.add(const [0x25, 0xE2, 0xE3, 0xCF, 0xD3, 0x0A]); // a comment of high bytes: "this file is binary"
    final offsets = <int>[];
    for (final (i, object) in _objects.indexed) {
      offsets.add(out.length);
      write('${i + 1} 0 obj\n');
      switch (object) {
        case final String dictionary:
          write('$dictionary\n');
        case final String Function() late:
          write('${late()}\n');
        case (final String entries, final List<int> data):
          final packed = zlib.encode(data);
          write('<< $entries /Filter /FlateDecode /Length ${packed.length} >>\nstream\n');
          out.add(packed);
          write('\nendstream\n');
        default:
          throw StateError('PDF object ${i + 1} was reserved and never written');
      }
      write('endobj\n');
    }
    final xref = out.length;
    write('xref\n0 ${_objects.length + 1}\n0000000000 65535 f \n');
    for (final o in offsets) {
      write('${o.toString().padLeft(10, '0')} 00000 n \n');
    }
    write('trailer\n<< /Size ${_objects.length + 1} /Root $root 0 R /Info $info 0 R >>\nstartxref\n$xref\n%%EOF\n');
    return out.takeBytes();
  }
}
