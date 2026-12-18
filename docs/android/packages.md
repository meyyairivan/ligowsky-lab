# LIGOWSKY LAB Android — audited packages

Rule 5 of `docs/android/phases.md` and ADR‑019: nothing from pub.dev is added before it is audited and listed here
with its version pinned. Vendored C code is listed with its version and SHA‑256.

For each package: what it does and why the SDK cannot; source read for network calls, telemetry and analytics (none
allowed); Android permissions and manifest entries it adds; transitive packages; publisher, licence, last release.

## Toolchain (fixed at gate A0)

| Item | Version | Note |
|---|---|---|
| Flutter | 3.50.0 stable (Dart 3.14.0) | `flutter --version`, 20 Nov 2026 |
| minSdk | 26 (Android 8.0) | AAudio exists from API 26; `AAudioStream_getInputPreset` needs API 28 and is looked up at run time |
| compileSdk / targetSdk | 36 | Flutter 3.50 defaults |
| NDK / CMake | Flutter's default NDK / 3.22.1 | 16 KB page size link option set |

## Vendored C

| Library | Version | File | SHA‑256 | Licence | Audit |
|---|---|---|---|---|---|
| miniaudio | 0.11.26 (31 Oct 2026) | `miniaudio.h`, from `github.com/mackron/miniaudio` tag `0.11.26` | `6B376C7FBB1352BA1E0E432AB66069B335EA9405E45CB6C30B97EF0F3C9C3E0E` | public domain or MIT‑0 | Single header, no network code, no telemetry. Built with `MA_ENABLE_ONLY_SPECIFIC_BACKENDS` + `MA_ENABLE_AAUDIO` and without decoding, encoding, generation, resource manager, node graph and engine, so only device capture is compiled. Adds no permission (the app declares `RECORD_AUDIO`). |
| miniaudio, **LIGOWSKY patch** (21 Nov 2026, phase D0, owner's choice) | 0.11.26 + `wasapi.rawCapture` | `packages/trap_audio/android/src/main/cpp/miniaudio.h` (the one copy both platforms build); the change as a diff against the tag: `packages/trap_audio/windows/miniaudio-raw-capture.patch` (32 changed lines, every added line marked `LIGOWSKY patch`); the unpatched tag file is still `ligowsky_flutter/spike/android/app/src/main/cpp/miniaudio.h` (SHA above) until the spike is deleted | `0065094B469B996EB0A13F41CED5F36924D45633C59AD70BF82E03E9D678D5B2` | as above | WASAPI only (`#ifdef` region of the WASAPI backend; the Android build does not compile it). One config switch, `ma_device_config.wasapi.rawCapture`: the existing pre-`Initialize` `IAudioClient2::SetClientProperties` call (offload) also carries `AUDCLNT_STREAMOPTIONS_RAW` for a capture stream, and `ma_device.wasapi.rawCaptureActive` says whether Windows accepted it. With the switch off (the zeroed default) the code path is the original's. No new API calls, no network. **An upgrade of miniaudio must re-apply this patch** (`patch -p0 < miniaudio-raw-capture.patch` from the folder of the new header, then compare by eye) and record the new SHA here. |

## pub.dev packages added by us

| Package | Version | Where | Audit |
|---|---|---|---|
| `material_ui` | 1.11.1 (exact) | spike (the screen); from A1 `trap_design` and `app` | The Flutter team's Material widgets, moved out of the SDK in Flutter 3.47 (repository `flutter/packages`, BSD‑3, "Copyright 2013 The Flutter Authors"). The SDK's `package:flutter/material.dart` is deprecated in its favour. Source in the pub cache searched for `HttpClient`, `package:http`, `Socket`, analytics and telemetry: none (the only `dart:io` use is `Platform`; "analytics" appears only as icon names). No `AndroidManifest.xml`, so no permission. Depends on `cupertino_ui`, `collection`, `intl`, `material_color_utilities`, `vector_math` and the SDK, all already brought in by Flutter itself (below). |
| `flutter_lints` | 6.0.0 (exact in the workspace; `^6.0.0` in the spike, locked to 6.0.0) | dev dependency only: spike, and from A1 the workspace root and all eight packages | Lint rule list from the Flutter team (publisher flutter.dev, BSD‑3). Not in the app. Came with `flutter create`. |

Apart from `material_ui` the A0 spike uses `dart:ffi`, `dart:isolate`, `dart:io` and a `MethodChannel` only;
`cupertino_icons` from the template was removed. `package:ffi` and `path_provider` were deliberately not added (the
C side owns the read buffer; Kotlin returns the files folder).

## Packages the Flutter SDK itself brings (not chosen by us)

Flutter 3.50 resolves these from pub.dev as dependencies of the SDK's own `flutter` and `flutter_test` packages
(`pubspec.lock` of the spike): `material_ui` 1.11.1, `cupertino_ui` 1.1.7, `material_color_utilities`, `characters`,
`collection`, `meta`, `vector_math`, `intl`, `listen`, and for tests `async`, `matcher`, `test_api`, `leak_tracker*`,
`vm_service` and friends. They are the Flutter team's and move with the Flutter version; A1 pins the Flutter version
and commits `pubspec.lock`.

Note for A1: since Flutter 3.47 `package:flutter/material.dart` is deprecated in favour of
`package:material_ui/material_ui.dart`. The spike already imports the new package (`flutter analyze`: no issues);
`trap_design` should do the same from its first line, with the version pinned exactly as here.

## Phase A1: the workspace (`ligowsky_flutter/pubspec.yaml`)

Nothing new from pub.dev was added in A1. The workspace (app + seven packages, one committed
`ligowsky_flutter/pubspec.lock`) depends directly on exactly two hosted packages, both audited above at the same
versions: `material_ui` 1.11.1 (`trap_design`, `app`) and `flutter_lints` 6.0.0 (dev only). Everything else is the
Flutter SDK (`flutter`, `flutter_test`) and what those bring.

**Pinned Flutter version:** `environment: flutter: 3.50.0` in `ligowsky_flutter/pubspec.yaml` (pub refuses any other
version), and `FLUTTER_VERSION: 3.50.0` in the CI job `flutter-android`, which clones that tag from
`github.com/flutter/flutter` (no third-party setup action). CI runs `flutter pub get --enforce-lockfile`.

**The lock file, in full** (31 entries, 20 Nov 2026): direct dev `flutter_lints` 6.0.0, `flutter_test` (SDK);
transitive, hosted: `material_ui` 1.11.1, `cupertino_ui` 1.1.7, `material_color_utilities` 0.13.0, `characters` 1.4.1,
`collection` 1.19.1, `meta` 1.19.0, `vector_math` 2.4.4, `intl` 0.20.3, `listen` 1.0.1, `lints` 6.1.0 (the rule list
`flutter_lints` includes), and for tests only `async` 2.13.1, `boolean_selector` 2.1.2, `clock` 1.1.3, `fake_async`
1.3.3, `leak_tracker` 11.0.2, `leak_tracker_flutter_testing` 3.0.10, `leak_tracker_testing` 3.0.2, `matcher` 0.12.20,
`path` 1.9.1, `source_span` 1.10.2, `stack_trace` 1.12.2, `stream_channel` 2.1.4, `string_scanner` 1.4.1, `term_glyph`
1.2.2, `test_api` 0.7.14, `vm_service` 15.4.0; from the SDK: `flutter`, `flutter_localizations`, `flutter_test`,
`sky_engine`. All of the transitive ones are the set listed above under "Packages the Flutter SDK itself brings";
none was chosen by us and none is imported by our code except `material_ui`.

**No test package was added for the pure Dart packages.** `trap_core` and the other empty packages take `flutter_test`
(SDK) as their dev dependency, so `package:test` does not have to be audited. Their `lib` stays free of Flutter imports.

## Vendored fonts (A1)

| Font | Files in `ligowsky_flutter/packages/trap_design/fonts/` | SHA‑256 | Licence | Audit |
|---|---|---|---|---|
| Inter 400 / 500 / 600 | `Inter_400Regular.ttf`, `Inter_500Medium.ttf`, `Inter_600SemiBold.ttf` | `a414b48a…08ebb50`, `f1738576…7a9f9cd5`, `f30e9d25…9a161841` | SIL OFL 1.1 (`OFL-Inter.txt` beside them) | Byte-identical copies of the files in `Packages/TrapDesign/Sources/TrapDesign/Resources/Fonts` (same SHA‑256, `sha256sum`, 20 Nov 2026). Data files, no code. |
| Bebas Neue 400 | `BebasNeue_400Regular.ttf` | `830ea186…01193f04` | SIL OFL 1.1 (`OFL-BebasNeue.txt`) | Same: byte-identical to the Swift package's file. |

The Material Icons font comes with `material_ui` (`uses-material-design: true`); the bottom nav and the gallery use it
where the Swift app uses SF Symbols.

## Android manifest (A1)

`app/android/app/src/main/AndroidManifest.xml` declares **no permission**. The debug APK shows
`android.permission.INTERNET` (`aapt2 dump badging app-debug.apk`): it comes from Flutter's template
`src/debug/AndroidManifest.xml`, which the tools need for hot reload and the debugger, and is not in a release build.


## Phase A3: storage (`packages/trap_data`)

Two packages were added from pub.dev, both exact in `packages/trap_data/pubspec.yaml`, both audited on 20 Nov 2026 by
reading the source in the pub cache **before** they were added. They bring 16 more; the lock file went from 31 to 49
entries. `drift_dev` and `build_runner` were **not** added: the table is written as SQL in
`lib/src/schema.dart`, so no code generator and none of its roughly forty packages is needed.

| Package | Version | Where | Audit |
|---|---|---|---|
| `drift` | 2.35.4 (exact; released 8 Nov 2026) | `trap_data` (`lib/src/schema.dart`, `lib/src/drift_repository.dart`) | SQLite access layer: connection, transactions, migrations by `user_version`, a background isolate for the database. The SDK has no SQLite. Publisher simonbinder.eu, repository `github.com/simolus3/drift`, MIT, four releases in the last ten weeks. Source searched for `HttpClient`, `package:http`, `Socket.connect`, `ServerSocket`, `RawSocket`, `WebSocket.connect`, analytics and telemetry in `lib/`: **none**. No `AndroidManifest.xml`, no permission. Used through `GeneratedDatabase`, `NativeDatabase`, `customSelect`, `customStatement`, `transaction` and `MigrationStrategy` only. |
| `sqlite3` | 3.9.1 (exact; released 8 Nov 2026) | `trap_data` (the search function and the WAL setting in `schema.dart`); needed by `drift` | `dart:ffi` bindings to SQLite, and SQLite itself. Same author and publisher as `drift`, repository `github.com/simolus3/sqlite3.dart`, MIT, four releases in the last six weeks. **Run time: no network call, no telemetry** (same search; the only hit is the build hook below). No `AndroidManifest.xml`, no permission. **Build time: one finding, accepted by the owner, see below.** |

### The finding: `sqlite3` downloads a ready-built SQLite when the app or the tests are built

`sqlite3` 3.x has a build hook (`hook/build.dart`, run by `flutter test`, `flutter run` and `flutter build`). By
default it does not compile SQLite: it fetches a ready-built library for the target from the author's GitHub
release, `https://github.com/simolus3/sqlite3.dart/releases/download/sqlite3-3.9.1/<file>`
(`lib/src/hook/compile/description.dart`, `PrecompiledFromGithubAssets`), and checks its SHA-256 against a table
that is part of the package (`lib/src/hook/asset_hashes.dart`); a file with another hash stops the build. The
request carries a User-Agent naming the downloader and its version, nothing about this project.

So: the app makes no call. The **build machine** makes one HTTPS request per target the first time (this PC, and
the CI runner on every clean run), and the SQLite inside the APK is a binary built by the package author's CI, not
by us. It is pinned twice: `pubspec.lock` pins `sqlite3` 3.9.1 by hash, and that package pins each binary by hash.

Files this project uses, with the hashes the package holds:

| Target | File | SHA-256 |
|---|---|---|
| Android arm64 (phones) | `libsqlite3.arm64.android.so` | `e684ef8646ffd48b95bae58bf29c55ffd85acebac2a7118ffde9fd02df37d629` |
| Android arm (old phones) | `libsqlite3.arm.android.so` | `f33868d94e80992af137c7cf046a99406800f15434e289733cf472346be00ed4` |
| Android x64 (emulator) | `libsqlite3.x64.android.so` | `ff28e78c5b790b3eafc15ceface32c3f5626ef80f622a726c60b0b802825699a` |
| Windows x64 (tests on this PC) | `sqlite3.x64.windows.dll` | `643956b011d5c705c6eae79d93085f5b206e4bfecf5d57a05aea3e2242612028` |
| Linux x64 (tests in CI) | `libsqlite3.x64.linux.so` | `0a65852703763619a7a34633b4959b3b86c4103804a4dfe4e8b27b5de1c0647b` (not fetched here; no CI run yet) |

**Owner's decision, 20 Nov 2026, asked in the session before anything was added:** *"Accept the download
(Recommended)"*. The other way stays open without touching the Dart code: put the SQLite source (`sqlite3.c`,
public domain) in the repository with its SHA-256, as `miniaudio.h` is, and set `hooks: user_defines: sqlite3:
source: source` with its path in `ligowsky_flutter/pubspec.yaml`; the NDK then compiles it for Android. It was not
chosen now because the Dart tests on this PC would need a C compiler, and none is installed (no Visual Studio).

