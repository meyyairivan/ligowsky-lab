import PhotosUI
import SwiftUI
import TrapCore
import TrapDesign

// Splash, Sign in, Create account and Forgot password (LIGOWSKY Phase 1, screens 01–03), drawn with TrapDesign.

/// Shows the app once someone is signed in; the splash while the last session reopens; Sign in otherwise.
/// Not in the app's tree: the app opens on Home (ADR-021) and the account is optional, in `AccountFlow` (ADR-032).
/// Debug demo runs put it in front for screenshots (`TrapAppRoot.showsGate`).
@MainActor
struct AuthGate<Content: View>: View {
    @Environment(AppModel.self) private var app
    @ViewBuilder var content: Content

    var body: some View {
        Group {
            switch app.auth.state {
            case .restoring: SplashView().task { await app.auth.restore() }
            case .signedOut: NavigationStack { SignInScreen() }
            case .signedIn:
                if app.auth.profileFirst {
                    NavigationStack { ProfileScreen(firstRun: true) }
                } else {
                    content
                        // a coach's request reaches the athlete wherever they are in the app
                        .sheet(item: Binding(get: { CoachLinks.isShown ? app.coaching.waitingRequest : nil }, set: { _ in })) {
                            CoachRequestSheet(link: $0)
                        }
                }
            }
        }
        .animation(BWMotion.standard, value: app.auth.state)
    }
}

/// Settings → Account → "Sign in or create account" (ADR-032): Sign in, with Create account behind it and
/// "Continue without an account" to leave; after either succeeds, the Profile page, then back to Settings.
/// Full screen over the shell; the app never opens on it.
@MainActor
struct AccountFlow: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if app.auth.account != nil, app.auth.profileFirst {
                NavigationStack { ProfileScreen(firstRun: true) }
            } else {
                NavigationStack { SignInScreen(leave: { dismiss() }) }
            }
        }
        .animation(BWMotion.standard, value: app.auth.account)
        // Save and continue or Skip for now on the Profile page ends the flow
        .onChange(of: app.auth.profileFirst) { _, first in
            if !first, app.auth.account != nil { dismiss() }
        }
    }
}

/// The Athlete | Coach switch and the invitation code on the Profile page. A coach code can only be approved by the
/// server, so until release 2 "Coach pending" would never end: hidden from Release builds (guideline 2.1), where
/// every account is an athlete account.
enum RoleChoice {
    #if DEBUG
    static let isShown = true
    #else
    static let isShown = false
    #endif
}

/// Screen 01: the mark, the name and a spinner while the session reopens. No controls.
@MainActor
struct SplashView: View {
    var body: some View {
        VStack(spacing: BWMetrics.s4) {
            BrandMark(width: 280)
            ProgressView().tint(BW.tint)
        }
        .padding(.horizontal, BWMetrics.s4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(BW.surface)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(AppConstants.displayName), loading")
    }
}

/// The LIGOWSKY logo (name and tagline included), at most `width` wide, on a transparent ground. The asset has a dark
/// appearance variant whose grey tagline and reticle are light (Tools/brand/make_transparent.swift).
@MainActor
struct BrandMark: View {
    var width: CGFloat = 320
    var body: some View {
        Image("LigowskyLogo", bundle: .module)
            .resizable()
            .scaledToFit()
            .frame(maxWidth: width)
            .accessibilityElement()
            .accessibilityLabel(AppConstants.displayName)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Sign in with Apple and Google: the screen only, for review. Signing in with them needs the server and Google's
/// sign-in library, so the real flow comes in release 2 (docs/release-2/server-accounts-otp.md). Hidden from Release
/// builds, because App Review rejects buttons that do nothing (guideline 2.1).
enum SocialSignIn {
    #if DEBUG
    static let isShown = true
    #else
    static let isShown = false
    #endif
}

/// "or", then Continue with Apple and Continue with Google. A tap says the option comes later; nothing is sent.
@MainActor
struct SocialSignInButtons: View {
    @State private var note: String?

    var body: some View {
        VStack(spacing: BWMetrics.s3) {
            HStack(spacing: BWMetrics.s3) {
                Rectangle().fill(BW.border).frame(height: BWMetrics.rule)
                Text("or").font(BWFont.secondary).foregroundStyle(BW.textSecondary)
                Rectangle().fill(BW.border).frame(height: BWMetrics.rule)
            }
            .accessibilityHidden(true)
            button("Continue with Apple", id: "signin.apple") { Image(systemName: "apple.logo") }
            button("Continue with Google", id: "signin.google") {
                // Google's four-colour G, kept in its own colours as Google's branding asks
                Image("GoogleG", bundle: .module).resizable().scaledToFit().frame(width: 18, height: 18)
            }
            MessageLine(note: note)
        }
    }

    private func button(_ title: String, id: String, @ViewBuilder icon: () -> some View) -> some View {
        Button {
            note = "\(title.replacingOccurrences(of: "Continue with ", with: "Sign in with ")) is not available."
        } label: {
            HStack(spacing: BWMetrics.s2) {
                icon().accessibilityHidden(true)
                Text(title)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bwSecondary)
        .accessibilityIdentifier(id)
    }
}

/// The page every auth screen sits on: centred column on iPad, gutter on iPhone.
@MainActor
private struct AuthPage<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BWMetrics.s4) { content }
                .padding(BWMetrics.gutter)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(BW.surface)
    }
}

// MARK: Sign in

/// Screen 02.
@MainActor
struct SignInScreen: View {
    /// Set in the account flow: "Continue without an account" calls it. Nil behind the demo gate, which has no way out.
    var leave: (() -> Void)?
    @Environment(AppModel.self) private var app
    @State private var email = ""
    @State private var password = ""
    @State private var error: DisplayError?
    @State private var legal: LegalDocument?
    @State private var forgot = false
    @FocusState private var focus: Field?
    private enum Field { case email, password }

