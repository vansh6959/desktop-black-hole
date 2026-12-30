// The real recordings (see sounds/CREDITS.txt) and an original organ score. Included by sound.h.
#pragma once
#include <mfapi.h>
#include <mfidl.h>
#include <mfreadwrite.h>
#include <shlwapi.h>
#include <vector>
#include <cmath>

struct Recording { std::vector<float> s; double rate = 48000; };
struct Recordings { Recording perseus, m87, hanford, livingston; std::atomic<bool> ready{ false }; };
static Recordings recordings;

static Recording Decode(int id, double from = 0, double to = 1e9)
{
    using Microsoft::WRL::ComPtr; Recording out;
    HRSRC r = FindResourceW(nullptr, MAKEINTRESOURCEW(id), MAKEINTRESOURCEW(10)); if (!r) return out;
    ComPtr<IStream> mem; mem.Attach(SHCreateMemStream(static_cast<const BYTE*>(LockResource(LoadResource(nullptr, r))), SizeofResource(nullptr, r)));
    ComPtr<IMFByteStream> bytes; ComPtr<IMFSourceReader> reader; ComPtr<IMFMediaType> want, got;
    if (!mem || FAILED(MFCreateMFByteStreamOnStream(mem.Get(), &bytes)) || FAILED(MFCreateSourceReaderFromByteStream(bytes.Get(), nullptr, &reader))) return out;
    MFCreateMediaType(&want); want->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Audio); want->SetGUID(MF_MT_SUBTYPE, MFAudioFormat_PCM); want->SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, 16);
    const DWORD first = DWORD(MF_SOURCE_READER_FIRST_AUDIO_STREAM);
    if (FAILED(reader->SetCurrentMediaType(first, nullptr, want.Get())) || FAILED(reader->GetCurrentMediaType(first, &got))) return out;
    UINT32 ch = 1, hz = 48000; got->GetUINT32(MF_MT_AUDIO_NUM_CHANNELS, &ch); got->GetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, &hz); out.rate = hz;
    for (;;) {
        DWORD flags = 0; ComPtr<IMFSample> smp; if (FAILED(reader->ReadSample(first, 0, nullptr, &flags, nullptr, &smp)) || (flags & MF_SOURCE_READERF_ENDOFSTREAM)) break;
        if (!smp) continue;
        ComPtr<IMFMediaBuffer> b; BYTE* p; DWORD n; if (FAILED(smp->ConvertToContiguousBuffer(&b)) || FAILED(b->Lock(&p, nullptr, &n))) break;
        const short* v = reinterpret_cast<short*>(p); for (DWORD i = 0; i + ch <= n / 2; i += ch) { float m = 0; for (UINT32 k = 0; k < ch; k++) m += v[i + k]; out.s.push_back(m / (32768.f * ch)); }
        b->Unlock();
    }
    size_t a = size_t(std::min(from * hz, double(out.s.size()))), z = size_t(std::min(to * hz, double(out.s.size()))); out.s = std::vector<float>(out.s.begin() + a, out.s.begin() + z);
    double e = 0; for (float x : out.s) e += x * x; float k = e > 0 ? 0.16f / float(std::sqrt(e / out.s.size())) : 0;      // same loudness for all
    for (float& x : out.s) x *= k;
    return out;
}

static void LoadRecordings()
{
    CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    if (SUCCEEDED(MFStartup(MF_VERSION, MFSTARTUP_LITE))) {
        recordings.perseus = Decode(101); recordings.m87 = Decode(102); recordings.hanford = Decode(103, 1.35, 2.15); recordings.livingston = Decode(104, 1.35, 2.15);
        MFShutdown(); recordings.ready = true;
    }
    CoUninitialize();
}