SQLite version in the binary: **3.54.1** (`SELECT sqlite_version()`, printed by `test/migration_test.dart`).

Checked on this PC after the first build: the four files the hook fetched
(`ligowsky_flutter/.dart_tool/hooks_runner/shared/sqlite3/build/download-*/`) have exactly the SHA-256 values of the
table (`sha256sum`). The copies inside the APK are smaller (arm64: 1,749,952 bytes against 1,850,176) and so have
other hashes: Gradle strips the symbols when it packs native libraries. The copies Gradle takes in
(`app/build/app/generated/jniLibs/`) still have the pinned hashes.

### What the two bring (16 packages, all transitive)

All sixteen are published by the Dart team (`dart.dev` / `tools.dart.dev` / `labs.dart.dev`, BSD-3,
repositories under `github.com/dart-lang/`). Each was searched like the two above: no network code, no telemetry,
no `AndroidManifest.xml`. (`web` has the browser's `WebSocket` type in its DOM bindings; it is not compiled for
Android.)

| Package | Version | Brought by | In the app? | What it is |
|---|---|---|---|---|
| `convert` | 3.1.2 | `drift` | yes | encoders (hex and so on) |
| `web` | 1.1.2 | `drift`, `sqlite3` | no (browser builds only) | browser API bindings |
| `ffi` | 2.2.0 | `sqlite3` | yes | helpers for `dart:ffi` |
| `typed_data` | 1.4.0 | `sqlite3` | yes | typed buffers |
| `crypto` | 3.0.8 | `sqlite3` | build hook only (SHA-256 of the download) | hashes |
| `hooks` | 2.2.0 | `sqlite3` | build hook only | the build-hook protocol |
| `code_assets` | 2.2.0 | `sqlite3` | build hook only | describes the native library to the build |
| `native_toolchain_c` | 0.19.6 | `sqlite3` | build hook only (used only when SQLite is compiled from source) | finds a C compiler |
| `record_use` | 1.1.1 | `hooks` | build hook only | build-hook records |
| `logging` | 1.3.0 | `hooks`, `native_toolchain_c` | build hook only | log records |
| `pub_semver` | 2.2.1 | `hooks`, `native_toolchain_c` | build hook only | version numbers |
| `yaml` | 3.1.4 | `hooks` | build hook only | YAML parser |
| `glob` | 2.2.0 | `native_toolchain_c` | build hook only | file patterns |
| `file` | 7.0.1 | `glob` | build hook only | file system interface |
| `platform` | 3.2.0 | `native_toolchain_c`, `process` | build hook only | host platform facts |
| `process` | 5.0.6 | `native_toolchain_c` | build hook only | starts the C compiler |

