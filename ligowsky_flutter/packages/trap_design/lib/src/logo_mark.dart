import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Brightness, Theme;

import 'bw_color.dart';
import 'bw_metrics.dart';
import 'bw_typography.dart';

part 'logo_mark_data.g.dart';

// The logo mark and the opening animation (ADR-029). The shapes are traced from the raster logo and generated into
// `logo_mark_data.g.dart` by `Tools/brand/make_logo_mark.js`; their colours belong to the mark only, like the PNG,
// and are not UI tokens (design-system § 9).

// ---- data types of the generated file

enum _LogoFill { blue, orange, clayFace, clayRim, clayDome, clayTop }

class _Shape {
  _Shape(this.id, this.fill, this.path, {this.groove = false});
  final String id;
  final _LogoFill fill;
  final Path path;
  final bool groove;
}

class _Gradient {
  const _Gradient(this.from, this.to, this.colours);
  final Offset from;
  final Offset to;
  final List<Color> colours;
}

Path _ellipse(double cx, double cy, double rx, double ry, double degrees) {
  final oval = Path()..addOval(Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2));
  final matrix = Matrix4.translationValues(cx, cy, 0)..rotateZ(degrees * math.pi / 180);
  return oval.transform(matrix.storage);
}

// ---- timeline

/// What the mark shows at one moment of the opening animation. Every value runs from 0 to 1.
@immutable
class LogoIntroFrame {
  /// Creates a frame.
  const LogoIntroFrame({
    required this.loop,
    required this.flight,
    required this.crosshair,
    required this.burst,
    required this.words,
    required this.opacity,
    required this.scale,
    this.ground = 1,
    this.mark = 1,
  });

  /// The finished mark, fully shown: what Reduce Motion fades in and out.
  static const LogoIntroFrame complete = LogoIntroFrame(
    loop: 1,
    flight: 1,
    crosshair: 1,
    burst: 0,
    words: [1, 1, 1],
    opacity: 1,
    scale: 1,
  );

  /// Share of the ribbon drawn, along its guide.
  final double loop;

  /// The clay's way along its flight path; the speed lines follow it. 1 is home in the crosshair.
  final double flight;

  /// How far the crosshair has closed in and locked on.
  final double crosshair;

  /// The hit: chips flying out from the clay; 0 is none (before the hit and once they are gone).
  final double burst;

  /// Opacity of each caption word: Precision, Performance, Intelligence.
  final List<double> words;

  /// Opacity of the whole overlay.
  final double opacity;

  /// Scale of the mark (it steps back as the overlay leaves).
  final double scale;

  /// The background's way from the launch screen's grey (0) to the theme's own background (1). The system launch
  /// screen is always the light grey (ADR-029); with the dark theme the overlay fades from it to black instead of
  /// jumping. A colour change only, so Reduce Motion keeps it.
  final double ground;

  /// Opacity of the mark and caption on their background (the Reduce Motion fade-in; 1 in the full animation).
  final double mark;
}

/// The opening animation's timing (ADR-029): about 2.2 s, or a 1.6 s fade with Reduce Motion.
abstract final class LogoIntroTimeline {
  /// Length of the full animation.
  static const Duration full = Duration(milliseconds: 2200);

  /// Length with Reduce Motion: fade in, hold, fade out.
  static const Duration reduced = Duration(milliseconds: 1600);

  /// The moment of the hit (a light haptic tap, never with Reduce Motion).
  static const Duration hit = Duration(milliseconds: 850);

  /// The length for the motion setting.
  static Duration length({required bool reduceMotion}) => reduceMotion ? reduced : full;

  static double _span(int ms, int from, int to, [Curve curve = Curves.linear]) =>
      curve.transform(((ms - from) / (to - from)).clamp(0.0, 1.0));

  /// The frame at [time] from the start.
  static LogoIntroFrame at(Duration time, {required bool reduceMotion}) {
    final ms = time.inMilliseconds;
    if (reduceMotion) {
      return LogoIntroFrame(
        loop: 1,
        flight: 1,
        crosshair: 1,
        burst: 0,
        words: const [1, 1, 1],
        opacity: 1 - _span(ms, 1300, 1600),
        scale: 1,
        ground: _span(ms, 0, 250, Curves.easeInOut),
        mark: _span(ms, 0, 300),
      );
    }
    final burst = _span(ms, hit.inMilliseconds, 1150);
    return LogoIntroFrame(
      loop: _span(ms, 0, 500, Curves.easeInOutCubic),
      flight: _span(ms, 300, 750, Curves.easeOutCubic),
      crosshair: _span(ms, 600, 850, Curves.easeOutBack),
      burst: burst >= 1 ? 0 : burst,
      words: [
        _span(ms, 600, 850, Curves.easeOut),
        _span(ms, 850, 1100, Curves.easeOut),
        _span(ms, 1100, 1400, Curves.easeOut),
      ],
      opacity: 1 - _span(ms, 1900, 2200, Curves.easeIn),
      scale: 1 - 0.06 * _span(ms, 1900, 2200, Curves.easeIn),
      ground: _span(ms, 0, 250, Curves.easeInOut),
    );
  }
}

