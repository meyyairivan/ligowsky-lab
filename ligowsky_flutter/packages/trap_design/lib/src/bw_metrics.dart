import 'package:flutter/widgets.dart';

import 'tokens.dart';

/// Spacing, radii, strokes, shadows and control sizes in dp: the Dart twin of `BWMetrics` in `BWMetrics.swift`.
abstract final class BWMetrics {
  // Spacing scale

  /// 4 dp.
  static const double s1 = tS1;

  /// 8 dp.
  static const double s2 = tS2;

  /// 12 dp.
  static const double s3 = tS3;

  /// 16 dp.
  static const double s4 = tS4;

  /// 20 dp.
  static const double s5 = tS5;

  /// 24 dp.
  static const double s6 = tS6;

  /// 32 dp.
  static const double s8 = tS8;

  /// 48 dp.
  static const double s12 = tS12;

  /// Screen side gutter.
  static const double gutter = tGutter;

  // Radii

  /// The smallest radius.
  static const double radiusXS = tRadiusXS;

  /// Icon chips, small ghost buttons.
  static const double radiusSM = tRadiusSM;

  /// Buttons, inputs, icon buttons.
  static const double radiusMD = tRadiusMD;

  /// Selected bottom-nav item (`radius.item`).
  static const double radiusItem = tRadiusItem;

  /// Cards, panels, the bottom nav, the tablet sidebar item.
  static const double radiusLG = tRadiusLG;

  /// Dialogs and form sheets.
  static const double radiusXL = tRadiusXL;

  // Strokes

  /// 1 dp borders.
  static const double hairline = tHairline;

  /// Pill borders.
  static const double stroke = tStroke;

  /// Section label underline, grand total rule.
  static const double rule = tRule;

  /// Width of hairline borders and dividers (`metrics.borderHairline`). 0 on the web: no border is drawn there.
  static const double borderHairline = tBorderHairline;

  /// Width of pill and status borders (`metrics.borderStroke`). 0 on the web.
  static const double borderStroke = tBorderStroke;

  /// Width of emphasis borders: the selected cell, the focus ring (`metrics.borderRule`). 0 on the web.
  static const double borderRule = tBorderRule;

  // Control sizes

  /// Inputs and primary buttons.
  static const double controlHeight = tControlHeight;

  /// Glass and destructive buttons: the drawn height. The tap target is [minTapTarget].
  static const double actionHeight = tActionHeight;

  /// Icon buttons: the drawn square. The tap target is [minTapTarget].
  static const double iconButton = tIconButton;

  /// Status dot.
  static const double statusDot = tStatusDot;

  /// Feature bullet.
  static const double featureBullet = tFeatureBullet;

  /// The shadow tint, #14476C.
  static const Color shadowTint = tShadowTint;

  // Android additions (no Swift twin)

  /// Smallest tap target on Android (rule 6 of `docs/android/phases.md`). Controls drawn at 44 dp keep their look
  /// and get a 48 dp target around them.
  static const double minTapTarget = tMinTapTarget;

  /// Blur of the bottom nav's frosted backdrop (the stand-in for SwiftUI's `.regularMaterial`).
  static const double navBlurSigma = tNavBlurSigma;
}

/// A shadow, tinted [BWMetrics.shadowTint]: the Dart twin of `BWMetrics.Shadow`.
///
/// [radius] holds the Swift value. SwiftUI's radius is half the CSS blur and Flutter's `blurRadius` is the CSS blur,
/// so [boxShadows] doubles it.
@immutable
class BWShadow {
  /// Creates a shadow.
  const BWShadow({required this.opacity, required this.radius, required this.y});

  /// Opacity of the tint.
  final double opacity;

  /// Blur radius as SwiftUI counts it.
  final double radius;

  /// Downward offset.
  final double y;

  /// `shadow.primary` 0 4px 8px 15 %: buttons, chips, tiles.
  static const BWShadow control = BWShadow(
    opacity: tShadowControlOpacity,
    radius: tShadowControlRadius,
    y: tShadowControlY,
  );

