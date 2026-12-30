// Every sound is synthesized live, so it follows what the hole is doing. No audio files.
// It plays in its own stream and never touches the volume of anything else.
#pragma once
#include <mmdeviceapi.h>
#include <audioclient.h>
#include <atomic>
#include <thread>

// Written by the drawing thread, read by the sound thread.
struct SoundControl {
    std::atomic<float> presence{ 0 };   // 0 = no hole, about 1 = normal size
    std::atomic<float> feed{ 0 };       // how violently it is eating
    std::atomic<float> worm{ 0 };       // 1 = wormhole
    std::atomic<float> pan{ 0 };        // -1 left .. 1 right
    std::atomic<float> ruin{ 0 };       // End of the World: 0 .. 1 while the screen is torn apart
    std::atomic<float> hush{ 0 };       // 1 = total silence before the bang
    std::atomic<bool> muted{ false }, running{ false };
    std::atomic<int> beat{ 0 }, softBeat{ 0 }, gulp{ 0 }, tear{ 0 }, whoosh{ 0 }, zap{ 0 }, snap{ 0 }, thud{ 0 }, bang{ 0 }, cutBang{ 0 };
};

class Synth {
    static constexpr float SR = 48000.f, TAU = 6.2831853f;
    unsigned seed = 1;
    float Noise() { seed = seed * 1664525u + 1013904223u; return float(int(seed)) / 2147483648.f; }
    struct Filter {                     // state-variable filter: low and band outputs
        float ic1 = 0, ic2 = 0, low = 0, band = 0;
        void Run(float x, float hz, float q) {
            float g = std::tan(3.14159265f * std::min(hz, 20000.f) / SR), k = 1 / q, a1 = 1 / (1 + g * (g + k));
            float v3 = x - ic2, v1 = a1 * ic1 + a1 * g * v3, v2 = ic2 + g * v1;
            ic1 = 2 * v1 - ic1; ic2 = 2 * v2 - ic2; low = v2; band = v1 * k;
        }
    };
    static void Ease(float& v, float target, float seconds) { v += (target - v) * (1 - std::exp(-1 / (seconds * SR))); }
    struct Shot { float t = -1; float x = 0, power = 1; int seen = 0; Filter f[2];
        bool Fire(int n, float p = 1) { if (n == seen) return false; seen = n; t = 0; x = 0; power = p; return true; } };

    float presence = 0, feed = 0, worm = 0, pan = 0, ruin = 0, hush = 0, mute = 0;
    float brown[2] = {}, phase[6] = {}, wander = 0;
    Filter deep[2], mid[2], grit[2], air[2], crackle[2];
    float spark[2] = {};
    Shot beat, soft, gulp, tear, whoosh, zap, snap, thud, bang;
    float bangCut = 1; int cutSeen = 0;
    double clock = 0;

public:
    float loudness = 0;                 // smoothed level, to know when everything has died away

