// Port of Packages/TrapApp/Sources/TrapApp/AppModel.swift: the store, the timer, the Record and Finals models, the
// optional profile, the weather fill, the coach links, and the platform behaviour of ADR-010 to ADR-012 (lifecycle,
// power, network, the unfinished-round reminder). Platform behaviour is wired here, not in screens.
//
// ADR-021 (26 Nov 2026): no sign-in is needed. The shooter's name and photo are an optional profile on the phone
// (Settings → Profile). ADR-032 (9 Dec 2026): an optional account on the device comes back under Settings →
// Account, with the Profile page of athlete details; the app still opens on Home, and a session is kept across
// launches. An account's name and photo become the profile once (`auth.adopted`).

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:trap_audio/trap_audio.dart' show ShotTimerControlling;
import 'package:trap_core/trap_core.dart';
import 'package:trap_data/trap_data.dart' show FinalsStore, RoundRepository;
import 'package:trap_io/trap_io.dart';
import 'package:trap_platform/trap_platform.dart';
import 'package:trap_reports/trap_reports.dart' show ReportAssets, loadReportAssets;
import 'package:trap_weather/trap_weather.dart';

import 'app_settings.dart';
import 'auth.dart';
import 'auth_model.dart';
import 'coach_links.dart';
import 'finals_model.dart';
import 'home_stats.dart';
import 'profile_photo.dart';
import 'record_model.dart';
import 'weather_model.dart';
import 'whats_new.dart';

/// No weather: tests and demo mode, where nothing may reach the network.
final class NoWeatherService implements WeatherService {
  /// The service.
  const NoWeatherService();

  @override
  Future<WeatherSample> current({required double latitude, required double longitude}) async =>
      throw const HttpError.transport(TransportFailure.offline);
}

/// The app's object graph, built once at launch: the store, the timer, the monitors and the screen models.
/// It takes the interfaces only; `bootstrap.dart` and `demo_mode.dart` choose what stands behind them.
class AppModel extends ChangeNotifier with LifecycleParticipant {
  AppModel._({
    required this.repository,
    required this.timer,
    required this.record,
    required this.finals,
    required this.defaults,
    required this.screen,
    required this.launchScreen,
    required this.launchWasDark,
    required this.haptics,
    required this.sharing,
    required this.picker,
    required this.photoPicker,
    required this.reports,
    required this.auth,
    required this.photos,
    required this.weather,
    required this.coaching,
    required this.network,
    required this.power,
    required this.notifier,
    required this.recordings,
    required this.storeFile,
    required this.deviceFacts,
    required this._settings,
    required this.storeProblem,
    required this._whatsNewPending,
    required this._version,
  }) {
    _wasRunning = timer.isRunning;
    _recordedBefore = record.round.recorded;
    record
      ..addListener(_recordChanged)
      ..timerChanges.addListener(_timerMayHaveChanged);
    auth.addListener(_authChanged);
    lifecycle.add(this);
    _authChanged();
  }

