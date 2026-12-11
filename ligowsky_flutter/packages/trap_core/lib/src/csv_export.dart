// Port of Packages/TrapCore/Sources/TrapCore/CSVExport.swift (`JSText` is in shared.dart).

import 'break_distance.dart';
import 'round.dart';
import 'schemes.dart';
import 'shared.dart';

/// CSV export, one row per recorded target. Same columns and formatting as the web app 7.0.7.
abstract final class CSVExport {
  /// The column names, in order.
  static const header = [
    'round_id', 'shooter_id', 'date', 'start_time', 'start_station', 'session', 'session_id', 'round_type', //
    'scheme', 'field', 'sky', 'wind', 'temp_c', 'humidity_pct', 'shooter', 'place', 'weapon', 'ammo', 'choke_1st',
    'choke_2nd', 'seq', 'station', 'direction', 'trap', 'side', 'angle_deg', 'angle_signed_deg', 'height_m',
    'status', 'hit', 'first_shot_s', 'second_shot_s', 'notes', 'call_db', 'timer_mic', 'break_m', 'break_shot',
    'release_delay_ms', 'shot_v1_ms', 'shot_size', 'no_target',
  ];

  /// The CSV text of [rounds]: the header, then one line per target that has anything entered.
  static String csv({required List<Round> rounds, required BreakDistanceModel breakModel}) {
    final out = [header.join(',')];
    final b = breakModel.settings;
    for (final r in rounds) {
      for (var i = 0; i < Round.targetCount; i++) {
        final d = r.directions[i], st = r.results[i];
        if (d == null && st == null && r.firstShot[i] == null && r.secondShot[i] == null && r.noTargetCount(i) == 0) {
          continue;
        }
        final stn = r.station(i);
        final t = d == null ? null : Schemes.machine(scheme: r.scheme, station: stn, direction: d);
        final brk = r.breakDistance(i, breakModel);
        final row = <Object?>[
          r.id, r.uid, r.date, r.startTime, r.startStation, r.session, r.sessionId, r.type, r.scheme, r.field, //
          r.sky, r.wind, r.temperature, r.humidity, r.shooter, r.place, r.weapon, r.ammo, r.choke1, r.choke2,
          i + 1, stn, d?.rawValue, t?.number, t?.side, t?.angle, t?.signedAngle, t?.height, st?.rawValue,
          st == null ? null : (st.isHit ? 1 : 0), r.firstShot[i], r.secondShot[i], r.notes, r.callLevel[i],
          r.timerMic[i], brk, brk == null ? null : r.breakShot(i), b.releaseDelayMs, b.shotSpeed,
          b.shotSize.rawValue, r.noTargetCount(i),
        ];
        out.add(row.map(cell).join(','));
      }
    }
    return out.join('\n');
  }

  /// One CSV cell: null is empty, numbers print like JavaScript, quotes when needed.
  /// Text that starts with = + - @ or a tab is prefixed with an apostrophe so a spreadsheet never treats a
  /// shooter's note as a formula (CSV injection). Numbers are not text and are never touched.
  static String cell(Object? v) {
    var s = switch (v) {
      null => '',
      final String x => x,
      final int x => x.toString(),
      final double x => JSText.number(x),
      _ => v.toString(),
    };
    if (v is String && s.isNotEmpty && '=+-@\t\r'.contains(s[0])) s = "'$s";
    if (s.contains('"') || s.contains(',') || s.contains('\n')) return '"${s.replaceAll('"', '""')}"';
    return s;
  }
}