    var body: some View {
        AuthPage {
            BrandMark()
                .frame(maxWidth: .infinity)
            .padding(.top, BWMetrics.s8)
            .padding(.bottom, BWMetrics.s2)

            VStack(alignment: .leading, spacing: BWMetrics.s3) {
                LabeledField("Email") {
                    TextField("name@example.com", text: $email)
                        .textContentType(.username).keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .focused($focus, equals: .email).submitLabel(.next)
                        .onSubmit { focus = .password }
                        .accessibilityIdentifier("signin.email")
                }
                LabeledField("Password") {
                    PasswordField(placeholder: "Password", text: $password, content: .password)
                        .focused($focus, equals: .password).submitLabel(.go)
                        .onSubmit(submit)
                        .accessibilityIdentifier("signin.password")
                }
                MessageLine(error: error)
                Button(action: submit) { BusyLabel(title: "Sign in", busy: app.auth.busy) }
                .buttonStyle(.bwPrimary)
                .disabled(app.auth.busy)
                .accessibilityIdentifier("signin.submit")
                Button("Forgot password?") { forgot = true }
                    .font(BWFont.secondary.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: BWMetrics.actionHeight)
            }
            .bwCard()

            if SocialSignIn.isShown { SocialSignInButtons() }

            VStack(spacing: BWMetrics.s3) {
                NavigationLink {
                    CreateAccountScreen()
                } label: {
                    Text("Create account").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bwSecondary)
                .accessibilityIdentifier("signin.create")
                if let leave {
                    Button("Continue without an account", action: leave)
                        .font(BWFont.secondary.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: BWMetrics.actionHeight)
                        .accessibilityIdentifier("signin.guest")
                }
            }
            .frame(maxWidth: .infinity)

            LocalOnlyNote()
            LegalLinks(legal: $legal)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $legal) { LegalSheet(document: $0) }
        .sheet(isPresented: $forgot) { ForgotPasswordSheet(email: email) }
    }

    private func submit() {
        focus = nil
        Task { error = await app.auth.signIn(email: email, password: password) }
    }
}

/// A full-width primary button label with a spinner while the request runs.
@MainActor
private struct BusyLabel: View {
    let title: String
    let busy: Bool
    var body: some View {
        HStack(spacing: BWMetrics.s2) {
            if busy { ProgressView().tint(BW.onAccent) }
            Text(title)
        }
        .frame(maxWidth: .infinity)
    }
}

/// A secure field with a show / hide eye; 44 pt tap target on the eye.
@MainActor
struct PasswordField: View {
    let placeholder: String
    @Binding var text: String
    var content: UITextContentType = .password
    @State private var shown = false

