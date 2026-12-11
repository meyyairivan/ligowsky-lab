package com.arthagnanam.ligowsky.trap_audio

import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import java.io.File
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.roundToInt

/**
 * Writes mono float samples as AAC-LC, 128 kbit/s, in an MPEG-4 file (`.m4a`): the format of the Swift
 * `RoundRecorder` (fixed decision 5). Used from one thread.
 */
internal class AacWriter(val path: String, val sampleRate: Int) {
    private val codec: MediaCodec
    private val muxer: MediaMuxer
    private val info = MediaCodec.BufferInfo()
    private var track = -1
    private var muxing = false
    private var frames = 0L

    init {
        val format = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, sampleRate, 1)
        format.setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
        format.setInteger(MediaFormat.KEY_BIT_RATE, 128_000)
        format.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 16_384)
        codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC)
        try {
            codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            codec.start()
            muxer = MediaMuxer(path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        } catch (e: Exception) {
            codec.release()
            throw e
        }
    }

    private fun timeUs() = frames * 1_000_000L / sampleRate

    fun write(samples: FloatArray) {
        var offset = 0
        var idle = 0
        while (offset < samples.size) {
            val index = codec.dequeueInputBuffer(10_000)
            if (index >= 0) {
                idle = 0
                val buffer = codec.getInputBuffer(index) ?: continue
                buffer.clear()
                buffer.order(ByteOrder.nativeOrder())
                val n = minOf(samples.size - offset, buffer.remaining() / 2)
                for (i in 0 until n) {
                    buffer.putShort((samples[offset + i] * 32767f).roundToInt().coerceIn(-32768, 32767).toShort())
                }
                codec.queueInputBuffer(index, 0, n * 2, timeUs(), 0)
                frames += n
                offset += n
            } else if (++idle > 200) {
                throw IllegalStateException("the encoder takes no input")
            }
            drain(false)
        }
    }

    /** Moves encoded packets to the file. With [toEnd], until the encoder says it is done. */
    private fun drain(toEnd: Boolean) {
        var waits = 0
        while (true) {
            val index = codec.dequeueOutputBuffer(info, if (toEnd) 10_000 else 0)
            when {
                index == MediaCodec.INFO_TRY_AGAIN_LATER -> if (!toEnd || ++waits > 500) return
                index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                    track = muxer.addTrack(codec.outputFormat)
                    muxer.start()
                    muxing = true
                }
                index >= 0 -> {
                    val out = codec.getOutputBuffer(index)
                    if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0) info.size = 0
                    if (out != null && info.size > 0 && muxing) {
                        out.position(info.offset)
                        out.limit(info.offset + info.size)
                        muxer.writeSampleData(track, out, info)
                    }
                    codec.releaseOutputBuffer(index, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return
                }
            }
        }
    }

    /** Closes the file; returns the frames written. */
    fun finish(): Long {
        try {
            var tries = 0
            while (tries++ < 500) {
                val index = codec.dequeueInputBuffer(10_000)
                if (index >= 0) {
                    codec.queueInputBuffer(index, 0, 0, timeUs(), MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                    break
                }
                drain(false)
            }
            drain(true)
        } finally {
            try {
                codec.stop()
            } catch (_: Exception) {
            }
            codec.release()
            try {
                if (muxing) muxer.stop()
            } catch (_: Exception) {
            }
            muxer.release()
        }
        return frames
    }
}

/** Reads a compressed recording with Android's own decoder and writes it as a 16-bit WAV file. */
internal object AacReader {
    class Failure(val code: String, message: String) : Exception(message)

    fun toWav(path: String, out: File) {
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            try {
                extractor.setDataSource(path)
            } catch (e: Exception) {
                throw Failure("unreadable", File(path).name)
            }
            var trackIndex = -1
            var format: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val f = extractor.getTrackFormat(i)
                if (f.getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true) {
                    trackIndex = i
                    format = f
                    break
                }
            }
            if (format == null) throw Failure("unreadable", File(path).name)
            extractor.selectTrack(trackIndex)
            val decoder = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
            codec = decoder
            decoder.configure(format, null, null, 0)
            decoder.start()