Already in the lock file before A3 and now also used by `drift` or `sqlite3`: `async` 2.13.1, `collection` 1.19.1,
`meta` 1.19.0, `path` 1.9.1, `stack_trace` 1.12.2, `stream_channel` 2.1.4, and through them `source_span`,
`string_scanner`, `term_glyph`. Until A3 these came with `flutter_test` only; from A3 they are in the app.

"In the app?" is read from which library imports the package (`lib/` of `drift` and `sqlite3` against `hook/` and
`lib/src/hook/`), not measured in the APK.

### Not added in A3

`path_provider`: the database and the finals file take their folder from the caller. The app has no screen that
opens them yet; the folder is supplied when the app shell exists (A5) or by `trap_platform` (A7), and whichever
package or Kotlin call gives it is audited then. `drift_dev`, `build_runner`, `sqlite3_flutter_libs` (end of life,
replaced by the hook above), `package:test`: not added.

### Android manifest (A3)

`app/android/app/src/main/AndroidManifest.xml` still declares **no permission**. New on `<application>`:
`android:allowBackup="false"`, `android:fullBackupContent="@xml/backup_rules"`,
`android:dataExtractionRules="@xml/data_extraction_rules"` (gate A3 row 7). `drift` and `sqlite3` add nothing to the
merged manifest; the proof is in `docs/android/gates/A3.md`, row 7.


## Phase A4: timer engine (`packages/trap_audio`)

**Nothing from pub.dev was added.** `trap_audio` depends on the Flutter SDK only: `dart:ffi`, `dart:isolate`,
`dart:io`, and its own method channel and event channel. `package:ffi`, `path_provider`, `permission_handler`,
`audio_session`, `record` and `wakelock` were deliberately not added: the C side owns the read buffer, and the Kotlin
plugin returns the recordings folder, asks for the microphone and reports plug, unplug and focus loss itself. The
lock file is unchanged in its hosted packages (49 entries; `trap_audio` was already a workspace member).

**miniaudio** is the same file as in A0, now at `ligowsky_flutter/packages/trap_audio/android/src/main/cpp/miniaudio.h`
(SHA-256 `6B376C7F…3C9C3E0E`, checked with `sha256sum` after the copy), built with the same switches. The copy in
`spike/` goes when the spike is deleted. New use of its API in A4: `notificationCallback` (disconnects are counted)
and `aaudio.noAutoStartAfterReroute = MA_TRUE` (a stream the system moved to another device stays stopped, so
miniaudio never converts a new device's rate to the old one behind the detector; the Dart session opens a fresh
stream instead).

