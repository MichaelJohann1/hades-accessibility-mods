#include "audio_feedback.h"
#include "logger.h"

#include <Windows.h>
#include <mmsystem.h>
#include <cmath>
#include <mutex>

#pragma comment(lib, "winmm.lib")

namespace AudioFeedback {

static constexpr int SAMPLE_RATE = 44100;
static constexpr int BITS_PER_SAMPLE = 16;
static constexpr int NUM_CHANNELS = 1;
static constexpr int BLOCK_ALIGN = NUM_CHANNELS * (BITS_PER_SAMPLE / 8);
static constexpr int MAX_DURATION_MS = 200;
static constexpr int MAX_SAMPLES = SAMPLE_RATE * MAX_DURATION_MS / 1000;
static constexpr int BUFFER_BYTES = MAX_SAMPLES * BLOCK_ALIGN;
static constexpr int NUM_BUFFERS = 3;
static constexpr double PI = 3.14159265358979323846;

static HWAVEOUT s_hwo = nullptr;
static WAVEHDR s_headers[NUM_BUFFERS] = {};
static short s_buffers[NUM_BUFFERS][MAX_SAMPLES] = {};
static int s_currentBuffer = 0;
static std::mutex s_mutex;
static bool s_initialized = false;

// Attack warnings: stereo, one device each, so they mix with each other and with the
// damage tones instead of cutting them off.
static constexpr int NUM_WARNINGS = 4;
struct WarningVoice {
    HWAVEOUT hwo = nullptr;
    WAVEHDR header = {};
    short samples[MAX_SAMPLES * 2] = {};
};
static WarningVoice s_warnings[NUM_WARNINGS];
static WarningVoice s_castVoice; // The cast finder has its own, so it never takes one from the warnings

static void OpenVoice(WarningVoice& voice)
{
    WAVEFORMATEX wfx = {};
    wfx.wFormatTag = WAVE_FORMAT_PCM;
    wfx.nChannels = 2;
    wfx.nSamplesPerSec = SAMPLE_RATE;
    wfx.wBitsPerSample = BITS_PER_SAMPLE;
    wfx.nBlockAlign = 2 * (BITS_PER_SAMPLE / 8);
    wfx.nAvgBytesPerSec = SAMPLE_RATE * wfx.nBlockAlign;

    MMRESULT res = waveOutOpen(&voice.hwo, WAVE_MAPPER, &wfx, 0, 0, CALLBACK_NULL);
    if (res != MMSYSERR_NOERROR) {
        Log::Warn("[AUDIO] waveOutOpen for a stereo tone failed: %d", (int)res);
        voice.hwo = nullptr;
        return;
    }
    voice.header.lpData = reinterpret_cast<LPSTR>(voice.samples);
    voice.header.dwBufferLength = sizeof(voice.samples);
    waveOutPrepareHeader(voice.hwo, &voice.header, sizeof(WAVEHDR));
    voice.header.dwFlags |= WHDR_DONE;
}

static void CloseVoice(WarningVoice& voice)
{
    if (!voice.hwo) return;
    waveOutReset(voice.hwo);
    waveOutUnprepareHeader(voice.hwo, &voice.header, sizeof(WAVEHDR));
    waveOutClose(voice.hwo);
    voice.hwo = nullptr;
}

static void WriteVoice(WarningVoice& voice, int numSamples)
{
    voice.header.dwBufferLength = numSamples * 2 * sizeof(short);
    voice.header.dwFlags &= ~WHDR_DONE;
    MMRESULT res = waveOutWrite(voice.hwo, &voice.header, sizeof(WAVEHDR));
    if (res != MMSYSERR_NOERROR) {
        voice.header.dwFlags |= WHDR_DONE;
        Log::Warn("[AUDIO] waveOutWrite (stereo tone) failed: %d", (int)res);
    }
}

// Also turns NaN into low
static double Clamp(double value, double low, double high)
{
    if (!(value > low)) return low;
    return value > high ? high : value;
}

bool Init()
{
    std::lock_guard<std::mutex> lock(s_mutex);

    if (s_initialized) return true;

    WAVEFORMATEX wfx = {};
    wfx.wFormatTag = WAVE_FORMAT_PCM;
    wfx.nChannels = NUM_CHANNELS;
    wfx.nSamplesPerSec = SAMPLE_RATE;
    wfx.wBitsPerSample = BITS_PER_SAMPLE;
    wfx.nBlockAlign = BLOCK_ALIGN;
    wfx.nAvgBytesPerSec = SAMPLE_RATE * BLOCK_ALIGN;

    MMRESULT res = waveOutOpen(&s_hwo, WAVE_MAPPER, &wfx, 0, 0, CALLBACK_NULL);
    if (res != MMSYSERR_NOERROR) {
        Log::Warn("[AUDIO] waveOutOpen failed: %d", (int)res);
        return false;
    }

    // Prepare both buffer headers
    for (int i = 0; i < NUM_BUFFERS; i++) {
        s_headers[i].lpData = reinterpret_cast<LPSTR>(s_buffers[i]);
        s_headers[i].dwBufferLength = BUFFER_BYTES;
        s_headers[i].dwFlags = WHDR_DONE; // Mark as done so first use doesn't need to wait
        waveOutPrepareHeader(s_hwo, &s_headers[i], sizeof(WAVEHDR));
    }

    s_initialized = true;
    Log::Info("[AUDIO] waveOut initialized (%d Hz, %d-bit, mono, %d buffers)",
              SAMPLE_RATE, BITS_PER_SAMPLE, NUM_BUFFERS);
    for (WarningVoice& voice : s_warnings) OpenVoice(voice);
    OpenVoice(s_castVoice);

    return true;
}

void Shutdown()
{
    std::lock_guard<std::mutex> lock(s_mutex);

    if (!s_initialized || !s_hwo) return;

    waveOutReset(s_hwo);

    for (int i = 0; i < NUM_BUFFERS; i++) {
        if (s_headers[i].dwFlags & WHDR_PREPARED) {
            waveOutUnprepareHeader(s_hwo, &s_headers[i], sizeof(WAVEHDR));
        }
    }

    waveOutClose(s_hwo);
    s_hwo = nullptr;

    for (WarningVoice& voice : s_warnings) CloseVoice(voice);
    CloseVoice(s_castVoice);
    s_initialized = false;
    Log::Info("[AUDIO] waveOut shut down");
}

void PlayTone(int frequencyHz, int durationMs)
{
    std::lock_guard<std::mutex> lock(s_mutex);

    if (!s_initialized || !s_hwo) return;

    // Clamp parameters
    if (frequencyHz < 20) frequencyHz = 20;
    if (frequencyHz > 20000) frequencyHz = 20000;
    if (durationMs < 1) durationMs = 1;
    if (durationMs > MAX_DURATION_MS) durationMs = MAX_DURATION_MS;

    int numSamples = SAMPLE_RATE * durationMs / 1000;
    if (numSamples > MAX_SAMPLES) numSamples = MAX_SAMPLES;
    if (numSamples < 1) return;

    // Find a free buffer (try all before resorting to waveOutReset)
    int bufIdx = -1;
    for (int attempt = 0; attempt < NUM_BUFFERS; attempt++) {
        int idx = (s_currentBuffer + attempt) % NUM_BUFFERS;
        if (s_headers[idx].dwFlags & WHDR_DONE) {
            bufIdx = idx;
            break;
        }
    }
    if (bufIdx < 0) {
        // All buffers busy — reset device as last resort
        waveOutReset(s_hwo);
        bufIdx = s_currentBuffer;
    }
    s_currentBuffer = (bufIdx + 1) % NUM_BUFFERS;

    WAVEHDR* hdr = &s_headers[bufIdx];
    short* buf = s_buffers[bufIdx];

    // Generate triangle wave with cosine fade-in/fade-out envelope
    // (approach from NVDA "Pleasant Progress Bar" addon)
    int fadeSamples = static_cast<int>(numSamples * 0.45); // 45% fade on each end
    double period = static_cast<double>(SAMPLE_RATE) / frequencyHz;
    double halfPeriod = period / 2.0;

    for (int i = 0; i < numSamples; i++) {
        // Triangle wave: linear ramp -1 to +1 to -1
        double pos = fmod(static_cast<double>(i), period);
        double sample;
        if (pos <= halfPeriod) {
            sample = (pos / halfPeriod) * 2.0 - 1.0;
        } else {
            sample = 1.0 - ((pos - halfPeriod) / halfPeriod) * 2.0;
        }

        // Raised cosine envelope (fade-in + fade-out)
        double envelope = 1.0;
        if (fadeSamples > 0) {
            if (i < fadeSamples) {
                envelope = (1.0 - cos(PI * i / fadeSamples)) / 2.0;
            } else if (i >= numSamples - fadeSamples) {
                int fadeIndex = numSamples - i - 1;
                envelope = (1.0 - cos(PI * fadeIndex / fadeSamples)) / 2.0;
            }
        }

        buf[i] = static_cast<short>(10000.0 * envelope * sample);
    }

    // Update header for actual size and write
    hdr->dwBufferLength = numSamples * BLOCK_ALIGN;
    hdr->dwFlags &= ~WHDR_DONE; // Clear done flag
    MMRESULT res = waveOutWrite(s_hwo, hdr, sizeof(WAVEHDR));
    if (res != MMSYSERR_NOERROR) {
        Log::Warn("[AUDIO] waveOutWrite failed: %d", (int)res);
    }
}

void PlayNoiseTone(int frequencyHz, int durationMs)
{
    std::lock_guard<std::mutex> lock(s_mutex);

    if (!s_initialized || !s_hwo) return;

    // Clamp parameters
    if (frequencyHz < 20) frequencyHz = 20;
    if (frequencyHz > 20000) frequencyHz = 20000;
    if (durationMs < 1) durationMs = 1;
    if (durationMs > MAX_DURATION_MS) durationMs = MAX_DURATION_MS;

    int numSamples = SAMPLE_RATE * durationMs / 1000;
    if (numSamples > MAX_SAMPLES) numSamples = MAX_SAMPLES;
    if (numSamples < 1) return;

    // Find a free buffer (try all before resorting to waveOutReset)
    int bufIdx = -1;
    for (int attempt = 0; attempt < NUM_BUFFERS; attempt++) {
        int idx = (s_currentBuffer + attempt) % NUM_BUFFERS;
        if (s_headers[idx].dwFlags & WHDR_DONE) {
            bufIdx = idx;
            break;
        }
    }
    if (bufIdx < 0) {
        waveOutReset(s_hwo);
        bufIdx = s_currentBuffer;
    }
    s_currentBuffer = (bufIdx + 1) % NUM_BUFFERS;

    WAVEHDR* hdr = &s_headers[bufIdx];
    short* buf = s_buffers[bufIdx];

    // Generate triangle wave mixed with white noise (for armor feedback)
    static unsigned int s_rng = 12345; // Simple LCG PRNG state
    constexpr double TONE_MIX = 0.60;
    constexpr double NOISE_MIX = 0.40;

    int fadeSamples = static_cast<int>(numSamples * 0.45);
    double period = static_cast<double>(SAMPLE_RATE) / frequencyHz;
    double halfPeriod = period / 2.0;

    for (int i = 0; i < numSamples; i++) {
        // Triangle wave
        double pos = fmod(static_cast<double>(i), period);
        double toneSample;
        if (pos <= halfPeriod) {
            toneSample = (pos / halfPeriod) * 2.0 - 1.0;
        } else {
            toneSample = 1.0 - ((pos - halfPeriod) / halfPeriod) * 2.0;
        }

        // White noise via LCG PRNG
        s_rng = s_rng * 1103515245 + 12345;
        double noise = ((s_rng >> 16) & 0x7FFF) / 16383.5 - 1.0;

        // Mix tone + noise
        double sample = TONE_MIX * toneSample + NOISE_MIX * noise;

        // Raised cosine envelope (same as PlayTone)
        double envelope = 1.0;
        if (fadeSamples > 0) {
            if (i < fadeSamples) {
                envelope = (1.0 - cos(PI * i / fadeSamples)) / 2.0;
            } else if (i >= numSamples - fadeSamples) {
                int fadeIndex = numSamples - i - 1;
                envelope = (1.0 - cos(PI * fadeIndex / fadeSamples)) / 2.0;
            }
        }

        buf[i] = static_cast<short>(10000.0 * envelope * sample);
    }

    hdr->dwBufferLength = numSamples * BLOCK_ALIGN;
    hdr->dwFlags &= ~WHDR_DONE;
    MMRESULT res = waveOutWrite(s_hwo, hdr, sizeof(WAVEHDR));
    if (res != MMSYSERR_NOERROR) {
        Log::Warn("[AUDIO] waveOutWrite (noise) failed: %d", (int)res);
    }
}

void PlayAttackWarning(double pan, double volume, bool boss)
{
    Log::Debug("[ATTACK-WARN] pan=%.2f volume=%.2f boss=%d", pan, volume, boss ? 1 : 0);

    std::lock_guard<std::mutex> lock(s_mutex);

    WarningVoice* voice = nullptr;
    for (WarningVoice& v : s_warnings) {
        if (v.hwo && (v.header.dwFlags & WHDR_DONE)) { voice = &v; break; }
    }
    if (!voice) return; // Four are sounding already

    pan = Clamp(pan, -1.0, 1.0);
    volume = Clamp(volume, 0.0, 1.0);

    // Both rise in pitch, which the damage tones never do
    const double startHz = boss ? 500.0 : 1100.0;
    const double endHz = boss ? 1000.0 : 1650.0;
    const int numSamples = SAMPLE_RATE * (boss ? 150 : 80) / 1000;
    const int fadeIn = SAMPLE_RATE * 5 / 1000; // Short, so the start is easy to react to
    const int fadeOut = numSamples / 2;

    // Constant power, and never fully silent in one ear
    const double angle = (pan * 0.9 + 1.0) * PI / 4.0;
    const double level = (boss ? 15000.0 : 10000.0) * volume;
    const double left = level * cos(angle);
    const double right = level * sin(angle);

    double phase = 0.0;
    for (int i = 0; i < numSamples; i++) {
        const double hz = startHz * pow(endHz / startHz, static_cast<double>(i) / numSamples);
        phase += 2.0 * PI * hz / SAMPLE_RATE;
        double sample = sin(phase);
        if (boss) sample = (sample + 0.5 * sin(2.0 * phase) + 0.33 * sin(3.0 * phase)) / 1.4;

        double envelope = 1.0;
        if (i < fadeIn) envelope = (1.0 - cos(PI * i / fadeIn)) / 2.0;
        else if (i >= numSamples - fadeOut) envelope = (1.0 - cos(PI * (numSamples - i - 1) / fadeOut)) / 2.0;

        voice->samples[i * 2] = static_cast<short>(left * envelope * sample);
        voice->samples[i * 2 + 1] = static_cast<short>(right * envelope * sample);
    }

    WriteVoice(*voice, numSamples);
}

void PlayCastTone(double pan, double height, double volume)
{
    Log::Debug("[CAST-TONE] pan=%.2f height=%.2f volume=%.2f", pan, height, volume);

    std::lock_guard<std::mutex> lock(s_mutex);

    WarningVoice& voice = s_castVoice;
    if (!voice.hwo || !(voice.header.dwFlags & WHDR_DONE)) return;

    pan = Clamp(pan, -1.0, 1.0);
    height = Clamp(height, -1.0, 1.0);
    volume = Clamp(volume, 0.0, 1.0);

    // A struck bell: steady pitch and a sharp start, where the attack warnings slide up
    const double hz = 600.0 * pow(2.0, height);
    const int numSamples = SAMPLE_RATE * 160 / 1000;
    const int fadeIn = SAMPLE_RATE * 2 / 1000;
    const int fadeOut = SAMPLE_RATE * 20 / 1000;

    const double angle = (pan * 0.9 + 1.0) * PI / 4.0;
    const double level = 11000.0 * volume;
    const double left = level * cos(angle);
    const double right = level * sin(angle);

    for (int i = 0; i < numSamples; i++) {
        const double t = static_cast<double>(i) / SAMPLE_RATE;
        const double phase = 2.0 * PI * hz * t;
        double sample = (sin(phase) * exp(-t * 18.0) + 0.5 * sin(2.76 * phase) * exp(-t * 40.0)) / 1.5;
        if (i < fadeIn) sample *= static_cast<double>(i) / fadeIn;
        else if (i >= numSamples - fadeOut) sample *= static_cast<double>(numSamples - i - 1) / fadeOut;

        voice.samples[i * 2] = static_cast<short>(left * sample);
        voice.samples[i * 2 + 1] = static_cast<short>(right * sample);
    }
    WriteVoice(voice, numSamples);
}

} // namespace AudioFeedback
