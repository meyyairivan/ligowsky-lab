// Port of Packages/TrapApp/Sources/TrapApp/Auth.swift, the account, its rules and `DeviceAuthService` (ADR-018).
// The screens' model is auth_model.dart.
//
// Since ADR-021 (26 Nov 2026) sign-in is not required and nothing in the shipped app signs anyone in: this code is
// kept for the server `AuthService`. The app itself uses two things of it: an install that had an account keeps its
// name as the profile (`AppModel.open`), and Settings → Erase all data removes the stored records (`removeAll`).
//
// There is no server, so `DeviceAuthService` keeps accounts on this phone only: a salted PBKDF2-HMAC-SHA256
// hash (600,000 rounds, worked out off the UI isolate) in the `SecretStore`, which on the phone is the Android
// Keystore (trap_platform); never the password, never synced. A server `AuthService` replaces it later without
// touching the screens.
//
// Android wording: where Swift says "this iPhone", these messages say "this phone".

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:trap_core/trap_core.dart';
import 'package:trap_io/trap_io.dart';
import 'package:trap_platform/trap_platform.dart' show SecretStore, TrapLog;

import 'countries.dart';
import 'password_hash.dart';

// MARK: Account

/// What a person may do in the app. Nobody can give themselves a role above athlete: a coach role needs an
/// invitation code that an organisation approves, and the administrator role is never offered.
enum AccountRole {
  /// Everyone.
  athlete('Athlete'),

  /// Asked for with a code; granted by an organisation.
  coach('Coach'),

  /// Never offered.
  administrator('Administrator');

  const AccountRole(this.title);

  /// "Athlete".
  final String title;

  /// The stored value of [raw], or null.
  static AccountRole? fromRaw(Object? raw) => values.where((r) => r.name == raw).firstOrNull;
}

/// The athlete's competition category. The stored value is the raw string, so the list can grow.
enum ShooterCategory {
  /// Men.
  men('Men'),

  /// Women.
  women('Women'),

  /// Junior men.
  juniorMen('Junior men'),

  /// Junior women.
  juniorWomen('Junior women'),

  /// Youth.
  youth('Youth'),

  /// Veteran.
  veteran('Veteran'),

  /// Any other; its name is typed by the shooter.
  other('Other');

  const ShooterCategory(this.title);

  /// The name on screen.
  final String title;

  /// The stored value of [raw], or null.
  static ShooterCategory? fromRaw(Object? raw) => values.where((r) => r.name == raw).firstOrNull;
}

/// Coach details: certified or not.
enum CoachClass {
  /// Certified.
  certified('Certified'),

  /// Not certified.
  nonCertified('Non certified');

  const CoachClass(this.title);

  /// The name on screen.
  final String title;

  /// The stored value of [raw], or null.
  static CoachClass? fromRaw(Object? raw) => values.where((r) => r.name == raw).firstOrNull;
}

/// The coaching certificate level, given only for a certified coach.
enum CoachCertification {
  /// A.
  a,

  /// B.
  b,

  /// C.
  c;

  /// "A".
  String get title => name.toUpperCase();

  /// The stored value of [raw], or null.
  static CoachCertification? fromRaw(Object? raw) => values.where((r) => r.name == raw).firstOrNull;
}

/// The coach's grade.
enum CoachGrade {
  /// National.
  national('National'),

  /// International.
  international('International');

  const CoachGrade(this.title);

  /// The name on screen.
  final String title;

  /// The stored value of [raw], or null.
  static CoachGrade? fromRaw(Object? raw) => values.where((r) => r.name == raw).firstOrNull;
}

/// One person signed in to the app. Holds no secret; the password hash stays inside `DeviceAuthService`.
/// The JSON keys are the ones Swift's `Codable` writes; optional values are left out when null.
final class Account {
  /// An account.
  Account({
    required this.id,
    required this.fullName,
    required this.email,
    this.mobile = '',
    this.country = '',
    this.dateOfBirth = '',
    this.role = AccountRole.athlete,
    this.requestedRole,
    this.invitationCode = '',
    this.emailVerified = false,
    this.createdAt = '',
    this.shooterCategory,
    this.shooterCategoryOther,
    this.nationalShooterID,
    this.issfID,
    this.armsLicenseNumber,
    this.armsLicenseType,
    this.weaponType,
    this.weaponModel,
    this.weaponMake,
    this.weaponMfgDetails,
    this.coachClass,
    this.coachCertification,
    this.coachGrade,
    this.issfCoach,
  });

