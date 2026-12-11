import SwiftUI
import TrapDesign

// Phase P2 (ADR-022): the "What's new" page. The text is `WhatsNew.entries`, built into the app; the page asks nothing
// and fetches nothing. It opens over the shell once after a version change (`AppShell`) and from Settings → About at
// any time. Port of ligowsky_flutter/app/lib/screens/whats_new_screen.dart.

/// Every version with its changes, newest first, and one button that closes the page.
@MainActor
struct WhatsNewScreen: View {
    /// The versions shown, newest first.
    var entries: [WhatsNewEntry] = WhatsNew.entries
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BWMetrics.s4) {
                    ForEach(entries, id: \.version) { entry in
                        VStack(alignment: .leading, spacing: BWMetrics.s2) {
                            BWSectionLabel("Version \(entry.version)")
                            ForEach(entry.changes, id: \.self) { change in
                                HStack(alignment: .firstTextBaseline, spacing: BWMetrics.s2) {
                                    Text("•").foregroundStyle(BW.textMuted).accessibilityHidden(true)
                                    Text(change).foregroundStyle(BW.text)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .font(BWFont.body)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .bwCard()
                        .accessibilityIdentifier("whatsNew.version.\(entry.version)")
                    }
                    Button { dismiss() } label: {
                        Text("Continue").frame(maxWidth: .infinity, minHeight: BWMetrics.actionHeight)
                    }
                    .buttonStyle(.bwPrimary)
                    .accessibilityIdentifier("whatsNew.done")
                }
                .padding(BWMetrics.gutter)
            }
            .background(BW.surface)
            .navigationTitle("What's new")
        }
    }
}