  /// Builds the app on the given stores, timer and services. The settings come from [defaults]; the Record model
  /// reopens the round that was being recorded, the finals model the final. Without [reports] the fonts and the logo
  /// of the printed pages are read from the app's own bundle.
  ///
  /// The services a test does not name are inert: no network, no location, no notifications, no photo picker.
  ///
  /// The app opens on Home whoever uses it (ADR-021). A stored session is reopened here, so the optional account
  /// (ADR-032) stays signed in across launches; its name and photo become the profile once. Rounds are never tied
  /// to the account. [account] and [profileFirst] set the sign-in model's state directly (demo mode, tests).
  static Future<AppModel> open({
    required RoundRepository repository,
    required FinalsStore finalsStore,
    required ShotTimerControlling timer,
    required KeyValueStore defaults,
    required ScreenAwake screen,
    LaunchScreen? launchScreen,
    required Haptics haptics,
    required FileSharing sharing,
    required FilePicking picker,
    PhotoPicking? photoPicker,
    ReportAssets? reports,
    AppSettings? settings,
    String? storeProblem,
    required AuthService authService,
    Account? account,
    bool profileFirst = false,
    ProfilePhotos? photos,
    WeatherService? weatherService,
    LocationOnce? location,
    NetworkMonitor? network,
    PowerMonitor? power,
    LocalNotifying? notifier,
    CoachingModel? coaching,
    RecordingsStore? recordings,
    File? storeFile,
    Future<DeviceFacts> Function()? deviceFacts,
    String version = AppInfo.version,
  }) async {
    final s = settings ?? AppSettings.load(defaults);
    // "What's new" (ADR-022): a fresh install keeps the version and shows nothing; a changed version shows the
    // screen once, and the version is kept when it is shown ([whatsNewShown]). Nothing is asked or fetched.
    final launch = WhatsNew.atLaunch(seen: defaults.string(AppState.whatsNewSeenKey), current: version);
    if (launch == WhatsNewLaunch.keepVersion) await defaults.set(AppState.whatsNewSeenKey, version);
    if (account == null) await _adoptAccount(authService, defaults, s, photos);
    final auth = AuthModel(
      service: authService,
      defaults: defaults,
      photos: photos,
      signedIn: account,
      profileFirst: profileFirst,
    );
    await auth.restore();
    final record = await RecordModel.open(repository: repository, timer: timer, settings: s, defaults: defaults);
    // the launch screen of this start, then the next ones follow the Dark theme setting (ADR-029)
    final launchGround = launchScreen ?? NoLaunchScreen();
    final launchWasDark = await launchGround.wasDark();
    unawaited(launchGround.setDark(on: s.darkTheme));
    return AppModel._(
      repository: repository,
      timer: timer,
      record: record,
      finals: await FinalsModel.open(store: finalsStore, defaults: defaults),
      defaults: defaults,
      screen: screen,
      launchScreen: launchGround,
      launchWasDark: launchWasDark,
      haptics: haptics,
      sharing: sharing,
      picker: picker,
      photoPicker: photoPicker ?? ScriptedPhotoPicking(),
      reports: reports ?? await loadReportAssets(rootBundle),
      auth: auth,
      photos: photos,
      weather: WeatherModel(
        service: weatherService ?? const NoWeatherService(),
        location: location ?? ScriptedLocation(error: WeatherError.locationUnavailable),
      ),
      coaching: coaching ?? CoachingModel(),
      network: network ?? NetworkMonitor(),
      power: power ?? PowerMonitor(),
      notifier: notifier ?? const SilentNotifier(),
      recordings: recordings,
      storeFile: storeFile,
      deviceFacts: deviceFacts ?? () async => DeviceFacts.unknown,
      settings: s,
      storeProblem: storeProblem,
      whatsNewPending: launch == WhatsNewLaunch.show,
      version: version,
    );
  }

  /// The Record and Timer screens' model.
  final RecordModel record;

  /// Finals (30 targets, eliminations), kept apart from the rounds.
  final FinalsModel finals;

  /// Where rounds are kept.
  final RoundRepository repository;

  /// The shot timer.
  final ShotTimerControlling timer;

  /// Small values that survive a relaunch.
  final KeyValueStore defaults;

  /// Keeps the display on while timing.
  final ScreenAwake screen;

  /// The system launch screen's ground, kept in step with the Dark theme setting (ADR-029).
  final LaunchScreen launchScreen;

  /// Whether the launch screen of this start was dark: the ground the logo animation opens on.
  final bool launchWasDark;

  /// Short vibrations.
  final Haptics haptics;

  /// The share sheet.
  final FileSharing sharing;

  /// The file picker.
  final FilePicking picker;

  /// The photo picker (Profile).
  final PhotoPicking photoPicker;

  /// The fonts and the logo the printed pages and the report cards are drawn with.
  final ReportAssets reports;

  /// Sign-in and the account: not used by the shipped app (ADR-021), kept for the server release.
  final AuthModel auth;

  /// The profile photo's store; null where there is none (tests, a store that did not open).
  final ProfilePhotos? photos;

  /// The name of the profile photo's file.
  static const profilePhotoID = 'profile';

  /// What the shooter reads when Erase all data could not remove everything.
  static const eraseProblem = DisplayError(
    'Not everything could be erased.',
    recovery: 'Restart the device, then try again.',
  );

  /// The weather fill.
  final WeatherModel weather;

  /// Coach ↔ athlete links; sample data until the server exists.
  final CoachingModel coaching;

  /// The network the weather fill would use.
  final NetworkMonitor network;

  /// Battery, battery saver and heat, and the advice for the Timer screen.
  final PowerMonitor power;

  /// The unfinished-round reminder.
  final LocalNotifying notifier;

  /// Round audio on disk, for Settings → Data; null where there is none (tests).
  final RecordingsStore? recordings;

  /// The database file, for Settings → Data; null for an in-memory store.
  final File? storeFile;

  /// The phone and the installed app, for the support bundle.
  final Future<DeviceFacts> Function() deviceFacts;

  /// Turns the app's phase changes into the four lifecycle calls (ADR-010).
  final LifecycleCoordinator lifecycle = LifecycleCoordinator();

  /// Set when the store could not open; the app runs on an in-memory store and says so.
  final String? storeProblem;

