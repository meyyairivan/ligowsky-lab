// Port of the model half of Packages/TrapApp/Sources/TrapApp/CoachLinks.swift (the cards are in
// screens/coach_views.dart).
//
// Coach ↔ athlete links: Profile → Map athlete for a coach; the request pop-up and Coach access for an athlete.
// Searching other people's athletes and delivering a request to another phone need the LIGOWSKY server, so release 1
// draws the screens only, over sample athletes, and only in a debug build.

import 'package:flutter/foundation.dart';

import 'auth.dart';

/// Shown only in a debug build until the server exists (Swift: `#if DEBUG`, App Review guideline 2.1).
///
/// How the build decides: `kDebugMode` is a compile-time constant of Flutter, true only for `flutter run` and
/// `flutter build apk --debug`. In a profile or release build it is false, so the compiler drops the coach cards,
/// the request pop-up and the sample athletes from the code that ships (tree shaking).
abstract final class CoachLinks {
  /// The cards are drawn.
  static const isShown = kDebugMode;
}

/// What a coach can find about an athlete before access: enough to pick the right person, nothing private.
final class AthleteSummary {
  /// A summary.
  const AthleteSummary({
    required this.id,
    required this.fullName,
    this.nationalShooterID,
    this.issfID,
    this.country = '',
    this.category,
  });

  /// Account id.
  final String id;

  /// Name.
  final String fullName;

  /// National ID.
  final String? nationalShooterID;

  /// ISSF ID.
  final String? issfID;

  /// ISO region.
  final String country;

  /// Category title.
  final String? category;

  /// Avatar initials.
  String get initials => Account.initialsOf(fullName);

  /// "National NRAI-0042 · ISSF SHMALEIND0101"
  String get idLine =>
      [if (nationalShooterID case final n?) 'National $n', if (issfID case final i?) 'ISSF $i'].join(' · ');
}

/// The coach as the athlete sees them in a request.
final class CoachSummary {
  /// A summary.
  const CoachSummary({required this.id, required this.fullName, required this.credentials});

  /// Account id.
  final String id;

  /// Name.
  final String fullName;

  /// "Certified · B · International · ISSF coach"
  final String credentials;

  /// Avatar initials.
  String get initials => Account.initialsOf(fullName);
}

/// Pending, accepted or declined.
enum LinkStatus {
  /// Waiting for the athlete.
  pending('Pending'),

  /// The athlete gave access.
  accepted('Access given'),

  /// The athlete declined.
  rejected('Declined');

  const LinkStatus(this.title);

  /// The pill's text.
  final String title;
}

/// One request from a coach to an athlete.
final class CoachLink {
  /// A link.
  CoachLink({
    required this.id,
    required this.coach,
    required this.athlete,
    required this.status,
    required this.requestedAt,
  });

  /// Link id.
  final String id;

  /// Who asks.
  final CoachSummary coach;

  /// Who is asked.
  final AthleteSummary athlete;

  /// Where it stands.
  LinkStatus status;

  /// When.
  final DateTime requestedAt;
}

/// Search, request, answer, remove. A server-backed implementation replaces the sample one in release 2.
abstract interface class CoachLinkService {
  /// Athletes whose name, national ID or ISSF ID contains [query] (at least 2 characters).
  Future<List<AthleteSummary>> search(String query);

  /// A request from [coach] to [athlete].
  Future<CoachLink> request(AthleteSummary athlete, CoachSummary coach);

  /// The athlete's answer.
  Future<void> respond(String linkID, {required bool accept});

  /// Removes a link.
  Future<void> remove(String linkID);
}

/// Sample athletes for the debug screens; nothing leaves the phone.
final class SampleCoachLinkService implements CoachLinkService {
  /// The service.
  const SampleCoachLinkService();

  /// The sample athletes.
  static const athletes = [
    AthleteSummary(
      id: 'a1',
      fullName: 'Sm Yugan',
      nationalShooterID: 'NRAI-0042',
      issfID: 'SHMALEIND0101',
      country: 'IN',
      category: 'Junior men',
    ),
    AthleteSummary(
      id: 'a2',
      fullName: 'Khalid Al Mansoori',
      nationalShooterID: 'UAE-1187',
      issfID: 'SHMALEUAE0303',
      country: 'AE',
      category: 'Men',
    ),
    AthleteSummary(id: 'a3', fullName: 'Priya Raman', nationalShooterID: 'NRAI-0311', country: 'IN', category: 'Women'),
    AthleteSummary(
      id: 'a4',
      fullName: 'Pittu Kumar',
      nationalShooterID: 'NRAI-0099',
      issfID: 'SHMALEIND0207',
      country: 'IN',
      category: 'Youth',
    ),
  ];

