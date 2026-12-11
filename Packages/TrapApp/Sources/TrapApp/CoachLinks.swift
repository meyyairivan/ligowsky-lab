import Foundation
import Observation
import SwiftUI
import TrapCore
import TrapDesign

// Coach ↔ athlete links (Profile → Map athlete for a coach; the request pop-up and Coach access for an athlete).
// Searching other people's athletes and delivering a request to another phone need the LIGOWSKY server, so release 1
// draws the screens only, in Debug builds, over sample athletes; the server implementation of `CoachLinkService`
// comes in release 2 (docs/release-2/server-data-and-plans.md, "Coach and athlete links").

/// The screens are shown only in Debug builds until the server exists: App Review rejects features that cannot work
/// (guideline 2.1).
enum CoachLinks {
    #if DEBUG
    static let isShown = true
    #else
    static let isShown = false
    #endif
}

/// What a coach can find about an athlete before access: enough to pick the right person, nothing private.
public struct AthleteSummary: Identifiable, Equatable, Hashable, Sendable {
    public var id: String
    public var fullName: String
    public var nationalShooterID: String?
    public var issfID: String?
    public var country: String
    public var category: String?
    public var initials: String { Account.initials(of: fullName) }
    public var idLine: String {
        [nationalShooterID.map { "National \($0)" }, issfID.map { "ISSF \($0)" }].compactMap { $0 }.joined(separator: " · ")
    }
}

/// The coach as the athlete sees them in a request.
public struct CoachSummary: Identifiable, Equatable, Hashable, Sendable {
    public var id: String
    public var fullName: String
    /// "Certified · B · International · ISSF coach"
    public var credentials: String
    public var initials: String { Account.initials(of: fullName) }
}

public enum LinkStatus: String, Equatable, Sendable {
    case pending, accepted, rejected
    var title: String {
        switch self { case .pending: return "Pending"; case .accepted: return "Access given"; case .rejected: return "Declined" }
    }
    var status: BW.Status {
        switch self { case .pending: return BW.warning; case .accepted: return BW.success; case .rejected: return BW.danger }
    }
}

/// One request from a coach to an athlete.
public struct CoachLink: Identifiable, Equatable, Sendable {
    public var id: String
    public var coach: CoachSummary
    public var athlete: AthleteSummary
    public var status: LinkStatus
    public var requestedAt: Date
}

/// Search, request, answer, remove. A server-backed implementation replaces the sample one in release 2.
public protocol CoachLinkService: Sendable {
    /// Athletes whose name, national shooter ID or ISSF ID contains `query` (at least 2 characters).
    func search(_ query: String) async -> [AthleteSummary]
    func request(athlete: AthleteSummary, from coach: CoachSummary) async -> CoachLink
    func respond(to linkID: String, accept: Bool) async
    func remove(_ linkID: String) async
}

/// Sample athletes for the Debug screens and previews; nothing leaves the phone.
actor SampleCoachLinkService: CoachLinkService {
    static let athletes: [AthleteSummary] = [
        AthleteSummary(id: "a1", fullName: "Sm Yugan", nationalShooterID: "NRAI-0042", issfID: "SHMALEIND0101", country: "IN", category: "Junior men"),
        AthleteSummary(id: "a2", fullName: "Khalid Al Mansoori", nationalShooterID: "UAE-1187", issfID: "SHMALEUAE0303", country: "AE", category: "Men"),
        AthleteSummary(id: "a3", fullName: "Priya Raman", nationalShooterID: "NRAI-0311", issfID: nil, country: "IN", category: "Women"),
        AthleteSummary(id: "a4", fullName: "Pittu Kumar", nationalShooterID: "NRAI-0099", issfID: "SHMALEIND0207", country: "IN", category: "Youth"),
    ]

    func search(_ query: String) async -> [AthleteSummary] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard q.count >= 2 else { return [] }
        return Self.athletes.filter {
            $0.fullName.lowercased().contains(q) || ($0.nationalShooterID?.lowercased().contains(q) ?? false)
                || ($0.issfID?.lowercased().contains(q) ?? false)
        }
    }

    func request(athlete: AthleteSummary, from coach: CoachSummary) async -> CoachLink {
        CoachLink(id: UUID().uuidString, coach: coach, athlete: athlete, status: .pending, requestedAt: Date())
    }

    func respond(to linkID: String, accept: Bool) async {}
    func remove(_ linkID: String) async {}
}

