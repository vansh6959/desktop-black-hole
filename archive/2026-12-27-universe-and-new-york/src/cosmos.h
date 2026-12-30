// The universe, seen from outside: when each scene plays, and where you are in it. Included after dive.h's helpers.
// Order: you rise off your own world, see through everything, watch it grow old, watch it end, and come back to now.
#pragma once

struct CosBeat { int scene, part; double from, to; };
static const CosBeat kBeats[] = {
    { COS_WORLD, 0, -9, 11.0 }, { COS_GIANT, 0, 10.2, 15.0 }, { COS_GALAXY, 0, 14.2, 20.2 }, { COS_DEEP, 0, 19.2, 24.2 }, { COS_WEB, 0, 23.2, 28.4 },            // up and out
    { COS_GALAXY, 1, 27.4, 33.2 }, { COS_STAR, 1, 32.4, 38.4 }, { COS_WORLD, 1, 37.6, 44.0 },                                                                     // and through everything
    { COS_GALAXY, 2, 43.0, 50.0 }, { COS_WEB, 2, 49.0, 54.6 }, { COS_STAR, 2, 53.8, 60.2 },                                                                       // it grows old, and the last star goes out
    { COS_END, 0, 59.6, 71.4 }, { COS_NOW, 0, 71.4, 999 } };
constexpr double kLastFlash = 69.4, kNowAt = 74.0, kCosmos = 81.5;

static void CosLook(DiveConstants& c, V3 at, V3 to, V3 up, double roll, double tan, double free)
{
    auto unit = [](V3 v) { return Mul(v, 1 / std::sqrt(Dot(v, v))); }; auto cross = [](V3 a, V3 b) { return V3{ a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x }; };
    V3 f = unit(to), r = unit(cross(f, up)), u = cross(r, f); f = unit(Add(f, Add(Mul(r, diving.mx * 0.30 * free), Mul(u, -diving.my * 0.22 * free)))); r = unit(cross(f, u)); u = cross(r, f);
    V3 r1 = Add(Mul(r, std::cos(roll)), Mul(u, std::sin(roll))), u1 = Add(Mul(u, std::cos(roll)), Mul(r, -std::sin(roll)));
    auto put = [](float* o, V3 v) { o[0] = float(v.x); o[1] = float(v.y); o[2] = float(v.z); }; put(c.cam, at); put(c.rgt, r1); put(c.upp, u1); put(c.fwd, f); c.open[3] = float(tan);
}

