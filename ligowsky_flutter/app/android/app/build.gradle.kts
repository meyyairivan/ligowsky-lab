import java.io.File
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// ---- Release signing (phase A8, docs/android/release.md) -------------------------------------------------------
// The release key never lives in this repository. The environment variable LIGOWSKY_KEY_PROPERTIES names a
// key.properties file OUTSIDE the repository with storeFile, storePassword, keyAlias and keyPassword. A release
// build without a usable file stops with the reason; a release is never signed with the debug key. Debug and profile
// builds do not need it. The messages name paths and property names only, never a value.
val repositoryRoot: File = rootProject.projectDir.resolve("../../..").canonicalFile
val releaseKey = Properties()

fun insideRepository(file: File): Boolean = file.canonicalFile.toPath().startsWith(repositoryRoot.toPath())

val releaseKeyProblem: String? = run {
    val path = System.getenv("LIGOWSKY_KEY_PROPERTIES")
    if (path.isNullOrBlank()) {
        return@run "LIGOWSKY_KEY_PROPERTIES is not set. Point it at your key.properties outside the repository."
    }
    val file = File(path)
    if (!file.isFile) return@run "LIGOWSKY_KEY_PROPERTIES names $path, which is not a file."
    if (insideRepository(file)) {
        return@run "key.properties ($path) is inside the repository ($repositoryRoot). Move it outside."
    }
    file.inputStream().use { releaseKey.load(it) }
    val missing = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
        .filter { releaseKey.getProperty(it).isNullOrBlank() }
    if (missing.isNotEmpty()) return@run "key.properties ($path) has no value for: ${missing.joinToString()}."
    val store = File(releaseKey.getProperty("storeFile")).let { if (it.isAbsolute) it else File(file.parentFile, it.path) }
    releaseKey.setProperty("storeFile", store.path)
    if (!store.isFile) return@run "the keystore named in key.properties (${store.path}) is not a file."
    if (insideRepository(store)) {
        return@run "the keystore (${store.path}) is inside the repository ($repositoryRoot). Move it outside."
    }
    null
}

android {
    namespace = "com.arthagnanam.ligowsky"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.arthagnanam.ligowsky"
        minSdk = 26 // AAudio; fixed decision 7
        targetSdk = flutter.targetSdkVersion
        // Both come from the one place, `version:` in app/pubspec.yaml (name+build); Scripts/android-release.ps1
        // raises the build number there. AppInfo in lib/app_settings.dart is kept equal by test/gate_test.dart.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (releaseKeyProblem == null) {
            create("release") {
                storeFile = File(releaseKey.getProperty("storeFile"))
                storePassword = releaseKey.getProperty("storePassword")
                keyAlias = releaseKey.getProperty("keyAlias")
                keyPassword = releaseKey.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // The release key or nothing: no fallback to the debug key (the build stops below instead).
            signingConfig = if (releaseKeyProblem == null) signingConfigs.getByName("release") else null
            // R8 (code shrinking and optimisation) and resource shrinking. Flutter turns both on by default for a
            // release; they are written here so the release does not depend on that default.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            // The native symbol table travels in the AAB's metadata (for readable native crashes), not in the APK.
            ndk { debugSymbolLevel = "SYMBOL_TABLE" }
        }
        // Profile stays as Flutter makes it (from debug, no R8). Tried in A8 and dropped: Flutter gives the profile
        // build type to the plugin library projects too, where resource shrinking is refused and R8 breaks
        // `:integration_test:minifyProfileWithR8` (docs/android/gates/A8.md, row 5).
    }
}

// A release task with no usable key stops the build before anything is compiled, with the reason.
gradle.taskGraph.whenReady {
    val releaseTask = Regex("^(assemble|bundle|package|sign)Release.*")
    val wantsRelease = allTasks.any { it.project == project && releaseTask.matches(it.name) }
    if (wantsRelease && releaseKeyProblem != null) {
        throw GradleException(
            "LIGOWSKY release signing: $releaseKeyProblem " +
                "A release is never signed with the debug key. See docs/android/release.md.",
        )
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