  /// Reads what [toJson] wrote, and accounts saved before the optional fields existed.
  factory Account.fromJson(Map<String, Object?> j) {
    String s(String k) => j[k] is String ? j[k]! as String : '';
    String? o(String k) => j[k] is String ? j[k]! as String : null;
    final id = j['id'], fullName = j['fullName'], email = j['email'];
    if (id is! String || fullName is! String || email is! String) throw const FormatException('account');
    return Account(
      id: id,
      fullName: fullName,
      email: email,
      mobile: s('mobile'),
      country: s('country'),
      dateOfBirth: s('dateOfBirth'),
      role: AccountRole.fromRaw(j['role']) ?? AccountRole.athlete,
      requestedRole: AccountRole.fromRaw(j['requestedRole']),
      invitationCode: s('invitationCode'),
      emailVerified: j['emailVerified'] == true,
      createdAt: s('createdAt'),
      shooterCategory: ShooterCategory.fromRaw(j['shooterCategory']),
      shooterCategoryOther: o('shooterCategoryOther'),
      nationalShooterID: o('nationalShooterID'),
      issfID: o('issfID'),
      armsLicenseNumber: o('armsLicenseNumber'),
      armsLicenseType: o('armsLicenseType'),
      weaponType: o('weaponType'),
      weaponModel: o('weaponModel'),
      weaponMake: o('weaponMake'),
      weaponMfgDetails: o('weaponMfgDetails'),
      coachClass: CoachClass.fromRaw(j['coachClass']),
      coachCertification: CoachCertification.fromRaw(j['coachCertification']),
      coachGrade: CoachGrade.fromRaw(j['coachGrade']),
      issfCoach: j['issfCoach'] is bool ? j['issfCoach']! as bool : null,
    );
  }

  /// A UUID.
  String id;

  /// Cleaned: trimmed, single spaces.
  String fullName;

  /// Lower-cased and trimmed.
  String email;

  /// E.164 ("+919876543210"), or "".
  String mobile;

  /// ISO 3166 region code ("IN", "AE"), or "" until given on the Profile page.
  String country;

  /// "yyyy-MM-dd", or "" until given on the Profile page.
  String dateOfBirth;

  /// The role in force. Always athlete until an organisation approves more.
  AccountRole role;

  /// The role asked for with an invitation code, waiting for approval; null when none was asked for.
  AccountRole? requestedRole;

  /// The code given on the Profile page.
  String invitationCode;

  /// False until a server has confirmed the address; on this phone it stays false.
  bool emailVerified;

  /// ISO timestamp.
  String createdAt;

  /// Athlete details from the Profile page.
  ShooterCategory? shooterCategory;

  /// The category's name when [shooterCategory] is other; null otherwise.
  String? shooterCategoryOther;

  /// The national federation ID, upper-cased.
  String? nationalShooterID;

  /// The ISSF ID, upper-cased.
  String? issfID;

  /// Arms licence number.
  String? armsLicenseNumber;

  /// Arms licence type.
  String? armsLicenseType;

  /// The shooter's gun: type.
  String? weaponType;

  /// Model.
  String? weaponModel;

  /// Make.
  String? weaponMake;

  /// Year, serial number, origin, as the shooter writes them.
  String? weaponMfgDetails;

  /// Coach details.
  CoachClass? coachClass;

  /// Only for a certified coach.
  CoachCertification? coachCertification;

  /// National or international.
  CoachGrade? coachGrade;

  /// An ISSF coach.
  bool? issfCoach;

  /// The category as the shooter sees it: the typed name for Other, the list's title otherwise.
  String? get shooterCategoryTitle =>
      shooterCategory == ShooterCategory.other ? shooterCategoryOther : shooterCategory?.title;

  /// "Make Model" for Settings → Shooter → Gun; null when neither is given.
  String? get gunLine {
    final line = [weaponMake, weaponModel].whereType<String>().where((s) => s.isNotEmpty).join(' ');
    return line.isEmpty ? null : line;
  }

  /// The first word of the name, for the greeting.
  String get firstName {
    final words = fullName.split(' ').where((w) => w.isNotEmpty);
    return words.isEmpty ? fullName : words.first;
  }

  /// Up to two initials, for the avatar.
  String get initials => initialsOf(fullName);

  /// Up to two initials of [name]; "?" for none.
  static String initialsOf(String name) {
    final parts = name
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => String.fromCharCode(w.runes.first));
    return parts.isEmpty ? '?' : parts.join().toUpperCase();
  }

  /// The country's name.
  String get countryName => Countries.name(country);

  /// The JSON Swift's `Codable` writes.
  Map<String, Object?> toJson() => {
    'id': id,
    'fullName': fullName,
    'email': email,
    'mobile': mobile,
    'country': country,
    'dateOfBirth': dateOfBirth,
    'role': role.name,
    'requestedRole': ?requestedRole?.name,
    'invitationCode': invitationCode,
    'emailVerified': emailVerified,
    'createdAt': createdAt,
    'shooterCategory': ?shooterCategory?.name,
    'shooterCategoryOther': ?shooterCategoryOther,
    'nationalShooterID': ?nationalShooterID,
    'issfID': ?issfID,
    'armsLicenseNumber': ?armsLicenseNumber,
    'armsLicenseType': ?armsLicenseType,
    'weaponType': ?weaponType,
    'weaponModel': ?weaponModel,
    'weaponMake': ?weaponMake,
    'weaponMfgDetails': ?weaponMfgDetails,
    'coachClass': ?coachClass?.name,
    'coachCertification': ?coachCertification?.name,
    'coachGrade': ?coachGrade?.name,
    'issfCoach': ?issfCoach,
  };

  /// A separate value with the same fields.
  Account copy() => Account.fromJson(toJson());

  @override
  bool operator ==(Object other) => other is Account && jsonEncode(other.toJson()) == jsonEncode(toJson());

  @override
  int get hashCode => jsonEncode(toJson()).hashCode;

  @override
  String toString() => 'Account($id)';
}

