import UIKit
import XCTest
import TrapCore
import TrapPlatform
@testable import TrapApp

final class AuthRulesTests: XCTestCase {
    private let now = ISO8601DateFormatter().date(from: "2026-11-06T12:00:00Z") ?? Date()

    private func valid() -> Registration {
        var r = Registration()
        r.fullName = "  Sm   Yugan "
        r.email = " SMYugan@Example.com "
        r.mobile = "+91 98765-43210"
        r.password = "trap2026"
        r.confirmPassword = "trap2026"
        r.acceptedTerms = true
        return r
    }

    func testValidFormHasNoIssues() {
        XCTAssertEqual(AuthRules.issues(valid(), now: now), [])
    }

    func testCleaning() {
        XCTAssertEqual(AuthRules.cleanName("  Sm \t Yugan\u{0007} "), "Sm Yugan")
        XCTAssertEqual(AuthRules.cleanEmail(" A@B.Com "), "a@b.com")
        XCTAssertEqual(AuthRules.cleanMobile("+91 98765-43210"), "+919876543210")
    }

    func testEachRule() {
        var r = valid(); r.email = "not-an-email"
        XCTAssertEqual(AuthRules.issues(r, now: now), [.invalidEmail])
        r = valid(); r.mobile = "98765 43210"
        XCTAssertEqual(AuthRules.issues(r, now: now), [.invalidMobile])
        r = valid(); r.password = "short1"; r.confirmPassword = "short1"
        XCTAssertEqual(AuthRules.issues(r, now: now), [.passwordTooShort(minimum: 8)])
        r = valid(); r.password = "onlyletters"; r.confirmPassword = "onlyletters"
        XCTAssertEqual(AuthRules.issues(r, now: now), [.passwordNeedsLetterAndDigit])
        r = valid(); r.confirmPassword = "trap2027"
        XCTAssertEqual(AuthRules.issues(r, now: now), [.passwordsDiffer])
        r = valid(); r.acceptedTerms = false
        XCTAssertEqual(AuthRules.issues(r, now: now), [.termsNotAccepted])
    }

    func testRegisterThenSignIn() async throws {
        let service = DeviceAuthService(store: MemorySecretStore(), iterations: 1_000)
        let a = try await service.register(valid(), now: now)
        XCTAssertEqual(a.email, "smyugan@example.com")
        XCTAssertEqual(a.fullName, "Sm Yugan")
        XCTAssertEqual(a.mobile, "+919876543210")
        XCTAssertEqual(a.role, .athlete)
        XCTAssertFalse(a.emailVerified)
        let b = try await service.signIn(email: "SMYUGAN@example.com ", password: "trap2026", now: now)
        XCTAssertEqual(a, b)
        do { _ = try await service.register(valid(), now: now); XCTFail("duplicate") } catch { XCTAssertEqual(error as? AuthError, .emailTaken) }
    }

    /// Role and details come after the account and are optional.
    func testRoleDetailsRules() {
        XCTAssertEqual(AuthRules.issues(RoleDetails(), now: now), [])
        XCTAssertEqual(AuthRules.issues(RoleDetails(country: "XX1"), now: now), [.invalidCountry])
        XCTAssertEqual(AuthRules.issues(RoleDetails(dateOfBirth: Calendar.current.date(byAdding: .year, value: -10, to: now)), now: now),
                       [.tooYoung(minimum: 13)])
        XCTAssertEqual(AuthRules.issues(RoleDetails(country: "IN", dateOfBirth: Calendar.current.date(byAdding: .year, value: -20, to: now)), now: now), [])
        XCTAssertEqual(AuthRules.issues(RoleDetails(wantsCoachRole: true), now: now), [.invitationNeeded])
        XCTAssertEqual(AuthRules.issues(RoleDetails(invitationCode: "bad code!"), now: now), [.invalidInvitationCode])
        XCTAssertEqual(AuthRules.issues(RoleDetails(wantsCoachRole: true, invitationCode: "CLUB-2026"), now: now), [])
    }

