/*
 * LIGOWSKY trap_audio: capture only. miniaudio (AAudio on Android, WASAPI on Windows) -> lock-free ring buffer with a
 * lost-sample counter. No detection logic lives here (docs/android/phases.md, fixed decision 1); the Dart timing
 * isolate reads the ring through dart:ffi and runs the detector. From the A0 spike, with three additions for A4: the
 * stream is not moved to another device behind our back, disconnects are counted, and a debug switch plays a dead
 * input. Phase D0 builds the same file for Windows (ADR-020): only the backend, the export macro, the log and the
 * Windows section at the end differ; the ring buffer and the data callback are the same lines on both.
 *
 * One writer (the device callback thread), one reader (the Dart timing isolate). cn_stat may be read from any thread.
 */
#define MA_ENABLE_ONLY_SPECIFIC_BACKENDS
#if defined(_WIN32)
#define MA_ENABLE_WASAPI
#else
#define MA_ENABLE_AAUDIO
#endif
#define MA_NO_DECODING
#define MA_NO_ENCODING
#define MA_NO_GENERATION
#define MA_NO_RESOURCE_MANAGER
#define MA_NO_NODE_GRAPH
#define MA_NO_ENGINE
#define MINIAUDIO_IMPLEMENTATION
#include "miniaudio.h"

#if defined(_WIN32)
#include <windows.h>
#include "devices_win.h"
#else
#include <android/log.h>
#include <dlfcn.h>
#endif
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#define TAG "trap_audio"
#if defined(_WIN32)
#define EXPORT __declspec(dllexport)
#else
#define EXPORT __attribute__((visibility("default"))) __attribute__((used))
#endif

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
static _Atomic int64_t g_disconnects; /* times the system took the stream away (unplug) */
static _Atomic int g_debug_stall;     /* debug: 1 = behave as a dead input */

static float g_scratch[SCRATCH_FRAMES * MAX_CH];

static ma_context g_ctx;
static ma_device g_dev;
static ma_device_id g_dev_id;
static int g_ctx_ok;
static _Atomic int g_dev_ok;
static int g_channels, g_rate;
static int g_requested_preset;

/* The last "started:" or "stopped:" line, for a platform without logcat (Windows) and for the timer check screen. */
static char g_line[1024];