// MARK: Errors

/// Everything that can go wrong signing in or creating an account, in the shooter's words (CLAUDE.md rule 11).
sealed class AuthError extends UserFacingError {
  const AuthError();

  @override
  String? get recovery => null;

  @override
  bool operator ==(Object other) => other is AuthError && other.runtimeType == runtimeType && other.text == text;

  @override
  int get hashCode => Object.hash(runtimeType, text);
}

/// `missing(field)`.
final class AuthMissing extends AuthError {
  /// [field] is empty.
  const AuthMissing(this.field);

  /// The field's name.
  final String field;

  @override
  String get message => '$field is required.';
}

/// Every other case, by its Swift name.
final class AuthProblem extends AuthError {
  const AuthProblem._(this.kind, this.message, [this.recovery]);

  /// The Swift case name.
  final String kind;

  @override
  final String message;

  @override
  final String? recovery;

  /// `nameLength`.
  static const nameLength = AuthProblem._('nameLength', 'Your name must be between 2 and 80 characters.');

  /// `invalidEmail`.
  static const invalidEmail = AuthProblem._('invalidEmail', 'That email address does not look right.');

  /// `invalidMobile`.
  static const invalidMobile = AuthProblem._(
    'invalidMobile',
    'The mobile number must start with + and the country code.',
  );

  /// The mobile number has the wrong number of digits for its country (Android: the country code is its own field).
  static AuthProblem mobileDigits(String country) => AuthProblem._(
    'invalidMobile',
    'A mobile number in ${Countries.name(country)} has ${Countries.mobileDigitsText(country)}.',
  );

  /// `invalidCountry`.
  static const invalidCountry = AuthProblem._('invalidCountry', 'Choose your country.');

  /// `invalidBirthDate`.
  static const invalidBirthDate = AuthProblem._('invalidBirthDate', 'That date of birth is not possible.');

  /// `tooYoung(minimum:)`.
  static AuthProblem tooYoung(int minimum) => AuthProblem._(
    'tooYoung',
    'You must be at least $minimum to create an account.',
    'Ask a parent or guardian to set up the app.',
  );

  /// `passwordTooShort(minimum:)`.
  static AuthProblem passwordTooShort(int minimum) =>
      AuthProblem._('passwordTooShort', 'The password must have at least $minimum characters.');

  /// `passwordTooLong`.
  static const passwordTooLong = AuthProblem._('passwordTooLong', 'The password can have at most 128 characters.');

  /// `passwordNeedsLetterAndDigit`.
  static const passwordNeedsLetterAndDigit = AuthProblem._(
    'passwordNeedsLetterAndDigit',
    'The password needs at least one letter and one number.',
  );

  /// `passwordsDiffer`.
  static const passwordsDiffer = AuthProblem._('passwordsDiffer', 'The two passwords are not the same.');

  /// `invalidInvitationCode`.
  static const invalidInvitationCode = AuthProblem._(
    'invalidInvitationCode',
    'An invitation code has only letters, numbers and dashes.',
  );

  /// `invitationNeeded`.
  static const invitationNeeded = AuthProblem._(
    'invitationNeeded',
    'A coach account needs an invitation code from your organisation.',
  );

  /// `invalidShooterCategory`.
  static const invalidShooterCategory = AuthProblem._(
    'invalidShooterCategory',
    'A category name can have up to 40 letters, numbers and spaces.',
  );

  /// `invalidNationalShooterID`.
  static const invalidNationalShooterID = AuthProblem._(
    'invalidNationalShooterID',
    'The national shooter ID can have letters, numbers, dashes and slashes only.',
  );

  /// `invalidISSFID`.
  static const invalidISSFID = AuthProblem._(
    'invalidISSFID',
    'The ISSF ID can have letters, numbers, dashes and slashes only.',
  );

  /// `invalidArmsLicense`.
  static const invalidArmsLicense = AuthProblem._(
    'invalidArmsLicense',
    'The arms license number can have up to 40 letters, numbers, dots, dashes and slashes.',
  );

