import CommonCrypto
import Foundation
import Observation
import TrapCore
import TrapPlatform

// Sign-in and accounts (LIGOWSKY Phase 1, screens 02 and 03). There is no server, so `DeviceAuthService` keeps
// accounts on this device only: a salted PBKDF2 hash in the Keychain, never the password, never synced. A server
// implementation of `AuthService` replaces it later without touching the screens (CLAUDE.md rule 3, ADR-018).

// Since ADR-021 (26 Nov 2026) sign-in is not required and nothing in the shipped app signs anyone in: this code is kept
// for the server `AuthService`. The app itself uses two things of it: an install that had an account keeps its name as
// the profile (`AppModel.adoptAccount`), and Settings → Erase all data removes the stored records (`removeAll`).

// MARK: Account

/// What a person may do in the app. Nobody can give themselves a role above athlete: a coach role needs an invitation
/// code that an organisation approves, and the administrator role is never offered.
public enum AccountRole: String, Codable, CaseIterable, Sendable {
    case athlete, coach, administrator
    public var title: String {
        switch self { case .athlete: return "Athlete"; case .coach: return "Coach"; case .administrator: return "Administrator" }
    }
}

/// The athlete's competition category (Profile page → Athlete details). ISSF shotgun categories plus the common national
/// ones; the stored value is the raw string, so the list can grow without breaking saved accounts.
public enum ShooterCategory: String, Codable, CaseIterable, Sendable {
    case men, women, juniorMen, juniorWomen, youth, veteran
    /// Any other category; its name is typed by the shooter (`Account.shooterCategoryOther`).
    case other
    public var title: String {
        switch self {
        case .men: return "Men"
        case .women: return "Women"
        case .juniorMen: return "Junior men"
        case .juniorWomen: return "Junior women"
        case .youth: return "Youth"
        case .veteran: return "Veteran"
        case .other: return "Other"
        }
    }
}

/// Coach details (Profile page → Coach details). Raw strings are stored, so the lists can grow without breaking
/// saved accounts.
public enum CoachClass: String, Codable, CaseIterable, Sendable {
    case certified, nonCertified
    public var title: String { self == .certified ? "Certified" : "Non certified" }
}

/// The coaching certificate level, given only for a certified coach.
public enum CoachCertification: String, Codable, CaseIterable, Sendable {
    case a, b, c
    public var title: String { rawValue.uppercased() }
}

public enum CoachGrade: String, Codable, CaseIterable, Sendable {
    case national, international
    public var title: String { self == .national ? "National" : "International" }
}

