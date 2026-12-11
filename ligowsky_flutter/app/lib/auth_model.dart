// Port of the `AuthModel` of Packages/TrapApp/Sources/TrapApp/Auth.swift: the signed-in state for the screens.
//
// The session (the account id) lives in the app's key-value store, so it ends when the app is uninstalled. Sign-in
// was required by ADR-018 (13 Nov 2026); ADR-021 (26 Nov 2026) dropped that. The app opens on Home and `AuthGate`
// is not in its widget tree. ADR-032 (9 Dec 2026): the account is optional, reached from Settings → Account, and a
// session is kept across launches (`AppModel.open` calls `restore`).

import 'package:flutter/foundation.dart';
import 'package:trap_core/trap_core.dart' show DisplayError;
import 'package:trap_platform/trap_platform.dart';

import 'auth.dart';
import 'profile_photo.dart';

/// Restoring the last session, signed out, or signed in.
sealed class AuthState {
  const AuthState();
}

/// The last session is being reopened (the splash).
final class AuthRestoring extends AuthState {
  /// The state.
  const AuthRestoring();
}

/// Nobody is signed in (Sign in).
final class AuthSignedOut extends AuthState {
  /// The state.
  const AuthSignedOut();
}

/// [account] is signed in.
final class AuthSignedIn extends AuthState {
  /// Signed in as [account].
  const AuthSignedIn(this.account);

  /// Who.
  final Account account;
}

/// The signed-in state for the screens.
class AuthModel extends ChangeNotifier {
  /// A model over [service]. With [signedIn] it starts signed in (demo mode, tests); otherwise it reads the session
  /// from [defaults].
  AuthModel({
    required this._service,
    required KeyValueStore defaults,
    this._photos,
    Account? signedIn,
    bool profileFirst = false,
    DateTime Function()? now,
  }) : _defaults = defaults,
       _now = now ?? DateTime.now {
    if (signedIn != null) {
      _state = AuthSignedIn(signedIn);
      _profileFirst = profileFirst;
    } else {
      _state = _launchState(defaults);
    }
  }

  /// Where the session id is kept.
  static const sessionKey = 'auth.accountID';

  /// True once the account's name and photo were given to the profile (`AppModel.open`), and after any sign-in.
  static const adoptedKey = 'auth.adopted';

  /// Set by builds that offered "Continue without an account"; cleared at launch and never read.
  static const retiredGuestKey = 'auth.guest';

  final AuthService _service;
  final KeyValueStore _defaults;
  final ProfilePhotos? _photos;
  final DateTime Function() _now;
  late AuthState _state;
  bool _profileFirst = false;
  bool _busy = false;

  /// Where the screens are.
  AuthState get state => _state;

  /// True right after Sign in or Create account: the Profile page opens before Home. Not remembered: a relaunch
  /// opens Home.
  bool get profileFirst => _profileFirst;

  /// A request is running.
  bool get busy => _busy;

  /// The signed-in account, or null.
  Account? get account => switch (_state) {
    AuthSignedIn(:final account) => account,
    _ => null,
  };

  /// The photos, for the avatar.
  ProfilePhotos? get photos => _photos;

  static AuthState _launchState(KeyValueStore defaults) {
    // ignore: discarded_futures, the in-memory value is cleared at once and the file follows
    defaults.set(retiredGuestKey, null);
    return defaults.string(sessionKey) != null ? const AuthRestoring() : const AuthSignedOut();
  }

  void _set(AuthState s) {
    _state = s;
    notifyListeners();
  }

  /// Reopens the last session at launch.
  Future<void> restore() async {
    if (_state is! AuthRestoring) return;
    final id = _defaults.string(sessionKey);
    Account? a;
    if (id != null) {
      try {
        a = await _service.account(id);
      } on Object {
        // the record cannot be read now (the device is locked): signed out for this run, the session stays
        _set(const AuthSignedOut());
        return;
      }
    }
    if (a == null) {
      await _defaults.set(sessionKey, null);
      _set(const AuthSignedOut());
      return;
    }
    _set(AuthSignedIn(a));
  }

  /// Null when signed in; otherwise the line to show.
  Future<DisplayError?> signIn({required String email, required String password}) =>
      _run(() => _service.signIn(email: email, password: password, now: _now()));

  /// Null when the account was made; otherwise the line to show.
  Future<DisplayError?> register(Registration form) => _run(() => _service.register(form, now: _now()));

  /// Settings → Account → Profile. Null when saved; otherwise the line to show.
  Future<DisplayError?> updateRole(RoleDetails details) async {
    final a = account;
    if (a == null) return null;
    _busy = true;
    notifyListeners();
    try {
      _state = AuthSignedIn(await _service.updateRole(a.id, details, now: _now()));
      return null;
    } on Object catch (e) {
      return DisplayError.any(e, fallback: 'Something went wrong. Try again.');
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Leaves the Profile page for Home, saved or skipped.
  void finishProfile() {
    _profileFirst = false;
    notifyListeners();
  }

  /// Back to Sign in.
  Future<void> signOut() async {
    await _defaults.set(sessionKey, null);
    _profileFirst = false;
    _set(const AuthSignedOut());
    TrapLog.auth.notice('signed out');
  }

  /// Settings → Delete account: removes the signed-in account from this phone and signs out. Rounds, settings and
  /// recordings stay.
  Future<DisplayError?> deleteAccount() async {
    final a = account;
    if (a == null) return null;
    try {
      await _service.removeAccount(a.email);
    } on Object catch (e) {
      return DisplayError.any(e);
    }
    _photos?.remove(a.id);
    await signOut();
    return null;
  }

  /// Settings → Erase all data: every account record goes from this phone, with the session. Throws what the
  /// service throws.
  Future<void> eraseAll() async {
    await _service.removeAll();
    await _defaults.set(sessionKey, null);
    _profileFirst = false;
    _set(const AuthSignedOut());
  }

  /// Forgot password, while there is no server to send a reset link: the sign-in for [email] is removed from this
  /// phone so a new account can be made. Rounds stay. No fingerprint, face or screen-lock check (owner's decision,
  /// 10 Dec 2026, App Store handover): the app asks for no biometric permission.
  Future<DisplayError?> resetOnDevice(String email) async {
    try {
      await _service.removeAccount(email);
      return null;
    } on Object catch (e) {
      return DisplayError.any(e);
    }
  }

  Future<DisplayError?> _run(Future<Account> Function() body) async {
    _busy = true;
    notifyListeners();
    try {
      final a = await body();
      await _defaults.set(sessionKey, a.id);
      await _defaults.set(adoptedKey, 'true');
      _profileFirst = true;
      _state = AuthSignedIn(a);
      return null;
    } on Object catch (e) {
      return DisplayError.any(e, fallback: 'Something went wrong. Try again.');
    } finally {
      _busy = false;
      notifyListeners();
    }
  }
}