/// The links for the signed-in person: as a coach (`sent`), as an athlete (`received`).
@MainActor
@Observable
final class CoachingModel {
    private(set) var sent: [CoachLink] = []
    private(set) var received: [CoachLink] = []
    private(set) var results: [AthleteSummary] = []
    @ObservationIgnored private let service: CoachLinkService

    init(service: CoachLinkService = SampleCoachLinkService(), received: [CoachLink] = []) {
        self.service = service
        self.received = received
    }

    /// The oldest request still waiting for the athlete's answer: the pop-up shows it.
    var waitingRequest: CoachLink? { received.first { $0.status == .pending } }

    func search(_ query: String) async {
        results = await service.search(query)
    }

    func isRequested(_ athlete: AthleteSummary) -> Bool { sent.contains { $0.athlete.id == athlete.id && $0.status != .rejected } }

    func request(_ athlete: AthleteSummary, from coach: CoachSummary) async {
        guard !isRequested(athlete) else { return }
        sent.insert(await service.request(athlete: athlete, from: coach), at: 0)
    }

    func respond(_ link: CoachLink, accept: Bool) async {
        await service.respond(to: link.id, accept: accept)
        guard let k = received.firstIndex(where: { $0.id == link.id }) else { return }
        received[k].status = accept ? .accepted : .rejected
    }

    func remove(_ link: CoachLink) async {
        await service.remove(link.id)
        sent.removeAll { $0.id == link.id }
        received.removeAll { $0.id == link.id }
    }

    /// Debug: what the coach's list looks like once athletes answer.
    func simulateAnswers() {
        for k in sent.indices where sent[k].status == .pending { sent[k].status = k.isMultiple(of: 2) ? .accepted : .rejected }
    }

    /// Demo (`-coachRequest`): a request waiting for the signed-in athlete.
    static func demoRequest(for athlete: Account) -> CoachLink {
        CoachLink(id: "demo-link",
                  coach: CoachSummary(id: "c1", fullName: "Arun Menon", credentials: "Certified · B · International · ISSF coach"),
                  athlete: AthleteSummary(id: athlete.id, fullName: athlete.fullName, nationalShooterID: athlete.nationalShooterID,
                                          issfID: athlete.issfID, country: athlete.country, category: athlete.shooterCategoryTitle),
                  status: .pending, requestedAt: Date())
    }
}

// MARK: Coach: Map athlete

/// Profile → Map athlete (coach): search athletes by name or ID, request access, follow the answers. An athlete who
/// accepts shows their details here.
@MainActor
struct MapAthleteCard: View {
    @Environment(AppModel.self) private var app
    @State private var query = ""
    @State private var open: String?

    var body: some View {
        let coaching = app.coaching
        VStack(alignment: .leading, spacing: BWMetrics.s3) {
            BWSectionLabel("Map athlete")
            LabeledField("Find an athlete") {
                HStack(spacing: BWMetrics.s2) {
                    Image(systemName: "magnifyingglass").foregroundStyle(BW.textMuted).accessibilityHidden(true)
                    TextField("Name, national ID or ISSF ID", text: $query)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .submitLabel(.search)
                        .accessibilityIdentifier("coach.search")
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(BW.textMuted) }
                            .accessibilityLabel("Clear search")
                    }
                }
            }
            .task(id: query) {
                try? await Task.sleep(for: .milliseconds(250))
                await coaching.search(query)
            }