/// One person signed in to the app. Holds no secret; the password hash stays inside `DeviceAuthService`.
public struct Account: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var fullName: String
    /// Lower-cased and trimmed.
    public var email: String
    /// E.164 ("+919876543210"), or "".
    public var mobile: String
    /// ISO 3166 region code ("IN", "AE"), or "" until given on the Profile page.
    public var country: String
    /// "yyyy-MM-dd", or "" until given on the Profile page.
    public var dateOfBirth: String
    /// The role in force. Always `.athlete` until an organisation approves more.
    public var role: AccountRole
    /// The role asked for with an invitation code, waiting for approval; nil when none was asked for.
    public var requestedRole: AccountRole?
    public var invitationCode: String
    /// False until a server has confirmed the address; on this device it stays false.
    public var emailVerified: Bool
    /// ISO timestamp.
    public var createdAt: String
    /// Athlete details from the Profile page. Optional so accounts saved before they existed still load.
    public var shooterCategory: ShooterCategory?
    /// The category's name when `shooterCategory` is `.other` ("Para", "Masters"); nil otherwise.
    public var shooterCategoryOther: String?
    /// The category as the shooter sees it: the typed name for Other, the list's title otherwise.
    public var shooterCategoryTitle: String? {
        shooterCategory == .other ? shooterCategoryOther : shooterCategory?.title
    }
    /// The shooter's ID with the national federation (e.g. NRAI), upper-cased; nil when not given.
    public var nationalShooterID: String?
    /// The shooter's ISSF ID, upper-cased; nil when not given.
    public var issfID: String?
    /// Arms licence (Profile page → Arms License details); nil when not given.
    public var armsLicenseNumber: String?
    public var armsLicenseType: String?
    /// The shooter's gun (Profile page → Weapon details); nil when not given.
    public var weaponType: String?
    public var weaponModel: String?
    public var weaponMake: String?
    /// Manufacturing details: year, serial number, origin, as the shooter writes them.
    public var weaponMfgDetails: String?
    /// Coach details; nil when not given.
    public var coachClass: CoachClass?
    /// Only for a certified coach.
    public var coachCertification: CoachCertification?
    public var coachGrade: CoachGrade?
    public var issfCoach: Bool?
    /// "Make Model" for Settings → Shooter → Gun, which prints on new rounds and scorecards; nil when neither is given.
    public var gunLine: String? {
        let line = [weaponMake, weaponModel].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
        return line.isEmpty ? nil : line
    }

    /// The first word of the name, for the greeting.
    public var firstName: String { fullName.split(separator: " ").first.map(String.init) ?? fullName }
    /// Up to two initials, for the avatar.
    public var initials: String { Self.initials(of: fullName) }
    /// Up to two initials of `name`; "?" for none.
    public static func initials(of name: String) -> String {
        let parts = name.split(separator: " ").prefix(2).compactMap(\.first)
        return parts.isEmpty ? "?" : String(parts).uppercased()
    }
    /// The country's name in the phone's language.
    public var countryName: String { Locale.current.localizedString(forRegionCode: country) ?? country }
}

// MARK: Errors

/// Everything that can go wrong signing in or creating an account, in the shooter's words (CLAUDE.md rule 11).
public enum AuthError: UserFacingError, Equatable, Sendable {
    case missing(String)
    case nameLength
    case invalidEmail
    case invalidMobile
    case invalidCountry
    case invalidBirthDate
    case tooYoung(minimum: Int)
    case passwordTooShort(minimum: Int)
    case passwordTooLong
    case passwordNeedsLetterAndDigit
    case passwordsDiffer
    case invalidInvitationCode
    case invitationNeeded
    case invalidShooterCategory
    case invalidNationalShooterID
    case invalidISSFID
    case invalidArmsLicense
    case tooLong(String, max: Int)
    case termsNotAccepted
    case emailTaken
    case wrongCredentials
    case locked(seconds: Int)
    case storeUnavailable

    public var message: String {
        switch self {
        case .missing(let field): return "\(field) is required."
        case .nameLength: return "Your name must be between 2 and 80 characters."
        case .invalidEmail: return "That email address does not look right."
        case .invalidMobile: return "The mobile number must start with + and the country code."
        case .invalidCountry: return "Choose your country."
        case .invalidBirthDate: return "That date of birth is not possible."
        case .tooYoung(let m): return "You must be at least \(m) to create an account."
        case .passwordTooShort(let m): return "The password must have at least \(m) characters."
        case .passwordTooLong: return "The password can have at most 128 characters."
        case .passwordNeedsLetterAndDigit: return "The password needs at least one letter and one number."
        case .passwordsDiffer: return "The two passwords are not the same."
        case .invalidInvitationCode: return "An invitation code has only letters, numbers and dashes."
        case .invitationNeeded: return "A coach account needs an invitation code from your organisation."
        case .invalidShooterCategory: return "A category name can have up to 40 letters, numbers and spaces."
        case .invalidNationalShooterID: return "The national shooter ID can have letters, numbers, dashes and slashes only."
        case .invalidISSFID: return "The ISSF ID can have letters, numbers, dashes and slashes only."
        case .invalidArmsLicense: return "The arms license number can have up to 40 letters, numbers, dots, dashes and slashes."
        case .tooLong(let field, let max): return "\(field) can have at most \(max) characters."
        case .termsNotAccepted: return "Accept the terms and the privacy policy to continue."
        case .emailTaken: return "An account with this email already exists on this device."
        case .wrongCredentials: return "The email or the password is wrong."
        case .locked(let s): return "Too many attempts. Try again in \(AuthError.duration(s))."
        case .storeUnavailable: return "Your account could not be read from this device."
        }
    }

