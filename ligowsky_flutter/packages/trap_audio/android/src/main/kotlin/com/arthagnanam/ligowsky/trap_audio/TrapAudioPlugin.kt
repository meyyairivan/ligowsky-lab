package com.arthagnanam.ligowsky.trap_audio

import android.Manifest
import android.app.Activity
import android.app.Application
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.usb.UsbConstants
import android.hardware.usb.UsbManager
import android.media.AudioAttributes
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.util.Log
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.io.File

/**
 * The Kotlin side of trap_audio. Three jobs only (docs/android/phases.md, fixed decision 2):
 *  1. AAC files: write `.m4a` (mono, 128 kbit/s) from the channel the detector hears, and read one back as WAV.
 *  2. The start beep on the built-in speaker, even with a USB receiver plugged in.
 *  3. The input device list, with raw-input support and each USB input's maker name.
 * With them travel the things only Android can tell the Dart session: the microphone permission, plug and unplug,
 * audio-focus loss (a phone call or an alarm), and the app leaving the screen (ADR-010).
 * No detection and no capture here: capture is C (capture.c), the detector is Dart.
 */
class TrapAudioPlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler,
    ActivityAware,
    PluginRegistry.RequestPermissionsResultListener,
    Application.ActivityLifecycleCallbacks {

    private lateinit var context: Context
    private lateinit var methods: MethodChannel
    private lateinit var events: EventChannel
    private val main = Handler(Looper.getMainLooper())
    private var sink: EventChannel.EventSink? = null

    private var activity: Activity? = null
    private var binding: ActivityPluginBinding? = null
    private var pendingPermission: MethodChannel.Result? = null

    // files: encoders and the decoder work on their own thread, in the order the calls arrive
    private val fileThread = HandlerThread("trap_audio files").apply { start() }
    private val files = Handler(fileThread.looper)
    private val writers = HashMap<Int, AacWriter>()
    private var nextWriter = 1

    // session: audio focus, device notifications, the beep
    private var focus: AudioFocusRequest? = null
    private var deviceCallback: AudioDeviceCallback? = null
    private var modeListener: Any? = null
    private var beepTrack: AudioTrack? = null

    private val audioManager get() = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager

    // MARK: plugin life

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        context = flutterPluginBinding.applicationContext
        methods = MethodChannel(flutterPluginBinding.binaryMessenger, "ligowsky/trap_audio")
        methods.setMethodCallHandler(this)
        events = EventChannel(flutterPluginBinding.binaryMessenger, "ligowsky/trap_audio/events")
        events.setStreamHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methods.setMethodCallHandler(null)
        events.setStreamHandler(null)
        endSession()
        fileThread.quitSafely()
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        this.binding = binding
        activity = binding.activity
        binding.addRequestPermissionsResultListener(this)
        binding.activity.application.registerActivityLifecycleCallbacks(this)
    }

    override fun onDetachedFromActivity() {
        binding?.removeRequestPermissionsResultListener(this)
        activity?.application?.unregisterActivityLifecycleCallbacks(this)
        binding = null
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
        this.sink = sink
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    private fun emit(event: String) {
        main.post { sink?.success(event) }
    }

    // MARK: calls from Dart

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "permission" -> permission(result)
            "devices" -> result.success(devices())
            "beginSession" -> beginSession(result)
            "endSession" -> {
                endSession()
                result.success(null)
            }
            "beep" -> result.success(beep())
            "recordingsDir" -> result.success(recordingsDir().absolutePath)
            "encoderBegin" -> encoderBegin(call, result)
            "encoderWrite" -> {
                val id = call.argument<Int>("id")
                val samples = call.argument<FloatArray>("samples")
                if (id != null && samples != null) {
                    files.post {
                        try {
                            writers[id]?.write(samples)
                        } catch (e: Exception) {
                            Log.w(TAG, "round audio: write failed, timing continues: $e") // disk full, codec lost
                        }
                    }
                }
                result.success(null)
            }
            "encoderFinish" -> encoderFinish(call, result)
            "decodeToWav" -> decodeToWav(call, result)
            else -> result.notImplemented()
        }
    }

    // MARK: permission

    private fun granted() = context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

    private fun permission(result: MethodChannel.Result) {
        if (granted()) {
            result.success(true)
            return
        }
        val a = activity
        if (a == null) {
            result.success(false)
            return
        }
        pendingPermission?.success(false)
        pendingPermission = result
        a.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), PERMISSION_REQUEST)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray): Boolean {
        if (requestCode != PERMISSION_REQUEST) return false
        pendingPermission?.success(grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED)
        pendingPermission = null
        return true
    }

    // MARK: job 3, the device list

    /** Microphones and wired or USB receivers. Bluetooth is left out, as on iOS: it is not a timing input. */
    private fun isMicrophone(d: AudioDeviceInfo) = d.isSource && d.type in INPUT_TYPES

    /** Maker and product name, as the device itself reports them, of each attached USB audio device. */
    private fun usbAudioDevices(): List<Pair<String, String>> = try {
        val usb = context.getSystemService(Context.USB_SERVICE) as? UsbManager
        usb?.deviceList?.values.orEmpty()
            .filter { device -> (0 until device.interfaceCount).any { device.getInterface(it).interfaceClass == UsbConstants.USB_CLASS_AUDIO } }
            .map { it.manufacturerName.orEmpty().trim() to it.productName.orEmpty().trim() }
    } catch (e: Exception) {
        Log.w(TAG, "usb devices: could not be read: ${e.javaClass.simpleName}")
        emptyList()
    }

    /**
     * The maker's name of a USB input, "" when Android does not tell. `AudioDeviceInfo` carries no USB identity,
     * so the input is paired with a USB audio device by product name, or taken as the only one attached.
     */
    private fun makerOf(d: AudioDeviceInfo, usb: List<Pair<String, String>>): String {
        if (d.type !in USB_TYPES || usb.isEmpty()) return ""
        val name = d.productName?.toString().orEmpty()
        val byName = usb.firstOrNull { (_, product) -> product.isNotEmpty() && name.contains(product, ignoreCase = true) }
        return (byName ?: usb.singleOrNull())?.first.orEmpty()
    }

    private fun devices(): Map<String, Any?> {
        val am = audioManager
        val usb = usbAudioDevices()
        val inputs = am.getDevices(AudioManager.GET_DEVICES_INPUTS).filter(::isMicrophone).map { d ->
            val builtIn = d.type == AudioDeviceInfo.TYPE_BUILTIN_MIC
            val address = if (Build.VERSION.SDK_INT >= 28) d.address.orEmpty() else ""
            val name = d.productName?.toString().orEmpty()
            mapOf(
                "id" to d.id,
                "label" to when {
                    builtIn && address.isNotBlank() && address != "bottom" -> "Phone microphone ($address)"
                    builtIn -> "Phone microphone"
                    name.isBlank() -> typeName(d.type)
                    else -> name
                },
                "kind" to typeName(d.type),
                "maker" to makerOf(d, usb),
                "external" to !builtIn,
                "sampleRates" to d.sampleRates.toList(),
                "channelCounts" to d.channelCounts.toList(),
            )
        }
        return mapOf(
            "inputs" to inputs,
            // the phone says it has a raw (unprocessed) input path
            "unprocessedSupported" to (am.getProperty(AudioManager.PROPERTY_SUPPORT_AUDIO_SOURCE_UNPROCESSED) == "true"),
            "sdk" to Build.VERSION.SDK_INT,
            "model" to "${Build.MANUFACTURER} ${Build.MODEL}",
            "granted" to granted(),
        )
    }

    private fun typeName(t: Int) = when (t) {
        AudioDeviceInfo.TYPE_BUILTIN_MIC -> "built-in mic"
        AudioDeviceInfo.TYPE_BUILTIN_SPEAKER -> "built-in speaker"
        AudioDeviceInfo.TYPE_USB_DEVICE -> "USB device"
        AudioDeviceInfo.TYPE_USB_HEADSET -> "USB headset"
        AudioDeviceInfo.TYPE_USB_ACCESSORY -> "USB accessory"
        AudioDeviceInfo.TYPE_WIRED_HEADSET -> "wired headset"
        AudioDeviceInfo.TYPE_LINE_ANALOG -> "line in"
        AudioDeviceInfo.TYPE_LINE_DIGITAL -> "digital line in"
        AudioDeviceInfo.TYPE_AUX_LINE -> "aux line"
        else -> "type $t"
    }

    // MARK: the session's notifications

    /** Takes the audio focus and starts the notifications. Called once per timer start. */
    private fun beginSession(result: MethodChannel.Result) {
        endSession()
        val am = audioManager
        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
            .setAudioAttributes(attributes)
            .setOnAudioFocusChangeListener({ change ->
                // A call or an alarm takes the focus; a notification only asks us to duck, which we ignore.
                if (change == AudioManager.AUDIOFOCUS_LOSS || change == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT) {
                    Log.i(TAG, "audio focus lost ($change): interrupted")
                    emit("interrupted")
                }
            }, main)
            .build()
        if (am.requestAudioFocus(request) != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) {
            result.error("busy", "a call or another app is using the audio", null)
            return
        }
        focus = request

        val callback = object : AudioDeviceCallback() {
            override fun onAudioDevicesAdded(added: Array<out AudioDeviceInfo>) {
                if (added.any(::isMicrophone)) emit("devices")
            }

            override fun onAudioDevicesRemoved(removed: Array<out AudioDeviceInfo>) {
                if (removed.any(::isMicrophone)) emit("devices")
            }
        }
        am.registerAudioDeviceCallback(callback, main)
        deviceCallback = callback

        if (Build.VERSION.SDK_INT >= 31) {
            val listener = AudioManager.OnModeChangedListener { mode ->
                if (mode == AudioManager.MODE_IN_CALL || mode == AudioManager.MODE_RINGTONE ||
                    mode == AudioManager.MODE_IN_COMMUNICATION
                ) {
                    Log.i(TAG, "audio mode $mode: interrupted")
                    emit("interrupted")
                }
            }
            am.addOnModeChangedListener(context.mainExecutor, listener)
            modeListener = listener
        }
        beepTrack = makeBeep()
        result.success(null)
    }

    private fun endSession() {
        val am = audioManager
        focus?.let { am.abandonAudioFocusRequest(it) }
        focus = null
        deviceCallback?.let { am.unregisterAudioDeviceCallback(it) }
        deviceCallback = null
        if (Build.VERSION.SDK_INT >= 31) {
            (modeListener as? AudioManager.OnModeChangedListener)?.let { am.removeOnModeChangedListener(it) }
        }
        modeListener = null
        beepTrack?.release()
        beepTrack = null
    }

    // ADR-010: no microphone while the app is not on the screen.
    override fun onActivityStopped(a: Activity) {
        if (a === activity) emit("background")
    }

    override fun onActivityCreated(a: Activity, savedInstanceState: Bundle?) {}
    override fun onActivityStarted(a: Activity) {}
    override fun onActivityResumed(a: Activity) {}
    override fun onActivityPaused(a: Activity) {}
    override fun onActivitySaveInstanceState(a: Activity, outState: Bundle) {}
    override fun onActivityDestroyed(a: Activity) {}

    // MARK: job 2, the beep

    /**
     * The iOS beep (0.30 s, 1 kHz square, 2 ms ramps, 0.9 of full scale) as a ready track, sent to the built-in
     * speaker by device, so a plugged-in USB receiver does not take it.
     */
    private fun makeBeep(): AudioTrack {
        val rate = 48000
        val frames = (rate * 0.30).toInt()
        val ramp = (rate * 0.002).toInt().coerceAtLeast(1)
        val pcm = ShortArray(frames) { i ->
            val phase = i * 1000.0 / rate
            val square = if (phase % 1.0 < 0.5) 1.0 else -1.0
            val env = when {
                i < ramp -> i.toDouble() / ramp
                i > frames - ramp -> (frames - i).toDouble() / ramp
                else -> 1.0
            }
            (0.9 * square * env * Short.MAX_VALUE).toInt().toShort()
        }
        val track = AudioTrack.Builder()
            .setAudioAttributes(
                AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build(),
            )
            .setAudioFormat(
                AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT).setSampleRate(rate).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build(),
            )
            .setTransferMode(AudioTrack.MODE_STATIC)
            .setBufferSizeInBytes(frames * 2)
            .build()
        track.write(pcm, 0, frames)
        return track
    }

    private fun beep(): String {
        val track = beepTrack ?: makeBeep().also { beepTrack = it }
        val speaker = audioManager.getDevices(AudioManager.GET_DEVICES_OUTPUTS).firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER }
        val preferred = speaker != null && track.setPreferredDevice(speaker)
        if (track.playState == AudioTrack.PLAYSTATE_PLAYING) track.stop()
        track.reloadStaticData()
        track.play()
        val routed = track.routedDevice
        val line = "beep: speaker found ${speaker != null}, preferred set $preferred, routed to " +
            (routed?.let { "${typeName(it.type)} (${it.productName}, id ${it.id}, type ${it.type})" } ?: "unknown")
        Log.i(TAG, line)
        return line
    }

    // MARK: job 1, AAC files

    /** The app's own files, `Recordings`: on shared storage when the phone has it, so a file manager can see it. */
    private fun recordingsDir() = context.getExternalFilesDir("Recordings") ?: File(context.filesDir, "Recordings")

    private fun encoderBegin(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        val rate = call.argument<Number>("sampleRate")?.toInt()
        if (path == null || rate == null) {
            result.error("arguments", "path and sampleRate are needed", null)
            return
        }
        val id = nextWriter++
        files.post {
            try {
                writers[id] = AacWriter(path, rate)
                main.post { result.success(id) }
            } catch (e: Exception) {
                // no path in the log: the file name carries the session id (gate A7 row 9)
                Log.w(TAG, "round audio: could not open the file: ${e.javaClass.simpleName}")
                main.post { result.error("open", "the audio file could not be opened", null) }
            }
        }
    }

    private fun encoderFinish(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<Int>("id")
        files.post {
            val writer = if (id == null) null else writers.remove(id)
            var frames = 0L
            var bytes = 0L
            if (writer != null) {
                try {
                    frames = writer.finish()
                } catch (e: Exception) {
                    Log.w(TAG, "round audio: could not close the file: ${e.javaClass.simpleName}")
                }
                bytes = File(writer.path).length()
                Log.i(TAG, "round audio: $frames frames at ${writer.sampleRate} Hz, $bytes bytes")
            }
            main.post { result.success(mapOf("frames" to frames, "bytes" to bytes)) }
        }
    }

    private fun decodeToWav(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        if (path == null) {
            result.error("unreadable", "no path", null)
            return
        }
        files.post {
            try {
                val out = File(context.cacheDir, "decoded-${File(path).nameWithoutExtension}.wav")
                AacReader.toWav(path, out)
                main.post { result.success(out.absolutePath) }
            } catch (e: AacReader.Failure) {
                main.post { result.error(e.code, e.message, null) }
            } catch (e: Exception) {
                main.post { result.error("readFailed", e.toString(), null) }
            }
        }
    }

    private companion object {
        const val TAG = "trap_audio"
        const val PERMISSION_REQUEST = 7411

        val USB_TYPES = setOf(
            AudioDeviceInfo.TYPE_USB_DEVICE,
            AudioDeviceInfo.TYPE_USB_ACCESSORY,
            AudioDeviceInfo.TYPE_USB_HEADSET,
        )

        val INPUT_TYPES = setOf(
            AudioDeviceInfo.TYPE_BUILTIN_MIC,
            AudioDeviceInfo.TYPE_WIRED_HEADSET,
            AudioDeviceInfo.TYPE_USB_DEVICE,
            AudioDeviceInfo.TYPE_USB_ACCESSORY,
            AudioDeviceInfo.TYPE_USB_HEADSET,
            AudioDeviceInfo.TYPE_LINE_ANALOG,
            AudioDeviceInfo.TYPE_LINE_DIGITAL,
            AudioDeviceInfo.TYPE_AUX_LINE,
        )
    }
}
