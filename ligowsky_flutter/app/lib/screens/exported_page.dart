// Port of `ExportedPage` in Packages/TrapApp/Sources/TrapApp/RoundsScreen.swift: a report page as it is exported, on
// the page of a round (rounds_screen.dart) or a final (finals_screen.dart).

import 'package:flutter/gestures.dart' show DeviceGestureSettings, kTouchSlop;
import 'package:material_ui/material_ui.dart';
import 'package:trap_design/trap_design.dart';
import 'package:trap_reports/trap_reports.dart';

/// A sheet of white paper in light and dark, at its own width at most, with the raised shadow; enlarged with two
/// fingers inside its own frame.
class ExportedPage extends StatelessWidget {
  /// Shows [page] of the round or final [id]; another one starts unzoomed.
  const ExportedPage({
    super.key,
    required this.name,
    required this.id,
    required this.page,
    required this.semanticLabel,
  });

  /// The key of the page; its zoom is "[name]Zoom.[id]".
  final String name;

  /// The round or final shown.
  final String id;

  /// The page.
  final ReportPage page;

  /// What a screen reader says for it.
  final String semanticLabel;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topLeft,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: page.width),
      child: DecoratedBox(
        decoration: BoxDecoration(boxShadow: BWShadow.raised.boxShadows),
        child: _PinchZoom(
          key: ValueKey('${name}Zoom.$id'),
          child: ReportPageView(key: ValueKey(name), page: page, semanticLabel: semanticLabel),
        ),
      ),
    ),
  );
}

/// A page that is enlarged with two fingers inside its own frame (1× to 4×) and, while enlarged, moved with one
/// finger. At 1× the frame takes no drag, so the screen scrolls as before.
class _PinchZoom extends StatefulWidget {
  const _PinchZoom({super.key, required this.child});

  /// The page.
  final Widget child;

  @override
  State<_PinchZoom> createState() => _PinchZoomState();
}

class _PinchZoomState extends State<_PinchZoom> {
  static const double _maxZoom = 4;

  /// Above this the page counts as enlarged (a pinch back rarely lands on exactly 1).
  static const double _zoomedFrom = 1.001;

  /// While enlarged, a drag belongs to the page after a quarter of the usual distance, so it starts before the
  /// screen's own scroll does.
  static const double _slopDivisor = 4;

  final TransformationController _controller = TransformationController();
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_changed);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _changed() {
    final zoomed = _controller.value.getMaxScaleOnAxis() > _zoomedFrom;
    if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final slop = media.gestureSettings.touchSlop ?? kTouchSlop;
    return MediaQuery(
      data: media.copyWith(gestureSettings: DeviceGestureSettings(touchSlop: _zoomed ? slop / _slopDivisor : slop)),
      child: InteractiveViewer(
        transformationController: _controller,
        maxScale: _maxZoom,
        panEnabled: _zoomed,
        child: widget.child,
      ),
    );
  }
}
