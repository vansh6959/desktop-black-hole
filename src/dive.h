// Falling in. A free fall through the horizon, traced exactly for as long as Einstein's equations work,
// then darkness, then one guess. Purely visual: nothing on the PC moves or closes. Included after doom.h.
#pragma once

constexpr float kDiveLean = 0.30f, kDiveFrom = 24, kDivePx = 40;           // start: 24 rs away, 0.3 rad above the disk
constexpr double kLead = 1.3, kFadeIn = 0.9, kToHorizon = 21.0, kInside = 19.0, kEdge = 1.4, kUnknown = 2.6, kNested = 8.5, kBack = 1.6, kMirror = 44.4;
constexpr double kSwallow = 12.0;                                          // the tesseract has closed around you, and the universe begins
constexpr double kNestAt = kLead + kToHorizon + kInside + kEdge + kUnknown;

struct DiveMoment { DiveConstants c; float size = 0; bool done = false; };
struct Diving { bool on = false, played = false; int mode = 0; /* 0 universes, 1 tesseract, 2 mirror */ float mx = 0, my = 0; std::vector<RECT> rects; int stage = 0, cosCue = 0, cue = 0; double tick = -9; double t0 = 0; float base = 34; std::vector<V3> path; } diving;

// Spacetime of the spinning hole at a point (Kerr-Schild): strength f, light direction l, radius r and its slope.
struct Field { double r, f; V3 l, dr; };
static Field FieldAt(V3 x, double a)
{
    double w = Dot(x, x) - a * a, r = std::sqrt(0.5 * (w + std::sqrt(w * w + 4 * a * a * x.z * x.z))), A = r * r + a * a;
    Field q; q.r = r; q.f = r * r * r / (r * r * r * r + a * a * x.z * x.z);
    q.l = { (r * x.x + a * x.y) / A, (r * x.y - a * x.x) / A, x.z / r };
    double D = r * (x.x * x.x + x.y * x.y) / (A * A) + x.z * x.z / (r * r * r);
    q.dr = { x.x / A / D, x.y / A / D, x.z / (r * r) / D };
    return q;
}

// Free fall from rest far away, with no spin of its own. Regular straight through the horizon.
struct Fall { double cov[4], con[4]; };                                    // x y z t
static Fall Falling(const Field& q)
{
    double g = std::sqrt(Dot(q.dr, q.dr)), s = std::sqrt(q.f), k = -s / (g + s), P = 1 + k * Dot(q.l, q.dr);
    V3 u = Mul(q.dr, k), v = Add(u, Mul(q.l, -q.f * P));
    return { { u.x, u.y, u.z, -1 }, { v.x, v.y, v.z, 1 + q.f * P } };
}

// The path, sampled evenly in log(r): dragged space carries the falling observer around the hole.
static const int kPath = 1200;
static double PathR(int i) { return kDiveFrom * std::pow(0.2 / kDiveFrom, double(i) / kPath); }
static void BuildPath(double a)
{
    diving.path.clear();
    double r = kDiveFrom, s = std::sin(kDiveLean), c = std::cos(kDiveLean);
    V3 x{ a * c, -r * c, r * s };                                          // the camera's place in front of your screen
    auto slope = [a](V3 p) { Field q = FieldAt(p, a); Fall u = Falling(q); V3 v{ u.con[0], u.con[1], u.con[2] }; return Mul(v, 1 / Dot(v, q.dr)); };
    for (int i = 0; i <= kPath; i++) {
        diving.path.push_back(x);
        double from = FieldAt(x, a).r, h = (PathR(i + 1) - from) / 4;
        for (int k = 0; k < 4; k++) { V3 m = Add(x, Mul(slope(x), h / 2)); x = Add(x, Mul(slope(m), h)); }
    }
}