static void CosPlace(const CosBeat& b, double c, DiveConstants& d)
{
    const double s = c - std::max(b.from, 0.0), len = b.to - std::max(b.from, 0.0), u = std::clamp(s / len, 0.0, 1.0); auto unit = [](V3 v) { return Mul(v, 1 / std::sqrt(Dot(v, v))); };
    auto sun = [&](V3 v) { v = unit(v); d.sun[0] = float(v.x); d.sun[1] = float(v.y); d.sun[2] = float(v.z); };
    d.cos[0] = float(c + 40); d.cos[1] = d.cos[2] = 0; d.cos[3] = 1; for (float& f : d.cos2) f = 0;
    if (b.scene == COS_WORLD && b.part == 0) {
        // straight up from your screen, tipping toward the edge of the world as the sun comes round it
        const double x = Glide(s / 11.5) * 0.35 + 0.65 * std::pow(std::clamp(s / 11.0, 0.0, 1.0), 1.15), h = 0.00190 * std::exp(8.15 * x), tip = Glide((s - 1.2) / 3.0) * (1 - Glide((s - 4.9) / 3.6)), away = Smooth((s - 1) / 5);
        V3 at{ 0.10 * h * std::sin(s * 0.3), -0.42 * h * away, h }, down = Mul(unit(Add(at, { 0, 0, h > 0.6 ? Smooth((h - 0.6) / 2) * 0.9 : 0.0 })), -1);
        CosLook(d, at, Add(Mul(down, 1 - 0.80 * tip), { 0.10 * tip, 1.02 * tip, 0.10 * tip }), { 0, 1, 0.02 }, 0.16 * std::sin(s * 0.35) * away, 0.60, Smooth((s - 1.5) / 2));
        const double turn = Glide((s - 3.6) / 7.0); sun({ 0.10 + 0.95 * turn, 0.94 - 0.55 * turn, -0.36 + 0.52 * turn }); d.cos2[0] = 0.00100f; d.cos2[1] = 1; d.cos[3] = Smooth(s / 1.1);
    }
    else if (b.scene == COS_WORLD) {
        const double a = 0.5 + 0.17 * s, r = 3.35 - 1.05 * Glide(s / 5); V3 p{ r * std::sin(a) * 0.92, 0.34 * r, r * std::cos(a) };
        CosLook(d, Add(p, { 0, 0, -1 }), Mul(p, -1), { 0, 1, 0 }, -0.10, 0.50, 1); sun({ -0.80, 0.42, 0.55 }); d.cos[2] = Glide((s - 1.0) / 2.6); d.cos2[0] = 0.0011f; d.cos2[1] = 1.6f;
    }
    else if (b.scene == COS_GIANT) {
        V3 p{ 3.0 - 1.15 * s, 0.10 + 0.21 * s, 2.3 + 0.42 * s }; CosLook(d, p, Add(Mul(p, -1), { -0.55, 0.05, 0 }), { 0.10, 1, 0 }, 0.20 - 0.05 * s, 0.62, 1); sun({ -0.86, 0.26, -0.44 });
    }
    else if (b.scene == COS_GALAXY && b.part == 0) {
        const double x = Glide(s / 6.4); V3 p{ 0.50 + 0.12 * x, 0.006 + 1.05 * std::pow(x, 1.6), 0.24 + 1.10 * x }; CosLook(d, p, Add(Mul(p, -1), { 0.25 * (1 - x), 0.05 * (1 - x), 0 }), { 0.12, 1, 0 }, -0.25 * (1 - x), 0.62, 1); d.cos2[3] = 1;
    }
    else if (b.scene == COS_GALAXY && b.part == 1) {
        const double x = Glide(s / 6.2), a = 2.1 + 0.10 * s, r = 1.25 - 1.02 * std::pow(x, 1.3); V3 p{ r * std::cos(a), r * (0.42 - 0.12 * x), r * std::sin(a) }; CosLook(d, p, Mul(p, -1), { 0, 1, 0 }, 0.12 * std::sin(s * 0.5), 0.58, 1); d.cos[2] = Glide((s - 0.9) / 2.4); d.cos2[2] = 3.1f; d.cos2[3] = 1;
    }
    else if (b.scene == COS_GALAXY) {
        // two old neighbours fall into each other
        const double x = Glide(s / 7.5); V3 p{ 1.25 - 0.5 * x, 1.05, 2.15 - 0.25 * x }; CosLook(d, p, Mul(p, -1), { 0, 1, 0 }, 0.10 * x, 0.60, 1); d.cos[1] = Smooth((s - 1.2) / 5.4); d.cos2[0] = 1; d.cos2[1] = Smooth((s + 1.0) / 5.0) * (1 - 0.5f * Smooth((s - 5) / 2)); d.cos2[2] = 5.3f; d.cos2[3] = 1;
        const double gap = 0.80 * std::pow(1 - 0.94 * x, 1.0), q = 0.4 + 2.4 * x; for (int g = 0; g < 2; g++) { const double k = g ? -1 : 1; d.holes[g][0] = float(k * gap * std::cos(q)); d.holes[g][1] = float(k * 0.10 * (1 - x)); d.holes[g][2] = float(k * gap * std::sin(q)); d.holes[g][3] = g ? 0.62f : -0.34f; }
    }
    else if (b.scene == COS_DEEP) {
        const double x = 2.4 * s + 1.1 * s * s; CosLook(d, { 3.37 + 0.10 * x, 7.61 + 0.16 * x, 5.42 - x }, { 0.10 * std::sin(s * 0.5), 0.12, -1 }, { 0, 1, 0 }, 0.18 * std::sin(s * 0.45), 0.66, 1);
    }
    else if (b.scene == COS_WEB) {
        const double r = b.part ? 2.75 + 0.35 * u : 0.35 + 2.3 * Glide((s + 0.3) / 5.2), a = 0.5 + 0.09 * c; V3 p{ r * std::sin(a), 0.30 * r, r * std::cos(a) }; CosLook(d, p, Mul(p, -1), { 0, 1, 0 }, 0.12, 0.56, 1); d.cos[1] = b.part ? Smooth((s - 0.4) / 5.0) : 0; d.cos2[0] = 0.22f; d.cos2[1] = -0.10f; d.cos2[2] = 0.30f; d.cos2[3] = 0.8f;
    }
    else if (b.scene == COS_STAR) {
        const bool last = b.part == 2; const double a = 0.8 + 0.13 * s, r = last ? 2.5 + 0.18 * s : 3.3 - 1.25 * Glide(s / 5); V3 p{ r * std::sin(a), 0.22 * r, r * std::cos(a) }; CosLook(d, p, Add(Mul(p, -1), last ? V3{ 0.42, 0, 0.30 } : V3{ 0.25, 0, -0.2 }), { 0.2, 1, 0 }, 0.1, 0.54, 1);
        const double fade = last ? 1 - std::pow(std::clamp((s - 0.6) / 5.0, 0.0, 1.0), 0.8) : 1, flick = last ? 1 + 0.10 * (1 - fade) * std::sin(s * 9) * std::sin(s * 4.1) : 1;
        d.cos[2] = last ? 0 : Glide((s - 1.1) / 2.3); d.cos2[0] = float(last ? 2900 - 1300 * (1 - fade) : 5300); d.cos2[1] = float((last ? 0.80 * fade * fade : 1) * flick); d.cos2[2] = last ? 0.02f : 0.8f;
    }
    else if (b.scene == COS_END) {
        static const double at[6][4] = { { -0.98, 0.42, 0.110, 2.6 }, { 1.12, -0.38, 0.150, 4.0 }, { 0.62, 0.58, 0.075, 5.2 }, { -0.62, -0.50, 0.090, 6.3 }, { 1.45, 0.50, 0.060, 7.2 }, { 0, 0, 0.300, kLastFlash - 59.6 } };
        for (int k = 0; k < 6; k++) {
            const double left = std::max(0.0, at[k][3] - s), size = std::pow(std::min(1.0, left / (k == 5 ? 6.6 : 2.4)), 0.36), z = k == 5 ? 1 : 1 + 0.02 * s, pop = s > at[k][3] ? std::exp(-(s - at[k][3]) * (k == 5 ? 2.6 : 5.0)) : 0;      // evaporating: slow at first, then all at once
            d.holes[k][0] = float(at[k][0] * z + (k == 5 ? 0 : 0.012 * s)); d.holes[k][1] = float(at[k][1] * z); d.holes[k][2] = left > 0 ? float(at[k][2] * size) : 0; d.holes[k][3] = float(pop * (k == 5 ? 7.0 : 0.45));
        }
        d.cos2[0] = float(0.35 + 0.65 * (1 - Smooth((s - 3) / 6))); d.cos2[1] = float(1.1 * (1 - Smooth((s - 0.5) / 7.5))); d.open[3] = 0.6f; d.cos[3] = float(1 - Smooth((s - (kLastFlash - 59.6) - 1.4) / 0.6));
    }
    else {
        const double n = c - kNowAt, x = std::clamp(n / 6.2, 0.0, 1.0), e = Glide(x); d.cos2[0] = float(n < 0 ? 0 : 0.0016 * std::pow(1 / 0.0016, e)); d.cos2[1] = float(Smooth(n / 1.4) * (1 - e * e)); d.cos[3] = Smooth(n / 1.2); d.tess[1] = Smooth((n - 6.0) / 0.4);
    }
}