    var body: some View {
        HStack(spacing: BWMetrics.s2) {
            Group {
                if shown { TextField(placeholder, text: $text) } else { SecureField(placeholder, text: $text) }
            }
            .textContentType(content)
            .textInputAutocapitalization(.never).autocorrectionDisabled()
            Button { shown.toggle() } label: {
                Image(systemName: shown ? "eye.slash" : "eye").foregroundStyle(BW.textMuted)
                    .frame(width: BWMetrics.iconButton, height: BWMetrics.iconButton)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(shown ? "Hide password" : "Show password")
        }
    }
}

/// Says where the account lives while there is no server.
@MainActor
private struct LocalOnlyNote: View {
    var body: some View {
        Label {
            Text("Your account stays on this device. Nothing is sent to a server.")
        } icon: {
            // a filled lock in the tint at body size: the outlined phone-with-lock in the muted note colour was too
            // faint to see (owner, 11 Dec 2026)
            Image(systemName: "lock.fill").font(BWFont.body).foregroundStyle(BW.tint)
        }
        .font(BWFont.note).foregroundStyle(BW.textMuted)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

@MainActor
private struct LegalLinks: View {
    @Binding var legal: LegalDocument?
    var body: some View {
        // three links side by side where they fit; one under the other on a narrow phone or at large text sizes
        ViewThatFits(in: .horizontal) {
            HStack(spacing: BWMetrics.s4) { links }
            VStack(spacing: BWMetrics.s2) { links }
        }
        .font(BWFont.note.weight(.semibold))
        .frame(maxWidth: .infinity, minHeight: BWMetrics.actionHeight)
    }

    @ViewBuilder private var links: some View {
        Button("Privacy policy") { legal = .privacy }
        Button("Terms of service") { legal = .terms }
        Button("Disclaimer") { legal = .disclaimer }
            .accessibilityIdentifier("legal.disclaimer")
    }
}

// MARK: Create account

/// Screen 03.
@MainActor
struct CreateAccountScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var form = Registration()
    @State private var error: DisplayError?
    @State private var legal: LegalDocument?

    var body: some View {
        AuthPage {
            VStack(alignment: .leading, spacing: BWMetrics.s1) {
                Text("Create account").bwDisplay(.title).foregroundStyle(BW.text)
                Text("Fields marked * are required.").font(BWFont.secondary).foregroundStyle(BW.textSecondary)
            }

            VStack(alignment: .leading, spacing: BWMetrics.s3) {
                BWSectionLabel("Your details")
                LabeledField("Full name *") {
                    TextField("First and last name", text: $form.fullName)
                        .textContentType(.name).textInputAutocapitalization(.words)
                        .accessibilityIdentifier("register.name")
                }
                LabeledField("Email *") {
                    TextField("name@example.com", text: $form.email)
                        .textContentType(.emailAddress).keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .accessibilityIdentifier("register.email")
                }
                LabeledField("Mobile number") {
                    TextField("+91 98765 43210", text: $form.mobile)
                        .textContentType(.telephoneNumber).keyboardType(.phonePad)
                }
                Text("With the country code.")
                    .font(BWFont.note).foregroundStyle(BW.textMuted)
            }
            .bwCard()

            VStack(alignment: .leading, spacing: BWMetrics.s3) {
                BWSectionLabel("Password")
                LabeledField("Password *") {
                    PasswordField(placeholder: "At least \(AuthRules.minimumPasswordLength) characters", text: $form.password, content: .newPassword)
                        .accessibilityIdentifier("register.password")
                }
                LabeledField("Confirm password *") {
                    PasswordField(placeholder: "Type it again", text: $form.confirmPassword, content: .newPassword)
                        .accessibilityIdentifier("register.confirm")
                }
                Text("At least \(AuthRules.minimumPasswordLength) characters, with a letter and a number.")
                    .font(BWFont.note).foregroundStyle(BW.textMuted)
            }
            .bwCard()

            VStack(alignment: .leading, spacing: BWMetrics.s3) {
                Toggle(isOn: $form.acceptedTerms) {
                    Text("I accept the Terms of service and the Privacy policy. *").font(BWFont.secondary)
                }
                .tint(BW.accentFill)
                .accessibilityIdentifier("register.terms")
                LegalLinks(legal: $legal)
            }
            .bwCard()

            MessageLine(error: error)
            Button(action: submit) { BusyLabel(title: "Create account", busy: app.auth.busy) }
            .buttonStyle(.bwPrimary)
            .disabled(app.auth.busy)
            .accessibilityIdentifier("register.submit")
            Button("Back to sign in") { dismiss() }
                .font(BWFont.secondary.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: BWMetrics.actionHeight)
            LocalOnlyNote()
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $legal) { LegalSheet(document: $0) }
    }

    private func submit() {
        if let first = AuthRules.issues(form).first {
            error = DisplayError(any: first)
            return
        }
        Task { error = await app.auth.register(form) }
    }
}

/// Countries for the picker: two-letter ISO regions, by name in the phone's language.
enum Countries {
    struct Entry { let code: String, name: String }
    static let all: [Entry] = Locale.Region.isoRegions
        .map(\.identifier)
        .filter { $0.count == 2 && $0.allSatisfy(\.isLetter) }
        .compactMap { code in Locale.current.localizedString(forRegionCode: code).map { Entry(code: code, name: $0) } }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
}

// MARK: Forgot password

/// With no server there is no reset email. The sign-in can be removed from this device so a new account can be made;
/// rounds stay.
@MainActor
private struct ForgotPasswordSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State var email: String
    @State private var error: DisplayError?
    @State private var done = false