            if query.trimmingCharacters(in: .whitespaces).count >= 2 {
                if coaching.results.isEmpty {
                    Text("No athlete found. Check the ID, or ask the athlete for their national or ISSF ID.")
                        .font(BWFont.secondary).foregroundStyle(BW.textSecondary)
                } else {
                    ForEach(coaching.results) { athlete in
                        SearchResultRow(athlete: athlete, requested: coaching.isRequested(athlete)) {
                            Task { await coaching.request(athlete, from: coachSummary) }
                        }
                    }
                }
            }

            if !coaching.sent.isEmpty {
                Divider().overlay(BW.border)
                Text("Your athletes").bwLabel()
                ForEach(coaching.sent) { link in
                    MappedAthleteRow(link: link, expanded: open == link.id) {
                        open = open == link.id ? nil : link.id
                    } remove: {
                        Task { await coaching.remove(link) }
                    }
                }
                #if DEBUG
                if coaching.sent.contains(where: { $0.status == .pending }) {
                    Button("Preview the athletes' answers") { coaching.simulateAnswers() }
                        .font(BWFont.secondary)
                }
                #endif
            }
            Text("The athlete gets a request and decides. Their details appear here only after they give access.")
                .font(BWFont.note).foregroundStyle(BW.textMuted)
        }
        .bwCard()
    }

    private var coachSummary: CoachSummary {
        let a = app.auth.account
        let parts: [String] = [a?.coachClass?.title, a?.coachCertification?.title, a?.coachGrade?.title,
                               a?.issfCoach == true ? "ISSF coach" : nil].compactMap { $0 }
        return CoachSummary(id: a?.id ?? "", fullName: a?.fullName ?? "Coach", credentials: parts.joined(separator: " · "))
    }
}

@MainActor
private struct SearchResultRow: View {
    let athlete: AthleteSummary
    let requested: Bool
    let request: () -> Void

    var body: some View {
        HStack(spacing: BWMetrics.s3) {
            AvatarView(photo: nil, initials: athlete.initials, size: 44).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(athlete.fullName).font(BWFont.body.weight(.semibold)).foregroundStyle(BW.text)
                Text([athlete.category, athlete.idLine].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(BWFont.note).foregroundStyle(BW.textSecondary)
            }
            Spacer(minLength: 0)
            if requested {
                BWPill("Requested", status: BW.neutral)
            } else {
                Button("Request", action: request)
                    .font(BWFont.secondary.weight(.semibold))
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel("Request access to \(athlete.fullName)")
            }
        }
        .accessibilityElement(children: .combine)
    }
}