  @override
  Future<List<AthleteSummary>> search(String query) async {
    final q = query.trim().toLowerCase();
    if (q.length < 2) return const [];
    return [
      for (final a in athletes)
        if (a.fullName.toLowerCase().contains(q) ||
            (a.nationalShooterID?.toLowerCase().contains(q) ?? false) ||
            (a.issfID?.toLowerCase().contains(q) ?? false))
          a,
    ];
  }

  @override
  Future<CoachLink> request(AthleteSummary athlete, CoachSummary coach) async => CoachLink(
    id: '${DateTime.now().microsecondsSinceEpoch}',
    coach: coach,
    athlete: athlete,
    status: LinkStatus.pending,
    requestedAt: DateTime.now(),
  );

  @override
  Future<void> respond(String linkID, {required bool accept}) async {}

  @override
  Future<void> remove(String linkID) async {}
}

/// The links for the signed-in person: as a coach ([sent]), as an athlete ([received]).
class CoachingModel extends ChangeNotifier {
  /// A model over [service], with [received] requests waiting.
  CoachingModel({this._service = const SampleCoachLinkService(), List<CoachLink> received = const []})
    : _received = List.of(received);

  final CoachLinkService _service;
  final List<CoachLink> _sent = [];
  final List<CoachLink> _received;
  List<AthleteSummary> _results = const [];

  /// Requests this coach sent.
  List<CoachLink> get sent => List.unmodifiable(_sent);

  /// Requests this athlete received.
  List<CoachLink> get received => List.unmodifiable(_received);

  /// The last search's athletes.
  List<AthleteSummary> get results => _results;

  /// The oldest request still waiting for the athlete's answer: the pop-up shows it.
  CoachLink? get waitingRequest => _received.where((l) => l.status == LinkStatus.pending).firstOrNull;

  /// Searches.
  Future<void> search(String query) async {
    _results = await _service.search(query);
    notifyListeners();
  }

  /// True when [athlete] was asked and has not declined.
  bool isRequested(AthleteSummary athlete) =>
      _sent.any((l) => l.athlete.id == athlete.id && l.status != LinkStatus.rejected);

  /// Asks [athlete] for access, once.
  Future<void> request(AthleteSummary athlete, CoachSummary coach) async {
    if (isRequested(athlete)) return;
    _sent.insert(0, await _service.request(athlete, coach));
    notifyListeners();
  }

  /// The athlete's answer to [link].
  Future<void> respond(CoachLink link, {required bool accept}) async {
    await _service.respond(link.id, accept: accept);
    for (final l in _received) {
      if (l.id == link.id) l.status = accept ? LinkStatus.accepted : LinkStatus.rejected;
    }
    notifyListeners();
  }

  /// Removes [link] from both lists.
  Future<void> remove(CoachLink link) async {
    await _service.remove(link.id);
    _sent.removeWhere((l) => l.id == link.id);
    _received.removeWhere((l) => l.id == link.id);
    notifyListeners();
  }

  /// Debug: what the coach's list looks like once athletes answer.
  void simulateAnswers() {
    for (var k = 0; k < _sent.length; k++) {
      if (_sent[k].status == LinkStatus.pending) _sent[k].status = k.isEven ? LinkStatus.accepted : LinkStatus.rejected;
    }
    notifyListeners();
  }

  /// Demo: a request waiting for the signed-in athlete.
  static CoachLink demoRequest(Account athlete) => CoachLink(
    id: 'demo-link',
    coach: const CoachSummary(
      id: 'c1',
      fullName: 'Arun Menon',
      credentials: 'Certified · B · International · ISSF coach',
    ),
    athlete: AthleteSummary(
      id: athlete.id,
      fullName: athlete.fullName,
      nationalShooterID: athlete.nationalShooterID,
      issfID: athlete.issfID,
      country: athlete.country,
      category: athlete.shooterCategoryTitle,
    ),
    status: LinkStatus.pending,
    requestedAt: DateTime.now(),
  );
}
