// Sounds are synthesized live, so they follow what the hole is doing, around real recordings from NASA and LIGO (score.h).
// It plays in its own stream and never touches the volume of anything else.
#pragma once
#include <mmdeviceapi.h>
#include <audioclient.h>
#include <atomic>
#include <thread>
#include "score.h"
#include "foley.h"

// Written by the drawing thread, read by the sound thread.
struct SoundControl {
    std::atomic<float> presence{ 0 };   // 0 = no hole, about 1 = normal size
    std::atomic<float> feed{ 0 };       // how violently it is eating
    std::atomic<float> pan{ 0 };        // -1 left .. 1 right
    std::atomic<float> ruin{ 0 };       // End of the World: 0 .. 1 while the screen is torn apart
    std::atomic<float> hush{ 0 };       // 1 = total silence
    std::atomic<float> organ{ 0 }, space{ 0 };   // the score, and the real M87 recording
    std::atomic<int> chord{ 0 }, chirp{ 0 };     // chirp = the real sound of two black holes merging
    std::atomic<bool> muted{ false }, running{ false };
    std::atomic<int> beat{ 0 }, softBeat{ 0 }, gulp{ 0 }, tear{ 0 }, whoosh{ 0 }, snap{ 0 }, blast{ 0 }, cutBlast{ 0 };
    std::atomic<int> hit[Foley::KINDS]{}; std::atomic<float> hitPan[Foley::KINDS]{}, hitPower[Foley::KINDS]{}, hitPitch[Foley::KINDS]{};      // the city coming apart
    std::atomic<float> riser{ 0 }, breath{ 0 }; std::atomic<bool> let{ false }; void LetGo() { riser = breath = 0; let = true; }                                                 // a tone that climbs for ever; your own lungs
    void Strike(int kind, float power, float side = 0, float pitch = 1) { let = false; hitPower[kind] = power; hitPan[kind] = side; hitPitch[kind] = pitch; hit[kind]++; }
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

    float presence = 0, feed = 0, pan = 0, ruin = 0, hush = 0, mute = 0;
    float brown[2] = {}, phase[6] = {}, wander = 0;
    Filter deep[2], mid[2], grit[2], air[2], crackle[2];
    float spark[2] = {};
    Shot beat, soft, gulp, tear, whoosh, snap, blast;
    float blastCut = 1; int cutSeen = 0;
    double clock = 0;
    Score score; float organ = 0, space = 0, riser = 0, lungs = 0, climb[9] = {}; double climbed = 0, breathAt = 0; Filter wind[2], chest; int struck[Foley::KINDS] = {}, nextVoice = 0; float hold = 1;
    struct Voice { int kind = -1; double at = 0; float speed = 1, gain[2] = {}; } voices[20];

public:
    float loudness = 0;                 // smoothed level, to know when everything has died away