    public var recovery: String? {
        switch self {
        case .wrongCredentials: return "Check both and try again."
        case .emailTaken: return "Sign in instead, or reset the account from Forgot password."
        case .storeUnavailable: return "Unlock the device, then try again."
        case .tooYoung: return "Ask a parent or guardian to set up the app."
        default: return nil
        }
    }

    static func duration(_ seconds: Int) -> String {
        seconds < 60 ? "\(seconds) seconds" : "\((seconds + 59) / 60) minutes"
    }
}

// MARK: Registration and its rules

/// The Create account form.
public struct Registration: Equatable, Sendable {
    public var fullName = ""
    public var email = ""
    public var mobile = ""
    public var password = ""
    public var confirmPassword = ""
    public var acceptedTerms = false
    public init() {}
}

/// Role and details, filled in after the account exists (Settings → Account → Profile). All optional: an
/// account without them is an athlete account. Kept off Create account so that a later sign-in with Google or Apple,
/// which brings only a name and an email, lands in the same place.
public struct RoleDetails: Equatable, Sendable {
    public var wantsCoachRole = false
    public var invitationCode = ""
    /// ISO 3166 region code, or "" when not given.
    public var country = ""
    public var dateOfBirth: Date?
    /// Athlete details.
    public var shooterCategory: ShooterCategory?
    /// Typed when `shooterCategory` is `.other`.
    public var shooterCategoryOther = ""
    public var nationalShooterID = ""
    public var issfID = ""
    /// Arms licence and weapon details; free text, all optional.
    public var armsLicenseNumber = ""
    public var armsLicenseType = ""
    public var weaponType = ""
    public var weaponModel = ""
    public var weaponMake = ""
    public var weaponMfgDetails = ""
    /// Coach details, all optional.
    public var coachClass: CoachClass?
    public var coachCertification: CoachCertification?
    public var coachGrade: CoachGrade?
    public var issfCoach: Bool?
    public init(wantsCoachRole: Bool = false, invitationCode: String = "", country: String = "", dateOfBirth: Date? = nil,
                shooterCategory: ShooterCategory? = nil, shooterCategoryOther: String = "", nationalShooterID: String = "",
                issfID: String = "") {
        self.wantsCoachRole = wantsCoachRole
        self.invitationCode = invitationCode
        self.country = country
        self.dateOfBirth = dateOfBirth
        self.shooterCategory = shooterCategory
        self.shooterCategoryOther = shooterCategoryOther
        self.nationalShooterID = nationalShooterID
        self.issfID = issfID
    }
    /// What the Profile page starts from. Without the role choice (`RoleChoice.isShown` is false in a release build,
    /// ADR-032) the page cannot ask for the coach role, so saving it clears a request an earlier build left.
    public static func forProfilePage(_ account: Account, roleChoice: Bool) -> RoleDetails {
        var d = RoleDetails(account)
        if !roleChoice { d.wantsCoachRole = false }
        return d
    }
    /// What `account` holds so far.
    public init(_ account: Account) {
        self.init(wantsCoachRole: account.requestedRole == .coach || account.role == .coach,
                  invitationCode: account.invitationCode, country: account.country,
                  dateOfBirth: AuthRules.day(account.dateOfBirth), shooterCategory: account.shooterCategory,
                  shooterCategoryOther: account.shooterCategoryOther ?? "",
                  nationalShooterID: account.nationalShooterID ?? "", issfID: account.issfID ?? "")
        armsLicenseNumber = account.armsLicenseNumber ?? ""
        armsLicenseType = account.armsLicenseType ?? ""
        weaponType = account.weaponType ?? ""
        weaponModel = account.weaponModel ?? ""
        weaponMake = account.weaponMake ?? ""
        weaponMfgDetails = account.weaponMfgDetails ?? ""
        coachClass = account.coachClass
        coachCertification = account.coachCertification
        coachGrade = account.coachGrade
        issfCoach = account.issfCoach
    }
}

