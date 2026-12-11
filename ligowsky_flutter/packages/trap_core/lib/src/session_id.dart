// Port of Packages/TrapCore/Sources/TrapCore/SessionID.swift.

import 'round.dart';
import 'shared.dart';

/// The round's title.
extension RoundTitle on Round {
  /// "13-11-2026 | 09:30am | KRC"; see [SessionID.title].
  String get displayTitle => SessionID.title(sessionId: sessionId, date: date, startTime: startTime, place: place);
}

/// Session id: date, start time and the shooter's initials, e.g. "20261022-0930-MT", "-2", "-3" on collision.
abstract final class SessionID {
  static final RegExp _whitespace = RegExp(r'\s+');

  /// Up to three initials of [name]; the first three letters of a single word; "USR" when empty.
  static String initials(String name) {
    final words = name.split(_whitespace).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return 'USR';
    if (words.length == 1) return SwiftText.prefix(words[0], 3).toUpperCase();
    return words.take(3).map((w) => SwiftText.prefix(w, 1)).join().toUpperCase();
  }

  /// The id before a collision number: "20261022-0930-MT".
  static String base({required String date, required String startTime, required String shooter, DateTime? now}) {
    final d = (date.isEmpty ? DateText.day(now ?? DateTime.now()) : date).replaceAll('-', '');
    final t = (startTime.isEmpty ? '0000' : startTime).replaceAll(':', '');
    return '$d-$t-${initials(shooter)}';
  }

  /// Short code of a range: the text in brackets when there is one ("Kongunadu (KRC)" → "KRC"), else the name.
  static String rangeCode(String place) {
    final p = SwiftText.trimSpaces(place);
    final open = p.lastIndexOf('('), close = p.lastIndexOf(')');
    if (open >= 0 && close >= 0 && open < close) {
      final code = SwiftText.trimSpaces(p.substring(open + 1, close));
      if (code.isNotEmpty) return code.toUpperCase();
    }
    return p;
  }

  /// The round's title on screens, reports and file names: "13-11-2026 | 09:30am | KRC". The last part is the range
  /// code, or the shooter's initials from the session id when no range is entered; a same-minute round keeps its
  /// number ("… | KRC (2)"). Display only: the stored session id (document v2, CSV, golden fixtures) keeps
  /// "20261113-0930-MT". Empty when the round has neither a date nor a session id.
  static String title({
    required String sessionId,
    required String date,
    required String startTime,
    required String place,
  }) {
    final parts = sessionId.split('-');
    final fromID = parts.length >= 3 && parts[0].length == 8 && parts[1].length == 4;
    // date "yyyy-MM-dd" → "dd-MM-yyyy"
    var day = date;
    if (day.isEmpty && fromID) {
      final d = parts[0];
      day = '${d.substring(0, 4)}-${d.substring(4, 6)}-${d.substring(6)}';
    }
    final ymd = day.split('-').where((s) => s.isNotEmpty).toList();
    if (ymd.length != 3) return sessionId;
    final datePart = '${ymd[2]}-${ymd[1]}-${ymd[0]}';
    // time "HH:mm" → "hh:mmam"
    var hm = startTime.replaceAll(':', '');
    if (hm.isEmpty && fromID) hm = parts[1];
    var timePart = '';
    if (hm.length == 4) {
      final h = SwiftText.integer(hm.substring(0, 2)), m = SwiftText.integer(hm.substring(2));
      if (h != null && m != null) {
        final h12 = h % 12 == 0 ? 12 : h % 12;
        String two(int v) => v.toString().padLeft(2, '0');
        timePart = '${two(h12)}:${two(m)}${h < 12 ? 'am' : 'pm'}';
      }
    }
    final code = rangeCode(place);
    final last = code.isEmpty ? (fromID ? parts[2] : '') : code;
    final suffix = fromID && parts.length >= 4 && SwiftText.integer(parts.last) != null ? ' (${parts.last})' : '';
    return [datePart, timePart, last + suffix].where((s) => s.isNotEmpty).join(' | ');
  }

  /// Unique id among [existing] (other rounds' id and session id; the round's own id is skipped).
  static String make(Round round, {required List<({String id, String sessionId})> existing, DateTime? now}) {
    final b = base(date: round.date, startTime: round.startTime, shooter: round.shooter, now: now);
    var id = b, n = 2;
    while (existing.any((e) => e.id != round.id && e.sessionId == id)) {
      id = '$b-$n';
      n += 1;
    }
    return id;
  }
}