    void Render(float* out, int frames, SoundControl& c)
    {
        beat.Fire(c.beat); soft.Fire(c.softBeat, 0.6f); gulp.Fire(c.gulp); tear.Fire(c.tear); whoosh.Fire(c.whoosh); snap.Fire(c.snap);
        if (blast.Fire(c.blast)) blastCut = 1;
        bool cut = cutSeen != c.cutBlast; if (cut) { cutSeen = c.cutBlast; blastCut = 0.999f; }
        const float dt = 1 / SR;
        for (int k = 0; k < Foley::KINDS; k++) { const int n = c.hit[k]; if (n == struck[k]) continue; struck[k] = n; if (!foley.ready) continue; Voice& v = voices[nextVoice++ % 20]; const float p = std::clamp(c.hitPan[k].load(), -1.f, 1.f), g = c.hitPower[k]; v.kind = k; v.at = 0; v.speed = c.hitPitch[k] * (1 + 0.05f * Noise()); v.gain[0] = g * std::min(1.f, 1 - p * 0.75f); v.gain[1] = g * std::min(1.f, 1 + p * 0.75f); }

        for (int i = 0; i < frames; i++) {
            clock += dt;
            Ease(presence, c.presence, 0.10f); Ease(feed, c.feed, 0.25f); 
            Ease(pan, c.pan, 0.08f); Ease(ruin, c.ruin, 0.15f); Ease(hush, c.hush, 0.02f); Ease(organ, c.organ, 0.6f); Ease(space, c.space, 0.8f); Ease(mute, c.muted ? 1.f : 0.f, 0.03f);
            if (blastCut < 1) blastCut *= 0.9997f;
            Ease(wander, 0.5f + 0.5f * float(std::sin(clock * 0.83) * std::sin(clock * 1.37 + 1)), 0.2f);

            // The body: detuned low tones whose overtones survive small laptop speakers.
            float power = presence * (0.30f + 0.26f * feed + 0.16f * ruin), bend = 1 + 0.10f * feed - 0.22f * ruin;
            const float hz[6] = { 36.7f, 55.3f, 73.1f, 98.6f, 110.4f, 164.9f };
            float tone = 0;
            for (int k = 0; k < 6; k++) {
                phase[k] += hz[k] * bend * (1 + 0.004f * float(std::sin(clock * (0.31 + 0.17 * k)))) * dt;
                phase[k] -= std::floor(phase[k]);
                float a = k < 4 ? (k == 0 ? 0.55f : k == 1 ? 0.50f : k == 2 ? 0.34f : 0.16f) : 0.02f;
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
                float hiss = air[s].band * (0.008f + 0.035f * feed + 0.10f * ruin);
                // The screen cracking
                if (ruin > 0.01f && Noise() > 1 - 0.0006f * ruin) spark[s] = 0.6f + 0.4f * Noise();
                crackle[s].Run(spark[s] * white, 900 + 1400 * wander, 1.2f); spark[s] *= 0.9985f;
                side[s] = power * (tone + rumble * 0.42f + hiss) + crackle[s].low * 0.42f * ruin;
            }

            float hit = 0;              // centred one-shots
            for (Shot* b : { &beat, &soft }) if (b->t >= 0) {
                float t = b->t; b->x += (44 + 62 * std::exp(-t * 26)) * dt;
                float env = std::min(1.f, t * 260) * std::exp(-t * 13);
                hit += std::tanh(std::sin(TAU * b->x) * 2.4f) * env * b->power * 0.55f * presence;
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
            if (whoosh.t >= 0) {        // a deep passing rush
                float t = whoosh.t; whoosh.x += (33 + 150 * std::exp(-t * 9)) * dt;
                hit += std::tanh(std::sin(TAU * whoosh.x) * 2.6f) * 0.75f * std::min(1.f, t * 300) * std::exp(-t * 3.4f);
            }
            if (snap.t >= 0) {          // space slamming shut
                float t = snap.t, w = Noise(); snap.x += (40 + 260 * std::exp(-t * 22)) * dt;
                snap.f[0].Run(w, 300 + 5000 * std::exp(-t * 30), 1.f);
                hit += (snap.f[0].low * 0.6f * std::exp(-t * 16) + std::tanh(std::sin(TAU * snap.x) * 2.5f) * 0.6f * std::exp(-t * 6)) * std::min(1.f, t * 900);
                snap.t = t > 1.2f ? -1 : t + dt;
            }
            for (int s = 0; s < 2; s++) {
                if (whoosh.t >= 0) {    // the rush itself
                    float t = whoosh.t, arc = std::exp(-t * 2.4f) * std::min(1.f, t * 30);
                    whoosh.f[s].Run(Noise(), 260 + 3400 * arc * arc, 2.2f);
                    side[s] += whoosh.f[s].band * 0.55f * arc;
                }
                side[s] *= 1 - 0.55f * std::max(0.f, s ? -pan : pan);
                side[s] += hit;
            }
            score.Run(side, organ, presence * (0.16f + 0.22f * feed) * (1 - 0.5f * organ), space * 0.45f, c.chord, c.chirp);
            for (int s = 0; s < 2; s++) side[s] *= (1 - hush) * (1 - hush);
            if (whoosh.t >= 0) whoosh.t = whoosh.t > 1.8f ? -1 : whoosh.t + dt;

            Ease(riser, c.riser, 0.5f); Ease(lungs, c.breath, 0.4f);
            if (riser > 1e-4f) {        // each voice climbs an octave and hands over to the one below, so it never arrives
                climbed += dt * 0.085; float v = 0; for (int k = 0; k < 9; k++) { float o = float(std::fmod(k + climbed, 9.0)), l = (o - 3.6f) / 1.7f; climb[k] += 27.5f * std::exp2(o) * dt; climb[k] -= std::floor(climb[k]); v += (std::sin(TAU * climb[k]) + 0.35f * std::sin(2 * TAU * climb[k]) + 0.18f * std::sin(3 * TAU * climb[k])) * std::exp(-l * l); }
                v *= riser * 0.13f * (0.85f + 0.15f * float(std::sin(clock * 31))); side[0] += v; side[1] += v;
            }
            if (lungs > 1e-4f) { breathAt += dt * (0.55 + 0.75 * lungs); const float p = float(breathAt - std::floor(breathAt)); const bool in = p < 0.42f; const float e = in ? std::sin(3.14159f * p / 0.42f) : std::sin(3.14159f * std::pow((p - 0.42f) / 0.58f, 0.6f)); chest.Run(Noise(), in ? 1750.f : 880.f, 1.5f); const float v = chest.band * e * lungs * (in ? 0.055f : 0.085f); side[0] += v; side[1] += v; }
            if (c.let) { Ease(hold, 0, 0.30f); if (hold < 1e-3f) for (Voice& v : voices) v.kind = -1; } else hold = 1;
            for (Voice& v : voices) if (v.kind >= 0) { const std::vector<float>& b = foley.s[v.kind]; const size_t k = size_t(v.at); if ((k + 1) * 2 + 1 >= b.size()) { v.kind = -1; continue; } const float f = float(v.at - k); for (int s = 0; s < 2; s++) side[s] += v.gain[s] * hold * (1 - hush) * (b[k * 2 + s] * (1 - f) + b[(k + 1) * 2 + s] * f); v.at += v.speed; }
            if (blast.t >= 0) {         // the star blows apart: a crack, a wall of noise, and a long fall into the deep
                float t = blast.t; blast.x += (24 + 90 * std::exp(-t * 2.6f)) * dt;
                float boom = std::tanh((std::sin(TAU * blast.x) + 0.45f * std::sin(TAU * 2.01f * blast.x)) * 3) * std::exp(-t * 0.55f), edge = std::min(1.f, t * 500);
                for (int s = 0; s < 2; s++) {
                    blast.f[s].Run(Noise(), 110 + 9000 * std::exp(-t * 2.2f), 0.7f);
                    grit[s].Run(brown[s], 190, 0.8f);
                    float wall = std::tanh(blast.f[s].low * 2.6f) * std::exp(-t * 0.8f), tail = std::tanh(grit[s].low * 3) * std::exp(-t * 0.38f) * std::min(1.f, t * 2);
                    side[s] += edge * blastCut * (boom * 1.25f + wall * 1.4f + tail * 0.8f);
                }
                blast.t = t > 10 || blastCut < 0.001f ? -1 : t + dt;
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
        foley.Begin();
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