class Score {
    static constexpr float SR = 48000.f, TAU = 6.2831853f;
    double at[2] = {};                                  // places in the two long recordings
    float chirp = -1; int chirpSeen = 0, chordSeen = -1, bank = 0;
    float freq[2][7] = {}, phase[2][7] = {}, gain[2] = {}, warm[2] = {};
    std::vector<float> line[4]; size_t head[4] = {}; float damp[4] = {};
    double clock = 0;
    static float Read(const Recording& r, double sec, bool loop)
    {
        size_t n = r.s.size(); if (n < 8) return 0;
        double p = sec * r.rate; if (loop) p = std::fmod(p, double(n)); else if (p < 1 || p > n - 3) return 0;
        size_t i = size_t(p); float f = float(p - i), a = r.s[(i + n - 1) % n], b = r.s[i % n], c = r.s[(i + 1) % n], d = r.s[(i + 2) % n];
        return b + 0.5f * f * (c - a + f * (2 * a - 5 * b + 4 * c - d + f * (3 * (b - c) + d - a)));
    }
    static float Loop(const Recording& r, double sec)   // the end melts into the beginning
    {
        double len = r.s.size() / r.rate, t = std::fmod(sec, len - 3); if (len < 8) return 0;
        float f = t < 3 ? float(t / 3) : 1; return Read(r, t, false) * std::sqrt(f) + (f < 1 ? Read(r, t + len - 3, false) * std::sqrt(1 - f) : 0);
    }
public:
    Score() { const int len[4] = { 4801, 6007, 7349, 8513 }; for (int k = 0; k < 4; k++) line[k].assign(len[k], 0.f); }
    // organ, hole, space = levels. chord = which chord sounds. Adds to out[2].
    void Run(float* out, float organ, float hole, float space, int chord, int chirps)
    {
        // Original slow progression in D minor.
        static const float notes[6][7] = {
            { 36.71f, 73.42f, 110.0f, 146.83f, 174.61f, 220.0f, 329.63f }, { 58.27f, 116.54f, 146.83f, 174.61f, 220.0f, 293.66f, 349.23f },
            { 49.0f, 98.0f, 146.83f, 196.0f, 233.08f, 293.66f, 440.0f }, { 43.65f, 87.31f, 130.81f, 174.61f, 220.0f, 261.63f, 392.0f },
            { 55.0f, 110.0f, 164.81f, 220.0f, 293.66f, 329.63f, 493.88f }, { 36.71f, 73.42f, 146.83f, 220.0f, 293.66f, 369.99f, 587.33f } };
        clock += 1 / SR; float dry[2] = {}, send = 0;
        if (chord != chordSeen) { chordSeen = chord; bank ^= 1; for (int k = 0; k < 7; k++) freq[bank][k] = notes[((chord % 6) + 6) % 6][k]; }
        for (int b = 0; b < 2; b++) {
            gain[b] += ((b == bank ? 1.f : 0.f) - gain[b]) / (SR * (b == bank ? 0.9f : 1.3f));
            if (organ < 1e-4f || gain[b] < 1e-4f) continue;
            for (int k = 0; k < 7; k++) {
                float& p = phase[b][k]; p += freq[b][k] / SR; if (p >= 1) p -= 1;
                float x = TAU * p, breath = 0.62f + 0.38f * float(std::sin(clock * (0.7 + 0.23 * k) + k * 1.9));
                float pipe = std::sin(x) + 0.50f * std::sin(2 * x) + 0.26f * std::sin(3 * x) + 0.20f * std::sin(4 * x) + 0.08f * std::sin(6 * x) + 0.06f * std::sin(8 * x);
                float v = pipe * organ * gain[b] * breath * (k < 2 ? 0.075f : k < 5 ? 0.055f : 0.040f), side = (k % 2 ? 1 : -1) * 0.22f;
                dry[0] += v * (1 - side); dry[1] += v * (1 + side);
            }
        }
        if (recordings.ready) {
            if (hole > 1e-4f) { at[0] += 0.70 / SR; for (int s = 0; s < 2; s++) dry[s] += hole * Loop(recordings.perseus, at[0] + s * 0.021); }
            if (space > 1e-4f) { at[1] += 0.80 / SR; for (int s = 0; s < 2; s++) dry[s] += space * Loop(recordings.m87, at[1] + s * 0.017); }
            if (chirps != chirpSeen) { chirpSeen = chirps; chirp = 0; }
            if (chirp >= 0) {                           // two real black holes merging, one detector in each ear, at half speed
                float env = std::min({ 1.f, chirp * 2.5f, std::max(0.f, (1.55f - chirp) * 2.5f) });
                dry[0] += 1.1f * env * Read(recordings.hanford, chirp * 0.5, false); dry[1] += 1.1f * env * Read(recordings.livingston, chirp * 0.5, false);
                chirp += 1 / SR; if (chirp > 1.55f) chirp = -1;
            }
        }
        // a very large, dark room
        send = (dry[0] + dry[1]) * 0.5f; float v[4], sum = 0;
        for (int k = 0; k < 4; k++) { v[k] = line[k][head[k]]; damp[k] += (v[k] - damp[k]) * 0.28f; v[k] = damp[k]; sum += v[k]; }
        for (int k = 0; k < 4; k++) { line[k][head[k]] = send * 0.42f + (v[k] - sum * 0.5f) * 0.90f; head[k] = (head[k] + 1) % line[k].size(); }
        out[0] += dry[0] * 0.75f + (v[0] + v[2]) * 0.55f; out[1] += dry[1] * 0.75f + (v[1] + v[3]) * 0.55f;
    }
};
