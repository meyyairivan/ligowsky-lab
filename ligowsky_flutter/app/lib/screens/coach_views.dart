// Port of the cards of Packages/TrapApp/Sources/TrapApp/CoachLinks.swift (the model is coach_links.dart). Drawn only
// in a debug build (`CoachLinks.isShown`), over sample athletes; nothing leaves the phone.
//
// Android differences: a mapped athlete is removed with its own Remove button (Swift: a long-press menu); the
// request pop-up is a bottom sheet that the athlete closes by answering.

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:trap_design/trap_design.dart';

import '../coach_links.dart';
import '../countries.dart';
import 'auth_screens.dart';
import 'shared_views.dart';

/// The pill colours of a link's state.
BWStatus _status(BuildContext context, LinkStatus s) {
  final bw = BW.of(context);
  return switch (s) {
    LinkStatus.pending => bw.warning,
    LinkStatus.accepted => bw.success,
    LinkStatus.rejected => bw.danger,
  };
}

/// Profile → Map athlete (coach): search athletes by name or ID, request access, follow the answers.
class MapAthleteCard extends StatefulWidget {
  /// The card.
  const MapAthleteCard({super.key});

  @override
  State<MapAthleteCard> createState() => _MapAthleteCardState();
}

class _MapAthleteCardState extends State<MapAthleteCard> {
  final _query = TextEditingController();
  Timer? _debounce;
  String? _open;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _changed(String q) {
    _debounce?.cancel();
    final coaching = AppScope.of(context).coaching;
    _debounce = Timer(const Duration(milliseconds: 250), () => unawaited(coaching.search(q)));
    setState(() {});
  }

  CoachSummary _coach() {
    final a = AppScope.of(context).auth.account;
    final parts = [
      a?.coachClass?.title,
      a?.coachCertification?.title,
      a?.coachGrade?.title,
      if (a?.issfCoach ?? false) 'ISSF coach',
    ].whereType<String>();
    return CoachSummary(id: a?.id ?? '', fullName: a?.fullName ?? 'Coach', credentials: parts.join(' · '));
  }

  @override
  Widget build(BuildContext context) {
    final coaching = AppScope.of(context).coaching;
    final bw = BW.of(context);
    return ListenableBuilder(
      listenable: coaching,
      builder: (context, _) => BWCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const BWSectionLabel('Map athlete'),
            Layout.gapSmall,
            LabeledField(
              'Find an athlete',
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Icon(Icons.search, color: bw.textMuted, size: BWMetrics.s5),
                  ),
                  const SizedBox(width: BWMetrics.s2),
                  Expanded(
                    child: AuthField(
                      key: const ValueKey('coach.search'),
                      label: 'Find an athlete',
                      placeholder: 'Name, national ID or ISSF ID',
                      controller: _query,
                      action: TextInputAction.search,
                      onSubmitted: _changed,
                    ),
                  ),
                  if (_query.text.isNotEmpty)
                    BWPressable(
                      semanticLabel: 'Clear search',
                      onPressed: () {
                        _query.clear();
                        _changed('');
                      },
                      builder: (context, pressed) => Icon(Icons.cancel, color: bw.textMuted, size: BWMetrics.s5),
                    ),
                ],
              ),
            ),
            // the field reports every change through its controller
            _QueryListener(controller: _query, onChanged: _changed),
            if (_query.text.trim().length >= 2) ...[
              Layout.gapSmall,
              if (coaching.results.isEmpty)
                Text(
                  'No athlete found. Check the ID, or ask the athlete for their national or ISSF ID.',
                  style: BWFont.secondary.copyWith(color: bw.textSecondary),
                )
              else
                for (final a in coaching.results)
                  _SearchResultRow(
                    athlete: a,
                    requested: coaching.isRequested(a),
                    request: () => unawaited(coaching.request(a, _coach())),
                  ),
            ],
            if (coaching.sent.isNotEmpty) ...[
              Layout.gapSmall,
              Divider(color: bw.border),
              const BWLabel('Your athletes'),
              for (final link in coaching.sent)
                _MappedAthleteRow(
                  link: link,
                  expanded: _open == link.id,
                  toggle: () => setState(() => _open = _open == link.id ? null : link.id),
                  remove: () => unawaited(coaching.remove(link)),
                ),
              if (coaching.sent.any((l) => l.status == LinkStatus.pending))
                TextLink(label: "Preview the athletes' answers", onPressed: coaching.simulateAnswers),
            ],
            Layout.gapSmall,
            Text(
              'The athlete gets a request and decides. Their details appear here only after they give access.',
              style: BWFont.note.copyWith(color: bw.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

/// Calls [onChanged] as the text changes.
class _QueryListener extends StatefulWidget {
  const _QueryListener({required this.controller, required this.onChanged});
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  State<_QueryListener> createState() => _QueryListenerState();
}

class _QueryListenerState extends State<_QueryListener> {
  String _last = '';

  void _listen() {
    if (widget.controller.text == _last) return;
    _last = widget.controller.text;
    widget.onChanged(_last);
  }

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_listen);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_listen);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class _SearchResultRow extends StatelessWidget {
  const _SearchResultRow({required this.athlete, required this.requested, required this.request});
  final AthleteSummary athlete;
  final bool requested;
  final VoidCallback request;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final sub = [athlete.category, athlete.idLine].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: BWMetrics.s1),
      child: Row(
        children: [
          ExcludeSemantics(
            child: AvatarView(photo: null, initials: athlete.initials, size: BWMetrics.iconButton),
          ),
          const SizedBox(width: BWMetrics.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  athlete.fullName,
                  style: BWFont.body.copyWith(color: bw.text, fontWeight: FontWeight.w600),
                ),
                Text(sub, style: BWFont.note.copyWith(color: bw.textSecondary)),
              ],
            ),
          ),
          if (requested)
            BWPill('Requested', status: bw.neutral)
          else
            BWPressable(
              semanticLabel: 'Request access to ${athlete.fullName}',
              onPressed: request,
              builder: (context, pressed) => Text(
                'Request',
                style: BWFont.secondary.copyWith(color: bw.tint, fontWeight: FontWeight.w600),
              ),
            ),
        ],
      ),
    );
  }
}

