// The report pieces on a screen: each card is drawn by the same code that draws it into the PDF, in the design
// system's colours and at the phone's text size; tiles are the design system's own widgets. Swift shows the same
// SwiftUI views on the screen and in the PDF (`ReportSectionView`, `FinalsAnalysisView`).

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_design/trap_design.dart';

import 'canvas_render.dart';
import 'finals_analysis.dart';
import 'page.dart';
import 'report_blocks.dart';
import 'report_sections.dart';
import 'report_style.dart';

/// Loads the report assets from the app's bundle: the four font files of `trap_design` and this package's logo.
Future<ReportAssets> loadReportAssets(AssetBundle bundle) async {
  Future<Uint8List> read(String key) async {
    final data = await bundle.load(key);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  final fonts = [for (final file in ReportAssets.fontFiles) await read('packages/${BWFont.package}/fonts/$file')];
  Uint8List? logo;
  try {
    logo = await read('packages/trap_reports/assets/${ReportAssets.logoFile}');
  } on Object {
    logo = null; // the pages then show the name in text
  }
  return ReportAssets(regular: fonts[0], medium: fonts[1], semibold: fonts[2], numeric: fonts[3], logoPng: logo);
}

/// Hands the report assets to the widgets below it.
class ReportAssetsScope extends InheritedWidget {
  /// Puts [assets] in scope.
  const ReportAssetsScope({super.key, required this.assets, required super.child});

  /// Fonts and logo.
  final ReportAssets assets;

  /// The assets above [context].
  static ReportAssets of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ReportAssetsScope>();
    assert(scope != null, 'No ReportAssetsScope above this widget.');
    return scope!.assets;
  }

  @override
  bool updateShouldNotify(ReportAssetsScope oldWidget) => !identical(oldWidget.assets, assets);
}

class _PagePainter extends CustomPainter {
  _PagePainter(this.page, this.logo);
  final ReportPage page;
  final ui.Image? logo;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / page.width, size.height / page.height);
    CanvasRenderer.paint(canvas, page, logo: logo);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PagePainter oldDelegate) => !identical(oldDelegate.page, page) || oldDelegate.logo != logo;
}

/// One card of a report, drawn at the width it is given. A screen reader reads its text in drawing order.
class ReportCardView extends StatefulWidget {
  /// A card for [draw]; [inCard] wraps it in the design system's card.
  const ReportCardView({super.key, required this.draw, this.inCard = true, this.semanticLabel});

  /// Draws the card's content.
  final BlockDraw draw;

  /// False when the caller supplies the surface.
  final bool inCard;

  /// Read before the card's own text.
  final String? semanticLabel;

  @override
  State<ReportCardView> createState() => ReportCardViewState();
}

/// The state of a [ReportCardView]; tests read the drawn text from it.
class ReportCardViewState extends State<ReportCardView> {
  ReportPage? _page;
  double _width = -1;
  ReportStyle? _style;
  BlockDraw? _drawn;

  /// The text drawn, in drawing order.
  List<String> get textRuns => _page?.textRuns ?? const [];

  ReportPage _build(double width, ReportStyle style, ReportAssets assets) {
    final cached = _page;
    if (cached != null && _width == width && _style == style && identical(_drawn, widget.draw)) return cached;
    final p = Painter(assets);
    final height = widget.draw(BlockCanvas(p, style, width));
    _width = width;
    _style = style;
    _drawn = widget.draw;
    return _page = ReportPage(width, height, p.ops);
  }

  @override
  Widget build(BuildContext context) {
    final style = ReportStyle.screen(BW.of(context), MediaQuery.textScalerOf(context).scale(1));
    final assets = ReportAssetsScope.of(context);
    final body = LayoutBuilder(
      builder: (context, constraints) {
        final page = _build(constraints.maxWidth, style, assets);
        final label = [?widget.semanticLabel, ...page.textRuns].join(', ');
        return Semantics(
          container: true,
          label: label,
          child: ExcludeSemantics(
            child: RepaintBoundary(
              child: CustomPaint(size: Size(page.width, page.height), painter: _PagePainter(page, null)),
            ),
          ),
        );
      },
    );
    return widget.inCard ? BWCard(child: body) : body;
  }
}

/// A grid of figure tiles.
class ReportTilesView extends StatelessWidget {
  /// Tiles in [columns] columns (at least two).
  const ReportTilesView({super.key, required this.tiles, required this.columns});

  /// The tiles.
  final List<ReportTile> tiles;

  /// Tiles in a row.
  final int columns;