/// Validation at the boundary (CLAUDE.md rule 12): everything typed into Sign in and Create account passes here.
public enum AuthRules {
    public static let minimumAge = 13
    public static let minimumPasswordLength = 8
    public static let maximumPasswordLength = 128

    /// Trimmed, single-spaced, without control characters.
    public static func cleanName(_ s: String) -> String {
        let kept = s.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }
        return String(String.UnicodeScalarView(kept)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
    /// Trimmed and lower-cased.
    public static func cleanEmail(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    /// "+91 98765-43210" → "+919876543210"; "" stays "".
    public static func cleanMobile(_ s: String) -> String { s.filter { $0 == "+" || $0.isASCII && $0.isNumber } }

    public static func isEmail(_ s: String) -> Bool {
        s.count <= 254 && s.range(of: #"^[^@\s]+@[^@\s]+\.[^@\s]{2,}$"#, options: .regularExpression) != nil
    }
    /// E.164: a plus, then 8 to 15 digits, the first not 0.
    public static func isMobile(_ s: String) -> Bool { s.range(of: #"^\+[1-9][0-9]{7,14}$"#, options: .regularExpression) != nil }

    public static func passwordIssue(_ p: String) -> AuthError? {
        if p.isEmpty { return .missing("Password") }
        if p.count < minimumPasswordLength { return .passwordTooShort(minimum: minimumPasswordLength) }
        if p.count > maximumPasswordLength { return .passwordTooLong }
        if !p.contains(where: \.isLetter) || !p.contains(where: \.isNumber) { return .passwordNeedsLetterAndDigit }
        return nil
    }

    /// Whole years between `birth` and `now`.
    /// "yyyy-MM-dd" back to a date; nil for "" or anything else.
    public static func day(_ s: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: s)
    }

    public static func age(birth: Date, now: Date, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.year], from: birth, to: now).year ?? 0
    }

    /// Every problem with the form, in the order of the fields; empty when it can be submitted.
    public static func issues(_ r: Registration, now: Date = Date()) -> [AuthError] {
        var out: [AuthError] = []
        let name = cleanName(r.fullName)
        if name.isEmpty { out.append(.missing("Full name")) } else if !(2...80).contains(name.count) { out.append(.nameLength) }
        let email = cleanEmail(r.email)
        if email.isEmpty { out.append(.missing("Email")) } else if !isEmail(email) { out.append(.invalidEmail) }
        let mobile = cleanMobile(r.mobile)
        if !mobile.isEmpty && !isMobile(mobile) { out.append(.invalidMobile) }
        if let p = passwordIssue(r.password) { out.append(p) }
        else if r.password != r.confirmPassword { out.append(.passwordsDiffer) }
        if !r.acceptedTerms { out.append(.termsNotAccepted) }
        return out
    }

    /// Every problem with the Profile page; empty when they can be saved. Every field may be left empty.
    public static func issues(_ d: RoleDetails, now: Date = Date()) -> [AuthError] {
        var out: [AuthError] = []
        if !d.country.isEmpty && !Locale.Region.isoRegions.contains(where: { $0.identifier == d.country }) { out.append(.invalidCountry) }
        if let dob = d.dateOfBirth {
            if dob > now || age(birth: dob, now: now) > 120 { out.append(.invalidBirthDate) }
            else if age(birth: dob, now: now) < minimumAge { out.append(.tooYoung(minimum: minimumAge)) }
        }
        let code = d.invitationCode.trimmingCharacters(in: .whitespaces)
        if !code.isEmpty && code.range(of: #"^[A-Za-z0-9-]{4,32}$"#, options: .regularExpression) == nil { out.append(.invalidInvitationCode) }
        if d.wantsCoachRole && code.isEmpty { out.append(.invitationNeeded) }
        if d.shooterCategory == .other {
            let name = cleanName(d.shooterCategoryOther)
            if name.isEmpty { out.append(.missing("Category name")) }
            else if name.count > 40 || name.range(of: #"^[\p{L}\p{N}][\p{L}\p{N} +/&().-]*$"#, options: .regularExpression) == nil {
                out.append(.invalidShooterCategory)
            }
        }
        if !isShooterID(d.nationalShooterID) { out.append(.invalidNationalShooterID) }
        if !isShooterID(d.issfID) { out.append(.invalidISSFID) }
        let license = d.armsLicenseNumber.trimmingCharacters(in: .whitespaces)
        if !license.isEmpty && (license.count > 40 || license.range(of: #"^[A-Za-z0-9][A-Za-z0-9 ./-]*$"#, options: .regularExpression) == nil) {
            out.append(.invalidArmsLicense)
        }
        for (field, text, max) in [("License type", d.armsLicenseType, 60), ("Weapon type", d.weaponType, 60),
                                   ("Model", d.weaponModel, 60), ("Make", d.weaponMake, 60),
                                   ("Manufacturing details", d.weaponMfgDetails, 200)]
        where cleanName(text).count > max {
            out.append(.tooLong(field, max: max))
        }
        return out
    }

    /// Empty, or 3–32 letters and digits with dashes, slashes or single spaces between them. Federations format their
    /// IDs differently, so this only keeps out what no ID contains.
    public static func isShooterID(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespaces)
        return t.isEmpty || t.range(of: #"^[A-Za-z0-9](?:[A-Za-z0-9/-]| (?! )){1,30}[A-Za-z0-9]$"#, options: .regularExpression) != nil
    }

    /// Free text cleaned like a name (no control characters, single spaces); nil when empty.
    public static func cleanText(_ s: String) -> String? {
        let t = cleanName(s)
        return t.isEmpty ? nil : t
    }

    /// Trimmed and upper-cased; nil when empty.
    public static func cleanShooterID(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespaces).uppercased()
        return t.isEmpty ? nil : t
    }
}

// MARK: Service

/// Sign-in, sign-up and the account record. `DeviceAuthService` today; a server-backed one later.
public protocol AuthService: Sendable {
    func signIn(email: String, password: String, now: Date) async throws -> Account
    func register(_ form: Registration, now: Date) async throws -> Account
    func account(id: String) async throws -> Account?
    /// Saves the Profile page (role and details) for the account `id`. A coach role is only requested, never granted here.
    func updateRole(accountID id: String, _ details: RoleDetails, now: Date) async throws -> Account
    /// Removes the account's sign-in from this device. Rounds are not touched.
    func removeAccount(email: String) async throws
    /// Removes every account record from this device (Settings → Erase all data). The iOS Keychain outlives the app,
    /// so this is the only way the record goes.
    func removeAll() async throws
}

/// PBKDF2-HMAC-SHA256.
enum PasswordHasher {
    /// OWASP's 2023 figure for PBKDF2-SHA256.
    static let defaultIterations = 600_000

    static func salt(count: Int = 16) -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        _ = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        return Data(bytes)
    }

    static func hash(_ password: String, salt: Data, iterations: Int) -> Data {
        let pw = Data(password.utf8)
        var out = [UInt8](repeating: 0, count: 32)
        let status = salt.withUnsafeBytes { s in
            pw.withUnsafeBytes { p in
                CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), p.bindMemory(to: CChar.self).baseAddress, pw.count,
                                     s.bindMemory(to: UInt8.self).baseAddress, salt.count,
                                     CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(iterations), &out, out.count)
            }
        }
        return status == kCCSuccess ? Data(out) : Data()
    }

