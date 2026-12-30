// The sounds of a city being torn apart. No recordings: each one is built once, when the app starts, from how such things make noise.
// Stone sticks and slips, steel groans through its own resonances, glass is hundreds of small bells, and a very large room answers.
#pragma once
#include <vector>
#include <cmath>
#include <atomic>
#include <thread>
#include <algorithm>

struct Foley {
    enum Kind { STONE, LOCK, GROAN, GLASS, BRASS, CRUSH, RUBBLE, STEP, LAND, FLIP, KINDS };
    static constexpr float SR = 48000.f, TAU = 6.2831853f;
    std::vector<float> s[KINDS];                 // two channels, interleaved
    std::atomic<bool> ready{ false }; std::thread worker;
    ~Foley() { if (worker.joinable()) worker.join(); }
    void Begin() { if (!worker.joinable() && !ready) worker = std::thread([this] { SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_BELOW_NORMAL); Build(); }); }

    unsigned seed = 77;
    float U() { seed = seed * 1664525u + 1013904223u; return (seed >> 8) / 16777216.f; }
    float N() { return U() * 2 - 1; }
    using Buf = std::vector<float>;
    static Buf Quiet(float seconds) { return Buf(size_t(seconds * SR) * 2, 0.f); }
    struct Band { float a = 0, b = 0, low = 0, band = 0; void Run(float x, float hz, float q) { const float g = std::tan(3.14159265f * std::min(hz, 19000.f) / SR), k = 1 / q, a1 = 1 / (1 + g * (g + k)), v3 = x - b, v1 = a1 * (a + g * v3), v2 = b + g * v1; a = 2 * v1 - a; b = 2 * v2 - b; low = v2; band = v1 * k; } };
    // something that rings when struck: two numbers per resonance
    struct Ring { float c, r2, g, y1 = 0, y2 = 0; Ring(float hz, float decay, float gain) { const float r = std::exp(-6.9f / (decay * SR)); c = 2 * r * std::cos(TAU * std::min(hz, 19000.f) / SR); r2 = r * r; g = gain * (1 - r) * 6; } float Run(float x) { const float y = x * g + c * y1 - r2 * y2; y2 = y1; y1 = y; return y; } };
    static void Mix(Buf& to, const Buf& from, float at, float gain, float speed = 1, float pan = 0) { const size_t o = size_t(at * SR); for (size_t i = 0; ; i++) { const double p = i * double(speed); const size_t k = size_t(p); if ((k + 1) * 2 + 1 >= from.size() || (o + i) * 2 + 1 >= to.size()) return; const float f = float(p - k); for (int c = 0; c < 2; c++) to[(o + i) * 2 + c] += gain * (1 + (c ? pan : -pan)) * (from[k * 2 + c] * (1 - f) + from[(k + 1) * 2 + c] * f); } }
    static void Level(Buf& b, float peak) { float m = 1e-6f; for (float v : b) m = std::max(m, std::fabs(v)); for (float& v : b) v *= peak / m; }
    static void Fade(Buf& b, float in, float out) { const size_t n = b.size() / 2; for (size_t i = 0; i < n; i++) { const float t = i / SR, e = (n - i) / SR, g = std::min({ 1.f, t / std::max(in, 1e-4f), e / out }); b[i * 2] *= g; b[i * 2 + 1] *= g; } }
    // eight delay lines feeding each other: concrete canyons, a long way up
    static void Room(Buf& b, float wet, float seconds, float bright)
    {
        const int len[8] = { 2473, 2969, 3571, 4177, 4967, 5939, 7079, 8431 }; std::vector<float> d[8]; int at[8] = {}; float damp[8] = {}, fb[8]; for (int k = 0; k < 8; k++) { d[k].assign(len[k], 0.f); fb[k] = std::pow(10.f, -3.f * len[k] / (seconds * SR)); }
        for (size_t i = 0; i + 1 < b.size(); i += 2) { float v[8], sum = 0; for (int k = 0; k < 8; k++) { damp[k] += (d[k][at[k]] - damp[k]) * bright; v[k] = damp[k] * fb[k]; sum += v[k]; } const float in[2] = { b[i], b[i + 1] }; for (int k = 0; k < 8; k++) { d[k][at[k]] = in[k & 1] * 0.5f + v[k] - sum * 0.25f; at[k] = (at[k] + 1) % len[k]; } b[i] += wet * (v[0] + v[2] - v[4] + v[6]) * 0.6f; b[i + 1] += wet * (v[1] - v[3] + v[5] + v[7]) * 0.6f; }
    }

    Buf Stone(float seconds, float size)
    {   // tons of stone dragged over stone: it sticks, loads up, lets go, dozens of times a second
        Buf o = Quiet(seconds); std::vector<Ring> body[2]; for (int c = 0; c < 2; c++) for (int k = 0; k < 26; k++) body[c].emplace_back(size * 62 * std::pow(1.17f, float(k)) * (0.94f + 0.12f * U()), 0.05f + 0.22f * std::pow(0.88f, float(k)), std::pow(0.93f, float(k)) * (0.5f + U()));
        Band low[2], grit[2]; float next = 0, kick = 0, brown[2] = {}, ph = 0; const size_t n = o.size() / 2;
        for (size_t i = 0; i < n; i++) {
            const float t = i / SR, u = t / seconds, push = std::sin(3.14159f * std::min(1.f, u * 1.25f)) * (0.65f + 0.35f * std::sin(t * 5.3f + std::sin(t * 2.1f) * 2)); if ((next -= 1 / SR) <= 0) { next = (0.012f + 0.035f * U()) / (0.4f + push); kick = (0.4f + 0.6f * U()) * push; } kick *= 0.985f; ph += (31 + 9 * push) * size / SR;
            for (int c = 0; c < 2; c++) { const float w = N(), e = kick * w; float r = 0; for (Ring& b : body[c]) r += b.Run(e); brown[c] = (brown[c] + w * 0.05f) * 0.996f; low[c].Run(brown[c], 110 + 120 * push, 0.8f); grit[c].Run(w, 1500 + 1700 * push, 0.7f); o[i * 2 + c] = std::tanh(r * 5 + low[c].low * 1.6f * push + grit[c].band * 0.34f * push * (0.25f + kick) + 0.35f * push * std::sin(TAU * ph)) * std::min(1.f, u * 14) * std::min(1.f, (1 - u) * 9); }
        }
        return o;
    }
    Buf Lock(float hz, float seconds)
    {   // a huge part falling into place
        Buf o = Quiet(seconds); static const float ratio[12] = { 1, 1.52f, 2.31f, 2.93f, 3.71f, 4.63f, 6.18f, 8.07f, 10.9f, 14.3f, 19.1f, 26.2f }; std::vector<Ring> r[2]; for (int c = 0; c < 2; c++) for (int k = 0; k < 12; k++) r[c].emplace_back(hz * ratio[k] * (c ? 1.004f : 1), 1.9f * std::pow(0.76f, float(k)), std::pow(0.84f, float(k))); float ph = 0; Band b[2];
        for (size_t i = 0; i < o.size() / 2; i++) { const float t = i / SR; ph += (hz * 0.8f + 90 * std::exp(-t * 30)) / SR; const float thud = std::tanh(2.4f * std::sin(TAU * ph)) * std::exp(-t * 5.5f); for (int c = 0; c < 2; c++) { const float w = N(), hit = w * std::exp(-t * 95) + 0.5f * w * std::exp(-std::fabs(t - 0.055f) * 220); float v = 0; for (Ring& q : r[c]) v += q.Run(hit); b[c].Run(w, 700 + 3000 * std::exp(-t * 40), 0.8f); o[i * 2 + c] = std::tanh(v * 3.2f + b[c].low * 0.7f * std::exp(-t * 24) + thud * 0.85f); } }
        return o;
    }
    Buf Groan(float seconds, float hz)
    {   // steel bending further than it should
        Buf o = Quiet(seconds); Band f[2][6]; float ph[3] = {}, jit = 0; const float form[6] = { 172, 391, 688, 1130, 1870, 2950 };
        for (size_t i = 0; i < o.size() / 2; i++) {
            const float t = i / SR, u = t / seconds, bend = 1 + 0.62f * std::sin(3.14159f * std::pow(u, 0.7f)) - 0.35f * u + 0.10f * std::sin(t * 3.1f) * std::sin(t * 1.3f + 1); jit += (N() * 0.06f - jit) * 0.02f; float x = 0; for (int k = 0; k < 3; k++) { ph[k] += hz * bend * (1 + jit * 3) * (k == 0 ? 1 : k == 1 ? 1.497f : 2.017f) / SR; ph[k] -= std::floor(ph[k]); x += (ph[k] < 0.9f ? ph[k] / 0.9f * 2 - 1 : 1 - (ph[k] - 0.9f) * 20) * (k == 0 ? 1 : k == 1 ? 0.55f : 0.4f); }
            const float env = std::pow(std::sin(3.14159f * std::min(1.f, std::pow(u, 0.8f))), 1.3f); for (int c = 0; c < 2; c++) { float v = 0; for (int k = 0; k < 6; k++) { f[c][k].Run(x + N() * 0.2f, form[k] * (0.9f + 0.25f * bend) * (c ? 1.02f : 0.985f), 9.f); v += f[c][k].band * std::pow(0.80f, float(k)); } o[i * 2 + c] = std::tanh(v * 1.5f) * env; }
        }
        return o;
    }
    Buf Glass(float seconds, int pieces)
    {   // each splinter is a tiny bell
        Buf o = Quiet(seconds); const size_t n = o.size() / 2; Band h[2]; for (size_t i = 0; i < size_t(0.35f * SR); i++) { const float t = i / SR; for (int c = 0; c < 2; c++) { h[c].Run(N(), 5200, 0.6f); o[i * 2 + c] += h[c].band * std::exp(-t * 26) * 1.6f; } }
        for (int k = 0; k < pieces; k++) { const float at = std::pow(U(), 2.6f) * seconds * 0.8f, hz = 1500 * std::pow(7.5f, U()), len = 0.015f + 0.30f * U() * U(), amp = 0.22f * U() * std::exp(-at * 0.8f), pan = N(), hz2 = hz * (2.3f + 0.5f * U()); const size_t o0 = size_t(at * SR), m = size_t(len * 5 * SR); for (size_t i = 0; i < m && o0 + i < n; i++) { const float t = i / SR, v = amp * std::exp(-t / len) * (std::sin(TAU * hz * t) + 0.4f * std::sin(TAU * hz2 * t)); o[(o0 + i) * 2] += v * (1 - pan); o[(o0 + i) * 2 + 1] += v * (1 + pan); } }
        return o;
    }
    Buf Brass(float seconds)
    {   // a wall of low brass that opens like a mouth
        Buf o = Quiet(seconds); static const float hz[6] = { 36.71f, 55.0f, 73.42f, 77.78f, 110.0f, 146.8f }; float ph[2][6][5] = {}, sub = 0; Band f[2], g[2];
        for (size_t i = 0; i < o.size() / 2; i++) { const float t = i / SR, open = std::min(1.f, t / 0.09f) * std::exp(-t * 0.75f), env = std::min(1.f, t / 0.035f) * std::exp(-t * 0.42f); sub += 36.71f * (1 + 0.5f * std::exp(-t * 16)) / SR;
            for (int c = 0; c < 2; c++) { float x = 0; for (int k = 0; k < 6; k++) for (int d = 0; d < 5; d++) { float& p = ph[c][k][d]; p += hz[k] * (1 + (d - 2) * 0.0042f + (c ? 0.0011f : -0.0009f) + 0.0016f * std::sin(t * (2.1f + d) + k)) / SR; p -= std::floor(p); x += (2 * p - 1) * (k == 3 ? 0.55f : k < 3 ? 1.f : 0.6f) * 0.10f; } f[c].Run(std::tanh(x * 1.8f), 130 + 2700 * open, 1.1f); g[c].Run(f[c].low, 130 + 3300 * open, 0.7f); o[i * 2 + c] = std::tanh(g[c].low * 2.3f + 0.75f * std::sin(TAU * sub)) * env; } }
        return o;
    }
    void Build()
    {
        Buf stone = Stone(4.2f, 1.f), heavy = Stone(6.5f, 0.62f), lock = Lock(47, 3.2f), deep = Lock(31, 4), groan = Groan(4.6f, 57), groan2 = Groan(6.8f, 38), glass = Glass(4.5f, 620), brass = Brass(7.5f); for (Buf* b : { &stone, &heavy, &lock, &deep, &groan, &groan2, &glass, &brass }) Level(*b, 0.9f);
        s[STONE] = Quiet(6.6f); Mix(s[STONE], stone, 0, 0.9f); Mix(s[STONE], lock, 3.72f, 0.75f); Room(s[STONE], 0.30f, 2.6f, 0.45f);
        s[LOCK] = Quiet(4.6f); Mix(s[LOCK], lock, 0, 1); Mix(s[LOCK], lock, 0.13f, 0.4f, 1.5f, 0.3f); Room(s[LOCK], 0.35f, 3, 0.4f);
        s[GROAN] = Quiet(7.5f); Mix(s[GROAN], groan, 0, 0.8f); Mix(s[GROAN], groan2, 0.4f, 0.5f, 1.1f, -0.3f); Room(s[GROAN], 0.45f, 4, 0.35f);
        s[GLASS] = Quiet(6); Mix(s[GLASS], glass, 0, 1); Mix(s[GLASS], glass, 0.11f, 0.5f, 0.72f, 0.4f); Room(s[GLASS], 0.25f, 2.4f, 0.75f);
        s[BRASS] = Quiet(10); Mix(s[BRASS], brass, 0, 1); Room(s[BRASS], 0.40f, 5, 0.30f);
        {   // two cities meeting: everything at once, but not all in the same instant
            Buf& o = s[CRUSH] = Quiet(11); Mix(o, deep, 0, 1.1f); Mix(o, heavy, 0.05f, 0.9f); Mix(o, groan2, 0.5f, 0.7f, 0.9f, 0.4f); Mix(o, groan, 1.9f, 0.5f, 0.8f, -0.5f); Mix(o, glass, 0.18f, 0.55f, 0.85f, -0.3f); Mix(o, glass, 1.05f, 0.45f, 1.1f, 0.5f); Mix(o, glass, 2.4f, 0.28f, 0.7f); for (int k = 0; k < 9; k++) Mix(o, lock, 0.3f + 4.2f * U(), 0.30f + 0.35f * U(), 0.6f + 1.1f * U(), N() * 0.7f); Mix(o, stone, 2.2f, 0.5f, 0.75f, 0.4f);
            float ph = 0; Band w[2]; for (size_t i = 0; i < o.size() / 2; i++) { const float t = i / SR; ph += (23 + 80 * std::exp(-t * 2.4f)) / SR; const float drop = std::tanh(2.6f * std::sin(TAU * ph)) * std::exp(-t * 0.65f) * std::min(1.f, t * 200); for (int c = 0; c < 2; c++) { w[c].Run(N(), 90 + 5200 * std::exp(-t * 2.8f), 0.7f); o[i * 2 + c] = std::tanh((o[i * 2 + c] + drop * 0.9f + w[c].low * 1.1f * std::exp(-t * 0.9f)) * 0.85f); } } Room(o, 0.40f, 5, 0.38f);
        }
        {   // rubble raining down and rolling to a stop
            Buf& o = s[RUBBLE] = Quiet(7); for (int k = 0; k < 520; k++) { const float at = 5.2f * std::pow(U(), 1.3f), size = U() * U(), hz = 140 + 1900 * (1 - size) * (0.5f + 0.5f * U()), pan = N(), amp = 0.10f + 0.55f * size * size; const size_t o0 = size_t(at * SR); Ring a(hz, 0.05f + 0.10f * size, 1), b(hz * 1.71f, 0.035f, 0.7f), c(hz * 2.63f, 0.02f, 0.5f); for (size_t i = 0; i < size_t(0.22f * SR) && (o0 + i) * 2 + 1 < o.size(); i++) { const float e = N() * std::exp(-(i / SR) * 260), v = amp * 6 * (a.Run(e) + b.Run(e) + c.Run(e)); o[(o0 + i) * 2] += v * (1 - pan); o[(o0 + i) * 2 + 1] += v * (1 + pan); } } Room(o, 0.28f, 2.2f, 0.5f);
        }
        {   // a shoe on wet asphalt
            Buf& o = s[STEP] = Quiet(0.7f); float ph = 0; Band a[2], b[2]; for (size_t i = 0; i < o.size() / 2; i++) { const float t = i / SR; ph += (58 + 70 * std::exp(-t * 60)) / SR; for (int c = 0; c < 2; c++) { const float w = N(); a[c].Run(w, 1900, 0.8f); b[c].Run(w, 5200, 1.2f); o[i * 2 + c] = std::sin(TAU * ph) * std::exp(-t * 32) + a[c].band * 0.65f * std::exp(-t * 48) + b[c].band * 0.45f * (std::exp(-std::fabs(t - 0.06f) * 45) + 0.4f * std::exp(-std::fabs(t - 0.12f) * 60)); } } Room(o, 0.12f, 0.9f, 0.6f);
        }
        {   // your whole weight on the ground
            Buf& o = s[LAND] = Quiet(4); Mix(o, s[STEP], 0, 0.6f, 0.7f); float ph = 0; Band a[2]; for (size_t i = 0; i < o.size() / 2; i++) { const float t = i / SR; ph += (34 + 95 * std::exp(-t * 24)) / SR; for (int c = 0; c < 2; c++) { a[c].Run(N(), 160 + 2400 * std::exp(-t * 18), 0.8f); o[i * 2 + c] = std::tanh(o[i * 2 + c] + 1.5f * std::sin(TAU * ph) * std::exp(-t * 4.5f) + a[c].low * 1.2f * std::exp(-t * 9)); } } Mix(o, glass, 0.12f, 0.14f, 1.2f); Room(o, 0.35f, 2.5f, 0.45f);
        }
        {   // gravity lets go: the air is pulled through a comb that slides down, while a tone falls for ever
            Buf& o = s[FLIP] = Quiet(6); std::vector<float> line[2]; line[0].assign(4096, 0.f); line[1].assign(4096, 0.f); Band a[2]; float ph[7] = {}; int at = 0; for (size_t i = 0; i < o.size() / 2; i++) { const float t = i / SR, u = std::min(1.f, t / 3.6f), env = std::sin(3.14159f * std::pow(u, 1.3f)); float tone = 0; for (int k = 0; k < 7; k++) { float oct = k - t * 0.55f; oct -= 7 * std::floor(oct / 7); const float hz = 27.5f * std::pow(2.f, oct), l = (oct - 3) / 1.6f; ph[k] += hz / SR; ph[k] -= std::floor(ph[k]); tone += std::sin(TAU * ph[k]) * std::exp(-l * l); }
                for (int c = 0; c < 2; c++) { a[c].Run(N(), 300 + 3800 * u * u, 0.9f); const float x = a[c].band, delay = 60 + 1400 * u * u + 40 * c; const float d = line[c][size_t(at + 8192 - int(delay)) % 4096]; line[c][at] = x + d * 0.72f; o[i * 2 + c] = std::tanh((x + d) * 0.8f + tone * 0.35f) * env; } at = (at + 1) % 4096; } Room(o, 0.45f, 4, 0.4f);
        }
        // Small speakers cannot move air that slowly: give the deepest notes overtones, and let the texture through
        for (int k = 0; k < KINDS; k++) { Band lo[2], top[2], edge[2]; for (size_t i = 0; i < s[k].size() / 2; i++) for (int c = 0; c < 2; c++) { float& v = s[k][i * 2 + c]; lo[c].Run(v, 105, 0.7f); const float deep = lo[c].low; edge[c].Run(std::tanh(deep * 5) , 260, 0.6f); top[c].Run(v, 1100, 0.6f); v = deep * 0.62f + (v - deep) * 1.35f + edge[c].band * 0.42f + (v - top[c].low) * (k == GLASS || k == STEP ? 0.4f : 2.2f); } }
        for (int k = 0; k < KINDS; k++) { Fade(s[k], 0.002f, 0.5f * std::min(2.f, s[k].size() / 2 / SR)); Level(s[k], 0.92f); }
        ready = true;
    }
};
static Foley foley;