class _MappedAthleteRow extends StatelessWidget {
  const _MappedAthleteRow({required this.link, required this.expanded, required this.toggle, required this.remove});
  final CoachLink link;
  final bool expanded;
  final VoidCallback toggle;
  final VoidCallback remove;

  Widget _detail(BuildContext context, String label, String? value) {
    final bw = BW.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(label, style: BWFont.secondary.copyWith(color: bw.textSecondary)),
        ),
        Text(value ?? '–', style: BWFont.secondary.copyWith(color: bw.text)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final accepted = link.status == LinkStatus.accepted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: BWPressable(
                semanticLabel: '${link.athlete.fullName}, ${link.status.title}',
                semanticHint: accepted ? (expanded ? 'Hide details' : 'Show details') : null,
                onPressed: accepted ? toggle : null,
                builder: (context, pressed) => Row(
                  children: [
                    AvatarView(photo: null, initials: link.athlete.initials, size: BWMetrics.iconButton),
                    const SizedBox(width: BWMetrics.s3),
                    Expanded(
                      child: Text(
                        link.athlete.fullName,
                        style: BWFont.body.copyWith(color: bw.text, fontWeight: FontWeight.w600),
                      ),
                    ),
                    BWPill(link.status.title, status: _status(context, link.status), dot: true),
                    if (accepted)
                      Icon(expanded ? Icons.expand_less : Icons.expand_more, color: bw.textMuted, size: BWMetrics.s5),
                  ],
                ),
              ),
            ),
            BWPressable(
              semanticLabel: 'Remove ${link.athlete.fullName}',
              onPressed: remove,
              builder: (context, pressed) => Icon(Icons.close, color: bw.danger.foreground, size: BWMetrics.s5),
            ),
          ],
        ),
        if (expanded && accepted)
          Container(
            padding: const EdgeInsets.all(BWMetrics.s3),
            decoration: BoxDecoration(color: bw.surfaceAlt, borderRadius: BorderRadius.circular(BWMetrics.radiusMD)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _detail(context, 'Category', link.athlete.category),
                _detail(context, 'National ID', link.athlete.nationalShooterID),
                _detail(context, 'ISSF ID', link.athlete.issfID),
                _detail(context, 'Country', Countries.name(link.athlete.country)),
                Text(
                  'Rounds and scores appear here once they sync (release 2).',
                  style: BWFont.note.copyWith(color: bw.textMuted),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Shows the coach's request to the athlete wherever they are in the app (Swift: the `.sheet` of `AuthGate`).
class CoachRequestHost extends StatefulWidget {
  /// Around the app [child].
  const CoachRequestHost({super.key, required this.child});

  /// The app.
  final Widget child;

  @override
  State<CoachRequestHost> createState() => _CoachRequestHostState();
}

class _CoachRequestHostState extends State<CoachRequestHost> {
  String? _shown;
  CoachingModel? _coaching;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!CoachLinks.isShown) return;
    final c = AppScope.of(context).coaching;
    if (c == _coaching) return;
    _coaching?.removeListener(_check);
    _coaching = c..addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    _coaching?.removeListener(_check);
    super.dispose();
  }

  void _check() {
    final link = _coaching?.waitingRequest;
    if (!mounted || link == null || link.id == _shown) return;
    _shown = link.id;
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        isDismissible: false,
        enableDrag: false,
        useSafeArea: true,
        backgroundColor: BW.of(context).surface,
        builder: (_) => CoachRequestSheet(link: link),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The pop-up an athlete gets when a coach asks for access: who, what they will see, Accept or Decline.
class CoachRequestSheet extends StatelessWidget {
  /// The request [link].
  const CoachRequestSheet({super.key, required this.link});

  /// The request.
  final CoachLink link;

  Widget _bullet(BuildContext context, IconData icon, String text) {
    final bw = BW.of(context);
    return Row(
      children: [
        ExcludeSemantics(
          child: Icon(icon, color: bw.tint, size: BWMetrics.s5),
        ),
        const SizedBox(width: BWMetrics.s2),
        Expanded(
          child: Text(text, style: BWFont.secondary.copyWith(color: bw.text)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final coaching = AppScope.of(context).coaching;
    Future<void> answer({required bool accept}) async {
      await coaching.respond(link, accept: accept);
      if (context.mounted) Navigator.of(context).pop();
    }

    return AuthPage(
      children: [
        Center(
          child: ExcludeSemantics(
            child: AvatarView(photo: null, initials: link.coach.initials, size: Layout.avatar + BWMetrics.s4),
          ),
        ),
        Column(
          children: [
            const BWLabel('Coach request'),
            Semantics(
              header: true,
              child: BWDisplayText(link.coach.fullName, style: BWTextSize.title, color: bw.text),
            ),
            if (link.coach.credentials.isNotEmpty)
              Text(
                link.coach.credentials,
                textAlign: TextAlign.center,
                style: BWFont.secondary.copyWith(color: bw.textSecondary),
              ),
          ],
        ),
        BWCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'wants to follow your training. If you accept, they will see:',
                style: BWFont.body.copyWith(color: bw.text),
              ),
              Layout.gapSmall,
              _bullet(context, Icons.badge_outlined, 'Your name, category, national and ISSF ID'),
              const SizedBox(height: BWMetrics.s2),
              _bullet(context, Icons.bar_chart, 'Your rounds, scores and times'),
              const SizedBox(height: BWMetrics.s2),
              _bullet(context, Icons.lock_outline, 'Not your arms license or weapon serial number'),
            ],
          ),
        ),
        BWPrimaryButton(
          key: const ValueKey('coachRequest.accept'),
          label: 'Accept',
          onPressed: () => unawaited(answer(accept: true)),
        ),
        BWSecondaryButton(
          key: const ValueKey('coachRequest.decline'),
          label: 'Decline',
          onPressed: () => unawaited(answer(accept: false)),
        ),
        Text(
          'You can remove a coach at any time in Settings → Account → Profile.',
          textAlign: TextAlign.center,
          style: BWFont.note.copyWith(color: bw.textMuted),
        ),
      ],
    );
  }
}

/// Profile → Coach access (athlete): who can see their details, with Remove.
class CoachAccessCard extends StatelessWidget {
  /// The card.
  const CoachAccessCard({super.key});

  @override
  Widget build(BuildContext context) {
    final coaching = AppScope.of(context).coaching;
    final bw = BW.of(context);
    return ListenableBuilder(
      listenable: coaching,
      builder: (context, _) {
        final links = coaching.received.where((l) => l.status != LinkStatus.rejected).toList();
        return BWCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const BWSectionLabel('Coach access'),
              Layout.gapSmall,
              if (links.isEmpty)
                Text(
                  'No coach can see your details. A coach asks for access by your national or ISSF ID; you decide.',
                  style: BWFont.secondary.copyWith(color: bw.textSecondary),
                )
              else
                for (final link in links)
                  Row(
                    children: [
                      ExcludeSemantics(
                        child: AvatarView(photo: null, initials: link.coach.initials, size: BWMetrics.iconButton),
                      ),
                      const SizedBox(width: BWMetrics.s3),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              link.coach.fullName,
                              style: BWFont.body.copyWith(color: bw.text, fontWeight: FontWeight.w600),
                            ),
                            if (link.coach.credentials.isNotEmpty)
                              Text(link.coach.credentials, style: BWFont.note.copyWith(color: bw.textSecondary)),
                          ],
                        ),
                      ),
                      if (link.status == LinkStatus.pending)
                        BWPill('Waiting', status: bw.warning, dot: true)
                      else
                        BWPressable(
                          semanticLabel: 'Remove ${link.coach.fullName}',
                          onPressed: () => unawaited(coaching.remove(link)),
                          builder: (context, pressed) => Text(
                            'Remove',
                            style: BWFont.secondary.copyWith(color: bw.danger.foreground, fontWeight: FontWeight.w600),
                          ),
                        ),
                    ],
                  ),
            ],
          ),
        );
      },
    );
  }
}