            var rate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            var channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            var float = false
            var dataBytes = 0L
            val info = MediaCodec.BufferInfo()
            RandomAccessFile(out, "rw").use { wav ->
                wav.setLength(0)
                wav.write(ByteArray(44))
                var inputDone = false
                var outputDone = false
                var idle = 0
                while (!outputDone) {
                    if (!inputDone) {
                        val index = decoder.dequeueInputBuffer(10_000)
                        if (index >= 0) {
                            val buffer = decoder.getInputBuffer(index)!!
                            val size = extractor.readSampleData(buffer, 0)
                            if (size < 0) {
                                decoder.queueInputBuffer(index, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                                inputDone = true
                            } else {
                                decoder.queueInputBuffer(index, 0, size, extractor.sampleTime, 0)
                                extractor.advance()
                            }
                        }
                    }
                    val index = decoder.dequeueOutputBuffer(info, 10_000)
                    when {
                        index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                            val f = decoder.outputFormat
                            rate = f.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                            channels = f.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                            float = f.containsKey(MediaFormat.KEY_PCM_ENCODING) &&
                                f.getInteger(MediaFormat.KEY_PCM_ENCODING) == AudioFormat.ENCODING_PCM_FLOAT
                        }
                        index >= 0 -> {
                            idle = 0
                            val buffer = decoder.getOutputBuffer(index)
                            if (buffer != null && info.size > 0) {
                                buffer.position(info.offset)
                                buffer.limit(info.offset + info.size)
                                val bytes = pcm16(buffer, float)
                                wav.write(bytes)
                                dataBytes += bytes.size
                            }
                            decoder.releaseOutputBuffer(index, false)
                            if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) outputDone = true
                        }
                        else -> if (++idle > 1000) {
                            throw Failure("readFailed", "at frame ${dataBytes / 2 / channels}: the decoder stopped answering")
                        }
                    }
                }
                if (dataBytes == 0L) throw Failure("empty", File(path).name)
                wav.seek(0)
                wav.write(header(rate, channels, dataBytes))
            }
        } finally {
            try {
                codec?.stop()
            } catch (_: Exception) {
            }
            codec?.release()
            extractor.release()
        }
    }

    /** The decoder's samples as little-endian 16-bit. */
    private fun pcm16(buffer: ByteBuffer, float: Boolean): ByteArray {
        val source = buffer.order(ByteOrder.nativeOrder())
        if (!float) {
            if (ByteOrder.nativeOrder() == ByteOrder.LITTLE_ENDIAN) {
                return ByteArray(source.remaining()).also { source.get(it) }
            }
            val shorts = source.asShortBuffer()
            val out = ByteBuffer.allocate(shorts.remaining() * 2).order(ByteOrder.LITTLE_ENDIAN)
            while (shorts.hasRemaining()) out.putShort(shorts.get())
            return out.array()
        }
        val floats = source.asFloatBuffer()
        val out = ByteBuffer.allocate(floats.remaining() * 2).order(ByteOrder.LITTLE_ENDIAN)
        while (floats.hasRemaining()) out.putShort((floats.get() * 32767f).roundToInt().coerceIn(-32768, 32767).toShort())
        return out.array()
    }

    private fun header(rate: Int, channels: Int, dataBytes: Long): ByteArray {
        val h = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
        h.put("RIFF".toByteArray()).putInt((36 + dataBytes).toInt()).put("WAVE".toByteArray())
        h.put("fmt ".toByteArray()).putInt(16).putShort(1).putShort(channels.toShort()).putInt(rate)
        h.putInt(rate * channels * 2).putShort((channels * 2).toShort()).putShort(16)
        h.put("data".toByteArray()).putInt(dataBytes.toInt())
        return h.array()
    }
}
