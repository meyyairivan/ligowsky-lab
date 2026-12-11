// Port of Packages/TrapReports/Sources/TrapReports/AnalysisPDFExporter.swift.

import 'dart:typed_data';

import 'package:trap_core/trap_core.dart';

import 'exporter.dart';
import 'page.dart';
import 'pdf_render.dart';
import 'report_blocks.dart';
import 'report_sections.dart';
import 'report_style.dart';

/// What the Analysis PDF needs besides the figures: who, which rounds, and the lines under the name.
final class AnalysisPDFInput {
  /// The input of one report.
  AnalysisPDFInput({
    required this.report,
    required this.shooter,
    required this.scopeTitle,
    this.details = const [],
    this.breakNote,
    DateTime? made,
  }) : made = made ?? DateTime.now();

  /// The figures.
  final AnalysisReport report;

  /// The shooter's name.
  final String shooter;

  /// "All rounds", "Latest 5 rounds", "One round · 17-10-2026 | 03:10pm | KRC".
  final String scopeTitle;

  /// Lines under the scope: round id, date, type, weather … for one round.
  final List<String> details;

  /// How break distances are estimated (Timer → Break distance settings).
  final String? breakNote;

  /// When the report was made.
  final DateTime made;
}

/// A measured piece of a paged report.
final class PagedBlock {
  /// A piece [height] high drawn by [draw]; with [part] it can be cut between its [rows].
  const PagedBlock({required this.height, required this.isBand, required this.draw, this.rows = 0, this.part});

  /// Its height on the page.
  final double height;

  /// A group heading, kept with the block that follows it.
  final bool isBand;

  /// Draws it at the origin.
  final void Function(Painter p) draw;

  /// The number of rows it can be cut between (0: it cannot be cut).
  final int rows;

  /// Rows `from` to `to` (not included) measured as a piece of their own, under the same head.
  final PagedBlock Function(int from, int to)? part;
}

/// Lays report blocks out on A4 pages: a head on the first page, a running head on the others, page numbers below.
abstract final class ReportPages {
  /// A4 in points.
  static const double pageW = ReportPage.a4Width, pageH = ReportPage.a4Height;

  /// The margin left and right, the gap between blocks, and the room kept for the footer.
  static const double margin = 30, gap = 10, footer = 34;

  /// The width blocks are drawn in.
  static const double width = pageW - 2 * margin;

  /// Padding inside a ruled card.
  static const double cardPadding = 12;

  /// Tiles in a row on paper.
  static const int tileColumns = 4;

  /// [block] measured at the page's content width, with what draws it at the origin.
  static PagedBlock measured(ReportBlock block, ReportAssets assets) => _measured(block, block.draw, assets);

  static PagedBlock _measured(ReportBlock block, BlockDraw? card, ReportAssets assets) {
    final st = ReportStyle.paper;
    double draw(Painter p) {
      final band = block.band, tiles = block.tiles;
      if (band != null) {
        const size = 17.0;
        final h = p.lineHeight(Face.numeric, size) + 12;
        p
          ..rect(0, 0, width, h, st.brand)
          ..text(band.toUpperCase(), 10, 6, Face.numeric, size, st.onBrand, tracking: 1);
        return h;
      }
      if (tiles != null) return Blocks.tileGrid(BlockCanvas(p, st, width), tiles, tileColumns);
      // a card on a screen, a ruled box on paper
      final h =
          p.shifted(cardPadding, cardPadding, () => card!(BlockCanvas(p, st, width - 2 * cardPadding))) +
          2 * cardPadding;
      p.outline(0, 0, width, h, Paper.line, 1);
      return h;
    }

    final rows = block.rows;
    return PagedBlock(
      height: draw(Painter(assets, measureOnly: true)),
      isBand: block.band != null,
      draw: draw,
      rows: rows?.count ?? 0,
      part: rows == null ? null : (from, to) => _measured(block, rows.part(from, to), assets),
    );
  }

  /// The rows `from` onwards of [b] as a block of their own whose own parts count from there.
  static PagedBlock _rest(PagedBlock b, int from) {
    final whole = b.part!(from, b.rows);
    return PagedBlock(
      height: whole.height,
      isBand: false,
      draw: whole.draw,
      rows: b.rows - from,
      part: (f, t) => b.part!(from + f, from + t),
    );
  }