// The falling observer's own axes, square to each other in curved spacetime.
static void Observer(double r, DiveConstants& d)
{
    const double a = app.spin;
    if (diving.path.empty()) BuildPath(a);
    double i = std::clamp(std::log(r / kDiveFrom) / std::log(0.2 / kDiveFrom) * kPath, 0.0, kPath - 0.001); int n = int(i);
    V3 x = Add(Mul(diving.path[n], 1 - (i - n)), Mul(diving.path[n + 1], i - n));
    Field q = FieldAt(x, a); Fall u = Falling(q);
    auto lower = [&](const double* v, double* o) {
        double L = v[3] + q.l.x * v[0] + q.l.y * v[1] + q.l.z * v[2];
        o[0] = v[0] + q.f * L * q.l.x; o[1] = v[1] + q.f * L * q.l.y; o[2] = v[2] + q.f * L * q.l.z; o[3] = -v[3] + q.f * L;
    };
    double len = std::sqrt(Dot(x, x)), flat = std::hypot(x.x, x.y), st = flat / len, ct = x.z / len, cp = x.x / flat, sp = x.y / flat;
    double e[4][4] = { { u.con[0], u.con[1], u.con[2], u.con[3] }, { -st * cp, -st * sp, -ct, 0 }, { -sp, cp, 0, 0 }, { -ct * cp, -ct * sp, st, 0 } };
    double low[4][4]; lower(e[0], low[0]);
    for (int k = 1; k < 4; k++) {
        for (int j = 0; j < k; j++) {
            double p = 0; for (int m = 0; m < 4; m++) p += e[k][m] * low[j][m];
            for (int m = 0; m < 4; m++) e[k][m] -= (j ? p : -p) * e[j][m];
        }
        lower(e[k], low[k]); double s = 0; for (int m = 0; m < 4; m++) s += e[k][m] * low[k][m];
        for (int m = 0; m < 4; m++) { e[k][m] /= std::sqrt(s); low[k][m] /= std::sqrt(s); }
    }
    for (int m = 0; m < 4; m++) { d.U[m] = float(low[0][m]); d.E3[m] = float(low[1][m]); d.E1[m] = float(low[2][m]); d.E2[m] = float(low[3][m]); }
    d.at[0] = float(x.x); d.at[1] = float(x.y); d.at[2] = float(x.z); d.at[3] = 0;
}

static float Glide(double x) { x = std::clamp(x, 0.0, 1.0); return float(x * x * x * (x * (x * 6 - 15) + 10)); }

// ---- What the fall does to things. Tides go as 1/r^3 (r in rs), the push of the gas and its light as its density and closeness.
static void ForceAt(double s, double r, double in, DiveConstants& c)
{
    const float press = Smooth((9.5 - r) / 6.0) * Smooth((r - 0.85) / 0.9);
    c.force[0] = press; c.force[1] = press * Smooth((8.0 - r) / 5.5); c.force[3] = Smooth((s - 1.5) / 2.5);
    // shaking, like a hull in a storm: stronger with the pressure, gone the moment the gas is gone
    const double a = 0.0055 * press * press;
    c.pitch += float(a * (std::sin(s * 61) + 0.7 * std::sin(s * 97 + 1) + 0.5 * std::sin(s * 23))); c.rot[0] += float(a * (std::sin(s * 71 + 2) + 0.6 * std::sin(s * 43))); c.rot[2] += float(a * 0.7 * std::sin(s * 53 + 4));
    // the boulder
    const double S = std::clamp(1 + 22 / (r * r * r), 1.0, 9.0), broken = Smooth((3.9 - r) / 1.7);
    const double come = Smooth((s - 4.0) / 5.0), away = Smooth((2.6 - r) / 1.6);
    c.force[2] = Smooth((s - 3.6) / 1.0) * (1 - Smooth((1.25 - r) / 0.35));
    c.rock[0] = float(-7.5 + 6.1 * come + 1.1 * away + 0.10 * std::sin(s * 0.7)); c.rock[1] = float(2.6 - 1.75 * come - 0.6 * away + 0.08 * std::sin(s * 0.9)); c.rock[2] = float(9.0 - 4.4 * come + 1.3 * away); c.rock[3] = 0.62f;
    c.rock2[0] = float(S); c.rock2[1] = float(Smooth((9.3 - r) / 5.5)); c.rock2[2] = float(broken); c.rock2[3] = float(0.35 * s * (1 - 0.6 * broken));
    (void)in;
}

