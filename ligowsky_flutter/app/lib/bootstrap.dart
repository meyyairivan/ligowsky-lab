// The one place where the app chooses what stands behind its interfaces (the body of Swift's `AppModel.init()`): the
// database file, the finals file, the settings file, the real timer, and since phase A7 the account store (the Android
// Keystore; since ADR-021 nothing signs in, it is read once for an install that had an account and emptied by Erase
// all data), the owner check, the network, power and notification monitors, the weather service with its
// one-shot location, the photo picker and the device facts. The app is free and sells nothing (ADR-024: no store,
// no Premium). Models and screens never name these classes
// (`tool/check_interfaces.dart`).

import 'dart:io';

import 'package:trap_audio/trap_audio.dart';
import 'package:trap_data/trap_data.dart';
import 'package:trap_platform/trap_platform.dart';
import 'package:trap_reports/trap_reports.dart' show ReportAssets;
import 'package:trap_weather/trap_weather.dart';

import 'app_model.dart';
import 'auth.dart';
import 'profile_photo.dart';

/// Where the app's files live under its private data folder (Android: `Context.getFilesDir()`,
/// `/data/user/0/com.arthagnanam.ligowsky/files`). Decided in phases A5, A6 and A7:
///
/// - `store/LIGOWSKY.sqlite` (with its `-wal` and `-shm` beside it): the rounds;
/// - `finals/finals.json`: the finals, apart from the rounds (Swift: `Application Support/Finals/finals.json`);
/// - `state.json`: the settings and the small values that survive a relaunch;
/// - `ProfilePhotos/profile.png`: the profile photo (phase A7; one file since ADR-021, `<account id>.png` before);
/// - `secrets/accounts.v1.bin`: the accounts an install made under ADR-018, encrypted under an Android Keystore key
///   (phase A7, written by Kotlin); no longer written, removed by Erase all data.
///
/// All are app-private and excluded from Android backup (gate A3 row 7). Recordings are not here: the audio plugin
/// keeps them in the app's external files folder (gate A4). Files made for the share sheet are not here either: they
/// go to the cache folder `share/` ([FileSharing.folder]).
abstract final class AppFiles {
  /// The folder of the database, inside the data folder.
  static const storeFolder = 'store';

  /// The folder of the finals file, inside the data folder.
  static const finalsFolder = 'finals';

  /// The folder of the profile photos, inside the data folder.
  static const photosFolder = 'ProfilePhotos';

  /// The database file under [data].
  static File database(Directory data) =>
      TrapDatabase.fileIn(Directory('${data.path}${Platform.pathSeparator}$storeFolder'));

  /// The folder of the finals file under [data]; the file in it is `finals.json`.
  static Directory finals(Directory data) => Directory('${data.path}${Platform.pathSeparator}$finalsFolder');

  /// The settings file under [data].
  static File state(Directory data) => File('${data.path}${Platform.pathSeparator}${FileKeyValueStore.fileName}');

  /// The profile photos under [data].
  static Directory photos(Directory data) => Directory('${data.path}${Platform.pathSeparator}$photosFolder');
}

/// Builds the app as it ships: rounds in the database under [folders], finals in their file beside it, the
/// microphone timer, the phone's screen flag, haptics, share sheet and pickers, the account store of ADR-018 (read
/// once, never written: ADR-021), and the monitors. When the database cannot be opened the app runs on in-memory stores and says so.
///
/// Nothing here reaches the network: the weather service is only called after a weather action or the automatic
/// fill (gate A7 row 4) and no permission is asked here (gate A7 row 6).
Future<AppModel> openApp({
  AppFolders folders = const ChannelAppFolders(),
  ShotTimerControlling? timer,
  ScreenAwake screen = const ChannelScreenAwake(),
  LaunchScreen launchScreen = const ChannelLaunchScreen(),
  Haptics haptics = const SystemHaptics(),
  FileSharing sharing = const ChannelFileSharing(),
  FilePicking picker = const ChannelFilePicking(),
  ReportAssets? reports,
}) async {
  RoundRepository repository;
  FinalsStore finals;
  KeyValueStore defaults;
  File? storeFile;
  ProfilePhotos? photos;
  String? problem;
  try {
    final data = await folders.data();
    final file = AppFiles.database(data);
    await file.parent.create(recursive: true);
    final database = DriftRoundRepository(TrapDatabase.open(file));
    try {
      await database.count(); // opens the file and runs the migrations now, not at the first save
    } on Object {
      await database.close();
      rethrow;
    }
    repository = database;
    storeFile = file;
    finals = FileFinalsStore(AppFiles.finals(data));
    defaults = await FileKeyValueStore.open(AppFiles.state(data));
    photos = ProfilePhotos(AppFiles.photos(data));
  } on Object catch (e) {
    TrapLog.data.error('store failed to open', public: {'error': e.runtimeType});
    repository = InMemoryRoundRepository();
    finals = InMemoryFinalsStore();
    defaults = MemoryKeyValueStore();
    problem = AppModel.storeProblemText;
  }
  final live = timer == null ? LiveTimer() : null;
  RecordingsStore? recordings;
  if (live != null) {
    try {
      final folder = await live.channel.recordingsFolder();
      if (folder.isNotEmpty) recordings = RecordingsStore(Directory(folder));
    } on Object {
      // Settings → Data then shows no round audio
    }
  }
  return AppModel.open(
    repository: repository,
    finalsStore: finals,
    timer: timer ?? live!.session,
    defaults: defaults,
    screen: screen,
    launchScreen: launchScreen,
    haptics: haptics,
    sharing: sharing,
    picker: picker,
    photoPicker: const ChannelPhotoPicking(),
    reports: reports,
    storeProblem: problem,
    authService: DeviceAuthService(store: const KeystoreSecretStore()),
    photos: photos,
    weatherService: OpenMeteoClient(),
    location: const ChannelLocation(),
    network: ChannelNetworkMonitor(),
    power: ChannelPowerMonitor(),
    notifier: const LocalNotifier(),
    recordings: recordings,
    storeFile: storeFile,
    deviceFacts: DeviceFacts.read,
  );
}