// ---- painter

/// Paints the emblem (loop, speed lines, crosshair, clay) at one [frame], fitted and centred in its box.
class LogoMarkPainter extends CustomPainter {
  /// Creates the painter; [dark] lightens the crosshair for a dark ground.
  LogoMarkPainter({required this.frame, required this.dark});

  /// What to show.
  final LogoIntroFrame frame;

  /// Whether the ground is dark.
  final bool dark;

  /// Width over height of the drawing.
  static double get aspectRatio => _frame.width / _frame.height;

  static final Map<_LogoFill, Paint> _paints = {
    for (final MapEntry(:key, :value) in _gradients.entries)
      key: Paint()
        ..isAntiAlias = true
        ..shader = ui.Gradient.linear(value.from, value.to, value.colours, [
          for (var i = 0; i < value.colours.length; i++) i / (value.colours.length - 1),
        ]),
  };

  static final ui.PathMetric _loopMetric = _guideLoop.computeMetrics().first;
  static final ui.PathMetric _flightMetric = _guideFlight.computeMetrics().first;

  /// Width of the stroke along the loop's guide that reveals the ribbon; covers both faces of the left lobe.
  static const double _revealWidth = 190;

  @override
  void paint(Canvas canvas, Size size) {
    final fit = math.min(size.width / _frame.width, size.height / _frame.height) * frame.scale;
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(fit)
      ..translate(-_frame.center.dx, -_frame.center.dy);
    _paintLoop(canvas);
    final clay = _clayPosition();
    _paintSpeedLines(canvas, clay);
    _paintCrosshair(canvas);
    _paintClay(canvas, clay);
    _paintBurst(canvas);
    canvas.restore();
  }

  void _paintLoop(Canvas canvas) {
    if (frame.loop <= 0) return;
    if (frame.loop >= 1) {
      _drawRibbon(canvas);
      return;
    }
    // the drawn part of the guide, as a thick stroke, is the mask; the ribbon is composited into it with srcIn,
    // which applies over the whole layer (a dstIn stroke would only touch the pixels it covers)
    final bounds = _frame.inflate(_revealWidth);
    final drawn = _loopMetric.extractPath(0, _loopMetric.length * frame.loop);
    canvas
      ..saveLayer(bounds, Paint())
      ..drawPath(
        drawn,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = _revealWidth
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      )
      ..saveLayer(bounds, Paint()..blendMode = BlendMode.srcIn);
    _drawRibbon(canvas);
    canvas
      ..restore()
      ..restore();
  }

  void _drawRibbon(Canvas canvas) {
    for (final s in _loop) {
      canvas.drawPath(s.path, _paints[s.fill]!);
    }
  }

  /// Where the clay's centre is now, on its flight path.
  Offset _clayPosition() {
    final tangent = _flightMetric.getTangentForOffset(_flightMetric.length * frame.flight);
    return tangent?.position ?? _clayCentre;
  }

  void _paintSpeedLines(Canvas canvas, Offset clay) {
    if (frame.flight <= 0) return;
    canvas
      ..save()
      // the lines stream out behind the clay: nothing ahead of it
      ..clipRect(Rect.fromLTRB(_frame.left, _frame.top, clay.dx, _frame.bottom));
    for (final s in _speedLines) {
      canvas.drawPath(s.path, _paints[s.fill]!);
    }
    canvas.restore();
  }

  void _paintCrosshair(Canvas canvas) {
    if (frame.crosshair <= 0) return;
    final t = frame.crosshair;
    final ink = (dark ? _crosshairDark : _crosshairLight).withValues(alpha: t.clamp(0.0, 1.0));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..color = ink;
    canvas
      ..save()
      ..translate(_ringCentre.dx, _ringCentre.dy)
      ..rotate((1 - t) * math.pi / 6)
      ..scale(1 + (1 - t) * 0.5)
      ..translate(-_ringCentre.dx, -_ringCentre.dy);
    paint.strokeWidth = _ringWidth;
    for (final a in _ringArcs) {
      final from = a[3] * math.pi / 180;
      final sweep = (a[4] - a[3]) * math.pi / 180;
      canvas.drawArc(Rect.fromCircle(center: Offset(a[0], a[1]), radius: a[2]), from, sweep, false, paint);
    }
    paint.strokeWidth = _tickWidth;
    for (final l in _ticks) {
      canvas.drawLine(Offset(l[0], l[1]), Offset(l[2], l[3]), paint);
    }
    canvas.restore();
  }