  /// `tooLong(field, max:)`.
  static AuthProblem tooLong(String field, int max) =>
      AuthProblem._('tooLong', '$field can have at most $max characters.');

  /// `termsNotAccepted`.
  static const termsNotAccepted = AuthProblem._(
    'termsNotAccepted',
    'Accept the terms and the privacy policy to continue.',
  );

  /// `emailTaken`.
  static const emailTaken = AuthProblem._(
    'emailTaken',
    'An account with this email already exists on this device.',
    'Sign in instead, or reset the account from Forgot password.',
  );

  /// `wrongCredentials`.
  static const wrongCredentials = AuthProblem._(
    'wrongCredentials',
    'The email or the password is wrong.',
    'Check both and try again.',
  );

  /// `locked(seconds:)`.
  static AuthProblem locked(int seconds) =>
      AuthProblem._('locked', 'Too many attempts. Try again in ${duration(seconds)}.');

  /// `storeUnavailable`.
  static const storeUnavailable = AuthProblem._(
    'storeUnavailable',
    'Your account could not be read from this device.',
    'Unlock the device, then try again.',
  );

  /// "30 seconds", "2 minutes".
  static String duration(int seconds) => seconds < 60 ? '$seconds seconds' : '${(seconds + 59) ~/ 60} minutes';

  @override
  String toString() => kind;
}

// MARK: Registration and its rules

/// The Create account form.
final class Registration {
  /// An empty form.
  Registration();

  /// Full name.
  String fullName = '';

  /// Email.
  String email = '';

  /// Mobile, optional.
  String mobile = '';

  /// Password.
  String password = '';

  /// The same again.
  String confirmPassword = '';

  /// The terms and the privacy policy.
  bool acceptedTerms = false;
}

/// Role and details, filled in after the account exists (Settings → Account → Profile). All optional.
final class RoleDetails {
  /// Details; every value may be left empty.
  RoleDetails({
    this.wantsCoachRole = false,
    this.invitationCode = '',
    this.country = '',
    this.dateOfBirth,
    this.shooterCategory,
    this.shooterCategoryOther = '',
    this.nationalShooterID = '',
    this.issfID = '',
  });

  /// What [account] holds so far.
  factory RoleDetails.of(Account account) =>
      RoleDetails(
          wantsCoachRole: account.requestedRole == AccountRole.coach || account.role == AccountRole.coach,
          invitationCode: account.invitationCode,
          country: account.country,
          dateOfBirth: AuthRules.day(account.dateOfBirth),
          shooterCategory: account.shooterCategory,
          shooterCategoryOther: account.shooterCategoryOther ?? '',
          nationalShooterID: account.nationalShooterID ?? '',
          issfID: account.issfID ?? '',
        )
        ..armsLicenseNumber = account.armsLicenseNumber ?? ''
        ..armsLicenseType = account.armsLicenseType ?? ''
        ..weaponType = account.weaponType ?? ''
        ..weaponModel = account.weaponModel ?? ''
        ..weaponMake = account.weaponMake ?? ''
        ..weaponMfgDetails = account.weaponMfgDetails ?? ''
        ..coachClass = account.coachClass
        ..coachCertification = account.coachCertification
        ..coachGrade = account.coachGrade
        ..issfCoach = account.issfCoach;

  /// What the Profile page starts from. Without the Role choice (a release build, `RoleChoice.isShown`) nobody can
  /// ask to be a coach, so an old request is cleared when the page is saved; the invitation code is kept.
  factory RoleDetails.forProfilePage(Account account, {required bool roleChoice}) {
    final d = RoleDetails.of(account);
    if (!roleChoice) d.wantsCoachRole = false;
    return d;
  }

  /// Coach chosen on the Role control.
  bool wantsCoachRole;

  /// From a club or organisation.
  String invitationCode;

  /// ISO 3166 region code, or "".
  String country;

  /// A local date, or null.
  DateTime? dateOfBirth;

  /// Athlete details.
  ShooterCategory? shooterCategory;

  /// Typed when [shooterCategory] is other.
  String shooterCategoryOther;

  /// National federation ID.
  String nationalShooterID;

  /// ISSF ID.
  String issfID;

  /// Arms licence number.
  String armsLicenseNumber = '';

  /// Arms licence type.
  String armsLicenseType = '';

  /// Weapon type.
  String weaponType = '';

  /// Weapon model.
  String weaponModel = '';

  /// Weapon make.
  String weaponMake = '';

  /// Manufacturing details.
  String weaponMfgDetails = '';

  /// Coach class.
  CoachClass? coachClass;

  /// Certification, for a certified coach.
  CoachCertification? coachCertification;

  /// Grade.
  CoachGrade? coachGrade;

  /// ISSF coach.
  bool? issfCoach;
}