    func testCoachRoleIsOnlyRequested() async throws {
        let service = DeviceAuthService(store: MemorySecretStore(), iterations: 1_000)
        let a = try await service.register(valid(), now: now)
        XCTAssertEqual(a.role, .athlete)
        XCTAssertNil(a.requestedRole)

        XCTAssertEqual(a.country, "")
        XCTAssertEqual(a.dateOfBirth, "")
        let dob = try XCTUnwrap(AuthRules.day("2006-05-17"))
        let b = try await service.updateRole(accountID: a.id,
                                             RoleDetails(wantsCoachRole: true, invitationCode: " CLUB-2026 ", country: "IN", dateOfBirth: dob), now: now)
        XCTAssertEqual(b.country, "IN")
        XCTAssertEqual(b.dateOfBirth, "2006-05-17")
        XCTAssertEqual(RoleDetails(b).dateOfBirth, dob)
        XCTAssertEqual(b.role, .athlete)
        XCTAssertEqual(b.requestedRole, .coach)
        XCTAssertEqual(b.invitationCode, "CLUB-2026")
        let reopened = try await service.account(id: a.id)
        XCTAssertEqual(reopened, b)

        let c = try await service.updateRole(accountID: a.id, RoleDetails(), now: now)
        XCTAssertNil(c.requestedRole)
        do { _ = try await service.updateRole(accountID: a.id, RoleDetails(wantsCoachRole: true), now: now); XCTFail("needs a code") }
        catch { XCTAssertEqual(error as? AuthError, .invitationNeeded) }
    }

    func testPasswordIsNotStoredInTheClear() async throws {
        let store = MemorySecretStore()
        _ = try await DeviceAuthService(store: store, iterations: 1_000).register(valid(), now: now)
        let blob = try XCTUnwrap(try store.data(for: DeviceAuthService.key))
        XCTAssertNil(String(data: blob, encoding: .utf8)?.range(of: "trap2026"))
    }

    func testWrongPasswordAndUnknownEmailLookTheSame() async throws {
        let service = DeviceAuthService(store: MemorySecretStore(), iterations: 1_000)
        _ = try await service.register(valid(), now: now)
        for email in ["smyugan@example.com", "nobody@example.com"] {
            do { _ = try await service.signIn(email: email, password: "wrong123", now: now); XCTFail() } catch {
                XCTAssertEqual(error as? AuthError, .wrongCredentials)
            }
        }
    }

    func testLockAfterFiveFailures() async throws {
        let service = DeviceAuthService(store: MemorySecretStore(), iterations: 1_000)
        _ = try await service.register(valid(), now: now)
        for _ in 0..<4 { _ = try? await service.signIn(email: "smyugan@example.com", password: "wrong123", now: now) }
        do { _ = try await service.signIn(email: "smyugan@example.com", password: "wrong123", now: now); XCTFail() } catch {
            XCTAssertEqual(error as? AuthError, .locked(seconds: 30))
        }
        // even the right password waits out the lock
        do { _ = try await service.signIn(email: "smyugan@example.com", password: "trap2026", now: now.addingTimeInterval(10)); XCTFail() } catch {
            XCTAssertEqual(error as? AuthError, .locked(seconds: 20))
        }
        let a = try await service.signIn(email: "smyugan@example.com", password: "trap2026", now: now.addingTimeInterval(31))
        XCTAssertEqual(a.email, "smyugan@example.com")
    }

    func testRemoveAccount() async throws {
        let service = DeviceAuthService(store: MemorySecretStore(), iterations: 1_000)
        let a = try await service.register(valid(), now: now)
        try await service.removeAccount(email: "SMYUGAN@example.com")
        let gone = try await service.account(id: a.id)
        XCTAssertNil(gone)
    }

