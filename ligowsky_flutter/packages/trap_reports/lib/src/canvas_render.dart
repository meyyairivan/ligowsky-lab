// Draws the same page steps on a canvas: the scorecard PNG, and the scorecard shown on the Rounds screen.
// `dart:ui` only (phase A6, owner's decision of 20 Nov 2026: no package for PNG).

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:trap_design/trap_design.dart' show BWFont;

import 'page.dart';

/// Draws [ReportPage]s with `dart:ui`.
abstract final class CanvasRenderer {
  // Kerning, ligatures and contextual forms are off, so a line is as wide as the font's own widths say: the PDF
  // writer counts with the same widths.
  static const _features = [
    ui.FontFeature.disable('kern'),
    ui.FontFeature.disable('liga'),
    ui.FontFeature.disable('calt'),
  ];

  static String _family(Face face) =>
      'packages/${BWFont.package}/${face.isNumeric ? BWFont.numericFamily : BWFont.interFamily}';

  static ui.Color _color(PaperColor c) => ui.Color(c.rgb).withAlpha(255);

  static const _tabular = [..._features, ui.FontFeature.tabularFigures()];

  static ui.Paragraph _paragraph(TextOp op) {
    final (text, face, size, color, tracking) = (op.text, op.face, op.size, op.color, op.tracking);
    final builder = ui.ParagraphBuilder(ui.ParagraphStyle(textDirection: ui.TextDirection.ltr, maxLines: 1))
      ..pushStyle(
        ui.TextStyle(
          fontFamily: _family(face),
          fontWeight: ui.FontWeight.values[face.weight ~/ 100 - 1],
          fontSize: size,
          color: _color(color),
          letterSpacing: tracking,
          fontFeatures: op.figures ? _tabular : _features,
        ),
      )
      ..addText(text);
    return builder.build()..layout(const ui.ParagraphConstraints(width: double.infinity));
  }

  static ui.Path _path(List<PathStep> steps) {
    final path = ui.Path();
    for (final s in steps) {
      switch (s.kind) {
        case 0:
          path.moveTo(s.x, s.y);
        case 1:
          path.lineTo(s.x, s.y);
        case 2:
          path.cubicTo(s.x1, s.y1, s.x2, s.y2, s.x, s.y);
        default:
          path.close();
      }
    }
    return path;
  }

  static ui.RRect _box(double x, double y, double w, double h, double corner) =>
      ui.RRect.fromRectAndRadius(ui.Rect.fromLTWH(x, y, w, h), ui.Radius.circular(corner));

  /// Draws [page] at the canvas's origin, one point to one canvas unit. [logo] is the decoded logo
  /// ([decodeLogo]); without it the logo's box stays empty.
  static void paint(ui.Canvas canvas, ReportPage page, {ui.Image? logo}) {
    final fill = ui.Paint()..isAntiAlias = true;
    for (final op in page.ops) {
      switch (op) {
        case FillRect():
          fill
            ..style = ui.PaintingStyle.fill
            ..color = _color(op.color);
          canvas.drawRRect(_box(op.x, op.y, op.w, op.h, op.corner), fill);
        case StrokeRect():
          fill
            ..style = ui.PaintingStyle.stroke
            ..strokeWidth = op.stroke
            ..color = _color(op.color);
          canvas.drawRRect(_box(op.x, op.y, op.w, op.h, op.corner), fill);
        case PathOp():
          final stroke = op.stroke;
          fill
            ..style = stroke == null ? ui.PaintingStyle.fill : ui.PaintingStyle.stroke
            ..strokeWidth = stroke ?? 0
            ..strokeCap = ui.StrokeCap.round
            ..strokeJoin = ui.StrokeJoin.round
            ..color = _color(op.color);
          canvas.drawPath(_path(op.steps), fill);
        case ClipBegin():
          canvas
            ..save()
            ..clipRRect(_box(op.x, op.y, op.w, op.h, op.corner));
        case ClipEnd():
          canvas.restore();
        case LogoOp():
          if (logo == null) continue;
          canvas.drawImageRect(
            logo,
            ui.Rect.fromLTWH(0, 0, logo.width.toDouble(), logo.height.toDouble()),
            ui.Rect.fromLTWH(op.x, op.y, op.w, op.h),
            ui.Paint()..filterQuality = ui.FilterQuality.high,
          );
        case TextOp():
          final p = _paragraph(op);
          canvas.drawParagraph(p, ui.Offset(op.x, op.baseline - p.alphabeticBaseline));
          p.dispose();
      }
    }
  }

  /// The logo of [assets] as a picture a canvas can draw; null when there is none.
  static Future<ui.Image?> decodeLogo(ReportAssets assets) async {
    final png = assets.logoPng;
    if (png == null) return null;
    final codec = await ui.instantiateImageCodec(png);
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  /// [page] as PNG bytes, [scale] pixels to a point (Swift: `ImageRenderer.scale = 2`).
  static Future<Uint8List> png(ReportPage page, ReportAssets assets, {double scale = 2}) async {
    final logo = await decodeLogo(assets);
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)..scale(scale);
    paint(canvas, page, logo: logo);
    final picture = recorder.endRecording();
    final image = await picture.toImage((page.width * scale).round(), (page.height * scale).round());
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('the picture could not be encoded');
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      image.dispose();
      picture.dispose();
      logo?.dispose();
    }
  }
}