/// Validation at the boundary (CLAUDE.md rule 12): everything typed into Sign in, Create account and the Profile
/// page passes here. Lengths count Unicode characters (Swift counts grapheme clusters; they differ only for
/// combined characters and emoji).
abstract final class AuthRules {
  /// You must be this old.
  static const minimumAge = 13;

  /// Shortest password.
  static const minimumPasswordLength = 8;

  /// Longest password.
  static const maximumPasswordLength = 128;

  static final _control = RegExp(r'[\p{Cc}\p{Cf}]', unicode: true);
  static final _space = RegExp(r'\s+', unicode: true);
  static final _letter = RegExp(r'\p{L}', unicode: true);
  static final _number = RegExp(r'\p{N}', unicode: true);
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$', unicode: true);
  static final _mobile = RegExp(r'^\+[1-9][0-9]{7,14}$');
  static final _code = RegExp(r'^[A-Za-z0-9-]{4,32}$');
  static final _category = RegExp(r'^[\p{L}\p{N}][\p{L}\p{N} +/&().-]*$', unicode: true);
  static final _shooterID = RegExp(r'^[A-Za-z0-9](?:[A-Za-z0-9/-]| (?! )){1,30}[A-Za-z0-9]$');
  static final _license = RegExp(r'^[A-Za-z0-9][A-Za-z0-9 ./-]*$');

  static int _count(String s) => s.runes.length;

  /// Trimmed, single-spaced, without control characters.
  static String cleanName(String s) =>
      s.replaceAll(_control, '').trim().split(_space).where((w) => w.isNotEmpty).join(' ');

  /// Trimmed and lower-cased.
  static String cleanEmail(String s) => s.trim().toLowerCase();

  /// "+91 98765-43210" → "+919876543210"; "" stays "".
  static String cleanMobile(String s) => s.replaceAll(RegExp(r'[^+0-9]'), '');

  /// The number as typed beside the country code: digits only, without the leading 0 of a national number.
  static String cleanNationalMobile(String s) => s.replaceAll(RegExp('[^0-9]'), '').replaceFirst(RegExp('^0+'), '');

  /// The problem with the number typed for [country], or null; no number is no problem (the field is optional).
  static AuthError? nationalMobileIssue({required String country, required String national}) {
    final digits = cleanNationalMobile(national);
    if (national.trim().isEmpty) return null;
    if (Countries.dialCode(country) == null) return AuthProblem.invalidCountry;
    final limits = Countries.mobileDigits(country);
    return digits.length < limits.min || digits.length > limits.max ? AuthProblem.mobileDigits(country) : null;
  }

  /// Country code and number as the one value an account stores: "+919876543210"; "" for no number.
  static String internationalMobile({required String country, required String national}) {
    final digits = cleanNationalMobile(national), dial = Countries.dialCode(country);
    return digits.isEmpty || dial == null ? '' : '+$dial$digits';
  }

  /// A plausible address.
  static bool isEmail(String s) => _count(s) <= 254 && _email.hasMatch(s);

  /// E.164: a plus, then 8 to 15 digits, the first not 0.
  static bool isMobile(String s) => _mobile.hasMatch(s);

  /// The first problem with [p], or null.
  static AuthError? passwordIssue(String p) {
    if (p.isEmpty) return const AuthMissing('Password');
    if (_count(p) < minimumPasswordLength) return AuthProblem.passwordTooShort(minimumPasswordLength);
    if (_count(p) > maximumPasswordLength) return AuthProblem.passwordTooLong;
    if (!_letter.hasMatch(p) || !_number.hasMatch(p)) return AuthProblem.passwordNeedsLetterAndDigit;
    return null;
  }