  /// The most rows from the top of [b] whose piece is no taller than [room], with that piece; null when not even one
  /// row fits.
  static (int, PagedBlock)? _fit(PagedBlock b, double room) {
    (int, PagedBlock)? best;
    for (var t = 1; t < b.rows; t++) {
      final piece = b.part!(0, t);
      if (piece.height > room) break;
      best = (t, piece);
    }
    return best;
  }

  /// Packs [blocks] onto pages in order: a band stays with the block that follows it, and a new page starts when the
  /// next block does not fit. A block taller than a whole page that has rows is cut between two rows, the rest
  /// running on to the next page under its head again; no row is drawn past the page body. [firstHead] and
  /// [laterHead] draw the top of a page and return its height; [footerText] is the line at the bottom.
  static List<ReportPage> pack({
    required List<PagedBlock> blocks,
    required ReportAssets assets,
    required double Function(Painter p) firstHead,
    required double Function(Painter p) laterHead,
    required String Function(int number, int of) footerText,
  }) {
    final measure = Painter(assets, measureOnly: true);
    final firstH = firstHead(measure), laterH = laterHead(measure);
    final laterRoom = pageH - laterH - footer - gap;
    final queue = [...blocks];
    final pages = <List<PagedBlock>>[[]];
    var room = pageH - firstH - footer - gap;
    var k = 0;
    while (k < queue.length) {
      final keep = queue[k].isBand && k + 1 < queue.length ? [k, k + 1] : [k];
      final need = keep.fold(0.0, (sum, i) => sum + queue[i].height + gap);
      final last = queue[keep.last];
      if (need > laterRoom && last.rows > 1) {
        // taller than any page: cut it between rows, as many on this page as fit
        final lead = keep.length > 1 ? queue[k].height + gap : 0.0;
        var fit = _fit(last, room - lead - gap);
        if (fit == null && pages.last.isNotEmpty) {
          pages.add([]);
          room = laterRoom;
          fit = _fit(last, room - lead - gap);
        }
        final (t, piece) = fit ?? (1, last.part!(0, 1));
        if (keep.length > 1) pages.last.add(queue[k]);
        pages.last.add(piece);
        pages.add([]);
        room = laterRoom;
        queue[keep.last] = _rest(last, t);
        k = keep.last;
        continue;
      }
      if (need > room && pages.last.isNotEmpty) {
        pages.add([]);
        room = laterRoom;
      }
      pages.last.addAll([for (final i in keep) queue[i]]);
      room -= need;
      k += keep.length;
    }
    if (pages.length > 1 && pages.last.isEmpty) pages.removeLast();
    return [
      for (final (n, list) in pages.indexed)
        () {
          final p = Painter(assets)..rect(0, 0, pageW, pageH, Paper.white);
          var y = (n == 0 ? firstHead(p) : laterHead(p)) + gap;
          for (final b in list) {
            p.shifted(margin, y, () => b.draw(p));
            y += b.height + gap;
          }
          p.text(
            footerText(n + 1, pages.length),
            0,
            pageH - 12 - p.lineHeight(Face.regular, 8),
            Face.regular,
            8,
            Paper.muted,
            align: TextAlignment.center,
            boxWidth: pageW,
          );
          return ReportPage(pageW, pageH, p.ops);
        }(),
    ];
  }

  /// "20 Nov 2026, 09:30".
  static String madeText(DateTime t) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final d = t.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.day} ${months[d.month - 1]} ${d.year}, ${two(d.hour)}:${two(d.minute)}';
  }
}

/// The performance report as an A4 PDF with vector text: the same sections as the Analysis screen, packed onto pages
/// in report order, a band at the start of each group (Overview, Traps, Breaks, Timing), page numbers in the footer.
final class AnalysisPDFExporter extends DocumentExporter<AnalysisPDFInput> {
  /// An exporter.
  const AnalysisPDFExporter({required this.appVersion, required this.assets});

  /// Written on every page.
  final String appVersion;

  /// Fonts and logo.
  final ReportAssets assets;

  @override
  ExportFormat get format => ExportFormat.pdf;

  @override
  String filename(AnalysisPDFInput input) {
    final d = input.made.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${AppConstants.exportName}-analysis-'
        '${d.year.toString().padLeft(4, '0')}${two(d.month)}${two(d.day)}-${two(d.hour)}${two(d.minute)}.pdf';
  }