@MainActor
private struct MappedAthleteRow: View {
    let link: CoachLink
    let expanded: Bool
    let toggle: () -> Void
    let remove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s2) {
            Button(action: toggle) {
                HStack(spacing: BWMetrics.s3) {
                    AvatarView(photo: nil, initials: link.athlete.initials, size: 44).accessibilityHidden(true)
                    Text(link.athlete.fullName).font(BWFont.body.weight(.semibold)).foregroundStyle(BW.text)
                    Spacer(minLength: 0)
                    BWPill(link.status.title, status: link.status.status, dot: true)
                    if link.status == .accepted {
                        Image(systemName: expanded ? "chevron.up" : "chevron.down").font(BWFont.note).foregroundStyle(BW.textMuted)
                    }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(link.status != .accepted)

            if expanded && link.status == .accepted {
                VStack(alignment: .leading, spacing: BWMetrics.s1) {
                    detail("Category", link.athlete.category)
                    detail("National ID", link.athlete.nationalShooterID)
                    detail("ISSF ID", link.athlete.issfID)
                    detail("Country", Locale.current.localizedString(forRegionCode: link.athlete.country))
                    Text("Rounds and scores appear here once they sync (release 2).")
                        .font(BWFont.note).foregroundStyle(BW.textMuted)
                }
                .padding(BWMetrics.s3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(BW.surfaceAlt, in: RoundedRectangle(cornerRadius: BWMetrics.radiusMD))
            }
        }
        .contextMenu { Button("Remove athlete", role: .destructive, action: remove) }
    }

    private func detail(_ label: String, _ value: String?) -> some View {
        HStack {
            Text(label).font(BWFont.secondary).foregroundStyle(BW.textSecondary)
            Spacer()
            Text(value ?? "–").font(BWFont.secondary).foregroundStyle(BW.text)
        }
    }
}

// MARK: Athlete: the request and Coach access

/// The pop-up an athlete gets when a coach asks for access: who, what they will see, Accept or Decline.
@MainActor
struct CoachRequestSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let link: CoachLink

    var body: some View {
        VStack(spacing: BWMetrics.s4) {
            AvatarView(photo: nil, initials: link.coach.initials, size: 72)
                .accessibilityHidden(true)
                .padding(.top, BWMetrics.s4)
            VStack(spacing: BWMetrics.s1) {
                Text("Coach request").bwLabel()
                Text(link.coach.fullName).bwDisplay(.title).foregroundStyle(BW.text).multilineTextAlignment(.center)
                if !link.coach.credentials.isEmpty {
                    Text(link.coach.credentials).font(BWFont.secondary).foregroundStyle(BW.textSecondary)
                        .multilineTextAlignment(.center)
                }
            }
            VStack(alignment: .leading, spacing: BWMetrics.s2) {
                Text("wants to follow your training. If you accept, they will see:")
                    .font(BWFont.body).foregroundStyle(BW.text)
                bullet("person.text.rectangle", "Your name, category, national and ISSF ID")
                bullet("chart.bar", "Your rounds, scores and times")
                bullet("lock", "Not your arms license or weapon serial number")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .bwCard()
            Spacer(minLength: 0)
            Button {
                Task { await app.coaching.respond(link, accept: true); dismiss() }
            } label: { Text("Accept").frame(maxWidth: .infinity) }
                .buttonStyle(.bwPrimary)
                .accessibilityIdentifier("coachRequest.accept")
            Button {
                Task { await app.coaching.respond(link, accept: false); dismiss() }
            } label: { Text("Decline").frame(maxWidth: .infinity) }
                .buttonStyle(.bwSecondary)
                .accessibilityIdentifier("coachRequest.decline")
            Text("You can remove a coach at any time in Settings → Account → Profile.")
                .font(BWFont.note).foregroundStyle(BW.textMuted).multilineTextAlignment(.center)
        }
        .padding(BWMetrics.gutter)
        .background(BW.surface)
        .presentationDetents([.large])
        .interactiveDismissDisabled()
    }

    private func bullet(_ symbol: String, _ text: String) -> some View {
        Label { Text(text).font(BWFont.secondary).foregroundStyle(BW.text) } icon: {
            Image(systemName: symbol).foregroundStyle(BW.tint)
        }
    }
}

/// Profile → Coach access (athlete): who can see their details, with Remove.
@MainActor
struct CoachAccessCard: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let links = app.coaching.received.filter { $0.status != .rejected }
        VStack(alignment: .leading, spacing: BWMetrics.s3) {
            BWSectionLabel("Coach access")
            if links.isEmpty {
                Text("No coach can see your details. A coach asks for access by your national or ISSF ID; you decide.")
                    .font(BWFont.secondary).foregroundStyle(BW.textSecondary)
            } else {
                ForEach(links) { link in
                    HStack(spacing: BWMetrics.s3) {
                        AvatarView(photo: nil, initials: link.coach.initials, size: 44).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(link.coach.fullName).font(BWFont.body.weight(.semibold)).foregroundStyle(BW.text)
                            if !link.coach.credentials.isEmpty {
                                Text(link.coach.credentials).font(BWFont.note).foregroundStyle(BW.textSecondary)
                            }
                        }
                        Spacer(minLength: 0)
                        if link.status == .pending {
                            BWPill("Waiting", status: BW.warning, dot: true)
                        } else {
                            Button("Remove", role: .destructive) { Task { await app.coaching.remove(link) } }
                                .font(BWFont.secondary.weight(.semibold))
                                .frame(minWidth: 44, minHeight: 44)
                        }
                    }
                }
            }
        }
        .bwCard()
    }
}