// ---- The tesseract comes in through the split in your screen. Turned in 4D by two independent angles, so it keeps passing through itself.
static void ArriveAt(double all, DiveConstants& c)
{
    c.tess[0] = 1; c.nest = -9; c.flash = c.dark = 0; c.fade = 1; c.tan = 0.7f; c.tess[3] = Smooth((all - 0.2) / 1.5);
    c.slit[3] = Smooth((all - 0.8) / 1.5); c.slit[0] = 1.55f * Glide((all - 2.4) / 6.4); c.slit[1] = 0.75f * Glide((all - 2.6) / 6.0); c.slit[2] = Smooth(all / 1.2) * (1 - Smooth((all - 8.2) / 1.6));
    c.hypOn[0] = Smooth((all - 2.2) / 0.8) * (1 - Smooth((all - kSwallow + 0.1) / 0.4)); c.hypOn[1] = float(all); c.hypOn[2] = Smooth((all - kSwallow + 0.9) / 0.9); c.hypOn[3] = 1 - Smooth((all - 9.0) / 2.0);
    for (int m = 0; m < 6; m++) {
        const double s = all - 0.30 * m, u = std::clamp((s - 8.4) / (kSwallow - 8.4), 0.0, 1.0), near1 = Smooth((s - 2.0) / 5.6), life = 1 + 0.07 * std::sin(s * 2.1) + 0.04 * std::sin(s * 3.7 + 1);
        const double far4 = 2.75, z = (15.0 - 10.2 * near1) * std::pow(1 - u, 1.6) + 0.02, size = (2.6 + 0.8 * near1) * life * (1 + 1.1 * u * u);
        const double px = (1.9 * std::sin(s * 0.62 + 0.6) * (1 - near1) + 0.30 * std::sin(s * 0.8)) * (1 - u) - 0.55 * m * (1 - u) * near1, py = (0.55 * std::sin(s * 0.9)) * (1 - u) + 0.20 * m * (1 - u) * near1, pz = 0.9 * m * (1 - u);
        const double a[4] = { s * 0.62 + 0.35 * std::sin(s * 0.7), s * 0.41 + 0.5 * std::sin(s * 0.45), 0.45 + s * 0.17 + diving.mx * 0.5, 0.30 + 0.22 * std::sin(s * 0.5) + diving.my * 0.35 };
        for (int k = 0; k < 16; k++) {
            double p[4]; for (int i = 0; i < 4; i++) p[i] = k >> i & 1 ? 1 : -1;
            auto spin = [&](int i, int j, double t) { double x = p[i], y = p[j]; p[i] = x * std::cos(t) - y * std::sin(t); p[j] = x * std::sin(t) + y * std::cos(t); };
            spin(2, 3, a[0]); spin(0, 3, a[1]); spin(0, 2, a[2]); spin(1, 2, a[3]);
            const double w = far4 - p[3]; float* o = c.hyp[m * 16 + k];
            o[0] = float(size * p[0] + px * w); o[1] = float(size * p[1] + py * w); o[2] = float(size * p[2] + (z + pz) * w); o[3] = float(w);
        }
    }
    for (int m = 0; m < 6; m++) {
        const int n = m < 5 ? 32 : 16; double q[3] = {}, far2 = 0; bool behind = false;
        for (int k = 0; k < n; k++) { const float* p = c.hyp[m * 16 + k]; behind |= p[3] < 0.02f; for (int i = 0; i < 3; i++) q[i] += p[i] / p[3] / n; }
        for (int k = 0; k < n; k++) { const float* p = c.hyp[m * 16 + k]; double e = 0; for (int i = 0; i < 3; i++) e += std::pow(p[i] / p[3] - q[i], 2); far2 = std::max(far2, e); }
        for (int i = 0; i < 3; i++) c.ball[m][i] = behind ? 0.f : float(q[i]);
        c.ball[m][3] = behind ? 1e6f : float(std::sqrt(far2));
    }
}

#include "cosmos.h"
#include "ride.h"
constexpr double kTess = kSwallow + kRide;

static void PutWindows(DiveConstants& c, int w, int h)
{
    int n = 0; for (const RECT& r : diving.rects) if (n < 8) { float* o = c.rects[n++]; o[0] = r.left / float(w); o[1] = r.top / float(h); o[2] = r.right / float(w); o[3] = r.bottom / float(h); }
    c.mir2[3] = float(n);
}