  void _paintClay(Canvas canvas, Offset clay) {
    if (frame.flight <= 0) return;
    final home = _flightMetric.getTangentForOffset(_flightMetric.length)?.position ?? _clayCentre;
    final grow = 0.35 + 0.65 * frame.flight;
    final pulse = 1 + 0.08 * math.sin(math.pi * frame.burst);
    canvas
      ..save()
      ..translate(clay.dx - home.dx + _clayCentre.dx, clay.dy - home.dy + _clayCentre.dy)
      ..scale(grow * pulse)
      ..translate(-_clayCentre.dx, -_clayCentre.dy);
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = _grooveColour;
    for (final s in _clay) {
      canvas.drawPath(s.path, _paints[s.fill]!);
      if (s.groove) canvas.drawPath(s.path, groove);
    }
    canvas.restore();
  }

  /// The hit: chips fly out from the clay and fade.
  void _paintBurst(Canvas canvas) {
    final b = frame.burst;
    if (b <= 0) return;
    const chips = 10;
    final paint = Paint()..color = _gradients[_LogoFill.orange]!.colours[1].withValues(alpha: 1 - b * b);
    for (var i = 0; i < chips; i++) {
      final angle = (i * 2 * math.pi / chips) + 0.3;
      final reach = 90 + 150 * Curves.easeOut.transform(b) + (i.isEven ? 0 : 25);
      final centre = _clayCentre + Offset(math.cos(angle) * reach, math.sin(angle) * reach * 0.7);
      final side = 26 * (1 - b * 0.4);
      canvas
        ..save()
        ..translate(centre.dx, centre.dy)
        ..rotate(angle + b * math.pi)
        ..drawPath(
          Path()
            ..moveTo(-side, -side * 0.4)
            ..lineTo(side, 0)
            ..lineTo(-side * 0.6, side * 0.5)
            ..close(),
          paint,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(LogoMarkPainter oldDelegate) => oldDelegate.frame != frame || oldDelegate.dark != dark;
}

// ---- the opening overlay

/// The opening animation over [child] (ADR-029): the mark plays one shot and the caption appears word by word, then
/// the overlay fades and leaves [child], which is built and working under it from the first frame. A tap skips it.
/// With Reduce Motion the mark and caption only fade in and out. Plays once, when first built with [enabled].
class LogoIntro extends StatefulWidget {
  /// Creates the overlay; [name] starts the spoken label ("LIGOWSKY LAB. Precision, …").
  const LogoIntro({
    super.key,
    required this.child,
    required this.name,
    this.enabled = true,
    this.launchDark = false,
    this.onDone,
  });

  /// What stays when the overlay has gone.
  final Widget child;

  /// The app's name, read before the caption by a screen reader.
  final String name;

  /// Whether to play; false shows [child] alone.
  final bool enabled;

  /// Whether the system launch screen of this start was dark ([launchGroundDark]); the overlay starts on that
  /// ground. From Android 12 the launch screen follows the app's Dark theme setting, so nothing changes colour.
  final bool launchDark;

  /// Called once the overlay has gone (played out or skipped).
  final VoidCallback? onDone;

  /// The caption words, in the order they appear.
  static List<String> get words => _captionWords;

  /// The ground of the light system launch screen: the light surface (Android `values/colors.xml`
  /// `launch_background`, ADR-029). The overlay starts on it unless [launchDark].
  static Color get launchGround => BW.forBrightness(Brightness.light).surface;

  /// The ground of the dark system launch screen: the dark surface (Android `launch_background_dark`), shown from
  /// Android 12 when the app's Dark theme is on.
  static Color get launchGroundDark => BW.forBrightness(Brightness.dark).surface;

  /// Widest the mark is drawn on a [screen]: 60 % of its shorter side, at least 460 and at most 720. A phone is
  /// narrower than 460 and gives the mark its whole width; a tablet gets a mark in proportion to its screen, not a
  /// phone-sized one. Swift twin: `LogoIntro.markWidth(in:)`.
  static double markWidth(Size screen) => (screen.shortestSide * 0.6).clamp(460.0, 720.0);

  /// What a screen reader says once: the name, then the caption.
  static String spokenLabel(String name) => '$name. ${_captionWords.join(', ')}.';

  @override
  State<LogoIntro> createState() => _LogoIntroState();
}

class _LogoIntroState extends State<LogoIntro> with TickerProviderStateMixin {
  // The animation's own clock (Swift: `LogoIntro.IntroClock`). It moves at most [_maxStep] per drawn frame, so a
  // stalled frame (the app loading under the overlay at a cold start) pauses the shot instead of skipping it: the
  // loop is seen drawing in. A plain ticker, so "Remove animations" does not cut the Reduce Motion fade short.
  Ticker? _play;
  Duration _at = Duration.zero;
  Duration? _last;
  Duration _length = LogoIntroTimeline.full;
  AnimationController? _skip;
  bool _reduce = false;
  bool _done = false;
  bool _tapped = false;

  @override
  void initState() {
    super.initState();
    _done = !widget.enabled;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_done || _play != null) return;
    _reduce = BWMotion.reduced(context);
    _length = LogoIntroTimeline.length(reduceMotion: _reduce);
    _play = createTicker(_tick);
    // the clock starts once the first frame is on screen: a slow first frame (a cold start on a slow phone) must not
    // use up the animation before anything is seen. Until then the overlay shows the empty first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_done && _skip == null) unawaited(_play!.start());
    });
  }

