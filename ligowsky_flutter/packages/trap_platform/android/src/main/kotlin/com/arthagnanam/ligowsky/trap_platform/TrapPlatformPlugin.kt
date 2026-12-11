package com.arthagnanam.ligowsky.trap_platform

import android.Manifest
import android.app.Activity
import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.BroadcastReceiver
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.BatteryManager
import android.app.UiModeManager
import android.content.res.Configuration
import android.os.Build
import android.os.CancellationSignal
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.os.PowerManager
import android.os.StatFs
import android.os.SystemClock
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.io.ByteArrayOutputStream
import java.io.File
import java.time.Instant

/**
 * The Kotlin behind trap_platform (phase A7). It took over the four channels the app's `MainActivity` had in
 * phases A5 and A6, with the same names and behaviour:
 *  - `ligowsky/screen`: keep the screen on while the timer runs; since ADR-029 also the launch screen's night mode;
 *  - `ligowsky/folders`: the app's private files folder;
 *  - `ligowsky/share`: the share sheet through the app's FileProvider;
 *  - `ligowsky/files`: the file picker (Storage Access Framework).
 * and adds `ligowsky/platform` (calls) with `ligowsky/platform/events` (changes): device facts, power, network,
 * notifications, location, the keystore, the owner check and the photo picker. Every permission is asked from a call
 * that follows the shooter's own action, never at launch. No network code here.
 */
