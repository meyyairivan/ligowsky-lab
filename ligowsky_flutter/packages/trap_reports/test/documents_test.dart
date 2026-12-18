// What the Swift tests cannot ask, because Swift leaves it to Core Graphics: the font reader, the fonts cut down to
// the glyphs used, the PDF file itself, the logo's pixels. Gate A6 rows 4, 8 and 9.

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_reports/trap_reports.dart';

import 'pdf_reader.dart';
import 'support.dart';
import 'trap_reports_test.dart' show goldFinal;

/// The tables of a TrueType file: tag to (offset, length).
Map<String, (int, int)> tablesOf(Uint8List font) {
  final view = ByteData.sublistView(font);
  return {
    for (var i = 0; i < view.getUint16(4); i++)
      String.fromCharCodes(font.sublist(12 + i * 16, 16 + i * 16)): (
        view.getUint32(12 + i * 16 + 8),
        view.getUint32(12 + i * 16 + 12),
      ),
  };
}

void main() {
  final assets = fileAssets();
  final model = BreakDistanceModel();

  group('fonts', () {
    test('the four files are TrueType with outlines, and Inter has fixed-width digits', () {
      for (final face in Face.values) {
        final font = assets.font(face);
        expect(font.tableTags, containsAll(['glyf', 'loca', 'cmap', 'hmtx']), reason: face.name);
        expect(font.unitsPerEm, greaterThan(0));
        for (final c in 'LIGOWSKY LAB 0123456789/.%'.runes) {
          expect(font.glyph(c), isNot(0), reason: '${face.name} has no "${String.fromCharCode(c)}"');
        }
      }
      for (final face in [Face.regular, Face.medium, Face.semibold]) {
        final font = assets.font(face);
        final widths = {for (final c in '0123456789'.runes) font.advance(font.tabular(font.glyph(c)))};
        expect(widths, hasLength(1), reason: '${face.name}: every fixed-width digit is as wide as the others');
        expect(font.tabular(font.glyph(0x31)), isNot(font.glyph(0x31)), reason: 'the "1" has a fixed-width form');
        expect(font.advance(font.glyph(0x31)), lessThan(font.advance(font.glyph(0x30))), reason: 'and needs one');
        expect(font.tabular(font.glyph(0x41)), font.glyph(0x41), reason: 'a letter stays as it is');
      }
    });

    test('a line is as wide as the sum of its characters, and wraps at spaces', () {
      final p = Painter(assets, measureOnly: true);
      final font = assets.font(Face.regular);
      expect(p.width('ab', Face.regular, 10), closeTo(font.charWidth(0x61, 10) + font.charWidth(0x62, 10), 1e-9));
      expect(p.width('ab', Face.regular, 10, tracking: 1), closeTo(p.width('ab', Face.regular, 10) + 1, 1e-9));
      expect(
        p.width('11', Face.regular, 10, figures: true),
        closeTo(p.width('00', Face.regular, 10, figures: true), 1e-9),
      );
      expect(p.width('11', Face.regular, 10), lessThan(p.width('00', Face.regular, 10)));
      final lines = p.wrap('one two three four five', Face.regular, 10, p.width('one two three', Face.regular, 10));
      expect(lines, ['one two three', 'four five']);
      expect(
        p.wrap('a b c d e f', Face.regular, 10, p.width('a b', Face.regular, 10) + 0.1, maxLines: 2).last,
        endsWith('…'),
      );
      // a sign Bebas Neue lacks is written in Inter, in a run of its own
      final q = Painter(assets)..text('A · B', 0, 0, Face.numeric, 12, Paper.ink);
      expect(q.ops.whereType<TextOp>().map((t) => t.face).toSet(), contains(Face.numeric));
      expect(q.ops.whereType<TextOp>().map((t) => t.text).join(), 'A · B');
    });

    test('a font cut down to its glyphs keeps glyph numbers and outlines, and little else', () {
      for (final face in Face.values) {
        final font = assets.font(face);
        final original = File('$fontFolder/${ReportAssets.fontFiles[face.index]}').readAsBytesSync();
        final used = [for (final c in 'CLAY 0123'.runes) font.glyph(c)];
        final subset = font.subset(used);
        final tables = tablesOf(subset);
        expect(tables.keys.toSet().difference({'cvt ', 'fpgm', 'prep'}), {
          'head',
          'hhea',
          'maxp',
          'hmtx',
          'loca',
          'glyf',
        });
        expect(subset.length, lessThan(original.length ~/ 4), reason: '${face.name}: ${subset.length} bytes');
        // the whole file sums to the TrueType magic number
        final view = ByteData.sublistView(subset);
        var sum = 0;
        for (var i = 0; i + 4 <= subset.length; i += 4) {
          sum = (sum + view.getUint32(i)) & 0xFFFFFFFF;
        }
        expect(sum, 0xB1B0AFBA, reason: face.name);
        // long loca; a used glyph has its outline, an unused one is empty
        final (headAt, _) = tables['head']!;
        expect(view.getInt16(headAt + 50), 1);
        final (locaAt, locaLength) = tables['loca']!;
        expect(locaLength, (font.glyphCount + 1) * 4);
        int outline(int g) => view.getUint32(locaAt + g * 4 + 4) - view.getUint32(locaAt + g * 4);
        expect(outline(font.glyph(0x43)), greaterThan(0));
        expect(outline(font.glyph(0x5A)), 0, reason: '"Z" was not asked for');
        // widths are untouched
        final (hmtxAt, hmtxLength) = tables['hmtx']!;
        final (origAt, origLength) = tablesOf(original)['hmtx']!;
        expect(subset.sublist(hmtxAt, hmtxAt + hmtxLength), original.sublist(origAt, origAt + origLength));
      }
    });
  });

  group('gate A6 row 4: the PDF files', () {
    final round = fullRound(id: 't', lostAt: [0, 6])
      ..shooter = 'Mohammad Tajudeen'
      ..place = 'Kongunadu (KRC)';
    final exporter = ScorecardPDFExporter(breakModel: model, appVersion: '1.0.0', assets: assets, today: '2026-11-20');

    test('the scorecard is one A4 page with its fonts embedded and its logo', () {
      final pdf = exporter.data(round);
      final reader = PdfReader(pdf); // reads every object from the cross-reference table
      expect(reader.pages, hasLength(1));
      expect(reader.mediaBox(reader.pages.first), [0, 0, 595, 842]);
      final fonts = reader.fonts(reader.pages.first);
      expect(fonts.values.map(reader.baseFont).map((n) => n.substring(7)).toSet(), {
        'Inter-Regular',
        'Inter-Medium',
        'Inter-SemiBold',
        'BebasNeue-Regular',
      });
      for (final font in fonts.values) {
        expect(RegExp(r'^[A-Z]{6}\+').hasMatch(reader.baseFont(font)), isTrue, reason: 'a subset carries a tag');
        final program = reader.fontProgram(font);
        expect(program.sublist(0, 4), [0, 1, 0, 0], reason: 'an embedded TrueType program');
        expect(tablesOf(program).keys, contains('glyf'));
        expect(reader.toUnicode(font), isNotEmpty);
      }
      final page = reader.dictionary(reader.pages.first);
      final logo = int.parse(RegExp(r'/Logo (\d+) 0 R').firstMatch(page)!.group(1)!);
      expect(reader.dictionary(logo), contains('/Subtype /Image'));
      expect(reader.dictionary(logo), contains('/SMask'));
      expect(reader.stream(logo), hasLength(480 * 240 * 3));
      expect(pdf.length, lessThan(250 * 1024), reason: '${pdf.length} bytes');
    });

    test('the PDF text is the page text: same runs, same order, every glyph a character', () {
      final page = Scorecard.page(
        round: round,
        breakModel: model,
        appVersion: '1.0.0',
        assets: assets,
        today: '2026-11-20',
      );
      final reader = PdfReader(exporter.data(round));
      expect(reader.textRuns(reader.pages.first), page.textRuns);
      expect(page.textRuns, containsAllInOrder(['SCORECARD', 'Mohammad Tajudeen', '23', '/25', 'ROUND', 'RESULT']));
      // the footer says the shot times are less the timing offset (ADR-026)
      expect(
        page.textRuns.last,
        'Shot times: call to shot less 149 ms offset  ·  Created with LIGOWSKY LAB Ver 1.0.0  ·  2026-11-20',
      );
    });

    test('the same round gives the same bytes, and no date is written into the file', () {
      expect(exporter.data(round), exporter.data(round));
    });

    test('the page without its logo shows the name in text', () {
      final plain = fileAssets(logo: false);
      final page = Scorecard.page(round: round, breakModel: model, appVersion: '1.0.0', assets: plain);
      expect(page.ops.whereType<LogoOp>(), isEmpty);
      expect(page.textRuns.first, AppConstants.displayName);
      final reader = PdfReader(PdfRenderer.render([page], plain, const PdfInfo(title: 't', creator: 'c')));
      expect(reader.dictionary(reader.pages.first), isNot(contains('/XObject')));
    });

    test('a round with no time has no timing columns, and one with break distances off has no BREAK M', () {
      final untimed = sampleRound()..firstShot[0] = null;
      final a = Scorecard.page(round: untimed, breakModel: model, appVersion: '1.0.0', assets: assets).textRuns;
      expect(a, isNot(contains('1ST SHOT S')));
      expect(a, isNot(contains('AVERAGE')));
      final off = BreakDistanceModel(settings: BreakSettings(enabled: false));
      final b = Scorecard.page(round: round, breakModel: off, appVersion: '1.0.0', assets: assets).textRuns;
      expect(b, contains('1ST SHOT S'));
      expect(b, isNot(contains('BREAK M')));
    });

    test('the analysis PDF: A4 pages, the four groups in order, page numbers', () {
      final rounds = [
        fullRound(id: 'a', lostAt: [0, 6]),
        fullRound(id: 'b', lostAt: [5]),
      ];
      final input = AnalysisPDFInput(
        report: AnalysisReport(rounds: rounds, scheme: 1, breakModel: model),
        shooter: 'Mohammad Tajudeen',
        scopeTitle: 'All rounds · 2 rounds',
        made: DateTime(2026, 11, 20, 9, 5),
      );
      final exporter = AnalysisPDFExporter(appVersion: '1.0.0', assets: assets);
      expect(exporter.filename(input), 'LIGOWSKY-LAB-analysis-20261120-0905.pdf');
      final reader = PdfReader(exporter.data(input));
      final pages = reader.pages;
      for (final (n, page) in pages.indexed) {
        expect(reader.mediaBox(page), [0, 0, 595, 842]);
        expect(reader.textRuns(page).join(' '), endsWith('Page ${n + 1} of ${pages.length}'));
      }
      final text = reader.text;
      expect(text, contains('Made 20 Nov 2026, 09:05'));
      var at = -1;
      for (final title in [
        'OVERVIEW',
        'RESULTS',
        'BY DIRECTION',
        'BY STATION',
        'THROUGH THE ROUND',
        'TRAP ANGLE, HEIGHT AND CONDITIONS',
        'TOP 2 LOST',
        'TRAPS',
        'HIT RATE BY TRAP',
        'FINDINGS',
        'BY TRAP',
        'BREAKS',
        'WHERE THE CLAY BROKE, FROM ABOVE',
        'HEIGHT AND DISTANCE AT THE BREAK',
        'BREAK DISTANCE',
        'AVERAGE BREAK BY DIRECTION',
        'TIMING',
        'SHOT TIME BY RESULT',
        '1ST SHOT TIME',
        '1ST SHOT BY DIRECTION',
        '1ST SHOT BY STATION',
      ]) {
        final found = text.indexOf(title, at + 1);
        expect(found, greaterThan(at), reason: '$title is missing or out of order');
        at = found;
      }
    });
  });

  group('gate A6 row 8: finals', () {
    test('the finals scorecard is one A4 page with every target shot', () {
      final gold = goldFinal();
      final exporter = FinalsPDFExporter(appVersion: '1.0.0', assets: assets, today: '2026-11-20');
      expect(exporter.filename(gold), 'LIGOWSKY-LAB-12-11-2026 | 08:58pm | KRC-final.pdf');
      final reader = PdfReader(exporter.data(gold));
      expect(reader.pages, hasLength(1));
      expect(reader.mediaBox(reader.pages.first), [0, 0, 595, 842]);
      final runs = reader.textRuns(reader.pages.first);
      expect(runs, containsAllInOrder(['FINAL', 'Mohammad Tajudeen', '29/30', 'Gold']));
      expect(runs, contains('Targets 26–30  ·  5 hit'));
      expect(runs, contains('Targets 11–15  ·  4 hit'));
      // the 30 target numbers, each with its station and direction under it
      for (var i = 0; i < 30; i++) {
        expect(runs, contains('${gold.station(i)} ${gold.direction(i).rawValue}'));
      }
      expect(FinalsScorecard.stages(gold), [(0, 10), (10, 15), (15, 20), (20, 25), (25, 30)]);
      final early = FinalsRound(id: 'e', createdAt: '', date: '2026-11-13', startTime: '10:00')..started = true;
      expect(FinalsScorecard.stages(early), [(0, 10)], reason: 'at least the first stage');
      for (var k = 0; k < 10; k++) {
        early.record(hit: true);
      }
      expect(FinalsScorecard.stages(early), [(0, 10)]);
      early
        ..continueFinal()
        ..record(hit: false);
      expect(FinalsScorecard.stages(early), [(0, 10), (10, 15)]);
    });

    test('a card taller than a page is cut between rows: every row is drawn, inside the page bodies', () {
      final rows = [
        for (var i = 1; i <= 60; i++)
          SplitRow(
            label: 'Row $i',
            split: ResultSplit(first: i % 7, lost: 1),
          ),
      ];
      BlockDraw part(int from, int to) =>
          (c) => Blocks.splitBars(c, 'Tall card', 'A note.', rows, from: from, to: to);
      final tall = ReportBlock.card(part(0, rows.length), rows: (count: rows.length, part: part));
      final blocks = [
        ReportPages.measured(const ReportBlock.tiles([ReportTile('A', '1')]), assets),
        ReportPages.measured(const ReportBlock.band('Group'), assets),
        ReportPages.measured(tall, assets),
        ReportPages.measured(ReportBlock.card((c) => Blocks.findings(c, ['After the tall card.'])), assets),
      ];
      expect(blocks[2].height, greaterThan(ReportPages.pageH), reason: 'the card must be taller than a page');
      final pages = ReportPages.pack(
        blocks: blocks,
        assets: assets,
        firstHead: (p) => 120,
        laterHead: (p) => 50,
        footerText: (n, of) => 'Page $n of $of',
      );
      expect(pages.length, greaterThanOrEqualTo(3));
      const bodyBottom = ReportPages.pageH - ReportPages.footer;
      final labels = <String>[];
      for (final (n, page) in pages.indexed) {
        var titles = 0, rowsHere = 0;
        for (final op in page.ops) {
          switch (op) {
            case TextOp(:final text, :final baseline) when !text.startsWith('Page '):
              expect(baseline, lessThanOrEqualTo(bodyBottom), reason: '"$text" on page ${n + 1} is under the body');
              if (text.startsWith('Row ')) {
                labels.add(text);
                rowsHere++;
              }
              if (text == 'TALL CARD') titles++;
            case FillRect(:final y, :final h, :final w) when w < ReportPages.pageW:
              expect(y + h, lessThanOrEqualTo(bodyBottom), reason: 'a bar on page ${n + 1} is under the body');
            case StrokeRect(:final y, :final h):
              expect(y + h, lessThanOrEqualTo(bodyBottom), reason: 'a card on page ${n + 1} is under the body');
            default:
          }
        }
        if (rowsHere > 0) expect(titles, 1, reason: 'page ${n + 1} repeats the card head once');
      }
      expect(labels, [for (final r in rows) r.label], reason: 'every row once, in order');
      expect(
        pages.last.ops.whereType<TextOp>().map((t) => t.text).join(' '),
        contains('After the tall card.'),
        reason: 'what follows runs on after the last piece',
      );
    });

    test('the finals analysis PDF has the cards of the screen, whole, and refuses an empty list', () {
      final gold = goldFinal();
      final out = gold.copy()
        ..id = 'h'
        ..finish = null
        ..cleared = [10];
      for (var i = 15; i < 30; i++) {
        out.results[i] = null;
      }
      out.eliminate();
      final exporter = FinalsAnalysisPDFExporter(appVersion: '1.0.0', assets: assets);
      final input = FinalsAnalysisPDFInput(
        finals: [gold, out],
        shooter: 'Mohammad Tajudeen',
        scopeTitle: 'All finals · 2',
        made: DateTime(2026, 11, 20),
      );
      expect(exporter.filename(input), 'LIGOWSKY-LAB-finals-analysis-2026-11-20.pdf');
      final reader = PdfReader(exporter.data(input));
      final text = reader.text;
      var at = -1;
      for (final title in [
        'FINALS ANALYSIS',
        'HIT AND LOST',
        'WHERE YOUR FINALS ENDED',
        'FINISHES',
        'STAGE BY STAGE',
        'BY DIRECTION',
        'BY STATION',
        'BY TRAP',
        'FINDINGS',
      ]) {
        final found = text.indexOf(title, at + 1);
        expect(found, greaterThan(at), reason: '$title is missing or out of order');
        at = found;
      }
      final a = FinalsAnalysis([gold, out]);
      expect(text, contains('${a.hits}/${a.shot}'));
      expect(text, contains(a.hitText));
      for (final f in a.findings) {
        expect(text.replaceAll('\n', ' '), contains(f.split(' ').take(3).join(' ')));
      }
      expect(
        () => exporter.data(
          FinalsAnalysisPDFInput(
            finals: [FinalsRound(id: 'e', createdAt: '', date: '2026-11-13', startTime: '')],
            shooter: '',
            scopeTitle: 'All finals',
          ),
        ),
        throwsA(ExportError.nothingToExport),
      );
      // one final: no finishes ring, no finishes card
      final single = FinalsAnalysisBlocks.blocks(FinalsAnalysis([gold]));
      expect(single.where((b) => b.tiles != null), hasLength(1));
      expect(single.length, FinalsAnalysisBlocks.blocks(a).length - 2);
    });
  });

  group('gate A6 row 9: file names', () {
    test('a name made from what the shooter typed carries nothing a file system or a share target reads', () async {
      final hostile = sampleRound()
        ..place = '../..\\etc/passwd\n<script>:*?"|'
        ..sessionId = '';
      final dir = Directory.systemTemp.createTempSync('names-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final exporters = <DocumentExporter<Round>>[
        SingleRoundCSVExporter(breakModel: model),
        ScorecardPDFExporter(breakModel: model, appVersion: '1.0.0', assets: assets),
      ];
      for (final exporter in exporters) {
        final result = await exporter.export(hostile, folder: dir);
        expect(RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(result.filename), isTrue, reason: result.filename);
        // dots may stay (Swift keeps them too): without a separator ".." is part of one name, not a way up
        expect(result.filename, isNot(anyOf('.', '..')));
        expect(result.file.parent.path, dir.path, reason: 'the file stays in the folder it was sent to');
        expect(result.file.lengthSync(), result.bytes);
      }
      expect(Exporters.safeFilename(''), 'export');
      expect(Exporters.safeFilename('....'), '....');
      final f = FinalsRound(id: 'f', createdAt: '', date: '2026-11-13', startTime: '10:00')
        ..place = 'a/b\\c'
        ..started = true
        ..record(hit: true);
      final result = await FinalsPDFExporter(appVersion: '1.0.0', assets: assets).export(f, folder: dir);
      expect(RegExp(r'^[A-Za-z0-9._-]+-final\.pdf$').hasMatch(result.filename), isTrue, reason: result.filename);
    });
  });

  testWidgets('the logo is read to the pixels the engine reads', (tester) async {
    await tester.runAsync(() async {
      final logo = assets.logo!;
      expect((logo.width, logo.height), (480, 240));
      final codec = await ui.instantiateImageCodec(assets.logoPng!);
      final image = (await codec.getNextFrame()).image;
      final data = (await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!;
      final rgba = data.buffer.asUint8List();
      // Opaque pixels are the same bytes. A half-transparent pixel goes through the engine's premultiplied form
      // and back, which rounds its colour; its alpha is exact.
      var alphaDifferent = 0, opaqueDifferent = 0, worst = 0;
      for (var i = 0; i < logo.width * logo.height; i++) {
        final alpha = rgba[i * 4 + 3];
        if (logo.alpha![i] != alpha) alphaDifferent++;
        if (alpha == 0) continue;
        for (var ch = 0; ch < 3; ch++) {
          final d = (logo.rgb[i * 3 + ch] - rgba[i * 4 + ch]).abs();
          if (alpha == 255 && d != 0) opaqueDifferent++;
          if (d > worst) worst = d;
        }
      }
      expect(alphaDifferent, 0);
      expect(opaqueDifferent, 0);
      expect(worst, lessThanOrEqualTo(8), reason: 'rounding of half-transparent pixels in the engine');
      image.dispose();
      codec.dispose();
    });
    expect(() => PngImage.decode(Uint8List.fromList([1, 2, 3])), throwsA(isA<PngFormatError>()));
  });
}