    /// Compares without stopping at the first different byte.
    static func equal(_ a: Data, _ b: Data) -> Bool {
        guard a.count == b.count, !a.isEmpty else { return false }
        return zip(a, b).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }
}

/// Accounts on this device only. One JSON value in the `SecretStore` (the Keychain in the app); five wrong passwords in a
/// row lock the account for 30 seconds, doubling up to 15 minutes.
public actor DeviceAuthService: AuthService {
    struct Record: Codable, Equatable {
        var account: Account
        var salt: Data
        var hash: Data
        var iterations: Int
        var failures = 0
        var lockedUntil: Date?
    }

    static let key = "accounts.v1"
    static let freeAttempts = 5
    static let firstLock: TimeInterval = 30
    static let longestLock: TimeInterval = 15 * 60

    private let store: SecretStore
    private let iterations: Int

    /// - Parameter iterations: PBKDF2 rounds; 600,000 (OWASP 2023) unless a test needs it fast.
    public init(store: SecretStore, iterations: Int = 600_000) {
        self.store = store
        self.iterations = iterations
    }

    /// Previews and demo mode: a store that already holds `account` (no password), so Profile saves find it.
    static func seededStore(_ account: Account?) -> MemorySecretStore {
        let store = MemorySecretStore()
        if let account, let data = try? JSONEncoder().encode([Record(account: account, salt: Data(), hash: Data(), iterations: 1)]) {
            try? store.set(data, for: key)
        }
        return store
    }

    private func load() throws -> [Record] {
        do {
            guard let data = try store.data(for: Self.key) else { return [] }
            return try JSONDecoder().decode([Record].self, from: data)
        } catch {
            TrapLog.auth.error("account store unreadable: \(String(describing: error), privacy: .public)")
            throw AuthError.storeUnavailable
        }
    }

    private func save(_ records: [Record]) throws {
        do { try store.set(try JSONEncoder().encode(records), for: Self.key) } catch {
            TrapLog.auth.error("account store unwritable: \(String(describing: error), privacy: .public)")
            throw AuthError.storeUnavailable
        }
    }

    public func signIn(email: String, password: String, now: Date) throws -> Account {
        let email = AuthRules.cleanEmail(email)
        if email.isEmpty { throw AuthError.missing("Email") }
        if password.isEmpty { throw AuthError.missing("Password") }
        var records = try load()
        guard let k = records.firstIndex(where: { $0.account.email == email }) else {
            // the same work as a real check, so a missing account takes as long as a wrong password
            _ = PasswordHasher.hash(password, salt: PasswordHasher.salt(), iterations: iterations)
            TrapLog.auth.notice("sign-in failed")
            throw AuthError.wrongCredentials
        }
        var r = records[k]
        if let until = r.lockedUntil, until > now { throw AuthError.locked(seconds: Int(until.timeIntervalSince(now).rounded(.up))) }
        if PasswordHasher.equal(PasswordHasher.hash(password, salt: r.salt, iterations: r.iterations), r.hash) {
            r.failures = 0
            r.lockedUntil = nil
            records[k] = r
            try save(records)
            TrapLog.auth.notice("signed in")
            return r.account
        }
        r.failures += 1
        if r.failures >= Self.freeAttempts {
            let wait = min(Self.longestLock, Self.firstLock * pow(2, Double(r.failures - Self.freeAttempts)))
            r.lockedUntil = now.addingTimeInterval(wait)
        }
        records[k] = r
        try save(records)
        TrapLog.auth.notice("sign-in failed, \(r.failures, privacy: .public) in a row")
        if let until = r.lockedUntil { throw AuthError.locked(seconds: Int(until.timeIntervalSince(now).rounded(.up))) }
        throw AuthError.wrongCredentials
    }

    public func register(_ form: Registration, now: Date) throws -> Account {
        if let first = AuthRules.issues(form, now: now).first { throw first }
        var records = try load()
        let email = AuthRules.cleanEmail(form.email)
        if records.contains(where: { $0.account.email == email }) { throw AuthError.emailTaken }
        let account = Account(
            id: UUID().uuidString, fullName: AuthRules.cleanName(form.fullName), email: email,
            mobile: AuthRules.cleanMobile(form.mobile), country: "", dateOfBirth: "",
            role: .athlete, requestedRole: nil, invitationCode: "",
            emailVerified: false, createdAt: DateText.iso(now))
        let salt = PasswordHasher.salt()
        records.append(Record(account: account, salt: salt,
                              hash: PasswordHasher.hash(form.password, salt: salt, iterations: iterations), iterations: iterations))
        try save(records)
        TrapLog.auth.notice("account created")
        return account
    }

    public func account(id: String) throws -> Account? { try load().first { $0.account.id == id }?.account }

    public func updateRole(accountID id: String, _ details: RoleDetails, now: Date) throws -> Account {
        if let first = AuthRules.issues(details, now: now).first { throw first }
        var records = try load()
        guard let k = records.firstIndex(where: { $0.account.id == id }) else { throw AuthError.storeUnavailable }
        var a = records[k].account
        a.invitationCode = details.invitationCode.trimmingCharacters(in: .whitespaces)
        a.country = details.country
        a.dateOfBirth = details.dateOfBirth.map(DateText.day) ?? ""
        a.shooterCategory = details.shooterCategory
        a.shooterCategoryOther = details.shooterCategory == .other ? AuthRules.cleanName(details.shooterCategoryOther) : nil
        a.nationalShooterID = AuthRules.cleanShooterID(details.nationalShooterID)
        a.issfID = AuthRules.cleanShooterID(details.issfID)
        a.armsLicenseNumber = AuthRules.cleanShooterID(details.armsLicenseNumber)
        a.armsLicenseType = AuthRules.cleanText(details.armsLicenseType)
        a.weaponType = AuthRules.cleanText(details.weaponType)
        a.weaponModel = AuthRules.cleanText(details.weaponModel)
        a.weaponMake = AuthRules.cleanText(details.weaponMake)
        a.weaponMfgDetails = AuthRules.cleanText(details.weaponMfgDetails)
        a.coachClass = details.coachClass
        a.coachCertification = details.coachClass == .certified ? details.coachCertification : nil
        a.coachGrade = details.coachGrade
        a.issfCoach = details.issfCoach
        if details.wantsCoachRole {
            if a.role != .coach { a.requestedRole = .coach }
        } else {
            a.requestedRole = nil
            if a.role == .coach { a.role = .athlete }
        }
        records[k].account = a
        try save(records)
        TrapLog.auth.notice("role details saved")
        return a
    }

    public func removeAccount(email: String) throws {
        let email = AuthRules.cleanEmail(email)
        var records = try load()
        records.removeAll { $0.account.email == email }
        try save(records)
        TrapLog.auth.notice("account removed from this device")
    }

    /// Removes the whole item, even one that cannot be decoded.
    public func removeAll() throws {
        do { try store.remove(Self.key) } catch {
            TrapLog.auth.error("account store not removed: \(String(describing: error), privacy: .public)")
            throw AuthError.storeUnavailable
        }
        TrapLog.auth.notice("every account removed from this device")
    }

    /// The account `id` read straight from `store`, for the one step at launch that keeps an install's name (ADR-021).
    /// Nil when there is no such account; throws when the store cannot be read now (the phone is locked).
    nonisolated static func storedAccount(id: String, in store: SecretStore) throws -> Account? {
        guard let data = try store.data(for: key) else { return nil }
        return try JSONDecoder().decode([Record].self, from: data).first { $0.account.id == id }?.account
    }
}

