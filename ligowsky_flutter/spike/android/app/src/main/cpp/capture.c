/*
 * LIGOWSKY A0 spike: capture only. miniaudio (AAudio) -> lock-free ring buffer with a lost-sample counter.
 * No detection logic lives here (docs/android/phases.md, fixed decision 1); the Dart isolate reads the ring
 * through dart:ffi and runs the detector.
 *
 * One writer (the AAudio callback thread), one reader (the Dart timing isolate).
 */
#define MA_ENABLE_ONLY_SPECIFIC_BACKENDS
#define MA_ENABLE_AAUDIO
#define MA_NO_DECODING
#define MA_NO_ENCODING
#define MA_NO_GENERATION
#define MA_NO_RESOURCE_MANAGER
#define MA_NO_NODE_GRAPH
#define MA_NO_ENGINE
#define MINIAUDIO_IMPLEMENTATION
#include "miniaudio.h"

#include <android/log.h>
#include <dlfcn.h>
#include <stdatomic.h>
#include <stdint.h>
#include <string.h>

#define TAG "cn_capture"
#define EXPORT __attribute__((visibility("default"))) __attribute__((used))

/* 2^19 floats: 5.4 s of stereo or 10.9 s of mono at 48 kHz. Power of two so positions wrap with a mask. */
#define RING_CAP (1u << 19)
#define RING_MASK (RING_CAP - 1u)
#define SCRATCH_FRAMES 4096
#define MAX_CH 8

static float g_ring[RING_CAP];
static _Atomic uint64_t g_wpos;       /* floats written, total */
static _Atomic uint64_t g_rpos;       /* floats read, total */
static _Atomic int64_t g_lost;        /* frames dropped because the ring was full */
static _Atomic int64_t g_frames;      /* frames delivered by the device */
static _Atomic int64_t g_callbacks;
static _Atomic int64_t g_max_block;   /* largest callback block, frames */

static float g_scratch[SCRATCH_FRAMES * MAX_CH];

static ma_context g_ctx;
static ma_device g_dev;
static ma_device_id g_dev_id;
static int g_ctx_ok, g_dev_ok;
static int g_channels, g_rate;
static int g_requested_preset;

static void on_data(ma_device *dev, void *out, const void *in, ma_uint32 frames) {
    (void)out;
    const uint32_t ch = dev->capture.channels;
    const uint64_t n = (uint64_t)frames * ch;
    atomic_fetch_add_explicit(&g_callbacks, 1, memory_order_relaxed);
    atomic_fetch_add_explicit(&g_frames, frames, memory_order_relaxed);
    if ((int64_t)frames > atomic_load_explicit(&g_max_block, memory_order_relaxed))
        atomic_store_explicit(&g_max_block, frames, memory_order_relaxed);
    if (in == NULL || n == 0) return;

    const uint64_t w = atomic_load_explicit(&g_wpos, memory_order_relaxed);
    const uint64_t r = atomic_load_explicit(&g_rpos, memory_order_acquire);
    if (n > RING_CAP - (w - r)) {              /* reader too far behind: drop the block whole and count it */
        atomic_fetch_add_explicit(&g_lost, frames, memory_order_relaxed);
        return;
    }
    const uint32_t at = (uint32_t)(w & RING_MASK);
    const uint32_t first = (uint32_t)(n < RING_CAP - at ? n : RING_CAP - at);
    memcpy(&g_ring[at], in, first * sizeof(float));
    if (n > first) memcpy(&g_ring[0], (const float *)in + first, (size_t)(n - first) * sizeof(float));
    atomic_store_explicit(&g_wpos, w + n, memory_order_release);
}

/* AAudio getters that miniaudio does not expose, looked up at run time (getInputPreset needs API 28). */
static int32_t stream_i32(const char *fn) {
    if (!g_dev_ok || g_dev.aaudio.pStreamCapture == NULL) return -1;
    static void *lib;
    if (lib == NULL) lib = dlopen("libaaudio.so", RTLD_NOW);
    if (lib == NULL) return -1;
    int32_t (*f)(void *) = (int32_t (*)(void *))dlsym(lib, fn);
    return f ? f(g_dev.aaudio.pStreamCapture) : -1;
}

/* device_id: AudioDeviceInfo.getId() from Kotlin, 0 = system default. unprocessed: 1 asks for
 * AAUDIO_INPUT_PRESET_UNPROCESSED, 0 for VOICE_RECOGNITION. Rate and channels are left to the device (0), so
 * nothing is resampled or mixed by miniaudio. Returns 0, or a miniaudio error code. */
