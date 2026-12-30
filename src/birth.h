// Creation: how a black hole is really made. A cloud falls together, a massive star burns, swells and runs out of fuel,
// its core gives way, the outside is blown off, and the hole that is left stays open on the desktop.
// Purely visual: nothing on the PC moves or closes. Included after dive.h.
#pragma once

constexpr double kIgnite = 5.0, kSwell = 8.3, kSwollen = 11.4, kFail = 12.4, kBlast = 13.8, kHoleAt = 1.3, kHoleGrown = 5.0, kBirthEnd = 21.0;   // seconds

struct Birth { bool on = false, played = false, blown = false; int stage = 0; double t0 = 0; float from = 0; } birth;
struct BirthMoment { BirthConstants c; float grown = 0; bool done = false; };   // grown = size of the hole, 0 .. 1

static BirthMoment BirthAt(double t, float hx, float hy, int w, int h)
{
    BirthMoment m; BirthConstants& c = m.c;
    auto mix = [](float a, float b, float k) { return a + (b - a) * k; };
    const double b = t - kBlast;
    c.screen[0] = float(w); c.screen[1] = float(h); c.hole[0] = hx; c.hole[1] = hy; c.time = float(t);
    c.dissolve = float(std::clamp((t - 0.2) / 3.2, 0.0, 1.0));
    c.cloud = Smooth((t - 0.9) / 1.8) * (1 - Smooth((t - kIgnite - 0.2) / 1.9));
    c.cloudR = mix(2.7f, 1.15f, Smooth(t / kIgnite)) + 1.6f * Smooth((t - kIgnite) / 2.2);      // starlight blows the rest away
    // Ignition, a few million calm years, then the swelling into a red supergiant.
    const float lit = Smooth((t - kIgnite + 1.4) / 1.9), swell = Smooth((t - kSwell) / (kSwollen - kSwell));
    const double sag = std::clamp((t - kFail) / (kBlast - kFail), 0.0, 1.0);
    c.star = mix(0.05f, 0.23f, lit) * (1 + 0.012f * float(std::sin(t * 2.1)));
    c.star = mix(c.star, 0.66f, swell) * (1 + 0.022f * swell * float(std::sin(t * 3.4)));
    c.star *= 1 - 0.20f * float(sag * sag * sag);                                              // nothing left to hold it up
    c.temp = mix(mix(4200.f, 17000.f, lit), 3150.f, Smooth((t - kSwell) / 2.0));
    c.puff = swell;
    c.light = lit * (1 - 0.72f * Smooth(sag * 1.15)) * (1 - 0.35f * float(sag > 0 && sag < 0.8 ? std::max(0.0, std::sin(t * 31) * std::sin(t * 13.7)) : 0));
    if (t < kIgnite - 1.4) c.light = 0;
    c.blast = float(b);
    if (b >= 0) c.light *= std::max(0.f, 1 - float(b) * 14);
    c.ember = b > 0.4 ? Smooth((b - 0.4) / 0.6) * (1 - Smooth((b - kHoleAt - 0.3) / 1.2)) : 0;
    c.back = Smooth((b - 3.9) / 2.5);
    m.grown = b > kHoleAt ? float(Smooth((b - kHoleAt) / (kHoleGrown - kHoleAt))) : 0;
    m.done = t >= kBirthEnd;
    return m;
}

static void BirthSound(SoundControl& s, double t, Birth& state, const BirthMoment& m)
{
    const double b = t - kBlast;
    s.presence = b < 0 ? 0.25f * Smooth(t / 3) + 0.35f * Smooth((t - kIgnite + 1) / 2) + 0.4f * m.c.puff : m.grown;
    s.feed = b < 0 ? 0.6f * m.c.puff : 0.7f * m.grown;
    s.ruin = b < 0 ? 0.12f * Smooth(t / 4) + 0.18f * Smooth((t - kIgnite + 1) / 1.5) + 0.45f * m.c.puff : 0.f;
    s.hush = b < 0 ? Smooth((t - kFail - 0.35) / 0.55) : 0.f;                 // the engine stops
    if (state.stage == 0 && t > kIgnite - 0.5) { state.stage = 1; s.whoosh++; }
    if (state.stage == 1 && b >= 0) { state.stage = 2; state.blown = true; s.blast++; }
    if (state.stage == 2 && b > kHoleAt) { state.stage = 3; s.gulp++; }
}

static void BirthEnded()                              // however it ends, the hole stays and finishes growing by itself
{
    if (!birth.on) return;
    if (birth.blown && Now() - birth.t0 < kBirthEnd - 0.05) sound.cutBlast++;
    birth.on = false; app.size = std::max(app.size, 0.2f); app.sizeSpeed = 0;
}

static void BirthStart()
{
    if (doom.active || app.closing) return;
    DoomStart();                                      // same rules as the End of the World: gives back a window inside, takes Esc and clicks
    if (!doom.active) return;
    birth = Birth(); birth.on = birth.played = true; birth.t0 = Now(); birth.from = app.size;
}

// Returns true while we draw the whole screen; the hole itself is drawn over it as usual and bends the explosion for real.
static bool BirthFrame(double t, BirthMoment& m)
{
    if (!birth.on || !app.haveDesktop) return false;
    if (birth.stage < 0) return false;
    const double at = t - birth.t0;
    app.tx = app.r.width * 0.5f; app.ty = app.r.height * 0.5f;
    const float gone = std::max(0.f, 1 - float(at) * 2.5f);
    if (gone <= 0) { app.x = app.tx; app.y = app.ty; }                        // an older hole fades away first
    m = BirthAt(at, app.tx, app.ty, app.r.width, app.r.height);
    if (m.done) { app.size = app.targetSize; DoomStop(); return false; }
    app.size = gone > 0 ? std::max(0.1f, birth.from * gone * gone) : std::max(0.1f, app.targetSize * m.grown); app.sizeSpeed = 0;
    app.shock = -1;
    BirthSound(sound, at, birth, m);
    return true;
}