**Android APIs the Kotlin plugin uses** (all in the platform, no library): `MediaCodec` + `MediaMuxer` (AAC-LC
encoder, MPEG-4 file), `MediaExtractor` + `MediaCodec` (decoder), `AudioTrack` (the beep), `AudioManager`
(`getDevices`, `registerAudioDeviceCallback`, `requestAudioFocus`, `addOnModeChangedListener` from API 31,
`PROPERTY_SUPPORT_AUDIO_SOURCE_UNPROCESSED`), `Application.ActivityLifecycleCallbacks`. No network API.

### Android manifest (A4)

The plugin's manifest adds **one permission, `android.permission.RECORD_AUDIO`**, the first the app declares. It is
asked for when the shooter starts the timer, never at launch. Release APK, `aapt2 dump badging`
(`docs/android/gates/A4/emulator-log.txt`): `uses-permission: name='android.permission.RECORD_AUDIO'` and the app's
own `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`; still no `INTERNET`. No `FOREGROUND_SERVICE`, no
`MODIFY_AUDIO_SETTINGS`, no Bluetooth permission: the timer has no background mode (ADR-010) and takes no Bluetooth
input. Native libraries in the APK: `libtrap_audio.so` (arm64-v8a 92 KB, armeabi-v7a 71 KB, x86_64 100 KB), 16 KB
page size link option set.

## Phase A5: app shell, Home, Record, Timer (`app`)

**Nothing was added to the app.** The shipped app depends on what it depended on after A4: the Flutter SDK,
`material_ui`, and the workspace packages. Deliberately not added:

| Not added | What is used instead |
|---|---|
| `path_provider` | One call in `MainActivity.kt` (channel `ligowsky/folders`, method `filesDir`) returns `Context.getFilesDir()`. Dart sees it through the interface `AppFolders` (`app/lib/platform.dart`), so desktop can put its own folder behind it. |
| `shared_preferences` | The settings and the small values that survive a relaunch are one JSON file, `state.json`, written by `FileKeyValueStore` (`app/lib/app_settings.dart`, `dart:io` only). |
| `wakelock_plus` | The `ligowsky/screen` channel of A4 (`FLAG_KEEP_SCREEN_ON`), now behind the interface `ScreenAwake`. |
| a haptics package | Flutter's own `HapticFeedback` (`package:flutter/services.dart`). No `VIBRATE` permission is needed for it. |
| `package_info_plus` | `AppInfo.version` is a constant; `app/test/gate_test.dart` keeps it equal to `pubspec.yaml`. |
| `provider`, `riverpod` | `ChangeNotifier`, `ListenableBuilder` and one `InheritedWidget` (`AppScope`). |

### One dev dependency: `integration_test` (Flutter SDK)

Gate A5 row 5 asks for `flutter test integration_test`. `integration_test` is part of the Flutter SDK
(`sdk: flutter`, pinned with Flutter 3.50.0) and is a **dev dependency of `app` only**.

**The finding, put to the owner before the test was run:** it brings five entries into `pubspec.lock` (49 → 54),
two of them from pub.dev. Asked on 20 Nov 2026, the owner chose *"Keep it (Recommended)"*.

| Lock entry | Version | From | What it is |
|---|---|---|---|
| `integration_test` | 0.0.0 | Flutter SDK | The test binding that runs a widget test on a device. Has an Android plugin class (`IntegrationTestPlugin`). |
| `flutter_driver` | 0.0.0 | Flutter SDK | `integration_test` depends on it (the host side of a driven test). |
| `fuchsia_remote_debug_protocol` | 0.0.0 | Flutter SDK | `flutter_driver` depends on it. Not used on Android. |
| `webdriver` | 3.2.0, sha256 `28b82ec8…13e5657e` | pub.dev, publisher tools.dart.dev (Google), Apache-2.0 | `flutter_driver` depends on it (`webdriver: any`) to drive a web browser. It is an HTTP client for a WebDriver server. Not used when the device is Android. |
| `sync_http` | 0.3.1, sha256 `7f0cd72e…1014a961` | pub.dev, publisher dart.dev (Google), BSD-3 | `webdriver` depends on it: a synchronous HTTP client on `dart:io` sockets. Not used when the device is Android. |

- Both pub.dev packages exist to make network calls, to a WebDriver server on the developer's machine. Nothing in
  this repository calls them; they are in the lock file because `flutter_driver` lists them.
- All five are `dependency: transitive` (or `direct dev` for `integration_test`) in `pubspec.lock`; none is a
  dependency of the app's `lib/`. `import 'package:integration_test…'` appears only in
  `app/integration_test/round_test.dart`.
- **Not in the release APK.** Flutter leaves dev-dependency plugins out of a release build. Proof, from the release
  APK built in this phase: `docs/android/gates/A5.md`, section "The release APK".
- A debug APK does contain the `integration_test` plugin class; that is the build the integration test runs on.

### Android manifest (A5)

No change: no new permission, no new component. `MainActivity.kt` gained the second channel
(`ligowsky/folders`); it reads one path and creates nothing.


## Phase A6: Rounds, Analysis, Schemes, Finals, exports (`app`, `packages/trap_reports`)

**Nothing from pub.dev was added.** The lock file has the 54 entries it had after A5 (`grep -c` of package names in
`ligowsky_flutter/pubspec.lock`, before and after). `trap_reports` depends on the Flutter SDK, `material_ui` (already
audited) and the workspace packages `trap_core`, `trap_data` and `trap_design`; `test/gate_test.dart` there fails if
another dependency or a network API appears in it.

PDF, PNG, charts, the share sheet and the file picker have no answer in the Flutter SDK alone. Four packages were
audited on 20 Nov 2026 and put to the owner **before anything was added**; the owner chose the way without a package
for each.

