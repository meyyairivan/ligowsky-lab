# LIGOWSKY LAB Android — release key and release build (phase A8)

The release build is signed with **your** key. It is never in this repository and never typed, stored or printed by
a Claude session: you make it once, by hand, with the steps below. Without it a release build stops with the reason
(`LIGOWSKY release signing: …`); it is never signed with the debug key.

## 1. Make the key (once)

You need `keytool`, which comes with Android Studio's JDK. In PowerShell:

```powershell
$keytool = 'C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe'
New-Item -ItemType Directory -Force "$env:USERPROFILE\ligowsky-signing" | Out-Null
& $keytool -genkeypair -v -keystore "$env:USERPROFILE\ligowsky-signing\ligowsky-release.jks" -storetype PKCS12 -keyalg RSA -keysize 4096 -validity 10000 -alias ligowsky
```

`keytool` asks for the keystore password (twice) and for your name and organisation (CN, O, L, C: use your own or
the business's; they are visible in the certificate). Use a long password from a password manager. With a PKCS12
keystore the key password is the same as the keystore password.

**Where to keep it:** outside this folder (the build refuses a key inside the repository), for example
`%USERPROFILE%\ligowsky-signing\`. **Back it up now**, in two places that are not this PC: the `.jks` file and the
password in your password manager, the `.jks` also on an encrypted USB stick or an encrypted cloud folder. If the
key is lost, an installed LIGOWSKY can never be updated with a new build: the shooters would have to uninstall
(and lose rounds not backed up) and install again. If you later publish on Google Play (phase A9), Play App Signing
keeps the app key and this one becomes the upload key, which can be reset if lost.

Write down the certificate's fingerprint for the release record:

```powershell
& $keytool -list -v -keystore "$env:USERPROFILE\ligowsky-signing\ligowsky-release.jks" -alias ligowsky | Select-String 'SHA256:'
```

## 2. key.properties (outside the repository)

Create `%USERPROFILE%\ligowsky-signing\key.properties` with a text editor (Notepad), four lines:

```properties
storeFile=ligowsky-release.jks
storePassword=<your keystore password>
keyAlias=ligowsky
keyPassword=<the same password>
```

`storeFile` may be absolute, or relative to the folder of `key.properties`. Then tell the build where it is, once
per PowerShell session, or permanently in your user environment:

```powershell
$env:LIGOWSKY_KEY_PROPERTIES = "$env:USERPROFILE\ligowsky-signing\key.properties"
# permanently (new windows): [Environment]::SetEnvironmentVariable('LIGOWSKY_KEY_PROPERTIES', "$env:USERPROFILE\ligowsky-signing\key.properties", 'User')
```

What reads it: `ligowsky_flutter/app/android/app/build.gradle.kts`. It refuses, with the reason and without printing
a value: no variable; a path that is not a file; a `key.properties` or keystore inside the repository; a missing
`storeFile`, `storePassword`, `keyAlias` or `keyPassword`; a keystore that is not a file. Debug and profile builds
(`flutter run`, `flutter test`, the integration tests, `tool/ci.sh`) do not need it.

The repository's own guard (gate A8 row 8): `ligowsky_flutter/tool/check_secrets.dart`, run by `tool/ci.sh`, by
`test/check_secrets_test.dart` and by the release script, fails on any `.jks`, `.keystore`, `.p12`, `.pem`,
`key.properties`, private key block, token or signing-password line in the repository.

## 3. Build a release

From the repository root, in PowerShell 7:

```powershell
pwsh Scripts/android-release.ps1
```

It needs PowerShell 7, **Git Bash** (for `ligowsky_flutter/tool/ci.sh`; found through `git`, or set `LIGOWSKY_BASH`),
Flutter 3.50.0, the Android SDK build-tools (`aapt2`, `apksigner`) and Android Studio's `keytool`. In order, it:

1. checks `LIGOWSKY_KEY_PROPERTIES` and the keystore it names are files outside the repository;
2. greps the repository for keystores, `key.properties`, private keys and password lines, then runs `check_secrets`;
3. runs `bash tool/ci.sh --no-apk`: pub get with the lock file, format, analyze, the hard-coded and interface checks,
   the secrets and version checks, every package's tests;
4. raises the build number by one in `ligowsky_flutter/app/pubspec.yaml` (`version: <name>+<build>`, the one place)
   and `AppInfo.build` with it (`dart run tool/version.dart bump`), and prints both versions (`-NoBump` keeps it);
5. builds the APK and the AAB (`--release`, R8 and resource shrinking on, Dart symbols split out to
   `debug-symbols/`);
6. checks: the APK's version name and code; signed with your key, verified by `apksigner`, not the debug key, the
   APK and the AAB with the same certificate; `aapt2 dump permissions` is exactly the agreed list
   (`INTERNET`, `RECORD_AUDIO`, `ACCESS_NETWORK_STATE`, `ACCESS_COARSE_LOCATION`, `POST_NOTIFICATIONS`
   and the `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` (no `USE_BIOMETRIC` since ADR-033)
   Android adds), any other permission fails, and so does any service or foreground service (no billing since
   ADR-024, 1 Dec 2026). **This check was changed in P3, by ADR-024 and on 23 Dec 2026 (it looked for the old
   package name in the AAB) and the script has not been run since: no release key yet**; the AAB's manifest holds no other permission; prints the SHA-256 of each file.

The result is in `ligowsky_flutter/build/release/<name>+<build>/`: `ligowsky-<v>.apk`, `ligowsky-<v>.aab`,
`SHA256SUMS.txt`, `r8-mapping.txt` (to read a Java/Kotlin stack trace) and `debug-symbols/` (to read a Dart stack
trace: `flutter symbolize -i <trace> -d debug-symbols/app.android-arm64.symbols`). Keep the folder for every build
you give out. Install on a phone: `adb install -r ligowsky-<v>.apk`. After a release, the raised build number in
`pubspec.yaml` and `app_settings.dart` is the version of the next one.

**Other release-type builds** (the timer check screen `-t lib/timer_debug_main.dart`, the storage timing) are signed
with the same key and need `LIGOWSKY_KEY_PROPERTIES` too. The A0 spike has its own Gradle file and is not changed.

## 4. What the release build turns on (and what it does not)

| Setting | State | Why |
|---|---|---|
| R8 code shrinking (`isMinifyEnabled`) | on, written in `build.gradle.kts` (Flutter's default too) | removes unused Java/Kotlin |
| Resource shrinking (`isShrinkResources`) | on | removes unused Android resources |
| Keep rules | `app/android/app/proguard-rules.pro` (MainActivity); `consumer-rules.pro` in `trap_audio` and `trap_platform` (each plugin package kept whole, about 12 KB) | the plugins are created by Flutter's registrant and reached by name over method channels; kept whole so stack traces stay readable. The C capture is reached through `dart:ffi`, not JNI: no rule needed |
| Dart symbols split out (`--split-debug-info`) | on in the release script | smaller `libapp.so`; the symbols stay beside the build |
| Dart obfuscation (`--obfuscate`) | **off** | Flutter's own help: it changes `runtimeType`, `Type.toString` and `Enum.toString`; the app logs error types into the support bundle and stores settings by name, so it would make diagnostics unreadable and risk the stored settings, for no size gain beyond the split symbols. The code holds no secret to hide (no server, no key) |
| Native symbol table in the AAB (`ndk.debugSymbolLevel = SYMBOL_TABLE`) | on | readable native crashes from Play (A9); not in the APK |
| Split APKs per ABI | off | one APK installs on every phone and on the emulator; Play makes per-device APKs from the AAB |

## 5. Premium: removed (ADR-024, 1 Dec 2026)

The app is free everywhere, so there is nothing to set up for purchases: no payments profile for subscriptions, no
subscription products or trials, no licence testers and no real-purchase check. The release has no
`com.android.vending.BILLING` permission and declares no service (section 3, step 6). What is still needed in the
Play Console: the **Data safety** form (approximate location, collected and shared for the weather: the call sends
a rounded location to Open-Meteo, not stored by us and not linked to the user; everything else stays on the
device), the content rating, the store listing, and the **privacy policy address** where `docs/privacy.md` is
published. The texts, pictures and answers are in `docs/android/play-store.md`. The steps for a paid release are in git history (this file
before the `free-app` branch).