    void Render(float* out, int frames, SoundControl& c)
    {
        beat.Fire(c.beat); soft.Fire(c.softBeat, 0.6f); gulp.Fire(c.gulp); tear.Fire(c.tear); whoosh.Fire(c.whoosh); zap.Fire(c.zap); snap.Fire(c.snap); thud.Fire(c.thud);
        if (bang.Fire(c.bang)) bangCut = 1;
        bool cut = cutSeen != c.cutBang; if (cut) { cutSeen = c.cutBang; bangCut = 0.999f; }
        const float dt = 1 / SR;

        for (int i = 0; i < frames; i++) {
            clock += dt;
            Ease(presence, c.presence, 0.10f); Ease(feed, c.feed, 0.25f); Ease(worm, c.worm, 0.3f);
            Ease(pan, c.pan, 0.08f); Ease(ruin, c.ruin, 0.15f); Ease(hush, c.hush, 0.02f); Ease(mute, c.muted ? 1.f : 0.f, 0.03f);
            if (bangCut < 1) bangCut *= 0.9997f;
            Ease(wander, 0.5f + 0.5f * float(std::sin(clock * 0.83) * std::sin(clock * 1.37 + 1)), 0.2f);

            // The body: detuned low tones whose overtones survive small laptop speakers.
            float power = presence * (0.30f + 0.26f * feed + 0.16f * ruin), bend = 1 + 0.10f * feed - 0.22f * ruin;
            const float hz[6] = { 36.7f, 55.3f, 73.1f, 98.6f, 110.4f, 164.9f };
            float tone = 0;
            for (int k = 0; k < 6; k++) {
                phase[k] += hz[k] * bend * (1 + 0.004f * float(std::sin(clock * (0.31 + 0.17 * k)))) * dt;
                phase[k] -= std::floor(phase[k]);
                float a = k < 4 ? (k == 0 ? 0.55f : k == 1 ? 0.50f : k == 2 ? 0.34f : 0.16f) * (1 - 0.6f * worm) : 0.02f + 0.24f * worm;
                tone += a * std::sin(TAU * phase[k]);
            }
            tone = std::tanh(tone * (1.6f + 2.2f * feed + 3 * ruin)) * 0.30f;

            float side[2];
            for (int s = 0; s < 2; s++) {
                brown[s] = (brown[s] + Noise() * 0.045f) * 0.9965f;
                deep[s].Run(brown[s], 62 + 40 * feed + 60 * ruin, 0.9f);
                mid[s].Run(brown[s], 135 + 150 * feed + 420 * ruin, 0.8f);
                float rumble = std::tanh((deep[s].low * 1.5f + mid[s].band * (0.9f + feed + 1.8f * ruin)) * 2.2f) * (0.55f + 0.45f * wander);
                float white = Noise();
                air[s].Run(white, 480 + 500 * wander + 900 * ruin, 1.6f);
                float hiss = air[s].band * (0.008f + 0.035f * feed + 0.10f * ruin + 0.02f * worm);
                // The screen cracking
                if (ruin > 0.01f && Noise() > 1 - 0.0006f * ruin) spark[s] = 0.6f + 0.4f * Noise();
                crackle[s].Run(spark[s] * white, 900 + 1400 * wander, 1.2f); spark[s] *= 0.9985f;
                side[s] = power * (tone + rumble * 0.42f + hiss) + crackle[s].low * 0.42f * ruin;
            }

            float hit = 0;              // centred one-shots
            for (Shot* b : { &beat, &soft }) if (b->t >= 0) {
                float t = b->t; b->x += (44 + 62 * std::exp(-t * 26)) * dt;
                float env = std::min(1.f, t * 260) * std::exp(-t * 13);
                hit += std::tanh(std::sin(TAU * b->x) * 2.4f) * env * b->power * 0.55f * presence * (1 - worm);
                b->t = t > 0.7f ? -1 : t + dt;
            }
            if (gulp.t >= 0) {          // a window going down
                float t = gulp.t; gulp.x += (34 + 190 * std::exp(-t * 6.5f)) * dt;
                gulp.f[0].Run(Noise(), 90 + 1500 * std::exp(-t * 7), 2.2f);
                hit += (std::tanh(std::sin(TAU * gulp.x) * 2.2f) * 0.75f + gulp.f[0].low * 0.55f) * std::min(1.f, t * 90) * std::exp(-t * 3.6f);
                gulp.t = t > 2 ? -1 : t + dt;
            }
            if (tear.t >= 0) {          // space ripping open
                float t = tear.t; tear.x += (38 + 80 * std::exp(-t * 7)) * dt;
                tear.f[0].Run(Noise(), 240 + 3800 * std::exp(-t * 5), 1.4f);
                hit += (tear.f[0].band * 0.5f * std::exp(-t * 4.2f) + std::tanh(std::sin(TAU * tear.x) * 2) * 0.55f * std::exp(-t * 2.8f)) * std::min(1.f, t * 60);
                tear.t = t > 2.5f ? -1 : t + dt;
            }
            if (whoosh.t >= 0) {        // the blast as a window arrives
                float t = whoosh.t; whoosh.x += (33 + 150 * std::exp(-t * 9)) * dt;
                hit += std::tanh(std::sin(TAU * whoosh.x) * 2.6f) * 0.75f * std::min(1.f, t * 300) * std::exp(-t * 3.4f);
            }
            if (zap.t >= 0) {           // lightning between the mouths
                float t = zap.t, w = Noise(), gate = Noise() > 0.2f + t ? 1.f : 0.25f;
                zap.f[0].Run(w * gate, 1500 + 2600 * std::exp(-t * 14), 1.1f); zap.x += (70 + 60 * std::exp(-t * 20)) * dt;
                hit += (zap.f[0].band * 0.30f * std::exp(-t * 9) + std::tanh(std::sin(TAU * zap.x) * 3) * 0.10f * std::exp(-t * 7)) * std::min(1.f, t * 900);
                zap.t = t > 0.8f ? -1 : t + dt;
            }
            if (thud.t >= 0) {          // a window slamming back into place
                float t = thud.t; thud.x += (38 + 120 * std::exp(-t * 24)) * dt;
                thud.f[0].Run(Noise(), 180 + 3200 * std::exp(-t * 34), 0.9f);
                hit += (std::tanh(std::sin(TAU * thud.x) * 2.8f) * 0.85f * std::exp(-t * 6.5f) + thud.f[0].low * 0.7f * std::exp(-t * 13)) * std::min(1.f, t * 700);
                thud.t = t > 1 ? -1 : t + dt;
            }
            if (snap.t >= 0) {          // space slamming shut
                float t = snap.t, w = Noise(); snap.x += (40 + 260 * std::exp(-t * 22)) * dt;
                snap.f[0].Run(w, 300 + 5000 * std::exp(-t * 30), 1.f);
                hit += (snap.f[0].low * 0.6f * std::exp(-t * 16) + std::tanh(std::sin(TAU * snap.x) * 2.5f) * 0.6f * std::exp(-t * 6)) * std::min(1.f, t * 900);
                snap.t = t > 1.2f ? -1 : t + dt;
            }
            for (int s = 0; s < 2; s++) {
                if (whoosh.t >= 0) {    // through the wormhole
                    float t = whoosh.t, arc = std::exp(-t * 2.4f) * std::min(1.f, t * 30);
                    whoosh.f[s].Run(Noise(), 260 + 3400 * arc * arc, 2.2f);
                    side[s] += whoosh.f[s].band * 0.55f * arc;
                }
                side[s] *= 1 - 0.55f * std::max(0.f, s ? -pan : pan);
                side[s] += hit;
                side[s] *= (1 - hush) * (1 - hush);
            }
            if (whoosh.t >= 0) whoosh.t = whoosh.t > 1.8f ? -1 : whoosh.t + dt;

            if (bang.t >= 0) {          // the Big Bang: crack, blast, and a long fall into the deep
                float t = bang.t; bang.x += (25 + 105 * std::exp(-t * 3.2f)) * dt;
                float boom = std::tanh((std::sin(TAU * bang.x) + 0.45f * std::sin(TAU * 2.01f * bang.x) + 0.25f * std::sin(TAU * 3.02f * bang.x)) * 3) * std::exp(-t * 0.62f);
                float edge = std::min(1.f, t * 700);
                // The later shock fronts, and the ones that roll through the newborn screen.
                float after = 0;
                const float at[2] = { 0.55f, 1.10f }, size[2] = { 0.75f, 0.55f };
                for (int k = 0; k < 2; k++) if (t > at[k]) { float u = t - at[k]; after += size[k] * std::tanh(std::sin(TAU * (30 * u + 9 * (1 - std::exp(-u * 7)))) * 2.5f) * std::min(1.f, u * 40) * std::exp(-u * 3.2f); }
                // Sound waves in the plasma: a throbbing roar that slows as everything cools.
                float throb = 0.55f + 0.45f * std::sin(8.5f * t), hot = std::min(1.f, t * 4) * std::exp(-t * 0.75f);
                for (int s = 0; s < 2; s++) {
                    float w = Noise();
                    bang.f[s].Run(w, 130 + 12000 * std::exp(-t * 2.6f), 0.7f);
                    grit[s].Run(brown[s], 210, 0.8f);
                    float blast = std::tanh(bang.f[s].low * 2.6f) * std::exp(-t * 0.95f), tail = std::tanh(grit[s].low * 3) * std::exp(-t * 0.40f) * std::min(1.f, t * 3);
                    air[s].Run(w, 170 + 1300 * std::exp(-t * 0.8f), 1.3f);
                    side[s] += bangCut * (after * 0.9f + air[s].band * hot * throb * 0.55f);
                    side[s] += edge * bangCut * (boom * 1.35f + blast * 1.5f + tail * 0.8f);
                }
                bang.t = t > 11 || bangCut < 0.001f ? -1 : t + dt;
            }
            for (int s = 0; s < 2; s++) {
                float v = std::tanh(side[s] * 0.95f) * 0.89f * (1 - mute);      // never clips
                out[i * 2 + s] = v;
                Ease(loudness, std::fabs(v), 0.05f);
            }
        }
    }
};