  @override
  Widget build(BuildContext context) {
    // large text gets the whole width for each tile
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.5;
    final n = big ? 1 : (columns < 2 ? 2 : columns);
    return Column(
      spacing: BWMetrics.s3,
      children: [
        for (var row = 0; row * n < tiles.length; row++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: BWMetrics.s3,
              children: [
                for (var i = row * n; i < row * n + n; i++)
                  Expanded(
                    child: i < tiles.length
                        ? BWKPITile(tiles[i].label, value: tiles[i].value, sub: tiles[i].sub)
                        : const SizedBox.shrink(),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A list of report blocks, one under the other.
class ReportBlocksView extends StatelessWidget {
  /// The [blocks] with tiles in [tileColumns] columns.
  const ReportBlocksView({super.key, required this.blocks, required this.tileColumns});

  /// The pieces, in order. Group headings are left out: they belong to the PDF.
  final List<ReportBlock> blocks;

  /// Tiles in a row.
  final int tileColumns;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: BWMetrics.s4,
    children: [
      for (final b in blocks)
        if (b.tiles case final tiles?)
          ReportTilesView(tiles: tiles, columns: tileColumns)
        else if (b.draw case final draw?)
          ReportCardView(draw: draw),
    ],
  );
}

/// One section of the analysis report (Swift: `ReportSectionView`).
class ReportSectionView extends StatelessWidget {
  /// The section [section] of [report].
  const ReportSectionView(this.section, {super.key, required this.report, this.tileColumns = 2, this.breakNote});

  /// Which section.
  final ReportSection section;

  /// The figures.
  final AnalysisReport report;

  /// Tiles in a row.
  final int tileColumns;

  /// How break distances are estimated.
  final String? breakNote;

  @override
  Widget build(BuildContext context) => ReportBlocksView(
    blocks: section.blocks(report, breakNote: breakNote),
    tileColumns: tileColumns,
  );
}

/// Bars split 1st / 2nd / lost with a title, as a card (the Analysis tab's ranges and round types).
class SplitCard extends StatelessWidget {
  /// A card of [rows].
  const SplitCard({super.key, required this.title, required this.note, required this.rows});

  /// The card's title.
  final String title;

  /// The line under it.
  final String note;

  /// The bars.
  final List<SplitRow> rows;

  @override
  Widget build(BuildContext context) => ReportCardView(draw: (c) => Blocks.splitBars(c, title, note, rows));
}

/// Analysis of one final or of all finals (Swift: `FinalsAnalysisView`).
class FinalsAnalysisView extends StatelessWidget {
  /// The analysis [analysis], announced as [title].
  const FinalsAnalysisView(this.analysis, {super.key, this.title = 'Final analysis', this.columns = 2});

  /// The figures.
  final FinalsAnalysis analysis;

  /// What a screen reader calls the group.
  final String title;

  /// Tiles in a row.
  final int columns;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: title,
    child: ReportBlocksView(blocks: FinalsAnalysisBlocks.blocks(analysis), tileColumns: columns),
  );
}

/// A whole printed page shown on a screen, scaled to the width it is given (the scorecard on the Rounds screen).
class ReportPageView extends StatefulWidget {
  /// Shows [page].
  const ReportPageView({super.key, required this.page, required this.semanticLabel});

  /// The page.
  final ReportPage page;

  /// What a screen reader says for the picture.
  final String semanticLabel;

  @override
  State<ReportPageView> createState() => _ReportPageViewState();
}

class _ReportPageViewState extends State<ReportPageView> {
  ui.Image? _logo;
  ReportAssets? _assets;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final assets = ReportAssetsScope.of(context);
    if (identical(assets, _assets)) return;
    _assets = assets;
    // the logo is decoded once; the page is shown without it until then
    unawaited(_decode(assets));
  }

  Future<void> _decode(ReportAssets assets) async {
    ui.Image? image;
    try {
      image = await CanvasRenderer.decodeLogo(assets);
    } on Object {
      return; // the page stays without its logo
    }
    if (!mounted || !identical(assets, _assets)) {
      image?.dispose();
      return;
    }
    setState(() {
      _logo?.dispose();
      _logo = image;
    });
  }

  @override
  void dispose() {
    _logo?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: widget.semanticLabel,
    child: ExcludeSemantics(
      child: AspectRatio(
        aspectRatio: widget.page.width / widget.page.height,
        child: RepaintBoundary(child: CustomPaint(painter: _PagePainter(widget.page, _logo))),
      ),
    ),
  );
}