    @MainActor
    func testModelKeepsTheSession() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "auth-test"))
        defaults.removePersistentDomain(forName: "auth-test")
        let service = DeviceAuthService(store: MemorySecretStore(), iterations: 1_000)
        let model = AuthModel(service: service, defaults: defaults, now: { self.now })
        XCTAssertEqual(model.state, .signedOut)
        let err = await model.register(valid())
        XCTAssertNil(err)
        XCTAssertNotNil(model.account)

        let reopened = AuthModel(service: service, defaults: defaults, now: { self.now })
        XCTAssertEqual(reopened.state, .restoring)
        await reopened.restore()
        XCTAssertEqual(reopened.account, model.account)

        reopened.signOut()
        XCTAssertEqual(reopened.state, .signedOut)
        XCTAssertNil(defaults.string(forKey: AuthModel.sessionKey))
    }

    /// A device that chose "Continue without an account" in a build before ADR-018 starts signed out like any other,
    /// and the retired flag is cleared.
    @MainActor
    func testRetiredGuestChoiceOpensSignIn() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "auth-guest-test"))
        defaults.removePersistentDomain(forName: "auth-guest-test")
        defaults.set(true, forKey: AuthModel.retiredGuestKey)
        let service = DeviceAuthService(store: MemorySecretStore(), iterations: 1_000)
        let model = AuthModel(service: service, defaults: defaults, now: { self.now })
        XCTAssertEqual(model.state, .signedOut)
        XCTAssertNil(model.account)
        XCTAssertNil(defaults.object(forKey: AuthModel.retiredGuestKey))
    }

    /// Signing in or creating an account opens the Profile page first; skipping it goes to Home, and a relaunch
    /// opens Home directly.
    @MainActor
    func testProfileOpensFirstAfterSignIn() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "auth-profile-test"))
        defaults.removePersistentDomain(forName: "auth-profile-test")
        let service = DeviceAuthService(store: MemorySecretStore(), iterations: 1_000)
        let model = AuthModel(service: service, defaults: defaults, now: { self.now })
        XCTAssertFalse(model.profileFirst)
        let err = await model.register(valid())
        XCTAssertNil(err)
        XCTAssertTrue(model.profileFirst)
        model.finishProfile()
        XCTAssertFalse(model.profileFirst)

        let reopened = AuthModel(service: service, defaults: defaults, now: { self.now })
        await reopened.restore()
        XCTAssertNotNil(reopened.account)
        XCTAssertFalse(reopened.profileFirst)
    }

    /// The photo is redrawn as a square JPEG; anything that is not an image is refused.
    func testProfilePhotoIsRedrawnSquare() throws {
        let id = "test-\(UUID().uuidString)"
        defer { ProfilePhoto.remove(for: id) }
        let wide = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 100)).image { ctx in
            UIColor.orange.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 300, height: 100))
        }
        let saved = try ProfilePhoto.save(try XCTUnwrap(wide.pngData()), for: id)
        XCTAssertEqual(saved.size.width, ProfilePhoto.side)
        XCTAssertEqual(saved.size.height, ProfilePhoto.side)
        XCTAssertNotNil(ProfilePhoto.load(for: id))
        XCTAssertThrowsError(try ProfilePhoto.save(Data("not a picture".utf8), for: id)) {
            XCTAssertEqual($0 as? ProfilePhoto.Problem, .notAnImage)
        }
        ProfilePhoto.remove(for: id)
        XCTAssertNil(ProfilePhoto.load(for: id))
        XCTAssertNil(ProfilePhoto.url(for: "../.."))
    }

    /// Athlete details: IDs are optional and loosely checked, saved upper-cased, and accounts saved before the fields
    /// existed still load.
    func testAthleteDetails() async throws {
        XCTAssertTrue(AuthRules.isShooterID(""))
        XCTAssertTrue(AuthRules.isShooterID("NRAI-2026/0042"))
        XCTAssertTrue(AuthRules.isShooterID("SHMALE IND 01"))
        XCTAssertFalse(AuthRules.isShooterID("ab"))
        XCTAssertFalse(AuthRules.isShooterID("bad id!"))
        XCTAssertFalse(AuthRules.isShooterID("TWO  SPACES"))
        XCTAssertEqual(AuthRules.issues(RoleDetails(nationalShooterID: "x!"), now: now), [.invalidNationalShooterID])
        XCTAssertEqual(AuthRules.issues(RoleDetails(issfID: "x!"), now: now), [.invalidISSFID])

        let service = DeviceAuthService(store: MemorySecretStore(), iterations: 1_000)
        let a = try await service.register(valid(), now: now)
        XCTAssertNil(a.shooterCategory)
        let b = try await service.updateRole(accountID: a.id,
            RoleDetails(shooterCategory: .juniorMen, nationalShooterID: " nrai-0042 ", issfID: "shjunind0101"), now: now)
        XCTAssertEqual(b.shooterCategory, .juniorMen)
        XCTAssertEqual(b.nationalShooterID, "NRAI-0042")
        XCTAssertEqual(b.issfID, "SHJUNIND0101")
        XCTAssertEqual(RoleDetails(b).nationalShooterID, "NRAI-0042")
        XCTAssertEqual(AuthRules.issues(RoleDetails(shooterCategory: .other), now: now), [.missing("Category name")])
        XCTAssertEqual(AuthRules.issues(RoleDetails(shooterCategory: .other, shooterCategoryOther: "Para!!"), now: now),
                       [.invalidShooterCategory])
        let other = try await service.updateRole(accountID: a.id,
            RoleDetails(shooterCategory: .other, shooterCategoryOther: "  Para  Trap "), now: now)
        XCTAssertEqual(other.shooterCategoryTitle, "Para Trap")
        let listed = try await service.updateRole(accountID: a.id,
            RoleDetails(shooterCategory: .youth, shooterCategoryOther: "left over"), now: now)
        XCTAssertNil(listed.shooterCategoryOther)
        XCTAssertEqual(listed.shooterCategoryTitle, "Youth")
        let cleared = try await service.updateRole(accountID: a.id, RoleDetails(), now: now)
        XCTAssertNil(cleared.nationalShooterID)

        let old = #"{"id":"x","fullName":"Sm Yugan","email":"a@b.com","mobile":"","country":"","dateOfBirth":"","role":"athlete","invitationCode":"","emailVerified":false,"createdAt":"2026-11-01T00:00:00.000Z"}"#
        let decoded = try JSONDecoder().decode(Account.self, from: Data(old.utf8))
        XCTAssertNil(decoded.shooterCategory)
        XCTAssertNil(decoded.issfID)
    }

    /// Arms licence and weapon details: optional, cleaned, length-checked, saved and read back.
    func testLicenseAndWeaponDetails() async throws {
        XCTAssertEqual(AuthRules.issues(RoleDetails(), now: now), [])
        var d = RoleDetails(); d.armsLicenseNumber = "DL/2019/12345.A"
        XCTAssertEqual(AuthRules.issues(d, now: now), [])
        d.armsLicenseNumber = "no #1!"
        XCTAssertEqual(AuthRules.issues(d, now: now), [.invalidArmsLicense])
        d = RoleDetails(); d.weaponModel = String(repeating: "x", count: 61)
        XCTAssertEqual(AuthRules.issues(d, now: now), [.tooLong("Model", max: 60)])

        let service = DeviceAuthService(store: MemorySecretStore(), iterations: 1_000)
        let a = try await service.register(valid(), now: now)
        d = RoleDetails()
        d.armsLicenseNumber = " dl/2019/12345 "; d.armsLicenseType = "  Sports "
        d.weaponType = "Over-and-under  shotgun"; d.weaponModel = "MX8"; d.weaponMake = "Perazzi"
        d.weaponMfgDetails = "2018, serial 123456, Italy"
        let b = try await service.updateRole(accountID: a.id, d, now: now)
        XCTAssertEqual(b.armsLicenseNumber, "DL/2019/12345")
        XCTAssertEqual(b.armsLicenseType, "Sports")
        XCTAssertEqual(b.weaponType, "Over-and-under shotgun")
        XCTAssertEqual(b.weaponMake, "Perazzi")
        XCTAssertEqual(b.gunLine, "Perazzi MX8")
        let back = RoleDetails(b)
        XCTAssertEqual(back.weaponModel, "MX8")
        XCTAssertEqual(back.weaponMfgDetails, "2018, serial 123456, Italy")
        let cleared = try await service.updateRole(accountID: a.id, RoleDetails(), now: now)
        XCTAssertNil(cleared.armsLicenseNumber)
        XCTAssertNil(cleared.weaponMake)
        XCTAssertNil(cleared.gunLine)
    }

    /// Coach details: saved and read back; a certification is kept only for a certified coach.
    func testCoachDetails() async throws {
        let service = DeviceAuthService(store: MemorySecretStore(), iterations: 1_000)
        let a = try await service.register(valid(), now: now)
        var d = RoleDetails(wantsCoachRole: true, invitationCode: "CLUB-2026")
        d.coachClass = .certified; d.coachCertification = .b; d.coachGrade = .international; d.issfCoach = true
        let b = try await service.updateRole(accountID: a.id, d, now: now)
        XCTAssertEqual(b.coachClass, .certified)
        XCTAssertEqual(b.coachCertification, .b)
        XCTAssertEqual(b.coachGrade, .international)
        XCTAssertEqual(b.issfCoach, true)
        XCTAssertEqual(RoleDetails(b).coachCertification, .b)

        d.coachClass = .nonCertified
        let c = try await service.updateRole(accountID: a.id, d, now: now)
        XCTAssertNil(c.coachCertification)
        XCTAssertEqual(CoachCertification.c.title, "C")
    }

    /// Coach ↔ athlete links over the sample service: search by name or ID, one request per athlete, the athlete's
    /// answer, removal.
    @MainActor
    func testCoachAthleteLinks() async {
        let coaching = CoachingModel()
        await coaching.search("n")
        XCTAssertTrue(coaching.results.isEmpty, "one character is not a search")
        await coaching.search("nrai-0042")
        XCTAssertEqual(coaching.results.map(\.fullName), ["Sm Yugan"])
        await coaching.search("SHMALEUAE")
        XCTAssertEqual(coaching.results.map(\.fullName), ["Khalid Al Mansoori"])

        let coach = CoachSummary(id: "c1", fullName: "Arun Menon", credentials: "Certified · B")
        let athlete = SampleCoachLinkService.athletes[0]
        await coaching.request(athlete, from: coach)
        await coaching.request(athlete, from: coach)
        XCTAssertEqual(coaching.sent.count, 1)
        XCTAssertTrue(coaching.isRequested(athlete))
        XCTAssertEqual(coaching.sent[0].status, .pending)

        let account = Account(id: "x", fullName: "Sm Yugan", email: "a@b.com", mobile: "", country: "IN", dateOfBirth: "",
                              role: .athlete, requestedRole: nil, invitationCode: "", emailVerified: false, createdAt: "")
        let inbox = CoachingModel(received: [CoachingModel.demoRequest(for: account)])
        let waiting = inbox.waitingRequest
        XCTAssertNotNil(waiting)
        if let waiting { await inbox.respond(waiting, accept: true) }
        XCTAssertNil(inbox.waitingRequest)
        XCTAssertEqual(inbox.received.first?.status, .accepted)
        if let link = inbox.received.first { await inbox.remove(link) }
        XCTAssertTrue(inbox.received.isEmpty)
    }

    /// Guideline 5.1.1(v): an account made in the app can be deleted in the app.
    @MainActor
    func testDeleteAccount() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "auth-delete-test"))
        defaults.removePersistentDomain(forName: "auth-delete-test")
        let service = DeviceAuthService(store: MemorySecretStore(), iterations: 1_000)
        let model = AuthModel(service: service, defaults: defaults, now: { self.now })
        _ = await model.register(valid())
        let id = try XCTUnwrap(model.account?.id)
        let err = await model.deleteAccount()
        XCTAssertNil(err)
        XCTAssertEqual(model.state, .signedOut)
        let gone = try await service.account(id: id)
        XCTAssertNil(gone)
        let again = await model.signIn(email: "smyugan@example.com", password: "trap2026")
        XCTAssertNotNil(again)                                             // the account is really gone
    }

    func testInitials() {
        XCTAssertEqual(Account.initials(of: "Mohammad Tajudeen Khan"), "MT")
        XCTAssertEqual(Account.initials(of: "  "), "?")
    }
}