class SoundPlayer {
    std::thread thread;
    std::atomic<bool> stop{ false };
    HANDLE wake = CreateEventW(nullptr, FALSE, FALSE, nullptr);
    Synth synth;

    // Plays until stopped, or returns if the output device goes away (for example headphones unplugged).
    void Play(SoundControl& c)
    {
        using Microsoft::WRL::ComPtr;
        ComPtr<IMMDeviceEnumerator> e; ComPtr<IMMDevice> d; ComPtr<IAudioClient> client; ComPtr<IAudioRenderClient> render;
        if (FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL, IID_PPV_ARGS(&e)))) return;
        if (FAILED(e->GetDefaultAudioEndpoint(eRender, eConsole, &d))) return;
        if (FAILED(d->Activate(__uuidof(IAudioClient), CLSCTX_ALL, nullptr, &client))) return;
        WAVEFORMATEX f{}; f.wFormatTag = WAVE_FORMAT_IEEE_FLOAT; f.nChannels = 2; f.nSamplesPerSec = 48000; f.wBitsPerSample = 32;
        f.nBlockAlign = 8; f.nAvgBytesPerSec = 48000 * 8;
        const DWORD flags = AUDCLNT_STREAMFLAGS_EVENTCALLBACK | AUDCLNT_STREAMFLAGS_AUTOCONVERTPCM | AUDCLNT_STREAMFLAGS_SRC_DEFAULT_QUALITY;
        if (FAILED(client->Initialize(AUDCLNT_SHAREMODE_SHARED, flags, 400000, 0, &f, nullptr))) return;
        HANDLE ready = CreateEventW(nullptr, FALSE, FALSE, nullptr);
        UINT32 size = 0;
        if (SUCCEEDED(client->SetEventHandle(ready)) && SUCCEEDED(client->GetBufferSize(&size)) && SUCCEEDED(client->GetService(IID_PPV_ARGS(&render))) && SUCCEEDED(client->Start())) {
            ok = true;
            while (!stop) {
                if (WaitForSingleObject(ready, 500) != WAIT_OBJECT_0) break;
                UINT32 used = 0; if (FAILED(client->GetCurrentPadding(&used))) break;
                UINT32 n = size - used; if (!n) continue;
                BYTE* p; if (FAILED(render->GetBuffer(n, &p))) break;
                synth.Render(reinterpret_cast<float*>(p), int(n), c);
                peak = std::max(peak.load(), synth.loudness);
                if (FAILED(render->ReleaseBuffer(n, 0))) break;
                if (!c.running && synth.loudness < 1e-4f) break;                 // all quiet: let the device sleep
            }
            client->Stop();
        }
        CloseHandle(ready);
    }

public:
    std::atomic<bool> ok{ false };
    std::atomic<float> peak{ 0 };

    void Start(SoundControl& c)
    {
        thread = std::thread([this, &c] {
            CoInitializeEx(nullptr, COINIT_MULTITHREADED);
            SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_TIME_CRITICAL);
            while (!stop) {
                if (!c.running) { WaitForSingleObject(wake, INFINITE); continue; }
                Play(c);
                if (c.running && !stop) Sleep(300);
            }
            CoUninitialize();
        });
    }
    void Wake() { SetEvent(wake); }
    ~SoundPlayer() { stop = true; SetEvent(wake); if (thread.joinable()) thread.join(); }
};