EXPORT int cn_start(int device_id, int unprocessed) {
    if (g_dev_ok) return 0;
    if (!g_ctx_ok) {
        ma_backend backends[] = {ma_backend_aaudio};
        ma_result r = ma_context_init(backends, 1, NULL, &g_ctx);
        if (r != MA_SUCCESS) return (int)r;
        g_ctx_ok = 1;
    }
    atomic_store(&g_wpos, 0); atomic_store(&g_rpos, 0); atomic_store(&g_lost, 0);
    atomic_store(&g_frames, 0); atomic_store(&g_callbacks, 0); atomic_store(&g_max_block, 0);

    ma_device_config c = ma_device_config_init(ma_device_type_capture);
    c.capture.format = ma_format_f32;
    c.capture.channels = 0;                    /* the device's own */
    c.sampleRate = 0;                          /* the device's own */
    c.performanceProfile = ma_performance_profile_low_latency;
    c.dataCallback = on_data;
    c.aaudio.inputPreset = unprocessed ? ma_aaudio_input_preset_unprocessed : ma_aaudio_input_preset_voice_recognition;
    g_requested_preset = unprocessed ? 9 : 6;
    if (device_id != 0) {
        memset(&g_dev_id, 0, sizeof g_dev_id);
        g_dev_id.aaudio = device_id;
        c.capture.pDeviceID = &g_dev_id;
    }
    ma_result r = ma_device_init(&g_ctx, &c, &g_dev);
    if (r != MA_SUCCESS) return (int)r;
    if (g_dev.capture.channels > MAX_CH) { ma_device_uninit(&g_dev); return (int)MA_FORMAT_NOT_SUPPORTED; }
    g_channels = (int)g_dev.capture.channels;
    g_rate = (int)g_dev.sampleRate;
    g_dev_ok = 1;
    r = ma_device_start(&g_dev);
    if (r != MA_SUCCESS) { ma_device_uninit(&g_dev); g_dev_ok = 0; return (int)r; }
    __android_log_print(ANDROID_LOG_INFO, TAG,
        "started: miniaudio %s, requested device %d preset %d; stream device %d, rate %d (internal %u), channels %d (internal %u), "
        "internal format %d, granted preset %d, burst %d, resampler %d, passthrough %d",
        MA_VERSION_STRING, device_id, g_requested_preset, stream_i32("AAudioStream_getDeviceId"), g_rate,
        g_dev.capture.internalSampleRate, g_channels, g_dev.capture.internalChannels, (int)g_dev.capture.internalFormat,
        stream_i32("AAudioStream_getInputPreset"), stream_i32("AAudioStream_getFramesPerBurst"),
        (int)g_dev.capture.converter.hasResampler, (int)g_dev.capture.converter.isPassthrough);
    return 0;
}

EXPORT void cn_stop(void) {
    if (!g_dev_ok) return;
    ma_device_uninit(&g_dev);
    g_dev_ok = 0;
}

/* Frames waiting in the ring. */
EXPORT int cn_available(void) {
    if (g_channels <= 0) return 0;
    const uint64_t w = atomic_load_explicit(&g_wpos, memory_order_acquire);
    const uint64_t r = atomic_load_explicit(&g_rpos, memory_order_relaxed);
    return (int)((w - r) / (uint64_t)g_channels);
}

/* The reader's buffer: SCRATCH_FRAMES frames of g_channels interleaved floats. */
EXPORT float *cn_buffer(void) { return g_scratch; }

/* Moves up to SCRATCH_FRAMES frames from the ring into cn_buffer(); returns the number of frames. */
EXPORT int cn_read(void) {
    if (g_channels <= 0) return 0;
    const uint64_t w = atomic_load_explicit(&g_wpos, memory_order_acquire);
    const uint64_t r = atomic_load_explicit(&g_rpos, memory_order_relaxed);
    uint64_t frames = (w - r) / (uint64_t)g_channels;
    if (frames > SCRATCH_FRAMES) frames = SCRATCH_FRAMES;
    if (frames == 0) return 0;
    const uint64_t n = frames * (uint64_t)g_channels;
    const uint32_t at = (uint32_t)(r & RING_MASK);
    const uint32_t first = (uint32_t)(n < RING_CAP - at ? n : RING_CAP - at);
    memcpy(g_scratch, &g_ring[at], first * sizeof(float));
    if (n > first) memcpy(g_scratch + first, &g_ring[0], (size_t)(n - first) * sizeof(float));
    atomic_store_explicit(&g_rpos, r + n, memory_order_release);
    return (int)frames;
}

/* 0 lost frames, 1 frames delivered, 2 callbacks, 3 sample rate, 4 channels, 5 internal sample rate,
 * 6 internal channels, 7 internal format (ma_format: 2 s16, 4 s32, 5 f32), 8 granted input preset (AAudio value,
 * 9 = UNPROCESSED, -1 unknown), 9 stream device id, 10 AAudio xruns, 11 frames per burst, 12 largest callback
 * block, 13 miniaudio resampler in use (0/1), 14 requested preset, 15 running (0/1). */
EXPORT int64_t cn_stat(int which) {
    switch (which) {
        case 0: return atomic_load(&g_lost);
        case 1: return atomic_load(&g_frames);
        case 2: return atomic_load(&g_callbacks);
        case 3: return g_rate;
        case 4: return g_channels;
        case 5: return g_dev_ok ? (int64_t)g_dev.capture.internalSampleRate : 0;
        case 6: return g_dev_ok ? (int64_t)g_dev.capture.internalChannels : 0;
        case 7: return g_dev_ok ? (int64_t)g_dev.capture.internalFormat : 0;
        case 8: return stream_i32("AAudioStream_getInputPreset");
        case 9: return stream_i32("AAudioStream_getDeviceId");
        case 10: return stream_i32("AAudioStream_getXRunCount");
        case 11: return stream_i32("AAudioStream_getFramesPerBurst");
        case 12: return atomic_load(&g_max_block);
        case 13: return g_dev_ok ? (int64_t)g_dev.capture.converter.hasResampler : 0;
        case 14: return g_requested_preset;
        case 15: return g_dev_ok && ma_device_is_started(&g_dev) ? 1 : 0;
        default: return -1;
    }
}

EXPORT const char *cn_miniaudio_version(void) { return MA_VERSION_STRING; }