// MARK: Model

/// The signed-in state for the screens. The session (the account id) lives in UserDefaults, so it ends when the app is
/// deleted, while the account itself stays in the Keychain. The app opens on Home signed out (ADR-021); an account is
/// optional and made or opened from Settings → Account (ADR-032), and a signed-in session is reopened at launch.
@MainActor
@Observable
public final class AuthModel {
    public enum State: Equatable { case restoring, signedOut, signedIn(Account) }

    public private(set) var state: State
    /// True right after Sign in or Create account: the Profile page (photo, role and details) opens before Home.
    /// Optional, so it is not remembered: a relaunch opens Home.
    public private(set) var profileFirst = false
    public private(set) var busy = false

    @ObservationIgnored private let service: AuthService
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: () -> Date
    static let sessionKey = "auth.accountID"
    /// Set by builds that offered "Continue without an account"; cleared at launch and never read.
    static let retiredGuestKey = "auth.guest"
    /// Set once the signed-in account's name and photo have been taken as the profile (`AppModel.adoptAccount`), and
    /// by every sign-in here, so a later launch never takes the name back from the account.
    static let adoptedKey = "auth.adopted"

    public var account: Account? { if case .signedIn(let a) = state { return a } else { return nil } }

    init(service: AuthService, defaults: UserDefaults = .standard, signedIn: Account? = nil, profileFirst: Bool = false,
         now: @escaping () -> Date = Date.init) {
        self.service = service
        self.defaults = defaults
        self.now = now
        if let a = signedIn {
            state = .signedIn(a)
            self.profileFirst = profileFirst
        } else {
            state = Self.launchState(defaults)
        }
    }