| Need | Package looked at | What the audit found | Owner's choice (20 Nov 2026) | What is used instead |
|---|---|---|---|---|
| PDF | `pdf` 3.13.1 (nfet.net, Apache-2.0, 19 Sep 2026; pure Dart, no manifest) | Brings about eleven packages into the app (`archive`, `barcode`, `qr`, `bidi`, `image`, `path_parsing`, `xml`, `petitparser`, `posix`, `args`; `crypto` is there already), roughly 170,000 lines, most unused (barcodes, image codecs). Source searched for network and telemetry: none, **but read at 3.12.0 and `image` 4.3.0**, the versions in this PC's pub cache, not at the latest. Its sister `printing` (PDF to raster, fonts from the network) was never considered | *"Own writer (Recommended)"* | `trap_reports/lib/src/pdf_render.dart` (PDF 1.4, objects and cross-reference table written by hand), `ttf.dart` (reads the four bundled TrueType files, cuts each down to the glyphs used, reads Inter's fixed-width digits from its GSUB table), `png.dart` (reads the logo). `dart:io` inflates and deflates. Fonts are embedded as CID TrueType with a ToUnicode table, so text is selectable |
| PNG | none needed | | | `dart:ui`: the same drawing steps on a `PictureRecorder`, `Picture.toImage`, `toByteData(png)` (`canvas_render.dart`) |
| Charts | `fl_chart` 1.3.1 (flchart.dev, MIT, 9 Nov 2026; brings `equatable`) | **Source not read**: it is not in this PC's pub cache. It could not draw into the PDF in any case | *"Drawn by hand (Recommended)"* | `report_blocks.dart` and `report_sections.dart`: rings, bars, columns, histograms, the break fan and the scatter are drawn as rectangles and paths, once, for the screen and for the PDF |
| Share sheet | `share_plus` 13.3.1 (fluttercommunity.dev, BSD-3, 1 Oct 2026) | Read at 13.3.1: no network or telemetry code. Manifest gains its own `<provider>` and a broadcast `<receiver>`, no permission. Brings about ten lock entries (`share_plus_platform_interface`, `cross_file`, `mime`, `file`, `win32`, `ffi`, `web`, three `url_launcher_*`) and `kotlinx-coroutines` in Gradle | *"Kotlin call (Recommended)"* | `MainActivity.kt`, channel `ligowsky/share`: `Intent.ACTION_SEND` through `androidx.core.content.FileProvider`. Dart sees the interface `FileSharing` (`app/lib/platform.dart`) |
| File import | `file_picker` 13.4.0 (victorcarreras.dev, MIT, 16 Nov 2026; four releases in November) with `android_file_picker` 2.2.0 | Read at those versions: no network or telemetry code. Manifest gains `<queries>` for four document intents, no permission. Brings seven federated packages and `cross_file` | *"Kotlin call (Recommended)"* | `MainActivity.kt`, channel `ligowsky/files`: `Intent.ACTION_OPEN_DOCUMENT` (Storage Access Framework), the picked document read off the main thread with the 50 MB limit. Dart sees the interface `FilePicking` |

### One library used for the first time: `androidx.core` (`FileProvider`)

`androidx.core.content.FileProvider` is not from pub.dev and was not added to any build file: `androidx.core` is
already on the app's classpath as a dependency of Flutter's Android embedding. It was the first time app code names
it. The release APK shows it compiled in (`FileProvider` found in `classes.dex`,
`docs/android/gates/A6/release-apk.txt`). If a later Flutter version stops bringing it, the build fails at
`MainActivity.kt` and the choice is put to the owner then (declare `androidx.core:core`, or a provider of our own).

### Vendored asset (A6)

| File | Where | SHA-256 | Audit |
|---|---|---|---|
| `ligowsky-logo.png` (480 × 240, RGBA, 95,798 bytes) | `packages/trap_reports/assets/` | `0689e3df058c16142adba36691a6d13e2349d4745ef39abec347cd6e599783ac` | Byte-identical copy of `Packages/TrapReports/Sources/TrapReports/Resources/ligowsky-logo.png` (same SHA-256, `sha256sum`, 20 Nov 2026; `trap_reports_test.dart` compares the two files on every run). A picture, no code |

### Android manifest (A6)

`app/android/app/src/main/AndroidManifest.xml` gained **one `<provider>` and no permission**:

- `androidx.core.content.FileProvider`, authority `com.arthagnanam.ligowsky.share`, `android:exported="false"`,
  `android:grantUriPermissions="true"`, paths in `res/xml/share_paths.xml`: the cache folder `share/` (the file just
  made for sharing) and the app's own external files folder (round audio, gate A4). Not the database, not the finals
  file, not the settings. A share grants the receiving app read access to the one file shared.
- The file picker needs no manifest entry and no storage permission: the system shows the picker and hands the app
  the one document picked.

Release APK built in this phase (`docs/android/gates/A6/release-apk.txt`, `aapt2 dump badging` and
`aapt2 dump permissions`): `android.permission.RECORD_AUDIO` and the app's own
`DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`, the same two as after A4 and A5. **No `INTERNET`**, no
`READ_EXTERNAL_STORAGE`, `WRITE_EXTERNAL_STORAGE` or `MANAGE_EXTERNAL_STORAGE`. The merged manifest also lists
`androidx.startup.InitializationProvider` and `androidx.profileinstaller.ProfileInstallReceiver`; both come with
Flutter's embedding, not with this phase (the A5 record printed permissions only, so they were not listed there).


## Phase A7: sign-in, Settings, platform (`app`, `packages/trap_platform`, `packages/trap_weather`)

**Nothing from pub.dev was added.** The lock file has the same 53 hosted entries it had at the start of A7
(`grep -E "^  [a-z_]+:$" ligowsky_flutter/pubspec.lock`, before and after; `flutter pub get --offline` resolved with
no download). `trap_weather` depends on `trap_core` only; `trap_platform` on the Flutter SDK, `trap_core` and
`trap_weather`; the app gained the two workspace packages. Each package's `test/gate_test.dart` fails if another
dependency, a Gradle library or a network API appears in it; `app/test/gate_test.dart` fails if any host other than
`api.open-meteo.com`, or any network API outside `trap_weather`, appears in the shipped sources.

The keystore, biometrics, local notifications, location, the network state and battery saver have no answer in the
Flutter SDK alone. These packages were audited on 20 Nov 2026 and put to the owner **before anything was added**:

