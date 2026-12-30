// Falling in. A free fall through the horizon, traced exactly for as long as Einstein's equations work,
// then darkness, then one guess. Purely visual: nothing on the PC moves or closes. Included after doom.h.
#pragma once

constexpr float kDiveLean = 0.30f, kDiveFrom = 24, kDivePx = 40;           // start: 24 rs away, 0.3 rad above the disk
constexpr double kLead = 1.3, kFadeIn = 0.9, kToHorizon = 18.0, kInside = 22.0, kEdge = 1.4, kUnknown = 4.0, kNested = 8.5, kBack = 1.6;
constexpr int kRooms = 3;
constexpr double kRoom = 7.0, kOverlap = 1.0, kLesson = 20.0, kGrowth = 9.0, kOpen = kLesson + kGrowth + 8.0, kTess = kOpen + kRooms * kRoom - kOverlap + kNested, kMirror = 30.0;      // before the grid: understanding 4D, drawing a hypercube, falling into it
constexpr double kNestAt = kLead + kToHorizon + kInside + kEdge + kUnknown;

struct V3 { double x, y, z; };
static double Dot(V3 a, V3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static V3 Mul(V3 a, double k) { return { a.x * k, a.y * k, a.z * k }; }
static V3 Add(V3 a, V3 b) { return { a.x + b.x, a.y + b.y, a.z + b.z }; }

struct DiveMoment { DiveConstants c; float size = 0; bool done = false; };
struct Diving { bool on = false, played = false; int mode = 0; /* 0 universes, 1 tesseract, 2 mirror */ float mx = 0, my = 0; std::vector<RECT> rects; int stage = 0, cue = 0; double t0 = 0; float base = 34; std::vector<V3> path; } diving;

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

// Every space is crossed the same way: down a lane between the blocks, then sideways through a frame in one of them.
// The frame's far side is the start of the next lane, turned so that sideways becomes forward, and up becomes sideways.
// What a flat screen sees of a cube, then what we would see of a 4D cube. Side by side they are cut at the same height.
static void LessonAt(double s, DiveConstants& c)
{
    auto pass = [&](double a, double len) { return -1.15 + 2.3 * std::clamp((s - a) / len, 0.0, 1.0); };
    double h = s < 5.4 ? pass(1.0, 4.2) : s < 11.2 ? -pass(7.4, 3.4) : pass(12.4, 6.4);
    if (s > 12.4) h += diving.mx * 0.45 * Smooth((s - 12.6) / 1.0) * (1 - Smooth((s - 17.8) / 0.8));      // your mouse pushes both through
    c.les[0] = Glide((s - 5.0) / 2.4); c.les[1] = Smooth((s - 5.4) / 1.4); c.les[2] = float(h); c.les[3] = Glide((s - 10.6) / 1.9);
    c.les2[0] = Smooth((s - 11.4) / 1.0); c.les2[1] = float(-0.35 + 0.075 * (s - 11)); c.les2[2] = std::max(0.0001f, Smooth(s / 0.9) * (1 - Smooth((s - 19.1) / 0.8)));
    c.tan = 0.7f; c.nest = -9; c.tess[0] = 1; c.tess[1] = 1 - Smooth((s - 4.8) / 1.2); c.tess[3] = Smooth((s - 5.0) / 1.5); c.fade = 1; c.dark = c.flash = 0;
}

static void HyperAt(double all, DiveConstants& c)
{   // A point is drawn out into a line, a square, a cube, and then once more, into the 4th direction (blue).
    // Only then does it turn through the 4th direction, slowly at first, and swallow you.
    const double g = all - kLesson, s0 = std::max(0.0, g - kGrowth), s = s0 - 1 + std::exp(-s0), first = Smooth((g - 7.4) / 2.6);
    const double grow[4] = { Glide((g - 0.7) / 1.3), Glide((g - 2.2) / 1.3), Glide((g - 3.7) / 1.4), Glide((g - 5.4) / 2.0) };
    for (int k = 0; k < 4; k++) c.grow[k] = float(grow[k]);
    double u = std::clamp(s0 / (kOpen - kLesson - kGrowth), 0.0, 1.15), far4 = 2.75, z = 4.6 * std::pow(1 - std::min(u, 1.0), 1.7) + 0.02, size = 3.4;
    double a[4] = { s * 0.52, s * 0.33 + 0.5 * first, 0.45 + g * 0.03 + s * 0.14 + diving.mx * 0.5, 0.30 + 0.12 * std::sin(s * 0.5) + diving.my * 0.35 };
    for (int k = 0; k < 16; k++) {
        double p[4]; for (int i = 0; i < 4; i++) p[i] = k >> i & 1 ? 2 * grow[i] - 1 : -1.;
        for (int i = 0; i < 3; i++) p[i] += (1 - grow[i]);                     // it grows from the middle of the picture
        auto spin = [&](int i, int j, double t) { double x = p[i], y = p[j]; p[i] = x * std::cos(t) - y * std::sin(t); p[j] = x * std::sin(t) + y * std::cos(t); };
        spin(2, 3, a[0]); spin(0, 3, a[1]); spin(0, 2, a[2]); spin(1, 2, a[3]);
        double w = far4 - p[3];
        c.hyp[k][0] = float(size * p[0]); c.hyp[k][1] = float(size * p[1]); c.hyp[k][2] = float(size * p[2] + z * w); c.hyp[k][3] = float(w);
    }
    c.hypOn[0] = Smooth(g / 0.6) * (1 - Smooth((all - kOpen) / 1.3)); c.hypOn[1] = float(g);
}

static void TessAt(double all, DiveConstants& c)
{
    if (all < kLesson) { LessonAt(all, c); return; }
    HyperAt(all, c); const double s = std::max(0.0, all - kOpen);
    int room = std::min(int(s / kRoom), kRooms - 1); double u = s / kRoom - room;
    // Leaving speed and arriving speed match: things are 0.28 times as big on the other side.
    double p = 0.158 * (u * u * u - 2 * u * u + u) + (3 - 2 * u) * u * u + 1.8 * (u * u * u - u * u), k = 1 - p;
    auto curve = [&](double a, double b, double d, double e) { return a * k * k * k + 3 * b * p * k * k + 3 * d * p * p * k + e * p * p * p; };
    V3 at{ curve(1.2, 1.2, 0.6, 1.6), curve(0.8, 0.8, 1.6, 1.6), curve(0, 3.2, 4.8, 4.8) };
    double wave = std::sin(3.14159265 * u), calm = wave * wave, turn = Smooth((u - 0.40) / 0.48), lift = Smooth(u / 0.62);
    auto unit = [](V3 v) { return Mul(v, 1 / std::sqrt(Dot(v, v))); };
    auto cross = [](V3 a, V3 b) { return V3{ a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x }; };
    double side = room % 2 ? 1 : -1;
    V3 f = unit({ turn + 0.30 * side * calm * (1 - turn) + diving.mx * 0.30 * calm, 0.22 * calm - diving.my * 0.22 * calm, 1 - turn });
    V3 up{ 1 - lift, lift, 0 }; up = unit(Add(up, Mul(f, -Dot(up, f)))); V3 r = cross(up, f);
    double a = side * 1.15 * calm + diving.mx * 0.5 * calm, b = 0.55 * calm * std::sin(s * 0.7) + diving.my * 0.35 * calm;
    auto into = [&](V3 v, float* o) {                                      // turned into the 4th direction
        double w = v.x * std::sin(a);                                      // only directions of space turn. Time (z) stays time
        o[0] = float(v.x * std::cos(a)); o[1] = float(v.y * std::cos(b) - w * std::sin(b)); o[2] = float(v.z); o[3] = float(v.y * std::sin(b) + w * std::cos(b));
    };
    into(r, c.rgt); into(up, c.upp); into(f, c.fwd);
    c.cam[0] = float(at.x); c.cam[1] = float(at.y); c.cam[2] = float(at.z); c.cam[3] = float(0.14 * calm * side);
    c.tess[0] = 1; c.tess[2] = float(room); c.mem[2] = 2;
    c.nest = -1.9f; c.flash = 0; c.dark = 1 - Smooth(s / 1.4); c.tan = 0.82f; c.fade = 1; c.jit[2] = float(0.0012 + 0.0032 * calm) * (1 - 0.7f * float(std::pow(1 - calm, 6)));
    c.tess[3] = 1;
}

static void PutWindows(DiveConstants& c, int w, int h)
{
    int n = 0; for (const RECT& r : diving.rects) if (n < 8) { float* o = c.rects[n++]; o[0] = r.left / float(w); o[1] = r.top / float(h); o[2] = r.right / float(w); o[3] = r.bottom / float(h); }
    c.mir2[3] = float(n);
}

static DiveMoment MirrorAt(double s, int w, int h)
{
    DiveMoment m{}; DiveConstants& c = m.c; c.tess[0] = -1; c.nest = -9;
    auto bump = [&](double a, double la, double b, double lb) { return Glide((s - a) / la) * (1 - Glide((s - b) / lb)); };
    c.fade = Smooth(s / 0.35) * (1 - Smooth((s - kMirror + 0.7) / 0.7));
    // One change at a time, and undone in the opposite order, so you can always follow how the city came to look like this.
    c.mir[0] = bump(2.6, 2.8, 24.0, 2.8);                                                     // your desktop rises into a city
    float fold = bump(7.4, 4.0, 20.8, 3.2);                                                   // its far half folds over your head
    c.mir[1] = fold > 0.02f ? 1.45f / std::pow(fold, 1.5f) : 0.f;
    c.mir3[0] = bump(12.0, 2.4, 19.4, 2.0); c.mir3[2] = bump(15.0, 2.4, 18.2, 1.8);           // one mirror, then a second
    c.mir3[1] = bump(9.5, 2.0, 20.0, 2.0);
    c.mir[2] = bump(0.4, 1.3, 3.4, 1.8) + bump(25.6, 1.2, 27.2, 1.6);
    c.mir2[2] = s < 10 ? float(std::max(0.0, s - 0.4) * 1.3) : 9.f;
    float go = bump(2.6, 3.4, 23.2, 3.6), deep = bump(7.6, 3.0, 20.6, 3.0), travel = 4 * Glide((s - 5.5) / 19);      // an even number of screens, so it ends the right way up
    c.tan = 0.7f; c.cam[2] = 0.5f / 0.7f + go * (0.10f - 0.255f * deep); c.cam[1] = travel - go * (0.62f - 0.42f * deep); c.cam[0] = (0.047f + diving.mx * 0.22f) * go;
    c.rot[0] = (0.12f * float(std::sin(s * 0.38)) - diving.mx * 0.4f) * go;
    c.rot[1] = (0.98f + 0.48f * deep - diving.my * 0.35f) * go; c.rot[2] = 0.16f * float(std::sin(s * 0.42 - 1)) * deep;
    c.mir2[0] = 6.2831853f * Glide((s - 16.6) / 5.0); c.mir2[1] = c.cam[1] + 1.1f;
    c.tess[1] = std::max(1 - Smooth((s - 0.5) / 1.2), Smooth((s - 27.4) / 1.2)); c.tess[3] = bump(2.0, 1.8, 25.8, 1.6);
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
    c.flash = Smooth((edge + 0.55) / 0.6) * float(std::exp(-std::max(0.0, edge - 0.05) * 4.5));
    c.dark = edge > 0.05 ? 1.f : 0.f;
    const double zoom = tess ? nest - (kTess - kNested) : nest, gates = tess ? kOpen + kRooms * kRoom : 0;
    if (nest > 0 && nest < gates) { TessAt(nest, c); PutWindows(c, w, h); }
    if (nest > 0 && (!tess || zoom > 0)) {
        double u = std::clamp(zoom / kNested, 0.0, 1.0);
        c.nest = float(-1.9 + 4.9 * (0.55 * u + 0.45 * u * u * (3 - 2 * u)));
        if (u > 0.85) { double k = (u - 0.85) / 0.15, u0 = 0.85, y0 = -1.9 + 4.9 * (0.55 * u0 + 0.45 * u0 * u0 * (3 - 2 * u0)); c.nest = float(y0 + (3 - y0) * (1 - (1 - k) * (1 - k))); }
        c.flash = 0; if (nest >= gates) c.dark = 0;
        if (tess) c.tess[3] = 1 - Smooth((u - 0.72) / 0.2);
    }
    c.fade *= 1 - Smooth((back - 0.9) / 0.7);
    m.size = diving.base * (1 + 0.5f * Smooth(t / kLead));
    m.done = t >= kNestAt + last + kBack;
    return m;
}

static void DiveEnded()
{
    if (!diving.on) return;
    diving.on = false; diving.rects.clear(); app.r.memFrozen = false;
    app.size = 0.2f; app.sizeSpeed = 0;
    app.r.ReleaseDive();
}

static void DiveStart(int mode)
{
    if (doom.active || app.closing) return;
    DoomStart();                                      // same rules as the End of the World: gives back a window inside, takes Esc and clicks
    if (!doom.active) return;
    diving.mode = mode; diving.mx = diving.my = 0; diving.rects.clear();
    if (mode) { WindowList list; EnumWindows(CollectWindow, reinterpret_cast<LPARAM>(&list)); diving.rects = list.rects; }
    if (mode == 1) std::erase_if(diving.rects, [](const RECT& r) { return (r.right - r.left) * 8 < app.r.width || (r.bottom - r.top) * 7 < app.r.height; });      // no slivers, no taskbar
    app.r.memFrozen = mode == 1;                      // the minute before you jumped
    diving.on = diving.played = true; diving.t0 = Now(); diving.stage = diving.cue = 0; diving.base = doom.base; diving.path.clear();
}

// Everything you hear, for one moment.
static void DiveSound(SoundControl& c, double at, const DiveMoment& m)
{
    c.pan = 0;
    if (diving.mode == 2) {
        c.presence = 0.55f * m.c.fade; c.feed = 0.4f * m.c.mir[0]; c.ruin = 0.35f * m.c.mir3[1]; c.hush = 0;
        c.organ = 0.85f * m.c.mir[0] * m.c.fade; c.space = 0.9f * m.c.mir[0]; c.chord = int(at / 4.5) + 1;
        const double cue[] = { 0.4, 7.4, 12.2, 15.2, 20.8, 27.4 };
        if (diving.stage < 6 && at > cue[diving.stage]) { if (diving.stage == 0) c.tear++; else if (diving.stage == 5) c.snap++; else c.whoosh++; if (diving.stage == 2 || diving.stage == 3) c.chirp++; diving.stage++; }
        return;
    }
    const bool tess = diving.mode == 1; const double last = tess ? kTess : kNested;
    const double in = at - kLead - kToHorizon, edge = in - kInside, nest = edge - kEdge - kUnknown;
    // A growing roar, a crack at the edge, true silence for the unknown, then the organ.
    c.presence = float(nest > 0 ? 0.42 * Smooth(nest / 3) * (1 - Smooth((nest - last) / 1.2)) : 1);
    c.feed = 0.3f + 0.7f * Smooth(in / 4) * (nest > 0 ? 0.5f : 1.f);
    c.ruin = nest > 0 ? 0.f : 0.9f * Smooth((at - 5) / 12); c.hush = edge > 0.25 && nest < 0 ? 1.f : 0.f;
    c.organ = nest > 0 ? float((tess ? 0.55 + 0.45 * Smooth((nest - kOpen) / 6) : 0.7) * Smooth(nest / 2.5) * (1 - Smooth((nest - last + 1) / 2))) : 0.f; c.space = 0.9f * c.organ;
    c.chord = nest < 0 ? 0 : tess ? (nest < kOpen ? int(nest / 4.6) : 2 + int((nest - kOpen) / kRoom)) : int(nest / 4.2) + 4;
    const double turn[] = { 1.4, 7.6, 12.9, kLesson + 0.7, kLesson + 2.2, kLesson + 3.7, kLesson + 5.4 };                // each step of the lesson has its own sound
    if (tess && diving.cue < 7 && nest > turn[diving.cue]) { if (diving.cue == 6) c.chirp++; if (diving.cue < 3 || diving.cue == 6) c.whoosh++; else c.softBeat++; diving.cue++; }
    if (diving.stage == 0 && in > 0) { diving.stage = 1; c.gulp++; c.chirp++; }
    if (diving.stage == 1 && edge > -0.05) { diving.stage = 2; c.tear++; }
    if (diving.stage == 2 && nest > (tess ? kOpen - 0.6 : 0.05)) { diving.stage = 3; c.whoosh++; c.chirp++; }
    if (tess && diving.stage >= 3 && diving.stage < 3 + kRooms && nest > kOpen + (diving.stage - 2) * kRoom - 0.25) { diving.stage++; c.whoosh++; c.chirp++; }   // every frame you pass
}

// Returns true once the fall covers the whole screen.
static bool DiveFrame(double t, DiveMoment& m)
{
    if (!diving.on || !app.haveDesktop) { m.c.fade = 0; return false; }
    double at = t - diving.t0;
    app.tx = app.r.width * 0.5f; app.ty = app.r.height * 0.5f;
    POINT mouse; if (GetCursorPos(&mouse)) {
        diving.mx += (std::clamp(mouse.x / float(app.r.width) * 2 - 1, -1.f, 1.f) - diving.mx) * 0.05f;
        diving.my += (std::clamp(mouse.y / float(app.r.height) * 2 - 1, -1.f, 1.f) - diving.my) * 0.05f;
    }
    m = DiveAt(at, app.r.width, app.r.height);
    if (m.done) { DoomStop(); m.c.fade = 0; return false; }
    const double in = at - kLead - kToHorizon; const bool covered = m.c.fade >= 1 || (diving.mode == 2 ? at > 1 : in > 0);
    if (covered) app.size = 0.2f; else if (diving.mode == 2) app.size *= 0.93f; else app.size += (m.size - app.size) * 0.12f;
    DiveSound(sound, at, m);
    return covered;
}