  /// "yyyy-MM-dd" back to a local date; null for "" or anything else.
  static DateTime? day(String s) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s);
    if (m == null) return null;
    final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
    final date = DateTime(y, mo, d);
    return date.year == y && date.month == mo && date.day == d ? date : null;
  }

  /// Whole years between [birth] and [now].
  static int age({required DateTime birth, required DateTime now}) {
    final b = birth.toLocal(), n = now.toLocal();
    var years = n.year - b.year;
    if (n.month < b.month || (n.month == b.month && n.day < b.day)) years -= 1;
    return years;
  }

  /// Every problem with the form, in the order of the fields; empty when it can be submitted.
  static List<AuthError> issues(Registration r, {DateTime? now}) {
    final out = <AuthError>[];
    final name = cleanName(r.fullName);
    if (name.isEmpty) {
      out.add(const AuthMissing('Full name'));
    } else if (_count(name) < 2 || _count(name) > 80) {
      out.add(AuthProblem.nameLength);
    }
    final email = cleanEmail(r.email);
    if (email.isEmpty) {
      out.add(const AuthMissing('Email'));
    } else if (!isEmail(email)) {
      out.add(AuthProblem.invalidEmail);
    }
    final mobile = cleanMobile(r.mobile);
    if (mobile.isNotEmpty && !isMobile(mobile)) out.add(AuthProblem.invalidMobile);
    final p = passwordIssue(r.password);
    if (p != null) {
      out.add(p);
    } else if (r.password != r.confirmPassword) {
      out.add(AuthProblem.passwordsDiffer);
    }
    if (!r.acceptedTerms) out.add(AuthProblem.termsNotAccepted);
    return out;
  }

  /// Every problem with the Profile page; empty when it can be saved. Every field may be left empty.
  static List<AuthError> roleIssues(RoleDetails d, {DateTime? now}) {
    final at = now ?? DateTime.now();
    final out = <AuthError>[];
    if (d.country.isNotEmpty && !Countries.isRegion(d.country)) out.add(AuthProblem.invalidCountry);
    final dob = d.dateOfBirth;
    if (dob != null) {
      if (dob.isAfter(at) || age(birth: dob, now: at) > 120) {
        out.add(AuthProblem.invalidBirthDate);
      } else if (age(birth: dob, now: at) < minimumAge) {
        out.add(AuthProblem.tooYoung(minimumAge));
      }
    }
    final code = d.invitationCode.trim();
    if (code.isNotEmpty && !_code.hasMatch(code)) out.add(AuthProblem.invalidInvitationCode);
    if (d.wantsCoachRole && code.isEmpty) out.add(AuthProblem.invitationNeeded);
    if (d.shooterCategory == ShooterCategory.other) {
      final name = cleanName(d.shooterCategoryOther);
      if (name.isEmpty) {
        out.add(const AuthMissing('Category name'));
      } else if (_count(name) > 40 || !_category.hasMatch(name)) {
        out.add(AuthProblem.invalidShooterCategory);
      }
    }
    if (!isShooterID(d.nationalShooterID)) out.add(AuthProblem.invalidNationalShooterID);
    if (!isShooterID(d.issfID)) out.add(AuthProblem.invalidISSFID);
    final license = d.armsLicenseNumber.trim();
    if (license.isNotEmpty && (_count(license) > 40 || !_license.hasMatch(license))) {
      out.add(AuthProblem.invalidArmsLicense);
    }
    for (final (field, text, max) in [
      ('License type', d.armsLicenseType, 60),
      ('Weapon type', d.weaponType, 60),
      ('Model', d.weaponModel, 60),
      ('Make', d.weaponMake, 60),
      ('Manufacturing details', d.weaponMfgDetails, 200),
    ]) {
      if (_count(cleanName(text)) > max) out.add(AuthProblem.tooLong(field, max));
    }
    return out;
  }

  /// Empty, or 3–32 letters and digits with dashes, slashes or single spaces between them.
  static bool isShooterID(String s) {
    final t = s.trim();
    return t.isEmpty || _shooterID.hasMatch(t);
  }

  /// Free text cleaned like a name; null when empty.
  static String? cleanText(String s) {
    final t = cleanName(s);
    return t.isEmpty ? null : t;
  }

  /// Trimmed and upper-cased; null when empty.
  static String? cleanShooterID(String s) {
    final t = s.trim().toUpperCase();
    return t.isEmpty ? null : t;
  }
}

// MARK: Service

/// Sign-in, sign-up and the account record. `DeviceAuthService` today; a server-backed one later.
abstract interface class AuthService {
  /// The account for [email] and [password]; throws [AuthError].
  Future<Account> signIn({required String email, required String password, required DateTime now});

  /// A new account from [form]; throws [AuthError].
  Future<Account> register(Registration form, {required DateTime now});

  /// The account [id], or null.
  Future<Account?> account(String id);

  /// Saves the Profile page for the account [id]. A coach role is only requested, never granted here.
  Future<Account> updateRole(String id, RoleDetails details, {required DateTime now});

  /// Removes the account's sign-in from this phone. Rounds are not touched.
  Future<void> removeAccount(String email);

  /// Removes every account record from this phone (Settings → Erase all data).
  Future<void> removeAll();
}

/// Works out a PBKDF2 hash: off the UI isolate in the app ([PasswordHasher.inIsolate]), directly in tests that run
/// under a fake clock.
typedef HashWork = Future<Uint8List> Function(String password, Uint8List salt, int iterations);

/// PBKDF2-HMAC-SHA256 (Swift: `PasswordHasher`).
abstract final class PasswordHasher {
  /// OWASP's 2023 figure for PBKDF2-SHA256.
  static const defaultIterations = 600000;

  static final _random = Random.secure();

  /// [count] random bytes.
  static Uint8List salt([int count = 16]) => Uint8List.fromList([for (var i = 0; i < count; i++) _random.nextInt(256)]);

  /// The hash, worked out in a new isolate so the screen never stalls (about half a second on this PC).
  static Future<Uint8List> inIsolate(String password, Uint8List salt, int iterations) =>
      Isolate.run(() => Pbkdf2.deriveKey(password, salt, iterations));