  /// What the shooter reads when the database cannot be opened.
  static const storeProblemText =
      'Your rounds could not be opened. New rounds are kept only until the app closes. '
      'Restart the device, then open the app again.';

  AppSettings _settings;
  bool _whatsNewPending;
  final String _version;
  int _libraryVersion = 0;
  bool _wasRunning = false;
  int _recordedBefore = 0;
  bool _askedReminder = false;
  Uint8List? _photo;
  bool _photoRead = false;

  /// The settings in force.
  AppSettings get settings => _settings;

  /// True from a launch whose version differs from the one this install last saw, until "What's new" has been
  /// shown ([whatsNewShown]). Never true on a fresh install.
  bool get whatsNewPending => _whatsNewPending;

  /// "What's new" is on screen: keep the version, so it is not shown again for it.
  Future<void> whatsNewShown() async {
    if (!_whatsNewPending) return;
    _whatsNewPending = false;
    await defaults.set(AppState.whatsNewSeenKey, _version);
  }

  /// Bumped whenever rounds change outside the Record screen (import, delete), so lists reload.
  int get libraryVersion => _libraryVersion;

  /// The shooter's name on reports, session ids and Home: Settings → Profile. Optional, so it may be "".
  String get shooterName => _settings.profile.name;

  /// The profile photo, or null. Read from its file once, then kept until [profileChanged].
  Uint8List? get profilePhoto {
    if (!_photoRead) {
      _photo = photos?.load(profilePhotoID);
      _photoRead = true;
    }
    return _photo;
  }

  /// The profile photo changed: Home and Settings draw it again.
  void profileChanged() {
    _photoRead = false;
    notifyListeners();
  }

  /// A signed-in install's account gives the profile its name and photo, once ([AuthModel.adoptedKey]); later
  /// the profile name is the shooter's to change. The session is kept (ADR-032). When the record cannot be read
  /// now, nothing is marked and the next launch tries again; when the account is gone, [AuthModel.restore] ends
  /// the session.
  static Future<void> _adoptAccount(
    AuthService service,
    KeyValueStore defaults,
    AppSettings settings,
    ProfilePhotos? photos,
  ) async {
    final id = defaults.string(AuthModel.sessionKey);
    if (id == null || defaults.string(AuthModel.adoptedKey) != null) return;
    final Account? a;
    try {
      a = await service.account(id);
    } on Object {
      TrapLog.auth.notice('account record not readable at launch; next launch tries again');
      return;
    }
    if (a == null) return;
    if (a.fullName.isNotEmpty && a.fullName != settings.profile.name) {
      settings.profile.name = a.fullName;
      await settings.save(defaults);
    }
    photos?.adopt(from: a.id, to: profilePhotoID);
    await defaults.set(AuthModel.adoptedKey, 'true');
    TrapLog.auth.notice('account kept as the profile');
  }

  /// The profile name is taken from [account] when Settings has none (the name ends every session id), and the
  /// account's photo when the profile has none. Called whenever the account changes.
  void fillProfileFrom(Account account) {
    if (_settings.profile.name.isEmpty || _settings.profile.dateOfBirth.isEmpty) {
      update((s) {
        if (s.profile.name.isEmpty) s.profile.name = account.fullName;
        if (s.profile.dateOfBirth.isEmpty) s.profile.dateOfBirth = account.dateOfBirth;
      });
    }
    final store = photos;
    if (store != null && store.load(profilePhotoID) == null && store.load(account.id) != null) {
      store.adopt(from: account.id, to: profilePhotoID);
      profileChanged();
    }
  }

  /// Settings → Erase all data: rounds, finals, round audio, the profile with its photo, files made for sharing
  /// and any stored account record go from this phone. The timer and display settings stay. Every part is tried;
  /// null when all of them went, otherwise the line to show.
  Future<DisplayError?> eraseAllData() async {
    var failed = false;
    Future<void> part(String name, FutureOr<void> Function() body) async {
      try {
        await body();
      } on Object catch (e) {
        failed = true;
        TrapLog.data.error('erase failed', public: {'part': name, 'error': e.runtimeType});
      }
    }

    await part('timer', record.stopTimer);
    // the profile first, so the fresh round carries no name
    update((s) => s.profile = Profile());
    await part('rounds', () async {
      await record.saved;
      await repository.deleteAll();
    });
    await part('round', record.reset);
    await part('finals', finals.eraseAll);
    await part('recordings', () {
      final store = recordings;
      if (store == null) return;
      for (final r in store.list()) {
        store.delete(r);
      }
    });
    await part('photos', () => photos?.removeAll());
    await part('account', auth.eraseAll);
    await part('shared', () async {
      final folder = await sharing.folder();
      if (!folder.existsSync()) return;
      for (final f in folder.listSync().whereType<File>()) {
        f.deleteSync();
      }
    });
    await part('reminders', notifier.cancelAll);
    _recordedBefore = 0;
    _photoRead = false;
    TrapLog.data.notice('all data erased', public: {'complete': !failed});
    libraryChanged();
    return failed ? eraseProblem : null;
  }