  /// The report's blocks in order, measured, with a band before each group.
  List<PagedBlock> blocks(AnalysisPDFInput input) => [
    for (final s in ReportSection.shown(input.report)) ...[
      if (s.band case final band?) ReportPages.measured(ReportBlock.band(band), assets),
      for (final b in s.blocks(input.report, breakNote: input.breakNote, paged: true)) ReportPages.measured(b, assets),
    ],
  ];

  /// Page 1 header: brand band, shooter, rounds covered, details, date made.
  double _title(Painter p, AnalysisPDFInput input) {
    const bandH = 70.0, margin = ReportPages.margin;
    p.rect(0, 0, ReportPages.pageW, bandH, Paper.brand);
    final soft = Paper.white.over(Paper.brand, 0.75);
    final h1 = p.lineHeight(Face.numeric, 30), h2 = p.lineHeight(Face.regular, 9);
    final r1 = p.lineHeight(Face.numeric, 22);
    const logoH = 56.0;
    final hasLogo = p.logoTile(margin, (bandH - logoH) / 2, logoH) != null;
    if (!hasLogo) {
      p
        ..text(
          AppConstants.displayName,
          margin,
          (bandH - h1 - 2 - h2) / 2,
          Face.numeric,
          30,
          Paper.white,
          tracking: 1.5,
        )
        ..text('Ver $appVersion  ·  Olympic Trap', margin, (bandH - h1 - 2 - h2) / 2 + h1 + 2, Face.regular, 9, soft);
    }
    p
      ..text(
        'ANALYSIS',
        margin,
        (bandH - r1 - 2 - h2) / 2,
        Face.numeric,
        22,
        Paper.white,
        tracking: 1,
        align: TextAlignment.trailing,
        boxWidth: ReportPages.width,
      )
      ..text(
        // with the logo on the left, the version moves to the right
        hasLogo ? 'Performance report  ·  Ver $appVersion' : 'Performance report',
        margin,
        (bandH - r1 - 2 - h2) / 2 + r1 + 2,
        Face.regular,
        9,
        soft,
        align: TextAlignment.trailing,
        boxWidth: ReportPages.width,
      );
    var y = bandH + 14;
    y += p.text(
      input.shooter.isEmpty ? 'Shooter' : input.shooter,
      margin,
      y,
      Face.numeric,
      26,
      Paper.ink,
      boxWidth: ReportPages.width,
      shrink: true,
    );
    y += 3;
    y += p.paragraph(input.scopeTitle, margin, y, Face.semibold, 11, Paper.ink, ReportPages.width);
    for (final line in input.details) {
      y += 3;
      y += p.paragraph(line, margin, y, Face.regular, 9.5, Paper.muted, ReportPages.width);
    }
    y += 3;
    y += p.text('Made ${ReportPages.madeText(input.made)}', margin, y, Face.regular, 9.5, Paper.muted);
    return y + 4;
  }

  /// Band at the top of pages 2 onwards.
  static double _runningHead(Painter p) {
    const bandH = 40.0, logoH = 30.0;
    p.rect(0, 0, ReportPages.pageW, bandH, Paper.brand);
    final top = (bandH - p.lineHeight(Face.numeric, 18)) / 2;
    if (p.logoTile(ReportPages.margin, (bandH - logoH) / 2, logoH) != null) {
      p.text(
        'ANALYSIS',
        ReportPages.margin,
        top,
        Face.numeric,
        18,
        Paper.white,
        tracking: 1,
        align: TextAlignment.trailing,
        boxWidth: ReportPages.width,
      );
    } else {
      p.text(
        '${AppConstants.displayName}  ·  ANALYSIS',
        ReportPages.margin,
        top,
        Face.numeric,
        18,
        Paper.white,
        tracking: 1,
      );
    }
    return bandH + 12 - ReportPages.gap;
  }

  /// The report as pages.
  List<ReportPage> pages(AnalysisPDFInput input) => ReportPages.pack(
    blocks: blocks(input),
    assets: assets,
    firstHead: (p) => _title(p, input),
    laterHead: _runningHead,
    footerText: (n, of) => '${AppConstants.displayName} Ver $appVersion  ·  Page $n of $of',
  );

  @override
  Uint8List data(AnalysisPDFInput input) {
    if (input.report.results.targets <= 0) throw ExportError.nothingToExport;
    return PdfRenderer.render(
      pages(input),
      assets,
      PdfInfo(
        title: '${AppConstants.displayName} analysis ${input.shooter}',
        creator: '${AppConstants.displayName} $appVersion',
      ),
    );
  }
}