  /// The hash, worked out here.
  static Future<Uint8List> direct(String password, Uint8List salt, int iterations) async =>
      Pbkdf2.deriveKey(password, salt, iterations);

  /// Compares without stopping at the first different byte.
  static bool equal(Uint8List a, Uint8List b) {
    if (a.length != b.length || a.isEmpty) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}

/// One account's stored sign-in.
final class _Record {
  _Record({
    required this.account,
    required this.salt,
    required this.hash,
    required this.iterations,
    this.failures = 0,
    this.lockedUntil,
  });

  factory _Record.fromJson(Map<String, Object?> j) {
    final account = j['account'], salt = j['salt'], hash = j['hash'], iterations = j['iterations'];
    if (account is! Map || salt is! String || hash is! String || iterations is! int) {
      throw const FormatException('record');
    }
    final locked = j['lockedUntil'];
    return _Record(
      account: Account.fromJson(account.cast<String, Object?>()),
      salt: base64.decode(salt),
      hash: base64.decode(hash),
      iterations: iterations,
      failures: j['failures'] is int ? j['failures']! as int : 0,
      lockedUntil: locked is String ? DateTime.tryParse(locked) : null,
    );
  }

  Account account;
  final Uint8List salt;
  final Uint8List hash;
  final int iterations;
  int failures;
  DateTime? lockedUntil;

  Map<String, Object?> toJson() => {
    'account': account.toJson(),
    'salt': base64.encode(salt),
    'hash': base64.encode(hash),
    'iterations': iterations,
    'failures': failures,
    'lockedUntil': ?lockedUntil?.toUtc().toIso8601String(),
  };
}

/// Accounts on this phone only. One JSON value in the [SecretStore] (the Android Keystore in the app); five wrong
/// passwords in a row lock the account for 30 seconds, doubling up to 15 minutes; an unknown email costs the same
/// work as a wrong password.
final class DeviceAuthService implements AuthService {
  /// Accounts in [store]; [iterations] PBKDF2 rounds (600,000 unless a test needs it fast); [hash] does the work.
  DeviceAuthService({required this.store, this.iterations = PasswordHasher.defaultIterations, HashWork? hash})
    : _hash = hash ?? PasswordHasher.inIsolate;

  /// The key of the accounts value.
  static const key = 'accounts.v1';

  /// Wrong passwords before the first lock.
  static const freeAttempts = 5;

  /// The first lock.
  static const firstLock = Duration(seconds: 30);

  /// The longest lock.
  static const longestLock = Duration(minutes: 15);

  /// PBKDF2 rounds for new accounts.
  final int iterations;

  /// Where the accounts are kept.
  final SecretStore store;
  final HashWork _hash;
  Future<void> _queue = Future.value();

  /// Previews and demo mode: a store that already holds [account] (no password), so Profile saves find it.
  static Future<void> seed(SecretStore store, Account account) => store.set(
    Uint8List.fromList(
      utf8.encode(
        jsonEncode([_Record(account: account, salt: Uint8List(0), hash: Uint8List(0), iterations: 1).toJson()]),
      ),
    ),
    key,
  );

  /// One call at a time, like Swift's actor.
  Future<T> _serial<T>(Future<T> Function() body) {
    final next = _queue.then((_) => body());
    _queue = next.then((_) {}, onError: (Object _) {});
    return next;
  }

  Future<List<_Record>> _load() async {
    try {
      final data = await store.data(key);
      if (data == null) return [];
      final list = jsonDecode(utf8.decode(data));
      if (list is! List) throw const FormatException('accounts');
      return [for (final r in list) _Record.fromJson((r as Map).cast<String, Object?>())];
    } on Object catch (e) {
      TrapLog.auth.error('account store unreadable', public: {'error': e.runtimeType});
      throw AuthProblem.storeUnavailable;
    }
  }

  Future<void> _save(List<_Record> records) async {
    try {
      await store.set(Uint8List.fromList(utf8.encode(jsonEncode([for (final r in records) r.toJson()]))), key);
    } on Object catch (e) {
      TrapLog.auth.error('account store unwritable', public: {'error': e.runtimeType});
      throw AuthProblem.storeUnavailable;
    }
  }