static void on_data(ma_device *dev, void *out, const void *in, ma_uint32 frames) {
    (void)out;
    if (atomic_load_explicit(&g_debug_stall, memory_order_relaxed)) return;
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

/* The system disconnected the stream (receiver pulled out) or moved it. Counted only: the Dart session builds a
 * fresh capture, on the device it chooses, at that device's own rate. On Windows a device that disappears stops the
 * stream, so a stop that this file did not ask for counts too. */
static void on_notify(const ma_device_notification *n) {
    if (n->type == ma_device_notification_type_rerouted || n->type == ma_device_notification_type_interruption_began)
        atomic_fetch_add_explicit(&g_disconnects, 1, memory_order_relaxed);
#if defined(_WIN32)
    else if (n->type == ma_device_notification_type_stopped && atomic_load(&g_dev_ok))
        atomic_fetch_add_explicit(&g_disconnects, 1, memory_order_relaxed);
#endif
}

static void reset_counters(void) {
    atomic_store(&g_wpos, 0); atomic_store(&g_rpos, 0); atomic_store(&g_lost, 0);
    atomic_store(&g_frames, 0); atomic_store(&g_callbacks, 0); atomic_store(&g_max_block, 0);
    atomic_store(&g_disconnects, 0);
}

#if !defined(_WIN32)

/* AAudio getters that miniaudio does not expose, looked up at run time (getInputPreset needs API 28). */
static int32_t stream_i32(const char *fn) {
    if (!atomic_load(&g_dev_ok) || g_dev.aaudio.pStreamCapture == NULL) return -1;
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
    if (atomic_load(&g_dev_ok)) return 0;
    if (!g_ctx_ok) {
        ma_backend backends[] = {ma_backend_aaudio};
        ma_result r = ma_context_init(backends, 1, NULL, &g_ctx);
        if (r != MA_SUCCESS) return (int)r;
        g_ctx_ok = 1;
    }
    reset_counters();

    ma_device_config c = ma_device_config_init(ma_device_type_capture);
    c.capture.format = ma_format_f32;
    c.capture.channels = 0;                    /* the device's own */
    c.sampleRate = 0;                          /* the device's own */
    c.performanceProfile = ma_performance_profile_low_latency;
    c.dataCallback = on_data;
    c.notificationCallback = on_notify;
    c.aaudio.inputPreset = unprocessed ? ma_aaudio_input_preset_unprocessed : ma_aaudio_input_preset_voice_recognition;
    /* After a disconnect miniaudio reopens the stream on the default device and would convert it to the old rate
     * and channel count. Leave that stream stopped: the watchdog and the device-change notice rebuild the capture. */
    c.aaudio.noAutoStartAfterReroute = MA_TRUE;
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
    atomic_store(&g_dev_ok, 1);
    r = ma_device_start(&g_dev);
    if (r != MA_SUCCESS) { atomic_store(&g_dev_ok, 0); ma_device_uninit(&g_dev); return (int)r; }
    snprintf(g_line, sizeof g_line,
        "started: miniaudio %s, requested device %d preset %d; stream device %d, rate %d (internal %u), channels %d (internal %u), "
        "internal format %d, granted preset %d, burst %d, resampler %d, passthrough %d",
        MA_VERSION_STRING, device_id, g_requested_preset, stream_i32("AAudioStream_getDeviceId"), g_rate,
        g_dev.capture.internalSampleRate, g_channels, g_dev.capture.internalChannels, (int)g_dev.capture.internalFormat,
        stream_i32("AAudioStream_getInputPreset"), stream_i32("AAudioStream_getFramesPerBurst"),
        (int)g_dev.capture.converter.hasResampler, (int)g_dev.capture.converter.isPassthrough);
    __android_log_print(ANDROID_LOG_INFO, TAG, "%s", g_line);
    return 0;
}

/* Closes the stream. The counters keep their last values until the next cn_start. */
EXPORT void cn_stop(void) {
    if (!atomic_load(&g_dev_ok)) return;
    atomic_store(&g_dev_ok, 0);
    ma_device_uninit(&g_dev);
    snprintf(g_line, sizeof g_line, "stopped: frames %lld, lost %lld, disconnects %lld",
        (long long)atomic_load(&g_frames), (long long)atomic_load(&g_lost), (long long)atomic_load(&g_disconnects));
    __android_log_print(ANDROID_LOG_INFO, TAG, "%s", g_line);
}

#endif /* !_WIN32 */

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

#if defined(_WIN32)
/* Windows: the counters AAudio gives on Android, from the WASAPI stream instead. */
static int g_mode = -1;          /* 9 = raw shared, 100 = shared, 101 = exclusive (probe only); -1 not started */
static int32_t g_key;            /* key of the device the stream is on */
static int32_t win_stat(int which);
#endif

/* 0 lost frames, 1 frames delivered, 2 callbacks, 3 sample rate, 4 channels, 5 internal sample rate,
 * 6 internal channels, 7 internal format (ma_format: 2 s16, 4 s32, 5 f32), 8 granted input preset (AAudio value,
 * 9 = UNPROCESSED, -1 unknown; Windows: 9 raw shared, 100 shared, 101 exclusive), 9 stream device id (Windows: the device
 * key), 10 AAudio xruns (Windows: -1), 11 frames per burst (Windows: the WASAPI period), 12 largest callback
 * block, 13 miniaudio resampler in use (0/1), 14 requested preset, 15 running (0/1), 16 disconnects. */
EXPORT int64_t cn_stat(int which) {
    const int ok = atomic_load(&g_dev_ok);
    switch (which) {
        case 0: return atomic_load(&g_lost);
        case 1: return atomic_load(&g_frames);
        case 2: return atomic_load(&g_callbacks);
        case 3: return g_rate;
        case 4: return g_channels;
        case 5: return ok ? (int64_t)g_dev.capture.internalSampleRate : 0;
        case 6: return ok ? (int64_t)g_dev.capture.internalChannels : 0;
        case 7: return ok ? (int64_t)g_dev.capture.internalFormat : 0;
#if defined(_WIN32)
        case 8: case 9: case 10: case 11: return win_stat(which);
#else
        case 8: return stream_i32("AAudioStream_getInputPreset");
        case 9: return stream_i32("AAudioStream_getDeviceId");
        case 10: return stream_i32("AAudioStream_getXRunCount");
        case 11: return stream_i32("AAudioStream_getFramesPerBurst");
#endif
        case 12: return atomic_load(&g_max_block);
        case 13: return ok ? (int64_t)g_dev.capture.converter.hasResampler : 0;
        case 14: return g_requested_preset;
        case 15: return ok && ma_device_is_started(&g_dev) ? 1 : 0;
        case 16: return atomic_load(&g_disconnects);
        default: return -1;
    }
}

/* Debug (gate A4 row 7): 1 makes the callback drop everything uncounted, as an input that went dead; it stays
 * so across cn_stop and cn_start, until 0. */
EXPORT void cn_debug_stall(int on) { atomic_store(&g_debug_stall, on ? 1 : 0); }

EXPORT const char *cn_miniaudio_version(void) { return MA_VERSION_STRING; }

/* The last "started:" or "stopped:" line. */
EXPORT const char *cn_last_line(void) { return g_line; }

#if defined(_WIN32)
/* ------------------------------------------------------------------------------------------------------------------
 * Windows (phase D0, ADR-020): the device list, the capture over WASAPI, and the start beep. The device list and the
 * beep are two of the three jobs the Kotlin plugin does on Android (fixed decision 2, desktop reading).
 * ---------------------------------------------------------------------------------------------------------------- */

#define MAX_DEVS 32

typedef struct {
    ma_device_id id;
    char name[256];
    int32_t key;          /* 31-bit FNV-1a of the endpoint id string; stable across plugging */
    int is_default;
    cn_endpoint_info info;
} dev_entry;

static SRWLOCK g_lock = SRWLOCK_INIT;   /* the context, the device tables and the beep device */
static dev_entry g_in[MAX_DEVS];
static int g_in_n;
static dev_entry g_out[MAX_DEVS];
static int g_out_n;
static dev_entry g_open;                /* the input the stream was opened on */

static int32_t key_of(const ma_device_id *id) {
    uint32_t h = 2166136261u;
    for (int i = 0; i < 64 && id->wasapi[i] != 0; i++) {
        const uint16_t c = (uint16_t)id->wasapi[i];
        h = (h ^ (c & 0xFFu)) * 16777619u;
        h = (h ^ (c >> 8)) * 16777619u;
    }
    h &= 0x7FFFFFFFu;
    return h == 0 ? 1 : (int32_t)h;
}

static ma_result ensure_ctx(void) {
    if (g_ctx_ok) return MA_SUCCESS;
    ma_backend backends[] = {ma_backend_wasapi};
    ma_result r = ma_context_init(backends, 1, NULL, &g_ctx);
    if (r == MA_SUCCESS) g_ctx_ok = 1;
    return r;
}

static int contains_mic(const char *s) {
    for (; *s; s++) {
        if ((s[0] == 'M' || s[0] == 'm') && (s[1] == 'I' || s[1] == 'i') && (s[2] == 'C' || s[2] == 'c')) return 1;
    }
    return 0;
}

/* Rebuilds [table] (old size *[n_old]) from miniaudio's list. The property store is read only for an endpoint that
 * was not in the table before, since the list is compared once a second while timing (device change). */
static int fill(dev_entry *table, int n_old, const ma_device_info *infos, ma_uint32 n) {
    static dev_entry fresh[MAX_DEVS];      /* under g_lock */
    int count = 0;
    for (ma_uint32 i = 0; i < n && count < MAX_DEVS; i++) {
        dev_entry *e = &fresh[count++];
        memset(e, 0, sizeof *e);
        e->id = infos[i].id;
        strncpy(e->name, infos[i].name, sizeof e->name - 1);
        e->key = key_of(&infos[i].id);
        e->is_default = infos[i].isDefault ? 1 : 0;
        int known = 0;
        for (int j = 0; j < n_old && !known; j++) {
            if (table[j].key == e->key) { e->info = table[j].info; known = 1; }
        }
        if (!known) cn_win_endpoint_info(infos[i].id.wasapi, &e->info);
    }
    memcpy(table, fresh, sizeof(dev_entry) * (size_t)count);
    return count;
}

/* Lists the inputs and outputs again; returns the number of inputs, or a negative miniaudio error. */
EXPORT int cn_devices(void) {
    AcquireSRWLockExclusive(&g_lock);
    ma_result r = ensure_ctx();
    ma_device_info *outs = NULL, *ins = NULL;
    ma_uint32 nOut = 0, nIn = 0;
    if (r == MA_SUCCESS) r = ma_context_get_devices(&g_ctx, &outs, &nOut, &ins, &nIn);
    if (r == MA_SUCCESS) {
        g_in_n = fill(g_in, g_in_n, ins, nIn);
        g_out_n = fill(g_out, g_out_n, outs, nOut);
    }
    const int result = r == MA_SUCCESS ? g_in_n : (int)r;
    ReleaseSRWLockExclusive(&g_lock);
    return result;
}

/* One input of the last cn_devices(): 0 key, 1 default (0/1), 2 bus (cn_bus), 3 raw processing the driver claims
 * (1 yes, 0 no, -1 unknown), 4 shared-mode format rate, 5 its channels, 6 its bits, 7 form factor (EndpointFormFactor,
 * -1 unknown). -1 for a bad index. */
EXPORT int64_t cn_device_stat(int index, int which) {
    if (index < 0 || index >= g_in_n) return -1;
    const dev_entry *e = &g_in[index];
    switch (which) {
        case 0: return e->key;
        case 1: return e->is_default;
        case 2: return e->info.bus;
        case 3: return e->info.raw_supported;
        case 4: return e->info.fmt_rate;
        case 5: return e->info.fmt_channels;
        case 6: return e->info.fmt_bits;
        case 7: return e->info.form_factor;
        default: return -1;
    }
}

/* One input's text: 0 its name, 1 the bus Windows enumerated it on ("USB", "HDAUDIO", …). UTF-8; "" for a bad index. */
EXPORT const char *cn_device_text(int index, int which) {
    if (index < 0 || index >= g_in_n) return "";
    return which == 0 ? g_in[index].name : g_in[index].info.enumerator;
}

static const dev_entry *find_input(int32_t key) {
    for (int i = 0; i < g_in_n; i++) {
        if (key == 0 ? g_in[i].is_default : g_in[i].key == key) return &g_in[i];
    }
    return NULL;
}

/* device_id: a key from cn_device_stat(i, 0), 0 = the Windows default input. unprocessed: 1 asks for a raw shared
 * stream (AUDCLNT_STREAMOPTIONS_RAW through the LIGOWSKY miniaudio patch: no Windows processing objects), 0 for a
 * plain shared stream, 2 for exclusive mode (tool/windows_probe.dart only: it miscounted on the owner's PC, gate D0).
 * Rate and channels are left to the device (0): the mix format, so nothing is resampled by miniaudio or by Windows.
 * Whether Windows granted raw is cn_stat(8): 9 raw, 100 shared, 101 exclusive. Returns 0, or a miniaudio error. */
EXPORT int cn_start(int device_id, int unprocessed) {
    if (atomic_load(&g_dev_ok)) return 0;
    if (g_in_n == 0) cn_devices();
    AcquireSRWLockShared(&g_lock);
    const dev_entry *e = find_input(device_id);
    if (e == NULL) { ReleaseSRWLockShared(&g_lock); return (int)MA_NO_DEVICE; }
    g_open = *e;
    ReleaseSRWLockShared(&g_lock);
    reset_counters();

    ma_device_config c = ma_device_config_init(ma_device_type_capture);
    c.capture.format = ma_format_f32;
    c.capture.channels = 0;                    /* the device's own */
    c.sampleRate = 0;                          /* the device's own (exclusive) or the mix format's (shared) */
    const int exclusive = unprocessed == 2;
    c.capture.shareMode = exclusive ? ma_share_mode_exclusive : ma_share_mode_shared;
    c.wasapi.rawCapture = unprocessed == 1 ? MA_TRUE : MA_FALSE;
    c.capture.pDeviceID = &g_open.id;
    c.performanceProfile = ma_performance_profile_low_latency;
    c.dataCallback = on_data;
    c.notificationCallback = on_notify;
    /* Stay on this device: the Dart session rebuilds the capture on the device it chooses, as on Android. */
    c.wasapi.noAutoStreamRouting = MA_TRUE;
    c.wasapi.noAutoConvertSRC = MA_TRUE;
    c.wasapi.usage = ma_wasapi_usage_pro_audio; /* MMCSS "Pro Audio" for the capture thread */
    g_requested_preset = exclusive ? 101 : unprocessed == 1 ? 9 : 100;
    ma_result r = ma_device_init(&g_ctx, &c, &g_dev);
    if (r != MA_SUCCESS) return (int)r;
    if (g_dev.capture.channels > MAX_CH) { ma_device_uninit(&g_dev); return (int)MA_FORMAT_NOT_SUPPORTED; }
    g_channels = (int)g_dev.capture.channels;
    g_rate = (int)g_dev.sampleRate;
    g_mode = exclusive ? 101 : g_dev.wasapi.rawCaptureActive ? 9 : 100;
    g_key = g_open.key;
    atomic_store(&g_dev_ok, 1);
    r = ma_device_start(&g_dev);
    if (r != MA_SUCCESS) { atomic_store(&g_dev_ok, 0); ma_device_uninit(&g_dev); return (int)r; }
    snprintf(g_line, sizeof g_line,
        "started: miniaudio %s (LIGOWSKY raw patch), WASAPI %s, device \"%s\" (key %d, bus %s, form factor %d); stream rate %d "
        "(internal %u), channels %d (internal %u), internal format %d, period %u frames, resampler %d, passthrough %d; "
        "endpoint shared-mode format %d Hz %d ch %d bit, raw processing claimed by the driver: %s",
        MA_VERSION_STRING,
        exclusive ? "exclusive mode" : g_mode == 9 ? "shared mode, raw (no processing objects)"
            : unprocessed == 1 ? "shared mode, raw refused by Windows" : "shared mode", g_open.name, g_open.key,
        g_open.info.enumerator[0] ? g_open.info.enumerator : "?", g_open.info.form_factor, g_rate,
        g_dev.capture.internalSampleRate, g_channels, g_dev.capture.internalChannels, (int)g_dev.capture.internalFormat,
        g_dev.capture.internalPeriodSizeInFrames, (int)g_dev.capture.converter.hasResampler,
        (int)g_dev.capture.converter.isPassthrough, g_open.info.fmt_rate, g_open.info.fmt_channels,
        g_open.info.fmt_bits,
        g_open.info.raw_supported > 0 ? "yes" : g_open.info.raw_supported == 0 ? "no" : "not stated");
    OutputDebugStringA(g_line);
    return 0;
}

static void beep_close(void);

/* Closes the stream and the beep output. The counters keep their last values until the next cn_start. */
EXPORT void cn_stop(void) {
    AcquireSRWLockExclusive(&g_lock);
    beep_close();
    ReleaseSRWLockExclusive(&g_lock);
    if (!atomic_load(&g_dev_ok)) return;
    atomic_store(&g_dev_ok, 0);
    ma_device_uninit(&g_dev);
    snprintf(g_line, sizeof g_line, "stopped: frames %lld, lost %lld, disconnects %lld",
        (long long)atomic_load(&g_frames), (long long)atomic_load(&g_lost), (long long)atomic_load(&g_disconnects));
    OutputDebugStringA(g_line);
}

static int32_t win_stat(int which) {
    const int ok = atomic_load(&g_dev_ok);
    switch (which) {
        case 8: return ok ? g_mode : -1;
        case 9: return ok ? g_key : -1;
        case 10: return -1;
        case 11: return ok ? (int32_t)g_dev.capture.internalPeriodSizeInFrames : -1;
        default: return -1;
    }
}

/* The start beep: the iOS beep (0.30 s, 1 kHz square, 2 ms ramps, 0.9 of full scale) on the PC's speakers. The
 * output is the Windows default unless that is the External microphone's own output (its headphone socket), then the first
 * output that is not. The device stays open from the first beep to cn_stop, so a beep starts within one period. */
#define BEEP_MAX (48000 * 2)              /* 0.30 s up to 320 kHz */
static ma_device g_beep;
static int g_beep_ok;
static float g_beep_pcm[BEEP_MAX];
static int g_beep_len;
static _Atomic int g_beep_req;           /* asked for by cn_beep; the callback plays one beep per new value */
static char g_beep_name[256];
static char g_beep_line[512];

static void on_beep(ma_device *dev, void *out, const void *in, ma_uint32 frames) {
    (void)in;
    static int seen, pos = -1;            /* callback thread only */
    const int req = atomic_load_explicit(&g_beep_req, memory_order_acquire);
    if (req != seen) { seen = req; pos = 0; }
    float *o = (float *)out;
    const uint32_t ch = dev->playback.channels;
    for (ma_uint32 i = 0; i < frames; i++) {
        float v = 0.0f;
        if (pos >= 0 && pos < g_beep_len) v = g_beep_pcm[pos++];
        else pos = -1;
        for (uint32_t c = 0; c < ch; c++) o[i * ch + c] = v;
    }
}

static void beep_close(void) {
    if (!g_beep_ok) return;
    g_beep_ok = 0;
    ma_device_uninit(&g_beep);
}

static ma_result beep_open(void) {
    if (g_beep_ok) return MA_SUCCESS;
    ma_result r = ensure_ctx();
    if (r != MA_SUCCESS) return r;
    if (g_out_n == 0) {
        ma_device_info *outs = NULL, *ins = NULL;
        ma_uint32 nOut = 0, nIn = 0;
        r = ma_context_get_devices(&g_ctx, &outs, &nOut, &ins, &nIn);
        if (r != MA_SUCCESS) return r;
        g_in_n = fill(g_in, g_in_n, ins, nIn);
        g_out_n = fill(g_out, g_out_n, outs, nOut);
    }
    const dev_entry *pick = NULL;
    for (int i = 0; i < g_out_n; i++) if (g_out[i].is_default && !contains_mic(g_out[i].name)) pick = &g_out[i];
    for (int i = 0; pick == NULL && i < g_out_n; i++) if (!contains_mic(g_out[i].name)) pick = &g_out[i];
    if (pick == NULL && g_out_n > 0) pick = &g_out[0];
    static ma_device_id id;
    ma_device_config c = ma_device_config_init(ma_device_type_playback);
    c.playback.format = ma_format_f32;
    c.playback.channels = 0;
    c.sampleRate = 0;
    c.performanceProfile = ma_performance_profile_low_latency;
    c.dataCallback = on_beep;
    if (pick != NULL) { id = pick->id; c.playback.pDeviceID = &id; }
    r = ma_device_init(&g_ctx, &c, &g_beep);
    if (r != MA_SUCCESS) return r;
    const int rate = (int)g_beep.sampleRate;
    int len = (int)(rate * 0.30);
    if (len > BEEP_MAX) len = BEEP_MAX;
    int ramp = (int)(rate * 0.002);
    if (ramp < 1) ramp = 1;
    for (int i = 0; i < len; i++) {
        const double phase = i * 1000.0 / rate;
        const double square = (phase - (double)(long long)phase) < 0.5 ? 1.0 : -1.0;
        double env = 1.0;
        if (i < ramp) env = (double)i / ramp;
        else if (i > len - ramp) env = (double)(len - i) / ramp;
        g_beep_pcm[i] = (float)(0.9 * square * env);
    }
    g_beep_len = len;
    strncpy(g_beep_name, pick != NULL ? pick->name : "Windows default output", sizeof g_beep_name - 1);
    g_beep_ok = 1;
    r = ma_device_start(&g_beep);
    if (r != MA_SUCCESS) { beep_close(); return r; }
    return MA_SUCCESS;
}

/* Plays the start beep now; returns the line saying where it went. */
EXPORT const char *cn_beep(void) {
    AcquireSRWLockExclusive(&g_lock);
    const ma_result r = beep_open();
    if (r == MA_SUCCESS) {
        const int n = atomic_fetch_add_explicit(&g_beep_req, 1, memory_order_release) + 1;
        snprintf(g_beep_line, sizeof g_beep_line, "beep %d: output \"%s\", %u Hz, %u ch, period %u frames", n,
            g_beep_name, g_beep.sampleRate, g_beep.playback.channels, g_beep.playback.internalPeriodSizeInFrames);
    } else {
        snprintf(g_beep_line, sizeof g_beep_line, "beep: no output could be opened (miniaudio error %d)", (int)r);
    }
    ReleaseSRWLockExclusive(&g_lock);
    return g_beep_line;
}
#endif /* _WIN32 */