    var body: some View {
        NavigationStack {
            AuthPage {
                Text("Reset your sign-in").bwDisplay(.title2).foregroundStyle(BW.text)
                Text("\(AppConstants.displayName) has no server, so there is no reset email. You can remove the sign-in for this email from this device and create the account again. Your rounds, settings and recordings stay.")
                    .font(BWFont.secondary).foregroundStyle(BW.textSecondary)
                LabeledField("Email") {
                    TextField("name@example.com", text: $email)
                        .textContentType(.username).keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                if done {
                    Text("The sign-in was removed. Create the account again to continue.")
                        .font(BWFont.secondary).foregroundStyle(BW.success.foreground)
                        .padding(BWMetrics.s3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(BW.success.background, in: RoundedRectangle(cornerRadius: BWMetrics.radiusMD))
                }
                MessageLine(error: error)
                if done {
                    Button("Done") { dismiss() }.buttonStyle(.bwPrimary)
                } else {
                    Button("Reset on this device") {
                        Task {
                            error = await app.auth.resetOnDevice(email: email)
                            done = error == nil
                        }
                    }
                    .buttonStyle(.bwDestructive)
                    .disabled(AuthRules.cleanEmail(email).isEmpty)
                }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: Legal

enum LegalDocument: String, Identifiable {
    case privacy, terms, disclaimer
    var id: String { rawValue }
    var title: String {
        switch self {
        case .privacy: return "Privacy policy"
        case .terms: return "Terms of service"
        case .disclaimer: return "Disclaimer"
        }
    }
    /// The page in parts. Only the disclaimer has headings; the other two are one part without one.
    var sections: [LegalSection] {
        self == .disclaimer ? Disclaimer.sections : [LegalSection(title: nil, paragraphs: paragraphs)]
    }
    var paragraphs: [String] {
        switch self {
        case .disclaimer:
            return Disclaimer.sections.flatMap(\.paragraphs)
        case .privacy:
            return [
                "\(AppConstants.displayName) keeps everything on your iPhone or iPad. There is no server, no analytics and no advertising. Nothing you enter is sent to us or to anyone else.",
                "No account is needed. The app opens without one, and a name and photo for your scorecard are optional (Settings → Profile).",
                "Account (optional): your name, email and mobile number are stored on this device only. Your password is never stored; only a salted hash is kept in the device Keychain, which is not synced or backed up to other devices.",
                "Athlete details (all optional, with an account): country, date of birth, shooter category, national shooter ID, ISSF ID, arms license number and type, weapon type, make, model and manufacturing details (which may include a serial number). They are stored on this device only and are never uploaded.",
                "Rounds and settings stay on the device and leave it only when you share or export a file yourself. The app does not save audio.",
                "Microphone: used only while the shot timer runs. Location: used only for the optional weather fill; the rounded position is sent once to Open-Meteo and not stored.",
                "Deleting: Settings → Account → Delete account removes the account and its details from this device. Settings → Erase all data removes everything the app has stored. Deleting the app does the same.",
                "Questions: ligowskylab@meyyairivan.com"
            ]
        case .terms:
            return [
                "\(AppConstants.displayName) is a training tool for Olympic Trap. Scores and times recorded in the app are not official results.",
                "You are responsible for the safe handling of firearms and for following the rules of your range and federation.",
                "Your data stays on your device. You can export or delete it at any time.",
                "Termination: you may stop using the app at any time by deleting your account, erasing the data or deleting the app. There is no fee or notice period, because nothing is sold. Your rounds and account are kept on your device, so there is no data for us to return. We may modify, suspend or discontinue the app or any feature as the platform develops (Disclaimer, section 6). The Disclaimer, including its acknowledgement, continues to apply to your earlier use of the app.",
                "Questions: ligowskylab@meyyairivan.com"
            ]
        }
    }
}

/// A legal page in a sheet. Also opened from Settings → About (the disclaimer), so it is not private to this file.
@MainActor
struct LegalSheet: View {
    let document: LegalDocument
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            AuthPage {
                ForEach(Array(document.sections.enumerated()), id: \.offset) { _, section in
                    if let title = section.title {
                        Text(title).font(BWFont.subheading).foregroundStyle(BW.text)
                            .padding(.top, BWMetrics.s2)
                            .accessibilityAddTraits(.isHeader)
                    }
                    ForEach(section.paragraphs, id: \.self) { p in
                        Text(p).font(BWFont.body).foregroundStyle(BW.text)
                    }
                }
            }
            .navigationTitle(document.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

// MARK: Profile

/// The Profile page: photo, greeting, name and role on top, then Role and Your details. Opens first after Sign in or
/// Create account (`firstRun`), and from Settings → Account → Profile. Everything on it is optional; Skip goes to Home.
@MainActor
struct ProfileScreen: View {
    var firstRun = false
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var details = RoleDetails()
    @State private var error: DisplayError?
    @State private var photo: UIImage?
    @State private var picked: PhotosPickerItem?

    var body: some View {
        ScreenScroll(title: "Profile") {
            profileCard
            if let error { MessageLine(error: error) }

            if RoleChoice.isShown {
                VStack(alignment: .leading, spacing: BWMetrics.s3) {
                    BWSectionLabel("Role")
                    Picker("Role", selection: $details.wantsCoachRole) {
                        Text("Athlete").tag(false)
                        Text("Coach").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("role.picker")
                    LabeledField(details.wantsCoachRole ? "Invitation code *" : "Invitation code") {
                        TextField("From your club or organisation", text: $details.invitationCode)
                            .textInputAutocapitalization(.characters).autocorrectionDisabled()
                            .accessibilityIdentifier("role.code")
                    }
                    Text(details.wantsCoachRole
                         ? "Coach access starts once your organisation approves the code. Until then the account works as an athlete account."
                         : "Optional. Links you to a club or coach once approved.")
                        .font(BWFont.note).foregroundStyle(BW.textMuted)
                }
                .bwCard()
            }

            if details.wantsCoachRole {
                VStack(alignment: .leading, spacing: BWMetrics.s3) {
                    BWSectionLabel("Coach details")
                    LabeledField("Coach class") {
                        FieldPicker("Coach class", selection: $details.coachClass,
                                    options: [(nil, "Not set")] + CoachClass.allCases.map { (Optional($0), $0.title) })
                            .accessibilityIdentifier("coach.class")
                    }
                    if details.coachClass == .certified {
                        LabeledField("Certification") {
                            FieldPicker("Certification", selection: $details.coachCertification,
                                        options: [(nil, "Not set")] + CoachCertification.allCases.map { (Optional($0), $0.title) })
                                .accessibilityIdentifier("coach.certification")
                        }
                    }
                    LabeledField("Grade") {
                        FieldPicker("Grade", selection: $details.coachGrade,
                                    options: [(nil, "Not set")] + CoachGrade.allCases.map { (Optional($0), $0.title) })
                            .accessibilityIdentifier("coach.grade")
                    }
                    LabeledField("ISSF Coach") {
                        FieldPicker("ISSF Coach", selection: $details.issfCoach,
                                    options: [(nil, "Not set"), (true, "Yes"), (false, "No")])
                            .accessibilityIdentifier("coach.issf")
                    }
                    Text("Optional. Certification applies to certified coaches only.")
                        .font(BWFont.note).foregroundStyle(BW.textMuted)
                }
                .bwCard()
                .transition(.opacity)

                if CoachLinks.isShown { MapAthleteCard().transition(.opacity) }
            }

            if !details.wantsCoachRole {
                VStack(alignment: .leading, spacing: BWMetrics.s3) {
                    BWSectionLabel("Athlete details")
                    LabeledField("Shooter category") {
                        FieldPicker("Shooter category", selection: $details.shooterCategory,
                                    options: [(nil, "Not set")] + ShooterCategory.allCases.map { (Optional($0), $0.title) })
                            .accessibilityIdentifier("athlete.category")
                    }
                    if details.shooterCategory == .other {
                        LabeledField("Category name *") {
                            TextField("For example Para, Masters, Ladies", text: $details.shooterCategoryOther)
                                .textInputAutocapitalization(.words)
                                .accessibilityIdentifier("athlete.categoryOther")
                        }
                    }
                    LabeledField("Shooter ID (National)") {
                        TextField("From your national federation", text: $details.nationalShooterID)
                            .textInputAutocapitalization(.characters).autocorrectionDisabled()
                            .accessibilityIdentifier("athlete.nationalID")
                    }
                    LabeledField("ISSF ID") {
                        TextField("From your ISSF athlete profile", text: $details.issfID)
                            .textInputAutocapitalization(.characters).autocorrectionDisabled()
                            .accessibilityIdentifier("athlete.issfID")
                    }
                    Text("Optional. Used for competition entries and results.")
                        .font(BWFont.note).foregroundStyle(BW.textMuted)
                }
                .bwCard()
                .transition(.opacity)

                VStack(alignment: .leading, spacing: BWMetrics.s3) {
                    BWSectionLabel("Arms License details")
                    LabeledField("Arms License no") {
                        TextField("As printed on the license", text: $details.armsLicenseNumber)
                            .textInputAutocapitalization(.characters).autocorrectionDisabled()
                            .accessibilityIdentifier("license.number")
                    }
                    LabeledField("Type") {
                        TextField("For example Sports, Target shooting", text: $details.armsLicenseType)
                            .textInputAutocapitalization(.words)
                            .accessibilityIdentifier("license.type")
                    }
                    Text("Optional. Kept on this device only.")
                        .font(BWFont.note).foregroundStyle(BW.textMuted)
                }
                .bwCard()
                .transition(.opacity)

                VStack(alignment: .leading, spacing: BWMetrics.s3) {
                    BWSectionLabel("Weapon details")
                    LabeledField("Type") {
                        TextField("For example Over-and-under shotgun", text: $details.weaponType)
                            .textInputAutocapitalization(.sentences)
                            .accessibilityIdentifier("weapon.type")
                    }
                    LabeledField("Model") {
                        TextField("For example MX8", text: $details.weaponModel)
                            .autocorrectionDisabled()
                            .accessibilityIdentifier("weapon.model")
                    }
                    LabeledField("Make") {
                        TextField("For example Perazzi", text: $details.weaponMake)
                            .textInputAutocapitalization(.words).autocorrectionDisabled()
                            .accessibilityIdentifier("weapon.make")
                    }
                    LabeledField("Mfg Details") {
                        TextField("Year, serial number, country", text: $details.weaponMfgDetails, axis: .vertical)
                            .lineLimit(1...3)
                            .accessibilityIdentifier("weapon.mfg")
                    }
                    Text("Optional. Kept on this device only.")
                        .font(BWFont.note).foregroundStyle(BW.textMuted)
                }
                .bwCard()
                .transition(.opacity)

                if CoachLinks.isShown { CoachAccessCard().transition(.opacity) }
            }

            VStack(alignment: .leading, spacing: BWMetrics.s3) {
                BWSectionLabel("Your details")
                LabeledField("Country") {
                    FieldPicker("Country", selection: $details.country,
                                options: [("", "Not set")] + Countries.all.map { ($0.code, $0.name) })
                        .accessibilityIdentifier("role.country")
                }
                LabeledField("Date of birth") {
                    if let dob = details.dateOfBirth {
                        HStack {
                            DatePicker("Date of birth", selection: Binding(get: { dob }, set: { details.dateOfBirth = $0 }),
                                       in: ...Date(), displayedComponents: .date)
                                .labelsHidden()
                            Spacer()
                            Button("Clear") { details.dateOfBirth = nil }.font(BWFont.secondary)
                        }
                    } else {
                        Button("Add date of birth") {
                            details.dateOfBirth = Calendar.current.date(byAdding: .year, value: -25, to: Date())
                        }
                        .font(BWFont.body)
                    }
                }
                Text("Used for age categories and safeguarding. You must be \(AuthRules.minimumAge) or older.")
                    .font(BWFont.note).foregroundStyle(BW.textMuted)
            }
            .bwCard()

            Button(action: save) { BusyLabel(title: firstRun ? "Save and continue" : "Save", busy: app.auth.busy) }
                .buttonStyle(.bwPrimary)
                .disabled(app.auth.busy)
                .accessibilityIdentifier("profile.save")
            if firstRun {
                Button { app.auth.finishProfile() } label: { Text("Skip for now").frame(maxWidth: .infinity) }
                    .buttonStyle(.bwSecondary)
                    .accessibilityIdentifier("profile.skip")
                Text("Everything here is optional. You can change it later in Settings → Account → Profile.")
                    .font(BWFont.note).foregroundStyle(BW.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .onAppear {
            if let a = app.auth.account { details = RoleDetails.forProfilePage(a, roleChoice: RoleChoice.isShown) }
            // one photo for the app: the one Home and Settings → Profile show (ADR-021)
            photo = app.profilePhoto
        }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task {
                do {
                    guard let data = try await item.loadTransferable(type: Data.self) else { throw ProfilePhoto.Problem.notAnImage }
                    photo = try ProfilePhoto.save(data, for: ProfilePhoto.profileID, in: app.photoFolder)
                    error = nil
                    app.profileChanged()
                } catch {
                    self.error = DisplayError(any: error, fallback: ProfilePhoto.Problem.notAnImage.message)
                }
                picked = nil
            }
        }
    }

    /// The Home identity card with the photo in place of the initials; tap the photo to choose one.
    private var profileCard: some View {
        let account = app.auth.account
        let current = photo
        let initials = account?.initials ?? "?"
        return HStack(alignment: .center, spacing: BWMetrics.s4) {
            PhotosPicker(selection: $picked, matching: .images, photoLibrary: .shared()) {
                AvatarView(photo: current, initials: initials, size: 88)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: current == nil ? "camera.fill" : "pencil")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(BW.onAccent)
                            .frame(width: 30, height: 30)
                            .background(BW.accentFill, in: Circle())
                            .overlay(Circle().strokeBorder(BW.surface, lineWidth: BWMetrics.rule))
                    }
                    .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(photo == nil ? "Add a profile photo" : "Change the profile photo")
            .accessibilityIdentifier("profile.photo")
            .contextMenu {
                if photo != nil {
                    Button("Remove photo", role: .destructive) {
                        ProfilePhoto.remove(for: ProfilePhoto.profileID, in: app.photoFolder)
                        photo = nil
                        app.profileChanged()
                    }
                }
            }
            VStack(alignment: .leading, spacing: BWMetrics.s1) {
                Text(IdentityCard.greeting()).font(BWFont.secondary).foregroundStyle(BW.textSecondary)
                Text(account?.firstName ?? "Shooter").bwDisplay(.title).foregroundStyle(BW.text)
                    .lineLimit(1).minimumScaleFactor(0.6)
                HStack(spacing: BWMetrics.s2) {
                    if let account {
                        BWPill(account.role.title, status: BW.accentStatus, uppercase: true)
                    }
                    if RoleChoice.isShown, let r = account?.requestedRole {
                        BWPill("\(r.title) pending", status: BW.warning, dot: true)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .bwCard()
    }

    private func save() {
        if let first = AuthRules.issues(details).first {
            error = DisplayError(any: first)
            return
        }
        Task {
            error = await app.auth.updateRole(details)
            guard error == nil else { return }
            // Weapon make and model become the Gun that fills new rounds (Settings → Shooter); demo mode writes nothing
            if let gun = app.auth.account?.gunLine, !DemoMode.isOn {
                app.update { $0.profile.weapon = gun }
            }
            if firstRun { app.auth.finishProfile() } else { dismiss() }
        }
    }
}