class TrapPlatformPlugin :
    FlutterPlugin,
    ActivityAware,
    EventChannel.StreamHandler,
    PluginRegistry.RequestPermissionsResultListener,
    PluginRegistry.ActivityResultListener {

    private lateinit var context: Context
    private val channels = mutableListOf<MethodChannel>()
    private lateinit var events: EventChannel
    private val main = Handler(Looper.getMainLooper())
    private var sink: EventChannel.EventSink? = null

    private var activity: Activity? = null
    private var binding: ActivityPluginBinding? = null

    // answers owed to Dart while a system screen is open
    private var pendingPick: MethodChannel.Result? = null
    private var pendingPickLimit = 0
    private var pendingPhoto: MethodChannel.Result? = null
    private var pendingPhotoLimit = 0
    private var pendingNotifications: MethodChannel.Result? = null
    private var pendingLocationPermission: ((Boolean) -> Unit)? = null

    // the keystore and file reads work on their own thread, in the order the calls arrive
    private val workThread = HandlerThread("trap_platform").apply { start() }
    private val work = Handler(workThread.looper)
    private val keystore by lazy { KeystoreBox(context) }

    // change listeners, while Dart listens
    private var networkCallback: ConnectivityManager.NetworkCallback? = null
    private var receiver: BroadcastReceiver? = null
    private var thermalListener: PowerManager.OnThermalStatusChangedListener? = null
    private var lastPower: Map<String, Any?>? = null
    private var lastNetwork: Map<String, Any?>? = null

    private val prefs get() = context.getSharedPreferences("ligowsky_platform", Context.MODE_PRIVATE)

    // MARK: plugin life

    override fun onAttachedToEngine(b: FlutterPlugin.FlutterPluginBinding) {
        context = b.applicationContext
        fun channel(name: String, handler: (MethodCall, MethodChannel.Result) -> Unit) {
            channels += MethodChannel(b.binaryMessenger, name).apply { setMethodCallHandler(handler) }
        }
        channel("ligowsky/screen", ::screen)
        channel("ligowsky/folders", ::folders)
        channel("ligowsky/share", ::share)
        channel("ligowsky/files", ::files)
        channel("ligowsky/platform", ::platform)
        events = EventChannel(b.binaryMessenger, "ligowsky/platform/events").apply { setStreamHandler(this@TrapPlatformPlugin) }
    }

    override fun onDetachedFromEngine(b: FlutterPlugin.FlutterPluginBinding) {
        channels.forEach { it.setMethodCallHandler(null) }
        channels.clear()
        events.setStreamHandler(null)
        stopWatching()
        workThread.quitSafely()
    }

    override fun onAttachedToActivity(b: ActivityPluginBinding) {
        binding = b
        activity = b.activity
        b.addRequestPermissionsResultListener(this)
        b.addActivityResultListener(this)
    }

    override fun onDetachedFromActivity() {
        binding?.removeRequestPermissionsResultListener(this)
        binding?.removeActivityResultListener(this)
        binding = null
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(b: ActivityPluginBinding) = onAttachedToActivity(b)

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()

    // MARK: A5 and A6 channels, moved from MainActivity

    private fun screen(call: MethodCall, result: MethodChannel.Result) {
        // The launch screen (ADR-029). Android draws it before any of the app's code runs, from the app's night
        // mode. From Android 12 the app can set that mode itself, so the launch screen follows the app's own Dark
        // theme setting and not the phone's; before Android 12 the launch screen stays light.
        if (call.method == "launchIsDark") {
            val night = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
            return result.success(Build.VERSION.SDK_INT >= 31 && night == Configuration.UI_MODE_NIGHT_YES)
        }
        if (call.method == "setLaunchDark") {
            if (Build.VERSION.SDK_INT >= 31) {
                context.getSystemService(UiModeManager::class.java)?.setApplicationNightMode(
                    if (call.arguments == true) UiModeManager.MODE_NIGHT_YES else UiModeManager.MODE_NIGHT_NO,
                )
            }
            return result.success(null)
        }
        if (call.method != "keepScreenOn") return result.notImplemented()
        val window = activity?.window ?: return result.success(null)
        if (call.arguments == true) {
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
        result.success(null)
    }

    private fun folders(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "filesDir") result.success(context.filesDir.absolutePath) else result.notImplemented()
    }

    private fun shareFolder(): File = File(context.cacheDir, "share").apply { mkdirs() }

    private fun share(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "folder" -> result.success(shareFolder().absolutePath)
            "share" -> {
                val a = activity ?: return result.error("share", "no activity", null)
                try {
                    val file = File(call.argument<String>("path") ?: "")
                    val real = file.canonicalFile
                    // only a file of the share folder or of the app's own external files (round audio)
                    val roots = listOfNotNull(shareFolder().canonicalFile, context.getExternalFilesDir(null)?.canonicalFile)
                    require(real.isFile && roots.any { real.path.startsWith(it.path + File.separator) }) { "not a shareable file" }
                    val uri = FileProvider.getUriForFile(context, context.packageName + ".share", real)
                    val send = Intent(Intent.ACTION_SEND).apply {
                        type = call.argument<String>("mimeType") ?: "application/octet-stream"
                        putExtra(Intent.EXTRA_STREAM, uri)
                        clipData = ClipData.newRawUri(real.name, uri)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    a.startActivity(Intent.createChooser(send, call.argument<String>("title")?.ifEmpty { null }))
                    result.success(null)
                } catch (e: Exception) {
                    result.error("share", e.javaClass.simpleName, null)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun files(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "pick") return result.notImplemented()
        val a = activity ?: return result.error("pick", "no activity", null)
        if (pendingPick != null) return result.error("pick", "a pick is already open", null)
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            // a backup is JSON; file managers also label it as text or as an unknown type
            putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/json", "text/plain", "application/octet-stream"))
        }
        pendingPick = result
        pendingPickLimit = call.argument<Int>("maxBytes") ?: 0
        try {
            a.startActivityForResult(intent, PICK_REQUEST)
        } catch (e: Exception) {
            pendingPick = null
            result.error("pick", e.javaClass.simpleName, null)
        }
    }

    // MARK: ligowsky/platform

    private fun platform(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "device" -> result.success(device())
            "power" -> result.success(power())
            "network" -> result.success(network())
            "notificationStatus" -> result.success(notificationStatus())
            "requestNotifications" -> requestNotifications(result)
            "scheduleReminder" -> {
                val id = call.argument<String>("id") ?: return result.error("reminder", "no id", null)
                if (Reminders.allowed(context)) {
                    Reminders.schedule(
                        context, id, call.argument<String>("title") ?: "", call.argument<String>("body") ?: "",
                        (call.argument<Number>("afterMs") ?: 1_200_000).toLong()
                    )
                }
                result.success(null)
            }
            "cancelReminder" -> {
                call.argument<String>("id")?.let { Reminders.cancel(context, it) }
                result.success(null)
            }
            "cancelAllReminders" -> {
                Reminders.cancelAll(context)
                result.success(null)
            }
            "locationStatus" -> result.success(locationStatus())
            "location" -> location((call.argument<Number>("timeoutMs") ?: 25_000).toLong(), result)
            "secretGet", "secretSet", "secretRemove" -> secret(call, result)
            "pickPhoto" -> pickPhoto(call.argument<Int>("maxBytes") ?: 0, result)
            else -> result.notImplemented()
        }
    }

    // device facts for the support bundle: no name, no account, no identifier

    private fun device(): Map<String, Any?> {
        val info = context.packageManager.getPackageInfo(context.packageName, 0)
        val code = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else @Suppress("DEPRECATION") info.versionCode.toLong()
        val exits = mutableListOf<String>()
        if (Build.VERSION.SDK_INT >= 30) {
            try {
                val am = context.getSystemService(ActivityManager::class.java)
                for (e in am.getHistoricalProcessExitReasons(context.packageName, 0, 5)) {
                    exits += "${Instant.ofEpochMilli(e.timestamp)} ${exitReason(e.reason)}"
                }
            } catch (e: Exception) {
                // none
            }
        }
        return mapOf(
            "manufacturer" to Build.MANUFACTURER,
            "model" to Build.MODEL,
            "release" to Build.VERSION.RELEASE,
            "sdk" to Build.VERSION.SDK_INT,
            "versionName" to (info.versionName ?: "?"),
            "versionCode" to code.toString(),
            "freeBytes" to StatFs(context.filesDir.path).availableBytes,
            "exits" to exits,
        )
    }

    private fun exitReason(r: Int): String = if (Build.VERSION.SDK_INT < 30) "unknown" else when (r) {
        ApplicationExitInfo.REASON_ANR -> "not responding"
        ApplicationExitInfo.REASON_CRASH -> "crash"
        ApplicationExitInfo.REASON_CRASH_NATIVE -> "native crash"
        ApplicationExitInfo.REASON_EXIT_SELF -> "closed itself"
        ApplicationExitInfo.REASON_LOW_MEMORY -> "low memory"
        ApplicationExitInfo.REASON_SIGNALED -> "stopped by the system"
        ApplicationExitInfo.REASON_USER_REQUESTED -> "closed by the user"
        ApplicationExitInfo.REASON_USER_STOPPED -> "force stopped"
        ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE -> "too much battery or CPU"
        ApplicationExitInfo.REASON_PERMISSION_CHANGE -> "permission changed"
        ApplicationExitInfo.REASON_DEPENDENCY_DIED -> "dependency died"
        ApplicationExitInfo.REASON_INITIALIZATION_FAILURE -> "failed to start"
        ApplicationExitInfo.REASON_OTHER -> "other"
        else -> "unknown"
    }

    // power: battery, battery saver, thermal state. No permission.

    private fun power(): Map<String, Any?> {
        val battery = registerCompat(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        val level = battery?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
        val scale = battery?.getIntExtra(BatteryManager.EXTRA_SCALE, -1) ?: -1
        val state = when (battery?.getIntExtra(BatteryManager.EXTRA_STATUS, -1)) {
            BatteryManager.BATTERY_STATUS_CHARGING -> "charging"
            BatteryManager.BATTERY_STATUS_FULL -> "full"
            BatteryManager.BATTERY_STATUS_DISCHARGING, BatteryManager.BATTERY_STATUS_NOT_CHARGING -> "unplugged"
            else -> "unknown"
        }
        val pm = context.getSystemService(PowerManager::class.java)
        return mapOf(
            "kind" to "power",
            "level" to (if (level >= 0 && scale > 0) level.toDouble() / scale else -1.0),
            "state" to state,
            "powerSave" to pm.isPowerSaveMode,
            "thermal" to (if (Build.VERSION.SDK_INT >= 29) pm.currentThermalStatus else 0),
        )
    }

    // network: the default network and Data Saver (ACCESS_NETWORK_STATE)

    private fun connectivity() = context.getSystemService(ConnectivityManager::class.java)

    private fun dataSaver() = connectivity().restrictBackgroundStatus != ConnectivityManager.RESTRICT_BACKGROUND_STATUS_DISABLED

    private fun network(caps: NetworkCapabilities? = null): Map<String, Any?> {
        val cm = connectivity()
        val c = caps ?: cm.activeNetwork?.let { cm.getNetworkCapabilities(it) }
        val reachable = c?.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) == true
        return mapOf(
            "kind" to "network",
            "reachable" to reachable,
            "metered" to (c != null && !c.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED)),
            "dataSaver" to dataSaver(),
            "interface" to when {
                c == null || !reachable -> "none"
                c.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> "wifi"
                c.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> "cellular"
                c.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) -> "wired"
                else -> "other"
            },
        )
    }

    // change events while Dart listens

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
        startWatching()
    }

    override fun onCancel(arguments: Any?) {
        sink = null
        stopWatching()
    }

    private fun emit(m: Map<String, Any?>) {
        main.post {
            when (m["kind"]) {
                "power" -> if (m == lastPower) return@post else lastPower = m
                "network" -> if (m == lastNetwork) return@post else lastNetwork = m
            }
            sink?.success(m)
        }
    }

    private fun startWatching() {
        stopWatching()
        val cm = connectivity()
        networkCallback = object : ConnectivityManager.NetworkCallback() {
            override fun onCapabilitiesChanged(n: Network, caps: NetworkCapabilities) = emit(network(caps))
            override fun onLost(n: Network) = emit(network())
        }.also { cm.registerDefaultNetworkCallback(it) }
        receiver = object : BroadcastReceiver() {
            override fun onReceive(c: Context, intent: Intent) {
                if (intent.action == ConnectivityManager.ACTION_RESTRICT_BACKGROUND_CHANGED) emit(network()) else emit(power())
            }
        }.also {
            registerCompat(it, IntentFilter().apply {
                addAction(Intent.ACTION_BATTERY_CHANGED)
                addAction(PowerManager.ACTION_POWER_SAVE_MODE_CHANGED)
                addAction(ConnectivityManager.ACTION_RESTRICT_BACKGROUND_CHANGED)
            })
        }
        if (Build.VERSION.SDK_INT >= 29) {
            thermalListener = PowerManager.OnThermalStatusChangedListener { emit(power()) }.also {
                context.getSystemService(PowerManager::class.java).addThermalStatusListener(it)
            }
        }
        emit(power())
        emit(network())
    }

    private fun stopWatching() {
        networkCallback?.let { runCatching { connectivity().unregisterNetworkCallback(it) } }
        networkCallback = null
        receiver?.let { runCatching { context.unregisterReceiver(it) } }
        receiver = null
        if (Build.VERSION.SDK_INT >= 29) {
            thermalListener?.let { context.getSystemService(PowerManager::class.java).removeThermalStatusListener(it) }
        }
        thermalListener = null
        lastPower = null
        lastNetwork = null
    }

    private fun registerCompat(r: BroadcastReceiver?, filter: IntentFilter): Intent? =
        if (Build.VERSION.SDK_INT >= 33) context.registerReceiver(r, filter, Context.RECEIVER_NOT_EXPORTED)
        else context.registerReceiver(r, filter)

    // notifications (POST_NOTIFICATIONS, Android 13 and later; asked at the first target of a round)

    private fun notificationStatus(): String = when {
        Reminders.allowed(context) -> "authorized"
        Build.VERSION.SDK_INT >= 33 && !prefs.getBoolean("askedNotifications", false) &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED -> "notDetermined"
        else -> "denied"
    }

    private fun requestNotifications(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33 || notificationStatus() != "notDetermined") return result.success(Reminders.allowed(context))
        val a = activity ?: return result.success(false)
        prefs.edit().putBoolean("askedNotifications", true).apply()
        pendingNotifications?.success(false)
        pendingNotifications = result
        a.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFY_REQUEST)
    }

    // location (ACCESS_COARSE_LOCATION; asked at the first weather action; a refusal is final, as on iOS)

    private fun locationGranted() =
        context.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED

    private fun locationStatus(): String = when {
        locationGranted() -> "authorized"
        prefs.getBoolean("askedLocation", false) -> "denied"
        else -> "notDetermined"
    }

    private fun location(timeoutMs: Long, result: MethodChannel.Result) {
        when (locationStatus()) {
            "authorized" -> fix(timeoutMs, result)
            "denied" -> result.error("denied", "location refused", null)
            else -> {
                val a = activity ?: return result.error("unavailable", "no activity", null)
                prefs.edit().putBoolean("askedLocation", true).apply()
                pendingLocationPermission?.invoke(false)
                pendingLocationPermission = { granted ->
                    if (granted) fix(timeoutMs, result) else result.error("denied", "location refused", null)
                }
                a.requestPermissions(arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION), LOCATION_REQUEST)
            }
        }
    }

    /** A last-known position under 10 minutes old, else one fresh fix, within [timeoutMs]. */
    @Suppress("MissingPermission")
    private fun fix(timeoutMs: Long, result: MethodChannel.Result) {
        val lm = context.getSystemService(LocationManager::class.java)
        if (Build.VERSION.SDK_INT >= 28 && !lm.isLocationEnabled) return result.error("unavailable", "location off", null)
        val providers = buildList {
            if (Build.VERSION.SDK_INT >= 31) add(LocationManager.FUSED_PROVIDER)
            add(LocationManager.NETWORK_PROVIDER)
            if (Build.VERSION.SDK_INT >= 31) add(LocationManager.GPS_PROVIDER)
            add(LocationManager.PASSIVE_PROVIDER)
        }.filter { runCatching { lm.isProviderEnabled(it) }.getOrDefault(false) }
        val recent = providers.mapNotNull { runCatching { lm.getLastKnownLocation(it) }.getOrNull() }
            .filter { SystemClock.elapsedRealtimeNanos() - it.elapsedRealtimeNanos < 10L * 60 * 1_000_000_000 }
            .maxByOrNull { it.elapsedRealtimeNanos }
        if (recent != null) return result.success(mapOf("latitude" to recent.latitude, "longitude" to recent.longitude))
        // one fix from every enabled provider at once, the first answer wins: on a range the network position may be
        // weak where GPS is good, and a phone without network location still has GPS (found on the emulator, A7)
        val fresh = providers.filter { it != LocationManager.PASSIVE_PROVIDER }
        if (fresh.isEmpty()) return result.error("unavailable", "no provider", null)
        var answered = false
        var empty = 0
        val cancels = mutableListOf<CancellationSignal>()
        val listeners = mutableListOf<LocationListener>()
        fun answer(loc: Location?, code: String) {
            if (answered) return
            if (loc == null && code == "unavailable" && ++empty < fresh.size) return // another provider may answer
            answered = true
            cancels.forEach { it.cancel() }
            listeners.forEach { runCatching { lm.removeUpdates(it) } }
            if (loc != null) result.success(mapOf("latitude" to loc.latitude, "longitude" to loc.longitude))
            else result.error(code, code, null)
        }
        main.postDelayed({ answer(null, "timeout") }, timeoutMs)
        for (provider in fresh) {
            try {
                if (Build.VERSION.SDK_INT >= 30) {
                    val cancel = CancellationSignal().also { cancels += it }
                    lm.getCurrentLocation(provider, cancel, context.mainExecutor) { answer(it, "unavailable") }
                } else {
                    val listener = LocationListener { answer(it, "unavailable") }.also { listeners += it }
                    @Suppress("DEPRECATION")
                    lm.requestSingleUpdate(provider, listener, Looper.getMainLooper())
                }
            } catch (e: Exception) {
                answer(null, "unavailable") // e.g. GPS without fine location before Android 12
            }
        }
    }

    // the keystore, off the main thread

    private fun secret(call: MethodCall, result: MethodChannel.Result) {
        val key = call.argument<String>("key") ?: return result.error("secret", "no key", null)
        val data = call.argument<ByteArray>("data")
        work.post {
            val answer: Any? = try {
                when (call.method) {
                    "secretGet" -> keystore.get(key)
                    "secretSet" -> keystore.set(key, data ?: ByteArray(0)).let { null }
                    else -> keystore.remove(key).let { null }
                }
            } catch (e: Exception) {
                e
            }
            main.post {
                if (answer is Exception) result.error("keystore", answer.javaClass.simpleName, null) else result.success(answer)
            }
        }
    }

    // the photo picker: no storage or media permission

    private fun pickPhoto(limit: Int, result: MethodChannel.Result) {
        val a = activity ?: return result.error("photo", "no activity", null)
        if (pendingPhoto != null) return result.error("photo", "a pick is already open", null)
        val intent = if (Build.VERSION.SDK_INT >= 33) {
            Intent(MediaStore.ACTION_PICK_IMAGES).apply { type = "image/*" }
        } else {
            Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "image/*"
            }
        }
        pendingPhoto = result
        pendingPhotoLimit = limit
        try {
            a.startActivityForResult(intent, PHOTO_REQUEST)
        } catch (e: Exception) {
            pendingPhoto = null
            result.error("photo", e.javaClass.simpleName, null)
        }
    }

    // results of system screens

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray): Boolean {
        val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        when (requestCode) {
            NOTIFY_REQUEST -> {
                pendingNotifications?.success(granted && Reminders.allowed(context))
                pendingNotifications = null
            }
            LOCATION_REQUEST -> {
                val next = pendingLocationPermission
                pendingLocationPermission = null
                next?.invoke(granted)
            }
            else -> return false
        }
        return true
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        when (requestCode) {
            PICK_REQUEST -> {
                val r = pendingPick ?: return true
                pendingPick = null
                deliverPicked(r, if (resultCode == Activity.RESULT_OK) data?.data else null, pendingPickLimit, "pick")
            }
            PHOTO_REQUEST -> {
                val r = pendingPhoto ?: return true
                pendingPhoto = null
                deliverPicked(r, if (resultCode == Activity.RESULT_OK) data?.data else null, pendingPhotoLimit, "photo")
            }
            else -> return false
        }
        return true
    }

    /** Reads the picked document off the main thread: a backup can be tens of megabytes. */
    private fun deliverPicked(result: MethodChannel.Result, uri: Uri?, limit: Int, code: String) {
        if (uri == null) return result.success(null) // nothing picked
        work.post {
            val answer: Any? = try {
                readPicked(uri, limit)
            } catch (e: Exception) {
                e
            }
            main.post {
                if (answer is Exception) result.error(code, answer.javaClass.simpleName, null) else result.success(answer)
            }
        }
    }

    /** The picked document's name and bytes; `tooLarge` and no bytes when it is over the limit. */
    private fun readPicked(uri: Uri, limit: Int): Map<String, Any> {
        var name = ""
        context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) name = cursor.getString(0) ?: ""
        }
        val out = ByteArrayOutputStream()
        var tooLarge = false
        context.contentResolver.openInputStream(uri)?.use { input ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val n = input.read(buffer)
                if (n < 0) break
                if (limit > 0 && out.size() + n > limit) {
                    tooLarge = true
                    break
                }
                out.write(buffer, 0, n)
            }
        } ?: throw IllegalStateException("no stream")
        return mapOf("name" to name, "bytes" to (if (tooLarge) ByteArray(0) else out.toByteArray()), "tooLarge" to tooLarge)
    }

    private companion object {
        const val PICK_REQUEST = 7106
        const val NOTIFY_REQUEST = 7201
        const val LOCATION_REQUEST = 7202
        const val PHOTO_REQUEST = 7204
    }
}