// Up to two scenes at once, while one melts into the next. The second one's weight says how far.
static int CosmosAt(double c, const DiveConstants& base, CosView out[2])
{
    int n = 0; for (const CosBeat& b : kBeats) if (c >= b.from && c < b.to && n < 2) { CosView& v = out[n++]; v.c = base; v.scene = b.scene; CosPlace(b, c, v.c); }
    if (!n) return 0; out[0].weight = 1;
    if (n == 2) for (const CosBeat& b : kBeats) if (c >= b.from && c < b.to) { double from = b.from, to = b.to; for (const CosBeat& e : kBeats) if (&e != &b && c >= e.from && c < e.to) from = e.from, to = std::min(to, e.to); out[1].weight = Smooth((c - from) / std::max(0.01, to - from)); break; }
    return n;
}

static void CosmosSound(SoundControl& s, double c)
{
    // It swells while you rise, thins out as everything ages, and stops with the last flash. Then nothing, until now comes back.
    const float rise = Smooth(c / 6), age = Smooth((c - 45) / 14), gone = Smooth((c - kLastFlash - 0.3) / 0.5), back = Smooth((c - kNowAt - 0.6) / 3.5) * (1 - Smooth((c - kCosmos + 1.2) / 1.4));
    s.presence = 0.30f * (1 - gone); s.feed = 0.25f * rise * (1 - age); s.ruin = 0; s.pan = 0; s.hush = c > kLastFlash + 0.9 && c < kNowAt + 0.4 ? 1.f : 0.f;
    s.organ = (0.35f + 0.65f * rise) * (1 - 0.85f * age) * (1 - gone) + 0.55f * back; s.space = (0.5f + 0.5f * age) * (1 - gone); s.chord = c > kNowAt ? 0 : int(c / 5.2) + 2;
    struct Cue { double t; int what; }; static const Cue cues[] = { { 0.4, 1 }, { 14.0, 1 }, { 19.4, 1 }, { 29.0, 1 }, { 33.6, 3 }, { 38.8, 1 }, { 46.5, 2 }, { 59.0, 3 }, { 62.2, 0 }, { 63.6, 0 }, { 64.8, 0 }, { 65.9, 0 }, { 66.8, 0 }, { kLastFlash, 4 }, { kNowAt + 3.4, 1 } };
    if (diving.cosCue < int(std::size(cues)) && c > cues[diving.cosCue].t) { const int q = cues[diving.cosCue++].what; if (q == 0) s.softBeat++; else if (q == 3) s.beat++; else if (q == 4) s.snap++; else { s.whoosh++; if (q == 2) s.chirp++; } }
}

