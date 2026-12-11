package com.arthagnanam.ligowsky_spike

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * A0 spike: the three Kotlin jobs of fixed decision 2 that the spike needs.
 *  - "devices": the input device list (ids for AAudio) and raw-input support
 *  - "beep": the start beep on the built-in speaker, even with a USB receiver plugged in
 *  - "permission": the microphone permission
 * AAC writing and reading come in A4.
 */
class MainActivity : FlutterActivity() {
    private var pendingPermission: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) // the one-hour capture row
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ligowsky_spike/audio").setMethodCallHandler { call, result ->
            when (call.method) {
                "devices" -> result.success(devices())
                "permission" -> permission(result)
                "beep" -> result.success(beep())
                "filesDir" -> result.success((getExternalFilesDir(null) ?: filesDir).absolutePath)
                else -> result.notImplemented()
            }
        }
    }

    private fun audioManager() = getSystemService(Context.AUDIO_SERVICE) as AudioManager

    private fun devices(): Map<String, Any?> {
        val am = audioManager()
        val inputs = am.getDevices(AudioManager.GET_DEVICES_INPUTS).map { d ->
            mapOf(
                "id" to d.id,
                "name" to d.productName?.toString().orEmpty(),
                "type" to d.type,
                "typeName" to typeName(d.type),
                "address" to if (Build.VERSION.SDK_INT >= 28) d.address else "",
                "sampleRates" to d.sampleRates.toList(),
                "channelCounts" to d.channelCounts.toList(),
                "encodings" to d.encodings.toList(),
                "external" to (d.type != AudioDeviceInfo.TYPE_BUILTIN_MIC && d.type != AudioDeviceInfo.TYPE_TELEPHONY &&
                    d.type != AudioDeviceInfo.TYPE_FM_TUNER && d.type != 28 /* TYPE_REMOTE_SUBMIX */),
            )
        }
        return mapOf(
            "inputs" to inputs,
            // "true" when the phone has a raw (unprocessed) input path
            "unprocessedSupported" to am.getProperty(AudioManager.PROPERTY_SUPPORT_AUDIO_SOURCE_UNPROCESSED),
            "outputSampleRate" to am.getProperty(AudioManager.PROPERTY_OUTPUT_SAMPLE_RATE),
            "outputFramesPerBuffer" to am.getProperty(AudioManager.PROPERTY_OUTPUT_FRAMES_PER_BUFFER),
            "sdk" to Build.VERSION.SDK_INT,
            "model" to "${Build.MANUFACTURER} ${Build.MODEL}",
            "granted" to (checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED),
        )
    }

    private fun typeName(t: Int) = when (t) {
        AudioDeviceInfo.TYPE_BUILTIN_MIC -> "built-in mic"
        AudioDeviceInfo.TYPE_BUILTIN_SPEAKER -> "built-in speaker"
        AudioDeviceInfo.TYPE_USB_DEVICE -> "USB device"
        AudioDeviceInfo.TYPE_USB_HEADSET -> "USB headset"
        AudioDeviceInfo.TYPE_USB_ACCESSORY -> "USB accessory"
        AudioDeviceInfo.TYPE_WIRED_HEADSET -> "wired headset"
        AudioDeviceInfo.TYPE_BLUETOOTH_SCO -> "Bluetooth SCO"
        AudioDeviceInfo.TYPE_TELEPHONY -> "telephony"
        else -> "type $t"
    }

    private fun permission(result: MethodChannel.Result) {
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) {
            result.success(true)
            return
        }
        pendingPermission?.success(false)
        pendingPermission = result
        requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), 7)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != 7) return
        pendingPermission?.success(grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED)
        pendingPermission = null
    }

    /**
     * The iOS beep (0.30 s, 1 kHz square, 2 ms ramps, 0.9 of full scale) sent to the built-in speaker by
     * device id, so a plugged-in USB receiver does not take it. Returns the device the track was routed to.
     */
    private fun beep(): Map<String, Any?> {
        val am = audioManager()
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
        val speaker = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS).firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER }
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
        val preferred = speaker != null && track.setPreferredDevice(speaker)
        track.play()
        val routed = track.routedDevice
        window.decorView.postDelayed({ track.release() }, 600)
        val line = "beep: speaker found ${speaker != null}, preferred set $preferred, routed to ${routed?.let { "${typeName(it.type)} (${it.productName}, id ${it.id}, type ${it.type})" } ?: "unknown"}"
        Log.i("cn_spike", line)
        return mapOf("speakerFound" to (speaker != null), "preferred" to preferred, "routedType" to routed?.type, "line" to line)
    }
}