final class HomeStatsTests: XCTestCase {
    private let now = ISO8601DateFormatter().date(from: "2026-11-06T12:00:00Z") ?? Date()

    func testDemoRounds() {
        let rounds = DemoMode.sampleRounds(now: now)
        let s = HomeStats.make(rounds, period: .all, type: .all, now: now)
        let full = rounds.filter { $0.recorded == Round.targetCount }
        XCTAssertEqual(s.rounds, 15)
        XCTAssertEqual(s.recent.count, 5)
        XCTAssertEqual(s.personalBest, full.map(\.score).max())
        XCTAssertEqual(s.stations.map(\.station), [1, 2, 3, 4, 5])
        XCTAssertEqual(s.stations.reduce(0) { $0 + $1.targets }, s.targets)
        XCTAssertEqual(s.targets, rounds.reduce(0) { $0 + $1.recorded })
        XCTAssertNotNil(s.lastAverages[5])
        XCTAssertNotNil(s.lastAverages[10])
        XCTAssertNil(s.lastAverages[20])                                   // only 14 full rounds
        XCTAssertEqual(s.schemes.map(\.scheme), [2, 7])
        XCTAssertEqual(s.schemes.reduce(0) { $0 + $1.rounds }, 15)
    }

    func testFilters() {
        let rounds = DemoMode.sampleRounds(now: now)
        let week = HomeStats.make(rounds, period: .week, type: .all, now: now)
        XCTAssertLessThan(week.rounds, 15)
        XCTAssertGreaterThan(week.rounds, 0)
        let comp = HomeStats.make(rounds, period: .all, type: .competition, now: now)
        XCTAssertEqual(comp.rounds, rounds.filter { $0.type == "Competition" }.count)
        let empty = HomeStats.make([], period: .all, type: .all, now: now)
        XCTAssertEqual(empty.rounds, 0)
        XCTAssertEqual(empty.targets, 0)
        XCTAssertNil(empty.personalBest)
        XCTAssertEqual(empty.stations.count, Round.stationCount)          // the card always shows five stations
    }
}