// The Mirror Dimension, lived through on foot. One table says when the city hits hard: your head, your eyelids and the sound all follow it.
struct Jolt { double t; float power, blink; };
static const Jolt kJolts[] = { { 4.2, 0.9f, 1 }, { 10.7, 0.45f, 0 }, { 14.2, 0.35f, 0 }, { 17.3, 0.35f, 1 }, { 23.9, 0.6f, 0 }, { 25.1, 1.0f, 1 }, { 26.3, 0.9f, 0 }, { 27.4, 1.3f, 0 }, { 31.6, 1.2f, 1 }, { 36.2, 0.4f, 0 }, { 39.6, 0.8f, 0 } };
static double Pace(double x, double a) { return x <= 0 ? 0.0 : x < a ? x * x / (2 * a) : x - a / 2; }      // distance covered at speed 1 after easing into it for a seconds
static double WalkedTo(double s) { return -60 + 15.5 * Pace(s - 7.4, 1.4) - 5 * Pace(s - 28.0, 1) + 9 * Pace(s - 32.2, 1) - 330 * Pace(s - 39.7, 1.8); }
static double StepsAt(double s) { return 2.75 * (Pace(s - 7.4, 0.5) - Pace(s - 28.0, 0.2) + Pace(s - 32.2, 0.4) - Pace(s - 39.6, 0.2)); }
static double ClashAt(double s) { return s < 19.6 ? 0 : s < 22.9 ? 1500 + 215 * (22.9 - s) + 190 * (22.9 - s) * (22.9 - s) : s < 27.75 ? 215 * (29.877 - s) : 414 + 43 * std::exp(-(s - 27.75) * 5); }
static DiveMoment MirrorAt(double s, int w, int h)
{
    DiveMoment m{}; DiveConstants& c = m.c; c.tess[0] = -1; c.nest = -9;
    auto bump = [&](double a, double la, double b, double lb) { return Glide((s - a) / la) * (1 - Glide((s - b) / lb)); };
    c.fade = Smooth(s / 0.35) * (1 - Smooth((s - kMirror + 0.6) / 0.6));
    c.mir[0] = std::max(0.f, Smooth((s - 0.4) / 1.5) * (1 - Smooth((s - 42.6) / 1.0)));       // cracks run through your screen
    c.mir[2] = Glide((s - 1.9) / 2.3) * (1 - Glide((s - 40.4) / 2.6));                        // you fall through it, and are dragged back out
    const double y = WalkedTo(s), H = ClashAt(s); const float flip = Glide((s - 28.1) / 3.4), on = Smooth((s - 4.0) / 0.4) * (1 - Smooth((s - 39.6) / 0.5)), look = Smooth((s - 4) / 1) * (1 - Smooth((s - 39.5) / 1));
    // what the city does
    c.five[0] = bump(5.2, 3.2, 38.5, 2.5) * (1 - 0.75f * bump(20.5, 3, 30, 2)); c.five[1] = bump(8.0, 3.0, 39.0, 2.0) * (1 - 0.6f * bump(20.0, 2, 32, 2)); c.five[2] = bump(12.6, 2.6, 19.6, 2.4) + bump(32.5, 2.0, 38.6, 2.0);
    c.hyp[0][0] = 95.f * bump(10.3, 5.0, 18.6, 2.8) + 60.f * bump(32.8, 2.6, 38.8, 1.6); c.hyp[0][1] = s < 25 ? -45.f : -100.f; c.hyp[0][2] = s < 25 ? 95.f : 110.f;                                 // the street tears open beside you
    c.hyp[1][0] = float(H); c.hyp[1][1] = 137; c.hyp[1][2] = 29.877f; c.hyp[1][3] = 215;                                                                                                 // the second city
    c.rock[0] = 0.0042f * bump(12.8, 4.0, 18.2, 3.2) + 0.0016f * bump(33.0, 2.6, 38.4, 2.0); c.rock[1] = float(y + 34); c.rock[2] = s < 25 ? 46.f : float(H - 46);
    const float fold = bump(14.0, 3.6, 18.6, 2.8); c.slit[1] = fold > 0.004f ? 760.f / std::pow(fold, 1.35f) : 0.f; c.slit[0] = float(y + 250); c.slit[2] = 0.9f * bump(13.0, 3.0, 19.0, 2.6) + 0.7f * bump(32.4, 2.0, 38.4, 2.0); c.slit[3] = float(s);
    c.mir3[0] = bump(34.4, 1.3, 38.8, 1.2); c.mir3[2] = bump(35.6, 1.4, 38.4, 1.2); c.mir3[3] = 1.5708f + 0.30f * float(std::max(0.0, s - 35.6)) + diving.mx * 0.2f;
    // your body: fall, land, get up, run, stumble, be pulled off your feet, land on the other street
    double shake = 0, dip = 0; float shut = 0; for (const Jolt& j : kJolts) { const double u = s - j.t; if (u > -0.06 && j.blink > 0) shut = std::max(shut, j.blink * Smooth((u + 0.06) / 0.09) * (1 - Smooth((u - 0.06) / 0.20))); if (u <= 0 || u > 3) continue; shake += j.power * std::exp(-u * 3.2) * (std::sin(u * 41) + 0.6 * std::sin(u * 67 + 1)); dip += j.power * std::exp(-u * 3.0) * std::sin(std::min(u * 5.0, 3.14159)); }
    for (double q : { 6.1, 9.6, 12.2, 21.2, 33.6 }) shut = std::max(shut, Smooth((s - q) / 0.08) * (1 - Smooth((s - q - 0.10) / 0.16)));
    c.rock2[0] = shut * c.mir[2];
    const double step = StepsAt(s), run = std::clamp((StepsAt(s + 0.05) - StepsAt(s - 0.05)) / 0.1 / 2.75, 0.0, 1.0), beat = std::sin(step * 3.14159265), sway = std::sin(step * 3.14159265 * 0.5 * 2); (void)sway;
    const double bob = run * (0.20 * std::fabs(beat) - 0.10), lean = run * 0.014 * beat, breath = 0.035 * std::sin(s * 2.3) * on;
    const double fall = s < 4.2 ? 16.1 * (4.2 - s) * (4.2 - s) : 0, feet = 5.6 + bob + breath - 2.3 * dip * (1 - flip) * on; double z = fall > 0 ? 5.6 + std::min(fall, 170.0) : feet;
    if (flip > 0) z = feet + (H - 2 * feet) * flip + 2.3 * dip * (s > 31 ? 1 : 0) * 1.0;
    c.cam[0] = float(5.1 + 0.10 * run * std::sin(step * 3.14159265) - 0.5 * flip * (1 - flip) * 8); c.cam[1] = float(y); c.cam[2] = float(z);
    // where you look: quick glances like real eyes, not a camera gliding on rails
    auto glance = [&](double a, double b) { return double(Smooth((s - a) / 0.32) * (1 - Smooth((s - b) / 0.42))); };
    const double yaw = -0.62 * glance(5.0, 6.0) + 0.58 * glance(6.1, 7.2) - 0.46 * glance(11.1, 13.7) + 0.42 * glance(15.8, 16.5) - 0.30 * glance(22.3, 23.0) + 0.36 * glance(24.1, 24.8) - 0.40 * glance(25.4, 26.1) + 0.45 * glance(32.6, 33.3) - 0.35 * glance(33.7, 34.3);
    const double pitch = -1.05 * (1 - Glide((s - 3.7) / 0.9)) - 0.30 * glance(4.2, 4.9) + 0.20 * glance(5.0, 7.2) - 0.20 * glance(11.2, 13.4) + 0.42 * glance(14.8, 17.0) + 0.62 * glance(20.4, 23.4) + 0.55 * glance(23.9, 25.2) + 0.50 * glance(25.9, 27.8) + 0.95 * Glide((s - 27.8) / 1.1) * (1 - Glide((s - 30.2) / 1.6)) + 0.10 - 0.16 * bump(34.8, 1.2, 38.6, 1.0);
    const double drift = 0.012 * std::sin(s * 1.7) + 0.008 * std::sin(s * 2.9 + 1);
    c.rot[0] = float(yaw + drift * on + 0.010 * run * beat + 0.020 * shake) + diving.mx * 0.70f * look; c.rot[1] = float(pitch * (flip > 0.5f ? 1 : 1) - 0.20 * flip + 0.6 * drift * on + 0.007 * run * std::cos(step * 6.2831853) - 0.05 * dip + 0.026 * shake) - diving.my * 0.50f * look * (1 - 2 * flip);
    c.rot[2] = float(lean + 0.022 * shake + 0.16 * bump(13.4, 2.6, 18.0, 2.4) * std::sin((s - 13.4) * 0.9)) + 3.14159265f * flip;
    c.tan = 0.66f + 0.14f * bump(28.1, 1.4, 30.6, 1.4) + 0.12f * Smooth((s - 39.7) / 1.0);
    c.tess[1] = std::max(1 - Smooth((s - 0.4) / 1.3), Smooth((s - 42.4) / 1.3)); c.tess[3] = 0;
    PutWindows(c, w, h);
    m.size = diving.base; m.done = s >= kMirror;
    return m;
}