  /// `shadow.secondary` 0 8px 16px 20 %: cards.
  static const BWShadow card = BWShadow(opacity: tShadowCardOpacity, radius: tShadowCardRadius, y: tShadowCardY);

  /// Raised previews (the scorecard on the round detail).
  static const BWShadow raised = BWShadow(
    opacity: tShadowRaisedOpacity,
    radius: tShadowRaisedRadius,
    y: tShadowRaisedY,
  );

  /// Sheets.
  static const BWShadow sheet = BWShadow(opacity: tShadowSheetOpacity, radius: tShadowSheetRadius, y: tShadowSheetY);

  /// No shadow (a disabled primary button lies flat).
  static const BWShadow none = BWShadow(opacity: tShadowNoneOpacity, radius: tShadowNoneRadius, y: tShadowNoneY);

  /// The shadow as a `BoxDecoration.boxShadow` list; empty for [none].
  List<BoxShadow> get boxShadows => opacity == 0
      ? const []
      : [
          BoxShadow(
            color: BWMetrics.shadowTint.withValues(alpha: opacity),
            blurRadius: radius * 2,
            offset: Offset(0, y),
          ),
        ];
}

/// A duration with its curve.
@immutable
class BWAnimation {
  /// Creates an animation description.
  const BWAnimation(this.duration, this.curve);

  /// How long it runs.
  final Duration duration;

  /// Its easing.
  final Curve curve;
}

/// Motion: the Dart twin of `BWMotion`.
abstract final class BWMotion {
  /// Pressed states: the theme's 180 ms cubic-bezier(0.22, 1, 0.36, 1).
  static const BWAnimation fast = BWAnimation(Duration(milliseconds: tMotionFastMs), tMotionFastCurve);

  /// 0.2 s colour and opacity changes.
  static const BWAnimation standard = BWAnimation(Duration(milliseconds: tMotionStandardMs), Curves.easeInOut);

  /// 0.28 s cubic-bezier(0.4, 0, 0.2, 1) layout changes.
  static const BWAnimation layout = BWAnimation(Duration(milliseconds: tMotionLayoutMs), tMotionLayoutCurve);

  /// Response of the [appear] spring, in seconds (SwiftUI `spring(response:)`).
  static const double appearResponse = tMotionAppearResponse;

  /// Damping fraction of the [appear] spring (SwiftUI `dampingFraction:`).
  static const double appearDampingFraction = tMotionAppearDampingFraction;

  /// Sheets and cards appearing: a spring with a slight overshoot.
  static final SpringDescription appear = SpringDescription.withDurationAndBounce(
    duration: Duration(milliseconds: (appearResponse * 1000).round()),
    bounce: 1 - appearDampingFraction,
  );

  /// Pressed scale of buttons.
  static const double pressedScale = tMotionPressedScale;

  /// Pressed opacity of filled buttons.
  static const double pressedOpacity = tMotionPressedOpacity;

  /// Whether the system asks for reduced motion. Buttons then do not move; colour and opacity still fade.
  static bool reduced(BuildContext context) => MediaQuery.disableAnimationsOf(context);
}

/// A hairline border in [color], at [BWMetrics.borderHairline] (0 on the web, where no border is drawn). Every
/// default-width border goes through here, so no border can skip the width token.
// The width is passed on purpose: it is 0 on the web, and Flutter's default of 1 would draw a line there.
// ignore: avoid_redundant_argument_values
Border bwHairlineBorder(Color color) => Border.all(color: color, width: BWMetrics.borderHairline);

/// A hairline side in [color], at [BWMetrics.borderHairline].
// ignore: avoid_redundant_argument_values (the width is passed on purpose: 0 on the web)
BorderSide bwHairlineSide(Color color) => BorderSide(color: color, width: BWMetrics.borderHairline);