  @override
  Future<Account> signIn({required String email, required String password, required DateTime now}) => _serial(() async {
    final address = AuthRules.cleanEmail(email);
    if (address.isEmpty) throw const AuthMissing('Email');
    if (password.isEmpty) throw const AuthMissing('Password');
    final records = await _load();
    final k = records.indexWhere((r) => r.account.email == address);
    if (k < 0) {
      // the same work as a real check, so a missing account takes as long as a wrong password
      await _hash(password, PasswordHasher.salt(), iterations);
      TrapLog.auth.notice('sign-in failed');
      throw AuthProblem.wrongCredentials;
    }
    final r = records[k];
    final until = r.lockedUntil;
    if (until != null && until.isAfter(now)) throw AuthProblem.locked(_secondsUntil(until, now));
    if (PasswordHasher.equal(await _hash(password, r.salt, r.iterations), r.hash)) {
      r
        ..failures = 0
        ..lockedUntil = null;
      await _save(records);
      TrapLog.auth.notice('signed in');
      return r.account.copy();
    }
    r.failures += 1;
    if (r.failures >= freeAttempts) {
      final ms = min(longestLock.inMilliseconds, firstLock.inMilliseconds * pow(2, r.failures - freeAttempts).toInt());
      r.lockedUntil = now.add(Duration(milliseconds: ms));
    }
    await _save(records);
    TrapLog.auth.notice('sign-in failed', public: {'inARow': r.failures});
    final locked = r.lockedUntil;
    if (locked != null) throw AuthProblem.locked(_secondsUntil(locked, now));
    throw AuthProblem.wrongCredentials;
  });

  static int _secondsUntil(DateTime until, DateTime now) => (until.difference(now).inMilliseconds / 1000).ceil();

  @override
  Future<Account> register(Registration form, {required DateTime now}) => _serial(() async {
    final issues = AuthRules.issues(form, now: now);
    if (issues.isNotEmpty) throw issues.first;
    final records = await _load();
    final email = AuthRules.cleanEmail(form.email);
    if (records.any((r) => r.account.email == email)) throw AuthProblem.emailTaken;
    final account = Account(
      id: _uuid(),
      fullName: AuthRules.cleanName(form.fullName),
      email: email,
      mobile: AuthRules.cleanMobile(form.mobile),
      createdAt: DateText.iso(now),
    );
    final salt = PasswordHasher.salt();
    records.add(
      _Record(account: account, salt: salt, hash: await _hash(form.password, salt, iterations), iterations: iterations),
    );
    await _save(records);
    TrapLog.auth.notice('account created');
    return account.copy();
  });

  @override
  Future<Account?> account(String id) => _serial(() async {
    for (final r in await _load()) {
      if (r.account.id == id) return r.account.copy();
    }
    return null;
  });

  @override
  Future<Account> updateRole(String id, RoleDetails details, {required DateTime now}) => _serial(() async {
    final issues = AuthRules.roleIssues(details, now: now);
    if (issues.isNotEmpty) throw issues.first;
    final records = await _load();
    final k = records.indexWhere((r) => r.account.id == id);
    if (k < 0) throw AuthProblem.storeUnavailable;
    final dob = details.dateOfBirth;
    final a = records[k].account
      ..invitationCode = details.invitationCode.trim()
      ..country = details.country
      ..dateOfBirth = dob == null ? '' : DateText.day(dob)
      ..shooterCategory = details.shooterCategory
      ..shooterCategoryOther = details.shooterCategory == ShooterCategory.other
          ? AuthRules.cleanName(details.shooterCategoryOther)
          : null
      ..nationalShooterID = AuthRules.cleanShooterID(details.nationalShooterID)
      ..issfID = AuthRules.cleanShooterID(details.issfID)
      ..armsLicenseNumber = AuthRules.cleanShooterID(details.armsLicenseNumber)
      ..armsLicenseType = AuthRules.cleanText(details.armsLicenseType)
      ..weaponType = AuthRules.cleanText(details.weaponType)
      ..weaponModel = AuthRules.cleanText(details.weaponModel)
      ..weaponMake = AuthRules.cleanText(details.weaponMake)
      ..weaponMfgDetails = AuthRules.cleanText(details.weaponMfgDetails)
      ..coachClass = details.coachClass
      ..coachCertification = details.coachClass == CoachClass.certified ? details.coachCertification : null
      ..coachGrade = details.coachGrade
      ..issfCoach = details.issfCoach;
    if (details.wantsCoachRole) {
      if (a.role != AccountRole.coach) a.requestedRole = AccountRole.coach;
    } else {
      a.requestedRole = null;
      if (a.role == AccountRole.coach) a.role = AccountRole.athlete;
    }
    await _save(records);
    TrapLog.auth.notice('role details saved');
    return a.copy();
  });

  @override
  Future<void> removeAccount(String email) => _serial(() async {
    final address = AuthRules.cleanEmail(email);
    final records = await _load()
      ..removeWhere((r) => r.account.email == address);
    await _save(records);
    TrapLog.auth.notice('account removed from this device');
  });

  /// The whole value goes, so this works even when what is stored can no longer be read.
  @override
  Future<void> removeAll() => _serial(() async {
    try {
      await store.remove(key);
    } on Object catch (e) {
      TrapLog.auth.error('account store not removed', public: {'error': e.runtimeType});
      throw AuthProblem.storeUnavailable;
    }
    TrapLog.auth.notice('all accounts removed from this device');
  });

  static String _uuid() {
    final b = PasswordHasher.salt();
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join().toUpperCase();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }
}