static DiveMoment DiveAt(double t, int w, int h)
{
    if (diving.mode == 2) return MirrorAt(t, w, h);
    const bool tess = diving.mode == 1; const double last = tess ? kTess : kNested;
    DiveMoment m{}; DiveConstants& c = m.c;
    const double rh = 0.5 * (1 + std::sqrt(1 - 4.0 * app.spin * app.spin)), ri = 1 - rh, stop = std::max(ri * 1.06, 0.24);
    double s = t - kLead, in = s - kToHorizon, edge = in - kInside, dark = edge - kEdge, nest = dark - kUnknown, back = nest - last;
    double x = std::clamp(s / kToHorizon, 0.0, 1.0);
    double r = in < 0 ? rh * std::pow(kDiveFrom / rh, 1 - std::pow(x, 1.12)) : rh * std::pow(stop / rh, std::pow(std::clamp(in / kInside, 0.0, 1.0), 1.25));
    Observer(r, c);
    c.px = kDivePx * h / 1080.f;
    c.tan = float((h * 0.5 / c.px) / (kDiveFrom + 13)) + (0.98f - 0.365f) * Smooth((x - 0.15) / 0.7);
    // Down at first. Then level, where the whole universe is squeezed into a ring around you. Then back up at the way you came, and level again.
    const float up = Glide((in - 9.5) / 4.5) * (1 - Glide((in - 16.0) / 4.0)), look = Smooth((s - 2) / 4);
    c.pitch = 1.50f * Glide((in - 1.0) / 6.0) + 1.30f * up - diving.my * 0.45f * look;
    c.rot[0] = 0.35f * float(std::sin((s - 3) * 0.21)) * Smooth((s - 3) / 5) * (1 - 0.7f * up) + diving.mx * 0.80f * look;
    c.rot[2] = 3.14159265f * up; c.rot[3] = 0.9f * float(std::pow(std::clamp(in / kInside, 0.0, 1.0), 5));
    c.rot[1] = 1 + 1.6f * Smooth((in - 9) / 5); c.glow = 0.36f - 0.22f * Smooth((x - 0.15) / 0.45);
    c.fade = Smooth(s / kFadeIn);
    if (in < 1) ForceAt(s, r, in, c); else c.force[3] = 1;
    c.flash = Smooth((edge + 0.55) / 0.6) * float(std::exp(-std::max(0.0, edge - 0.05) * 4.5));
    c.dark = edge > 0.05 ? 1.f : 0.f;
    if (nest > 0) c.force[0] = c.force[1] = c.force[2] = 0;
    if (nest > 0 && tess) {
        if (nest < kSwallow) { ArriveAt(nest, c); c.tess[1] = 0; c.open[1] = 1 - Smooth((nest - kSwallow + 0.6) / 0.6); c.open[3] = 0.7f; }
        else {
            const double u = nest - kSwallow, home = u - kSlamAt; c.tess[0] = 2; c.nest = -9; c.dark = 0; c.cos[0] = float(u); c.fade = 1; c.jit[2] = 0;
            c.flash = float(home > 0 ? std::exp(-home * 7) * 0.9 : 0.75 * Smooth((home + 0.12) / 0.12) + 0.8 * std::exp(-u * 6)); c.tess[3] = 1 - Smooth((home - 0.7) / 0.9); for (float& f : c.force) f = 0;
            if (home > 0) { c.force[0] = float(1.6 * std::exp(-home * 2.6)); c.tess[1] = Smooth((home - 1.2) / 0.9); }
        }
    }
    else if (nest > 0) {
        double u = std::clamp(nest / kNested, 0.0, 1.0);
        c.nest = float(-1.9 + 4.9 * (0.55 * u + 0.45 * u * u * (3 - 2 * u)));
        if (u > 0.85) { double k = (u - 0.85) / 0.15, u0 = 0.85, y0 = -1.9 + 4.9 * (0.55 * u0 + 0.45 * u0 * u0 * (3 - 2 * u0)); c.nest = float(y0 + (3 - y0) * (1 - (1 - k) * (1 - k))); }
        c.flash = c.dark = 0;
    }
    c.fade *= 1 - Smooth((back - 0.9) / 0.7);
    m.size = diving.base * (1 + 0.5f * Smooth(t / kLead));
    m.done = t >= kNestAt + last + kBack;
    return m;
}