    private static func launchState(_ defaults: UserDefaults) -> State {
        defaults.removeObject(forKey: retiredGuestKey)
        return defaults.string(forKey: sessionKey) != nil ? .restoring : .signedOut
    }

    /// Reopens the last session at launch (`TrapAppRoot`). Home never waits for it.
    func restore() async {
        guard state == .restoring else { return }
        guard let id = defaults.string(forKey: Self.sessionKey) else { state = .signedOut; return }
        do {
            guard let a = try await service.account(id: id) else {
                defaults.removeObject(forKey: Self.sessionKey)                  // the account is gone
                state = .signedOut
                return
            }
            state = .signedIn(a)
        } catch {
            // the record cannot be read now (the device is locked): signed out for this run, the session stays
            state = .signedOut
            TrapLog.auth.notice("account record not readable; session kept for the next launch")
        }
    }

    /// Nil when signed in; otherwise the line to show.
    func signIn(email: String, password: String) async -> DisplayError? {
        await run { try await self.service.signIn(email: email, password: password, now: self.now()) }
    }

    func register(_ form: Registration) async -> DisplayError? {
        await run { try await self.service.register(form, now: self.now()) }
    }

    /// Settings → Account → Profile. Nil when saved; otherwise the line to show.
    func updateRole(_ details: RoleDetails) async -> DisplayError? {
        guard let a = account else { return nil }
        busy = true
        defer { busy = false }
        do {
            state = .signedIn(try await service.updateRole(accountID: a.id, details, now: now()))
            return nil
        } catch {
            return DisplayError(any: error, fallback: "Something went wrong. Try again.")
        }
    }

