/// Pure Dart round logic: rules, schemes, codec, break distance, CSV, analysis, finals, validation.
///
/// Mirrors the Swift package `TrapCore` file by file (phase A2 of `docs/android/phases.md`). Imports nothing but
/// `dart:core`, `dart:convert`, `dart:math` and `dart:typed_data`.
library;

export 'src/analysis.dart';
export 'src/analysis_report.dart';
export 'src/break_distance.dart';
export 'src/csv_export.dart';
export 'src/direction.dart';
export 'src/errors.dart';
export 'src/finals_analysis.dart';
export 'src/finals_round.dart';
export 'src/release_time.dart';
export 'src/result_timing.dart';
export 'src/round.dart';
export 'src/round_document.dart';
export 'src/round_rules.dart';
export 'src/round_session.dart';
export 'src/schemes.dart';
export 'src/session_id.dart';
export 'src/shared.dart';
// The functions of trap_analysis.dart are reached through `Analysis` (Swift: `extension Analysis`).
export 'src/trap_analysis.dart'
    show DeviationBand, GeometryFit, HitBucket, Overview, StationStat, TimedPoint, TrapAnalysis, TrapStat, TrendPoint;
export 'src/twelve_seconds.dart';
export 'src/validation.dart';