  /// Most the clock moves per drawn frame.
  static const Duration _maxStep = Duration(milliseconds: 50);

  void _tick(Duration elapsed) {
    final step = _last == null ? Duration.zero : elapsed - _last!;
    _last = elapsed;
    _at += step > _maxStep ? _maxStep : step;
    if (!_reduce && !_tapped && _at >= LogoIntroTimeline.hit) {
      _tapped = true;
      unawaited(HapticFeedback.lightImpact());
    }
    if (_at >= _length) {
      _play?.stop();
      _finish();
    } else {
      setState(() {});
    }
  }

  void _skipNow() {
    if (_done || _skip != null) return;
    _play?.stop();
    _skip = AnimationController(vsync: this, duration: BWMotion.standard.duration)
      ..addListener(() => setState(() {}))
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _finish();
      })
      ..forward();
  }

  void _finish() {
    if (_done) return;
    setState(() => _done = true);
    widget.onDone?.call();
  }

  @override
  void dispose() {
    _play?.dispose();
    _skip?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return widget.child;
    final frame = LogoIntroTimeline.at(_at, reduceMotion: _reduce);
    final opacity = frame.opacity * (1 - (_skip?.value ?? 0));
    final bw = BW.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: GestureDetector(
            key: const ValueKey('logoIntro'),
            behavior: HitTestBehavior.opaque,
            onTap: _skipNow,
            child: ColoredBox(
              // from the launch screen's ground to this theme's background (the same colour when they match)
              color: Color.lerp(
                widget.launchDark ? LogoIntro.launchGroundDark : LogoIntro.launchGround,
                bw.surface,
                frame.ground,
              )!,
              child: Semantics(
                container: true,
                liveRegion: true,
                label: LogoIntro.spokenLabel(widget.name),
                child: ExcludeSemantics(
                  child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(BWMetrics.gutter),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: LogoIntro.markWidth(MediaQuery.sizeOf(context))),
                          child: Opacity(
                            opacity: frame.mark,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AspectRatio(
                                  aspectRatio: LogoMarkPainter.aspectRatio,
                                  child: CustomPaint(
                                    painter: LogoMarkPainter(frame: frame, dark: dark),
                                  ),
                                ),
                                const SizedBox(height: BWMetrics.s5),
                                _Caption(words: frame.words, dark: dark),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// "PRECISION · PERFORMANCE · INTELLIGENCE", each word at its own opacity, rising as it appears. On one line when it
/// fits at the shooter's text size, otherwise one word per line.
class _Caption extends StatelessWidget {
  const _Caption({required this.words, required this.dark});
  final List<double> words;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final base = BWFont.inter(BWTextSize.caption, FontWeight.w600);
    // the overlay stands above the app's pages, where no default text style is set: say everything, or Flutter
    // draws its yellow "missing style" underline
    final style = base.copyWith(
      decoration: TextDecoration.none,
      color: dark ? _captionDark : _captionLight,
      letterSpacing: (base.fontSize ?? BWTextSize.caption.size) * _captionTracking,
    );
    final dot = style.copyWith(color: _captionDot);
    final texts = [for (final w in _captionWords) w.toUpperCase()];
    Widget word(int i) => Opacity(
      opacity: words[i],
      child: Transform.translate(
        offset: Offset(0, (1 - words[i]) * BWMetrics.s2),
        child: Text(texts[i], style: style, maxLines: 1, softWrap: false),
      ),
    );
    Widget separator(int i) => Opacity(
      opacity: words[i],
      child: Text(' • ', style: dot, maxLines: 1),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final line = TextPainter(
          text: TextSpan(text: texts.join(' • '), style: style),
          textDirection: TextDirection.ltr,
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final fits = line.width <= constraints.maxWidth;
        line.dispose();
        if (fits) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [word(0), separator(1), word(1), separator(2), word(2)],
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < texts.length; i++)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : BWMetrics.s1),
                child: word(i),
              ),
          ],
        );
      },
    );
  }
}