  /// Changes the settings, saves them and hands them to the Record model.
  void update(void Function(AppSettings settings) change) {
    final s = _settings.copy();
    change(s);
    if (s == _settings) return;
    if (s.darkTheme != _settings.darkTheme) unawaited(launchScreen.setDark(on: s.darkTheme));
    _settings = s;
    unawaited(s.save(defaults));
    record.apply(s);
    if (!s.unfinishedReminder) unawaited(notifier.cancelAll());
    notifyListeners();
  }

  /// Rounds changed outside the Record screen.
  void libraryChanged() {
    _libraryVersion += 1;
    notifyListeners();
  }

  // Home's filters, kept across launches (Swift: `@AppStorage("home.period")`, `@AppStorage("home.type")`).

  /// Home's period filter.
  HomePeriod get homePeriod => HomePeriod.fromRaw(defaults.string(AppState.homePeriodKey)) ?? HomePeriod.month;

  set homePeriod(HomePeriod p) {
    unawaited(defaults.set(AppState.homePeriodKey, p.rawValue));
    notifyListeners();
  }

  /// Home's type filter.
  HomeTypeFilter get homeType => HomeTypeFilter.fromRaw(defaults.string(AppState.homeTypeKey)) ?? HomeTypeFilter.all;

  set homeType(HomeTypeFilter t) {
    unawaited(defaults.set(AppState.homeTypeKey, t.rawValue));
    notifyListeners();
  }

  /// The screen stays on only while the timer runs (phase A5, build item 3).
  void _timerMayHaveChanged() {
    final running = timer.isRunning;
    if (running == _wasRunning) return;
    _wasRunning = running;
    unawaited(screen.keep(on: running));
  }

  /// The first target of a round with the reminder on asks for the notification permission (Android 13 and later;
  /// owner's decision, 20 Nov 2026), because Android cannot ask while the app goes to the background, where iOS does.
  /// Asked once: after the answer the status is no longer "not determined".
  void _recordChanged() {
    final recorded = record.round.recorded;
    final first = _recordedBefore == 0 && recorded > 0;
    _recordedBefore = recorded;
    if (!first || !_settings.unfinishedReminder || _askedReminder) return;
    _askedReminder = true;
    unawaited(_askReminder());
  }

  Future<void> _askReminder() async {
    if (await notifier.authorizationStatus() == NotificationPermission.notDetermined) {
      await notifier.requestAuthorizationIfNeeded();
    }
  }

  /// The account changed (signed in, restored, saved): the profile takes what it lacks from it, and Settings
  /// draws its Account card again.
  void _authChanged() {
    final a = auth.account;
    if (a != null) fillProfileFrom(a);
    notifyListeners();
  }

  // lifecycle (ADR-010, ADR-011)

  /// The app is about to lose the screen (a call, the app switcher): save.
  @override
  void appWillResignActive() {
    unawaited(record.persist());
  }

  /// The app left the screen: save the round and stop timing, and schedule the reminder for an unfinished round.
  @override
  void appDidEnterBackground() {
    final r = record.round;
    final unfinished = r.hasData && !r.isComplete;
    unawaited(record.enteredBackground());
    _wasRunning = false;
    unawaited(screen.keep(on: false));
    if (!unfinished || !_settings.unfinishedReminder) return;
    unawaited(
      notifier.scheduleUnfinishedRound(
        id: r.id,
        sessionId: r.displayTitle,
        targetsLeft: Round.targetCount - r.recorded,
      ),
    );
  }

  /// The app is back: the reminder goes, the inputs are read again (a receiver may have been plugged in meanwhile).
  @override
  void appWillEnterForeground() {
    unawaited(notifier.cancelUnfinishedRound(record.round.id));
    if (!timer.isRunning) unawaited(timer.refreshInputs());
  }

  @override
  void dispose() {
    auth
      ..removeListener(_authChanged)
      ..dispose();
    record
      ..removeListener(_recordChanged)
      ..timerChanges.removeListener(_timerMayHaveChanged)
      ..dispose();
    finals.dispose();
    weather.dispose();
    coaching.dispose();
    super.dispose();
  }
}