// The web of galaxies: matter drains out of the emptiest places, so it ends up in walls, in threads where walls meet, and in knots where threads meet.
// Those are the borders between the cells round scattered points. Repeats without a seam.
static std::vector<UINT> WebVolume(int n)
{
    constexpr int C = 5; static float pt[C][C][C][3]; unsigned seed = 77; auto rnd = [&] { seed = seed * 1664525u + 1013904223u; return (seed >> 8) / 16777216.f; };
    for (auto& a : pt) for (auto& b : a) for (auto& p : b) for (float& v : p) v = 0.08f + 0.84f * rnd();
    std::vector<UINT> out(size_t(n) * n * n);
    auto slab = [&](int from, int to) { for (int z = from; z < to; z++) for (int y = 0; y < n; y++) for (int x = 0; x < n; x++) {
        const float q[3] = { (x + 0.5f) * C / n, (y + 0.5f) * C / n, (z + 0.5f) * C / n }; const int c[3] = { int(q[0]), int(q[1]), int(q[2]) }; float d[4] = { 9, 9, 9, 9 };
        for (int k = -1; k <= 1; k++) for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
            const float* p = pt[(c[2] + k + C) % C][(c[1] + j + C) % C][(c[0] + i + C) % C]; const float a = c[0] + i + p[0] - q[0], b = c[1] + j + p[1] - q[1], e = c[2] + k + p[2] - q[2]; float r = std::sqrt(a * a + b * b + e * e);
            for (float& s : d) if (r < s) std::swap(r, s); }
        auto near1 = [](float gap, float w) { return UINT(255 * std::exp(-gap * gap / (w * w))); };
        out[(size_t(z) * n + y) * n + x] = near1(d[2] - d[0], 0.048f) | near1(d[3] - d[0], 0.085f) << 8 | near1(d[1] - d[0], 0.035f) << 16 | 0xFF000000u; } };
    std::vector<std::thread> t; for (int k = 0; k < 4; k++) t.emplace_back(slab, n * k / 4, n * (k + 1) / 4); for (auto& a : t) a.join(); return out;
}