static void DiveEnded()
{
    if (!diving.on) return;
    sound.LetGo(); diving.on = false; diving.rects.clear(); app.r.memFrozen = false;
    app.size = 0.2f; app.sizeSpeed = 0;
    app.r.ReleaseDive();
}

static void DiveStart(int mode)
{
    if (doom.active || app.closing) return;
    DoomStart();                                      // same rules as the End of the World: gives back a window inside, takes Esc and clicks
    if (!doom.active) return;
    diving.mode = mode; diving.mx = diving.my = 0; diving.rects.clear();
    if (mode == 2) { WindowList list; EnumWindows(CollectWindow, reinterpret_cast<LPARAM>(&list)); diving.rects = list.rects; app.r.city.Begin(); }
    diving.on = diving.played = true; diving.t0 = Now(); diving.stage = diving.cue = diving.cosCue = 0; diving.tick = -9; diving.base = doom.base; diving.path.clear();
}

// Everything you hear, for one moment.
static void DiveSound(SoundControl& c, double at, const DiveMoment& m)
{
    c.pan = 0;
    c.riser = c.breath = 0;
    if (diving.mode == 2) {
        const float there = m.c.mir[2] * m.c.fade; auto between = [&](double a, double la, double b, double lb) { return float(Smooth((at - a) / la) * (1 - Smooth((at - b) / lb))); };
        c.presence = 0.26f * m.c.fade; c.feed = 0.25f * there; c.ruin = 0.10f * m.c.slit[2] * there; c.organ = 0.30f * there * between(4, 3, 38, 3); c.space = 0.35f * there; c.chord = int(at / 7.0) + 1;
        c.hush = between(28.05, 0.25, 28.75, 0.5) * 0.85f;                                                       // for a moment, nothing: gravity has gone
        c.riser = 0.55f * between(9, 5, 17.5, 1.2) + 1.0f * between(19.4, 5, 27.3, 0.25) + 0.6f * between(33, 3, 39.4, 0.4); c.breath = between(4.5, 0.6, 39.4, 0.5) * (0.35f + 0.5f * between(8, 2, 27.8, 1) + 0.5f * between(32, 1, 39.3, 0.4));
        const int step = int(StepsAt(at)); static int lastStep = 0; if (at < 1) lastStep = 0; if (step > lastStep) c.Strike(Foley::STEP, 0.34f, step & 1 ? -0.25f : 0.25f, 0.93f + 0.06f * (step % 3)); lastStep = step;
        struct Cue { double t; int what; float power, side, pitch; };          // what you hear is what is moving at that moment, and from its side
        static const Cue cues[] = {
            { 0.45, Foley::GLASS, 0.35f, -0.4f, 1.15f }, { 1.05, Foley::GLASS, 0.30f, 0.5f, 0.95f }, { 2.0, Foley::GLASS, 0.80f, 0, 0.85f }, { 2.05, Foley::LOCK, 0.45f, 0, 0.8f }, { 4.2, Foley::LAND, 0.95f, 0, 1 },
            { 5.3, Foley::STONE, 0.42f, -0.7f, 1.05f }, { 6.4, Foley::STONE, 0.45f, 0.7f, 0.9f }, { 7.6, Foley::LOCK, 0.38f, -0.5f, 1.2f }, { 8.3, Foley::STONE, 0.50f, -0.3f, 0.78f }, { 9.4, Foley::LOCK, 0.42f, 0.6f, 1.0f }, { 9.9, Foley::STONE, 0.45f, 0.5f, 1.1f },
            { 10.6, Foley::CRUSH, 0.62f, -0.6f, 1.12f }, { 11.0, Foley::GROAN, 0.42f, -0.5f, 1 }, { 11.8, Foley::RUBBLE, 0.55f, -0.7f, 1 }, { 13.0, Foley::GROAN, 0.50f, 0.3f, 0.85f }, { 13.4, Foley::STONE, 0.55f, 0, 0.62f }, { 14.1, Foley::BRASS, 0.62f, 0, 1 }, { 14.9, Foley::LOCK, 0.55f, -0.4f, 0.8f }, { 15.7, Foley::LOCK, 0.50f, 0.5f, 0.9f }, { 16.2, Foley::STONE, 0.5f, 0.4f, 0.8f }, { 16.6, Foley::LOCK, 0.50f, -0.2f, 0.7f }, { 17.3, Foley::GROAN, 0.45f, -0.3f, 1.15f }, { 18.4, Foley::STONE, 0.5f, 0, 0.7f },
            { 19.8, Foley::GROAN, 0.48f, 0, 0.62f }, { 21.4, Foley::BRASS, 0.50f, 0, 0.89f }, { 22.4, Foley::STONE, 0.55f, 0.2f, 0.55f }, { 23.9, Foley::CRUSH, 0.60f, 0.4f, 1.1f }, { 25.1, Foley::CRUSH, 0.85f, -0.3f, 0.95f }, { 25.15, Foley::BRASS, 0.60f, 0, 1 }, { 25.8, Foley::RUBBLE, 0.65f, 0.4f, 0.9f }, { 26.3, Foley::GROAN, 0.55f, 0.3f, 0.75f }, { 26.7, Foley::GLASS, 0.50f, -0.5f, 0.9f }, { 27.4, Foley::CRUSH, 1.0f, 0, 0.82f }, { 27.45, Foley::BRASS, 0.75f, 0, 0.75f },
            { 28.1, Foley::FLIP, 0.95f, 0, 1 }, { 29.2, Foley::RUBBLE, 0.50f, -0.4f, 0.8f }, { 31.6, Foley::LAND, 1.0f, 0, 0.88f }, { 32.6, Foley::RUBBLE, 0.60f, 0.3f, 0.95f }, { 33.1, Foley::STONE, 0.55f, -0.6f, 0.8f }, { 34.4, Foley::GLASS, 0.32f, 0, 1.3f }, { 34.5, Foley::LOCK, 0.50f, 0, 0.75f }, { 35.6, Foley::LOCK, 0.55f, -0.3f, 0.65f }, { 36.2, Foley::BRASS, 0.55f, 0, 1.12f }, { 36.9, Foley::STONE, 0.5f, 0.4f, 0.7f }, { 38.0, Foley::GROAN, 0.5f, -0.2f, 0.9f },
            { 39.6, Foley::FLIP, 0.85f, 0, 1.35f }, { 39.7, Foley::CRUSH, 0.60f, 0, 0.9f }, { 41.3, Foley::GLASS, 0.45f, 0.3f, 0.7f }, { 42.9, Foley::LOCK, 0.75f, 0, 0.6f } };
        if (diving.cue < int(std::size(cues)) && at > cues[diving.cue].t) { const Cue& q = cues[diving.cue++]; c.Strike(q.what, q.power * 0.85f, q.side, q.pitch); }
        return;
    }
    const bool tess = diving.mode == 1; const double last = tess ? kTess : kNested;
    const double in = at - kLead - kToHorizon, edge = in - kInside, nest = edge - kEdge - kUnknown;
    // A growing roar, a crack at the edge, true silence for the unknown, then the organ.
    c.presence = float(nest > 0 ? 0.42 * Smooth(nest / 3) * (1 - Smooth((nest - last) / 1.2)) : 1);
    const float press = m.c.force[0];
    c.feed = nest > 0 ? 0.35f : std::max(0.3f + 0.7f * press, 0.55f * Smooth(in / 6));
    c.ruin = nest > 0 ? 0.f : 0.95f * press; c.hush = edge > 0.25 && nest < 0.6 ? 1.f : 0.f;                 // the roar of the gas; past the horizon it falls away
    c.pan = nest > 0 ? 0.f : -0.35f * press;
    c.organ = nest > 0 ? float((tess ? 0.25 + 0.75 * Smooth((nest - 6) / 7) : 0.7) * Smooth(nest / 2.5) * (1 - Smooth((nest - last + 1) / 2))) : 0.f; c.space = 0.9f * c.organ;
    c.chord = nest < 0 ? 0 : tess ? int(nest / 5.2) : int(nest / 4.2) + 4;
    if (diving.stage == 0 && in > 0) { diving.stage = 1; c.gulp++; c.chirp++; }
    if (diving.stage == 1 && edge > -0.05) { diving.stage = 2; c.tear++; }
    if (!tess) { if (diving.stage == 2 && nest > 0.05) { diving.stage = 3; c.whoosh++; c.chirp++; } return; }
    if (nest > kSwallow) { RideSound(c, nest - kSwallow); return; }
    struct Cue { double t; int what; };                                      // 0 snap, 1 whoosh, 2 whoosh and the real merger
    static const Cue cues[] = { { 1.0, 0 }, { 2.5, 0 }, { 3.4, 1 }, { 6.2, 1 }, { kSwallow - 1.6, 2 } };
    if (diving.cue < int(std::size(cues)) && nest > cues[diving.cue].t) { const int q = cues[diving.cue++].what; if (q == 0) c.snap++; else { c.whoosh++; if (q == 2) c.chirp++; } }
}