    /// Leaves the Profile page for Home, saved or skipped.
    func finishProfile() { profileFirst = false }

    /// Back to Sign in.
    func signOut() {
        defaults.removeObject(forKey: Self.sessionKey)
        profileFirst = false
        state = .signedOut
        TrapLog.auth.notice("signed out")
    }

    /// Settings → Delete account (App Store guideline 5.1.1(v)): removes the signed-in account from this device and
    /// signs out. Rounds, settings and recordings stay.
    func deleteAccount() async -> DisplayError? {
        guard let a = account else { return nil }
        do {
            try await service.removeAccount(email: a.email)
        } catch {
            return DisplayError(any: error)
        }
        ProfilePhoto.remove(for: a.id)
        signOut()
        return nil
    }

    /// Settings → Erase all data: every account record goes from this device and the session ends.
    func eraseAll() async throws {
        try await service.removeAll()
        defaults.removeObject(forKey: Self.sessionKey)
        profileFirst = false
        state = .signedOut
    }

    /// Forgot password, while there is no server to send a reset link: the sign-in for `email` is removed from this
    /// device so a new account can be made. Rounds stay. No Face ID or passcode check (owner's decision, 10 Dec 2026,
    /// App Store handover): the app asks for no biometric permission.
    func resetOnDevice(email: String) async -> DisplayError? {
        do {
            try await service.removeAccount(email: email)
            return nil
        } catch {
            return DisplayError(any: error)
        }
    }

    private func run(_ body: @escaping () async throws -> Account) async -> DisplayError? {
        busy = true
        defer { busy = false }
        do {
            let a = try await body()
            defaults.set(a.id, forKey: Self.sessionKey)
            defaults.set(true, forKey: Self.adoptedKey)
            profileFirst = true
            state = .signedIn(a)
            return nil
        } catch {
            return DisplayError(any: error, fallback: "Something went wrong. Try again.")
        }
    }
}
