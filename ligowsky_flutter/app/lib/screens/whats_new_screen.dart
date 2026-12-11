// Phase P2 (ADR-022): the "What's new" page. The text is `WhatsNew.entries`, built into the app; the page asks
// nothing and fetches nothing. It opens over the shell once after a version change (`AppShell`) and from
// Settings → About at any time. Swift twin: WhatsNewScreen.swift (mac-notes item 26).

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:trap_design/trap_design.dart';

import '../whats_new.dart';
import 'shared_views.dart';

/// Every version with its changes, newest first, and one button that closes the page.
class WhatsNewScreen extends StatelessWidget {
  /// The page; [entries] is the built-in list unless a test gives its own.
  const WhatsNewScreen({super.key, this.entries = WhatsNew.entries});

  /// The versions shown, newest first.
  final List<WhatsNewEntry> entries;

  /// Opens the page over whatever [context] shows.
  static Future<void> open(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const WhatsNewScreen()));

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return Material(
      color: bw.surface,
      child: ScreenScroll(
        title: "What's new",
        children: [
          for (final entry in entries)
            BWCard(
              key: ValueKey('whatsNew.version.${entry.version}'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  BWSectionLabel('Version ${entry.version}'),
                  for (final change in entry.changes) ...[
                    const SizedBox(height: BWMetrics.s2),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // drawn only: the screen reader reads the sentence
                        ExcludeSemantics(
                          child: Text('•', style: BWFont.body.copyWith(color: bw.textMuted)),
                        ),
                        const SizedBox(width: BWMetrics.s2),
                        Expanded(
                          child: Text(change, style: BWFont.body.copyWith(color: bw.text)),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          BWPrimaryButton(
            key: const ValueKey('whatsNew.done'),
            label: 'Continue',
            onPressed: () => unawaited(Navigator.of(context).maybePop()),
          ),
          // room under the button for the system's gesture bar
          SizedBox(height: MediaQuery.paddingOf(context).bottom),
        ],
      ),
    );
  }
}