| Need | Package looked at | What the audit found (versions in this PC's pub cache) |
|---|---|---|
| Keystore | `flutter_secure_storage` 11.2.0 (repository mogol/flutter_secure_storage) | No network or telemetry code in `lib` or the Android sources. AES-GCM or RSA keys in the Android Keystore, values in SharedPreferences, legacy `EncryptedSharedPreferences` migration code. Brings five federated packages (darwin, linux, platform_interface, web, windows) |
| Biometrics | `local_auth` 3.0.2 with `local_auth_android` 2.3.0 (flutter.dev, flutter/packages) | No network code. Adds `USE_BIOMETRIC`; its Gradle file adds `androidx.biometric:biometric:1.1.0` and `androidx.fragment:fragment:1.8.9` (`api`); `MainActivity` must become a `FlutterFragmentActivity`; brings `flutter_plugin_android_lifecycle` and `intl` |
| PBKDF2 | `crypto` 3.0.8 (dart.dev) | Already in the lock as a transitive entry; no network code in `lib` (one tool script in the package fetches test vectors). Its HMAC does about twice the work per round of a PBKDF2 with precomputed pad states |
| Notifications, location, network, battery | `flutter_local_notifications`, `geolocator`, `connectivity_plus`, `battery_plus` | **Not read**: not in this PC's pub cache, and not downloaded for the audit |

Owner's choice (20 Nov 2026): *"No packages, Dart PBKDF2 (Recommended)"*. What is used instead:

| Need | Code | Where |
|---|---|---|
| PBKDF2-HMAC-SHA256 | SHA-256 (FIPS 180-4), HMAC (RFC 2104), PBKDF2 (RFC 8018) written in Dart, run with `Isolate.run`; checked against the RFC 7914 §11 vectors and the common `password`/`salt` vectors (`app/test/auth_test.dart`) | `app/lib/password_hash.dart` |
| Secure storage | Kotlin: an AES-256-GCM key in the Android Keystore (`KeyGenParameterSpec`, never exportable); each value sealed in `files/secrets/<key>.bin` (12-byte IV + ciphertext + tag) | `KeystoreBox.kt`, `KeystoreSecretStore` |
| Owner check (Forgot password) | Kotlin: framework `android.hardware.biometrics.BiometricPrompt` with `BIOMETRIC_WEAK or DEVICE_CREDENTIAL` on Android 11+, `KeyguardManager.createConfirmDeviceCredentialIntent` on 8–10; a phone without a screen lock passes | `TrapPlatformPlugin.kt`, `ChannelDeviceOwnerCheck` |
| Local notification | Kotlin: `NotificationManager` (channel "Round reminders", low importance) and an `AlarmManager.setAndAllowWhileIdle` alarm (20 to 35 minutes, delivered while dozing; owner's decision, 20 Nov 2026) to a not-exported `BroadcastReceiver` | `Reminders.kt`, `LocalNotifier` |
| One-shot location | Kotlin: `LocationManager`: a last-known position under 10 minutes old, else one fix from every enabled provider at once (fused, GPS, network; first answer wins), 25 s limit | `TrapPlatformPlugin.kt`, `ChannelLocation` |
| Network state and Data Saver | Kotlin: `ConnectivityManager.registerDefaultNetworkCallback`, `getRestrictBackgroundStatus`, `ACTION_RESTRICT_BACKGROUND_CHANGED` | `ChannelNetworkMonitor` |
| Battery, battery saver, heat | Kotlin: sticky `ACTION_BATTERY_CHANGED`, `PowerManager.isPowerSaveMode` with `ACTION_POWER_SAVE_MODE_CHANGED`, `getCurrentThermalStatus` with a thermal listener (Android 10+) | `ChannelPowerMonitor` |
| HTTP | `dart:io` `HttpClient`, a new client per request (no cache, no cookies), 15 s per attempt, retry of transient failures only | `trap_weather/lib/src/http_client.dart` |
| Photo picker | Kotlin: `MediaStore.ACTION_PICK_IMAGES` (Android 13+), `ACTION_OPEN_DOCUMENT` for `image/*` before; no media permission | `ChannelPhotoPicking` |
| Device facts | Kotlin: `Build`, `PackageManager`, `StatFs`, `ActivityManager.getHistoricalProcessExitReasons` (Android 11+, the reason and time only) | `DeviceFacts.read` |

### The Kotlin of A5 and A6 moved

`MainActivity.kt` is now a bare `FlutterActivity`. Its four channels (`ligowsky/screen`, `ligowsky/folders`,
`ligowsky/share`, `ligowsky/files`) moved unchanged into `trap_platform`'s plugin (`TrapPlatformPlugin.kt`) with the
Dart interfaces of `app/lib/platform.dart` (deleted). `androidx.core`'s `FileProvider` is reached from the plugin:
Flutter's embedding brings `androidx.core:core:1.13.1` at compile scope (its POM in the Gradle cache), so the plugin's
Gradle file declares no library (`trap_platform/test/gate_test.dart` checks that).

### Vendored assets (A7)

| File | Where | SHA-256 | Audit |
|---|---|---|---|
| `ligowsky-logo.png` (1600 × 800, 723,657 bytes) | `app/assets/brand/` | `bbad77aeee6f72faedce887a42fc67589766672987cb4c516ecf1127c005abda` | Byte-identical copy of `Packages/TrapApp/Sources/TrapApp/Resources/Brand.xcassets/LigowskyLogo.imageset/ligowsky-logo.png` (same SHA-256, `sha256sum`, 20 Nov 2026). The Sign in and splash logo. A picture, no code |
| `ligowsky-logo-dark.png` (1600 × 800, 721,705 bytes) | `app/assets/brand/` | `3af710b807408f58c208c8391627afbffcf6f36648d76f30362514a1447b56f1` | Byte-identical copy of the dark variant beside it |

### Android manifest (A7)

The release APK's permissions are exactly the list the owner agreed on 20 Nov 2026 (`docs/android/gates/A7/release-apk.txt`,
`aapt2 dump permissions`):

| Permission | Declared by | Feature | Asked |
|---|---|---|---|
| `RECORD_AUDIO` | trap_audio (A4) | the shot timer | at Start timer |
| `INTERNET` | the app's manifest | the weather fill, one GET to `api.open-meteo.com` | no dialog |
| `ACCESS_NETWORK_STATE` | trap_platform | reachable, metered, Data Saver for the weather fill; the support bundle's network line | no dialog |
| `ACCESS_COARSE_LOCATION` | trap_platform | the weather's position, kilometre accuracy; no fine location | at the first weather action (a tap on Weather, or the automatic fill when a round is opened) |
| `POST_NOTIFICATIONS` | trap_platform | the unfinished-round reminder | at the first target of a round with the reminder on (Android 13+) |
| `com.arthagnanam.ligowsky.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` | the Android build (since A4) | the app's own dynamic receivers | no dialog |

No alarm permission (`SCHEDULE_EXACT_ALARM`, `USE_EXACT_ALARM`), no `RECEIVE_BOOT_COMPLETED`, no fine location, no
storage or media permission, no camera, no `FOREGROUND_SERVICE` of any kind and no `<service>`. New component: one
`<receiver>` (`com.arthagnanam.ligowsky.trap_platform.ReminderReceiver`, `exported="false"`). `allowBackup="false"` and the
backup and data-extraction rules of A3 are unchanged, so the sealed accounts file and the Keystore key never leave the
phone.

## Phase A8: device certification and release build

**Nothing was added** from pub.dev or Gradle: `pubspec.lock` and every `dependencies` block are unchanged.

| What | Where | Package? |
|---|---|---|
| Release signing from `key.properties` outside the repository | `app/android/app/build.gradle.kts` (`java.util.Properties`, Gradle's own API) | none |
| R8 and resource shrinking, keep rules | `build.gradle.kts`, `proguard-rules.pro`, `consumer-rules.pro` of `trap_audio` and `trap_platform`; `proguard-android-optimize.txt` is the Android Gradle Plugin's own file | none |
| `flutter drive` entry point | `app/test_driver/integration_test.dart` imports `integration_test`, already a dev dependency from the SDK (A5) | none |
| Launcher, monochrome and notification icons | PNGs made once by `Scripts/android-icons.py` with Python and Pillow on the PC (a build-time tool, like ffmpeg for the fixtures); the app gets PNG files and two XML resources only; `flutter_launcher_icons` was not used | none in the app |
| Version tool, secrets check | `ligowsky_flutter/tool/version.dart`, `tool/check_secrets.dart` (`dart:io` only) | none |
| Release script | `Scripts/android-release.ps1`: PowerShell 7, Git Bash, the SDK's `aapt2`/`apksigner`, the JDK's `keytool` | none |

## Phase D0: desktop audio proof (Windows, ADR-020)

**Nothing was added** from pub.dev: `pubspec.lock` and every `dependencies` block are unchanged. `package:ffi` was
deliberately not used; C strings are read with `dart:ffi` alone (`cString` in `trap_audio/lib/src/capture/sample_source.dart`).

| What | Where | Package? |
|---|---|---|
| miniaudio's **WASAPI** backend | the same vendored `miniaudio.h` 0.11.26 (with the raw-capture patch of 21 Nov, "Vendored C" above), read in place from `packages/trap_audio/android/src/main/cpp` by `packages/trap_audio/windows/CMakeLists.txt`; `MA_ENABLE_WASAPI` instead of `MA_ENABLE_AAUDIO` on `_WIN32` | none new |
| Endpoint property store (bus, raw-processing claim, shared-mode format, form factor) | `packages/trap_audio/windows/devices_win.c`: COM in C against the Windows SDK headers; links `ole32.lib` only | none |
| The app's Windows runner | `app/windows/`, generated by `flutter create --platforms=windows` (Flutter 3.50.0); window title and product name set to LIGOWSKY | Flutter SDK |
| Build tools (not shipped) | Visual Studio 2022 Build Tools 17.14 with the "Desktop development with C++" workload (MSVC, Windows SDK, CMake); `winget` id `Microsoft.VisualStudio.2022.BuildTools`. MSVC needs `/std:c11 /experimental:c11atomics` for `<stdatomic.h>` | none in the app |
| Probe | `packages/trap_audio/tool/windows_probe.dart`: loads `trap_audio.dll` from the current folder with the package's own classes; `dart:ffi`, `dart:io` only | none |
| Installer tool | **fixed in ADR-020, added in D2**: Inno Setup 6, pinned and audited here then | — |

No Windows capability or manifest entry was added: a desktop program has no permission manifest; the microphone is
governed by Windows' privacy setting "Let desktop apps access your microphone".

## Phase P3: the Premium subscription (`packages/trap_store`, ADR-023)

**Removed 1 Dec 2026 (ADR-024, the app is free):** `packages/trap_store` and `com.android.billingclient:billing` are no
longer in the build, so this audit is history. A new audit is needed before any billing library comes back.

**Nothing from pub.dev was added.** `trap_store` depends on the Flutter SDK and `trap_core`; the lock file's hosted
entries are unchanged (`flutter pub get --enforce-lockfile` passes in `tool/ci.sh`).

**One Gradle library was added, the first in the app's own Gradle files:** `com.android.billingclient:billing`
**9.1.0** (exact), in `packages/trap_store/android/build.gradle.kts` as `implementation`. It was audited on
27 Nov 2026 **before** it was added to a build file, by downloading the AAR and its POM from Google's Maven
repository (`dl.google.com/android/maven2`) with the owner's OK, and the findings were put to the owner, who chose
*"Accept as is (Recommended)"*. `packages/trap_store/test/gate_test.dart` fails if the version changes, a second
library appears or a dependency is excluded.

### Why a library at all, and why this one

| Way | What it adds | Owner's choice (27 Nov 2026) |
|---|---|---|
| The Play Billing Library called from Kotlin behind a Dart interface | the library below | **chosen** |
| `in_app_purchase` (flutter.dev) with `in_app_purchase_android`, `_storekit`, `_platform_interface` | the same library, plus four pub.dev packages and theirs; the StoreKit part is unused, because iOS is the Swift app | not chosen; **source not read** (not in this PC's pub cache) |

Google Play accepts subscriptions only through a recent version of this library, so there is no way without it.
9.1.0 was the newest of the versions listed in the repository's `group-index.xml` on 27 Nov 2026.

### What was read

The library is **closed source** (licence: Android Software Development Kit License). Read: its POM, its
`AndroidManifest.xml`, its `proguard.txt`, the public API with `javap`, and the names and strings in its 607 class
files. **Not read: what its code does line by line**, and not the source of the seven libraries it brings.

| File | Bytes | SHA-256 |
|---|---|---|
| `billing-9.1.0.aar` | 543,478 | `d28286d4e4c18725510980de01211d9b72501e7146d96817fa0c9999af9b0d22` |
| `transport-api-3.0.0.aar` | 4,898 | `4e6983c0703b357df6f1c6ceacb1b5dfc2c5006a789c799fec2298b2b5337466` |
| `transport-backend-cct-3.1.8.aar` | 35,074 | `e17edd1ef7fd475c90baa4e39422332f27087d34bcb46cb48ce86af9a54a612e` |
| `transport-runtime-3.1.8.aar` | 112,298 | `cb9353ef1791ae17097d878ca711e25a9c32cec9042adc49b00cadfee1a7290b` |
| `play-services-base-18.5.0.aar` | 439,602 | `59a5c0c2da12311d75d965ce1f419498536b1a167fb28ff7dfc2dfd9cefa4157` |
| `play-services-basement-18.9.0.aar` | 439,122 | `c6ed7236b1b3ce0296b508a5c0a09108fd52d83559d35cad2639505cd04ab255` |
| `play-services-tasks-18.2.0.aar` | 80,343 | `7f2aaa8f502068eaf54356ca92aec04271d6e7c416c52c45c0d23440fcbd1654` |
| `play-services-location-19.0.0.aar` | 182,560 | `6b205c43ba5df751eca8ce9dae7a58effafac7d637fb4fc708a7522d1b99cf80` |

These are the versions the library's POM names. Gradle may resolve a newer one where another dependency asks for
it; the versions inside a release are those of that build. The POM also names `androidx.activity:activity` 1.2.3 and
`androidx.core:core` 1.15.0, which Flutter's embedding already brings (`core` at 1.13.1, so Gradle now takes 1.15.0).
Further down: `androidx.fragment`, `androidx.collection`, `firebase-encoders`, `firebase-encoders-json`,
`firebase-encoders-proto`, `javax.inject`, `play-services-places-placereport`.

### Findings

| # | Finding | Detail |
|---|---|---|
| 1 | **The library sends its own diagnostics to Google.** | Two of its classes (`BillingLogger`, log source `PLAY_BILLING_LIBRARY`) hand events to Google's `datatransport` libraries; `transport-backend-cct` sends them to `firebaselogging.googleapis.com` (the address is in its class files in a split form, as in Google's public source of that library). Which fields are in an event could not be read. The app's code gives the library product ids and nothing else: no round, profile, recording or identifier. **This is the second thing in the app that reaches the network, and it is Google's code, not ours.** Accepted by the owner; said in ADR-023, rule 3 of `CLAUDE.md` and `docs/privacy.md`. |
| 2 | Removing the sender was considered and rejected. | Excluding `transport-backend-cct` in Gradle would stop the sending, but `BillingLogger` names its class `CCTDestination` directly. Whether a purchase survives that cannot be tested from this PC. |
| 3 | `play-services-location` is declared but no billing class names a location class. | It adds no permission. The app's only location permission is still `ACCESS_COARSE_LOCATION`, asked at the first weather action. It is not excluded, for the reason of finding 2. |
| 4 | No network API in the billing classes themselves. | No `HttpURLConnection`, `java.net.URL`, socket or OkHttp name in `billing-9.1.0`: purchases go through the Play Store app over a bound service (`com.android.vending.billing.InAppBillingService.BIND`). |
| 5 | It is Google's code, so "no third-party SDKs" needed the owner's decision. | ADR-023 amends rule 3 for exactly this library. No other SDK may be added on its strength. |

### Android manifest (P3)

`packages/trap_store/android/src/main/AndroidManifest.xml` declares nothing itself. The library's manifests add
(profile APK of 27 Nov 2026, `docs/android/gates/P3/profile-apk.txt`, `aapt2 dump permissions` and `dump xmltree`):

| Kind | Name | From | Note |
|---|---|---|---|
| permission | `com.android.vending.BILLING` | billing | no dialog |
| permission | `INTERNET`, `ACCESS_NETWORK_STATE` | transport libraries | already declared by the app and `trap_platform`; the list does not grow |
| activity | `com.android.billingclient.api.ProxyBillingActivity`, `ProxyBillingActivityV2` | billing | not exported; Google Play's purchase sheet |
| activity | `com.google.android.gms.common.api.GoogleApiActivity` | play-services-base | not exported |
| service | `com.google.android.datatransport.runtime.backends.TransportBackendDiscovery` | transport | not exported; holds the list of backends as meta-data |
| service | `com.google.android.datatransport.runtime.scheduling.jobscheduling.JobInfoSchedulerService` | transport | not exported; a `JobScheduler` job (`BIND_JOB_SERVICE`), not a foreground service |
| receiver | `com.google.android.datatransport.runtime.scheduling.jobscheduling.AlarmManagerSchedulerBroadcastReceiver` | transport | not exported |
| queries | `InAppBillingService.BIND`, `billingtestcompanion.BillingOverrideService.BIND` | billing | so the app can find the Play Store app |

So the lines "no `<service>`" of phases A4 and A7 above are no longer true of the whole APK: **the app's own code
still has no service and no background mode**; the two services are the billing library's. `Scripts/android-release.ps1`
now allows exactly `BILLING` and those two services and still fails on any other permission, any other service and
any foreground service. **That script was changed and not run** (no release key on this PC).

### What the Kotlin uses

`TrapStorePlugin.kt`: `BillingClient` (`startConnection` at the first call from Dart, never at launch;
`enableAutoServiceReconnection`; `enablePendingPurchases`), `queryProductDetailsAsync`, `launchBillingFlow` (with
`SubscriptionUpdateParams` when another plan is held), `queryPurchasesAsync`, `acknowledgePurchase`, and one
`Intent.ACTION_VIEW` for Google Play's subscription page. No billing type appears in the plugin class's own
signature, so the library stays private to the package.

### Not checked

- **A real purchase**, the real prices, renewal, expiry, a change of plan, a pending payment and a refund: they need
  a signed build on a Play Console test track and a licence tester (`docs/android/release.md`, section 5).
- The size the library adds to a **release** APK after R8 (a profile build is not shrunk the same way).
- What the diagnostics events contain.