// Returns true once the fall covers the whole screen.
static bool DiveFrame(double t, DiveMoment& m)
{
    if (!diving.on || !app.haveDesktop) { m.c.fade = 0; return false; }
    double at = t - diving.t0; if (diving.mode == 1) at = RideWarp(at);
    app.tx = app.r.width * 0.5f; app.ty = app.r.height * 0.5f;
    POINT mouse; if (GetCursorPos(&mouse)) {
        diving.mx += (std::clamp(mouse.x / float(app.r.width) * 2 - 1, -1.f, 1.f) - diving.mx) * 0.05f;
        diving.my += (std::clamp(mouse.y / float(app.r.height) * 2 - 1, -1.f, 1.f) - diving.my) * 0.05f;
    }
    m = DiveAt(at, app.r.width, app.r.height);
    if (m.done) { DoomStop(); m.c.fade = 0; return false; }
    if (diving.mode == 1 && at > kNestAt - 0.5) app.r.memFrozen = true;            // from here on the past stands still
    const double in = at - kLead - kToHorizon; const bool covered = m.c.fade >= 1 || (diving.mode == 2 ? at > 1 : in > 0);
    if (covered) app.size = 0.2f; else if (diving.mode == 2) app.size *= 0.93f; else app.size += (m.size - app.size) * 0.12f;
    DiveSound(sound, at, m);
    return covered;
}
