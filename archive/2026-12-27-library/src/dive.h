// Falling in. A free fall through the horizon, traced exactly for as long as Einstein's equations work,
// then darkness, then one guess. Purely visual: nothing on the PC moves or closes. Included after doom.h.
#pragma once

constexpr float kDiveLean = 0.30f, kDiveFrom = 24, kDivePx = 40;           // start: 24 rs away, 0.3 rad above the disk
constexpr double kLead = 1.3, kFadeIn = 0.9, kToHorizon = 21.0, kInside = 19.0, kEdge = 1.4, kUnknown = 2.6, kNested = 8.5, kBack = 1.6, kMirror = 30.0;
constexpr double kSwallow = 12.0, kLibrary = 3.0, kLibraryLong = 37.0, kTess = kLibrary + kLibraryLong;       // the tesseract has closed around you; the library's own clock starts; how long it runs
constexpr double kNestAt = kLead + kToHorizon + kInside + kEdge + kUnknown;

struct V3 { double x, y, z; };
static double Dot(V3 a, V3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static V3 Mul(V3 a, double k) { return { a.x * k, a.y * k, a.z * k }; }
static V3 Add(V3 a, V3 b) { return { a.x + b.x, a.y + b.y, a.z + b.z }; }

struct DiveMoment { DiveConstants c; float size = 0; bool done = false; };
struct Diving { bool on = false, played = false; int mode = 0; /* 0 universes, 1 tesseract, 2 mirror */ float mx = 0, my = 0; std::vector<RECT> rects; int stage = 0, cue = 0; double tick = -9; double t0 = 0; float base = 34; std::vector<V3> path; } diving;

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

// ---- The library. Along a lane between the beams, a slow turn through the two unseen directions, then in among the threads of one room,
// up to the back of its bookcase, through the books, and to the screen on the desk: yours, now.
static void LibraryAt(double s, DiveConstants& c, int w, int h)
{
    struct Key { double t, x, y, z; }; static const Key k[] = { { 0, 1.60, 1.15, -9.6 }, { 9, 1.60, 1.15, -3.2 }, { 16, 1.58, 1.12, 2.6 }, { 21, 1.12, 0.78, 5.55 }, { 25, 0.20, 0.14, 6.45 }, { 28, 0, 0, 6.72 }, { 32, 0, 0, 7.75 }, { 36, 0, -0.02, 9.20 } };
    const int N = int(std::size(k)); const double tanEnd = 0.5, stop = 9.20 - 0.12 / tanEnd; s = std::clamp(s, 0.0, 36.0); int i = 0; while (i < N - 2 && s > k[i + 1].t) i++;
    auto val = [&](int n, int a) { return a == 0 ? k[n].x : a == 1 ? k[n].y : n == N - 1 ? stop : k[n].z; };
    auto rate = [&](int n, int a) { if (n == N - 1) return 0.; if (n == 0) return (val(1, a) - val(0, a)) / (k[1].t - k[0].t); double l = (val(n, a) - val(n - 1, a)) / (k[n].t - k[n - 1].t), r = (val(n + 1, a) - val(n, a)) / (k[n + 1].t - k[n].t); return l * r <= 0 ? 0. : 2 * l * r / (l + r); };
    double H1 = k[i + 1].t - k[i].t, u = (s - k[i].t) / H1, p[3];
    for (int a = 0; a < 3; a++) p[a] = (1 + 2 * u) * (1 - u) * (1 - u) * val(i, a) + u * (1 - u) * (1 - u) * H1 * rate(i, a) + u * u * (3 - 2 * u) * val(i + 1, a) - u * u * (1 - u) * H1 * rate(i + 1, a);
    auto unit = [](V3 v) { return Mul(v, 1 / std::sqrt(Dot(v, v))); }; auto cross = [](V3 a, V3 b) { return V3{ a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x }; };
    const double free = 1 - Smooth((s - 27) / 4), aim = Glide((s - 13) / 8), drift = 1 - aim;
    V3 at{ p[0], p[1], p[2] }, lane = unit({ -0.42 * std::sin(0.23 * s + 0.35), -0.26 + 0.20 * std::sin(0.31 * s), 1 }), goal = unit(Add({ 0, -0.02 * Smooth((s - 30) / 4), 9.21 }, Mul(at, -1)));
    if (s > 30) goal = { 0, 0, 1 };
    V3 f = unit(Add(Add(Mul(lane, drift), Mul(goal, aim)), { diving.mx * 0.42 * free, -diving.my * 0.32 * free, 0 }));
    double roll = 0.55 * std::cos(0.19 * s) * (1 - Glide((s - 8) / 12)); V3 up{ std::sin(roll), std::cos(roll), 0 }; up = unit(Add(up, Mul(f, -Dot(up, f)))); V3 r = cross(up, f);
    // the turn through the 4th direction (x with w) and through laid-out time (z with the fifth)
    const double turn = Glide((s - 4.5) / 4) * (1 - Glide((s - 13.5) / 5)), a = 0.85 * turn + diving.mx * 0.30 * free * drift, b = 0.42 * turn * std::sin((s - 4.5) * 0.42);
    auto into = [&](V3 v, float* o, float& five) { o[0] = float(v.x * std::cos(a)); o[1] = float(v.y); o[2] = float(v.z * std::cos(b)); o[3] = float(v.x * std::sin(a)); five = float(v.z * std::sin(b)); };
    into(r, c.rgt, c.five[0]); into(up, c.upp, c.five[1]); into(f, c.fwd, c.five[2]);
    c.cam[0] = float(at.x); c.cam[1] = float(at.y); c.cam[2] = float(at.z); c.cam[3] = float(0.5 * turn * std::sin(s * 0.5)); c.five[3] = float(0.4 * turn * std::sin(s * 0.37));
    c.open[0] = 0.30f * Glide((s - 28.2) / 3.4); c.open[1] = Smooth((s + 0.8) / 2); c.open[2] = Smooth((s - 33.5) / 2.2); c.open[3] = float(0.80 + (tanEnd - 0.80) * Glide((s - 27) / 8));
    c.jit[2] = float(0.0030 * (1 - Smooth((s - 27) / 4))); if (s > 34) c.jit[2] = 0;
    c.tess[3] = 1 - Smooth((s - 33.0) / 2.5); c.tess[1] = Smooth((s - 34.9) / 1.0);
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
    if (in < 1) ForceAt(s, r, in, c); else c.force[3] = 1;
    c.flash = Smooth((edge + 0.55) / 0.6) * float(std::exp(-std::max(0.0, edge - 0.05) * 4.5));
    c.dark = edge > 0.05 ? 1.f : 0.f;
    if (nest > 0) c.force[0] = c.force[1] = c.force[2] = 0;
    if (nest > 0 && tess) {
        ArriveAt(nest, c); const float bars = c.tess[3]; LibraryAt(nest - kLibrary, c, w, h); c.tess[3] = std::min(bars, c.tess[3]);
        if (nest < kSwallow) c.tess[1] = 0;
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
    if (mode == 2) { WindowList list; EnumWindows(CollectWindow, reinterpret_cast<LPARAM>(&list)); diving.rects = list.rects; }
    diving.on = diving.played = true; diving.t0 = Now(); diving.stage = diving.cue = 0; diving.tick = -9; diving.base = doom.base; diving.path.clear();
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
    const float press = m.c.force[0];
    c.feed = nest > 0 ? 0.35f : std::max(0.3f + 0.7f * press, 0.55f * Smooth(in / 6));
    c.ruin = nest > 0 ? 0.f : 0.95f * press; c.hush = edge > 0.25 && nest < 0.6 ? 1.f : 0.f;                 // the roar of the gas; past the horizon it falls away
    c.pan = nest > 0 ? 0.f : -0.35f * press;
    c.organ = nest > 0 ? float((tess ? 0.25 + 0.75 * Smooth((nest - 6) / 7) : 0.7) * Smooth(nest / 2.5) * (1 - Smooth((nest - last + 1) / 2))) : 0.f; c.space = 0.9f * c.organ;
    c.chord = nest < 0 ? 0 : tess ? int(nest / 5.2) : int(nest / 4.2) + 4;
    if (diving.stage == 0 && in > 0) { diving.stage = 1; c.gulp++; c.chirp++; }
    if (diving.stage == 1 && edge > -0.05) { diving.stage = 2; c.tear++; }
    if (!tess) { if (diving.stage == 2 && nest > 0.05) { diving.stage = 3; c.whoosh++; c.chirp++; } return; }
    struct Cue { double t; int what; };                                      // 0 snap, 1 whoosh, 2 whoosh and the real merger, 3 thud
    static const Cue cues[] = { { 1.0, 0 }, { 2.5, 0 }, { 3.4, 1 }, { 6.2, 1 }, { kSwallow - 1.6, 2 }, { kLibrary + 7.6, 1 }, { kLibrary + 20.5, 1 }, { kLibrary + 28.4, 3 }, { kLibrary + 29.6, 3 }, { kLibrary + 32.0, 1 } };
    if (diving.cue < int(std::size(cues)) && nest > cues[diving.cue].t) { const int q = cues[diving.cue++].what; if (q == 0) c.snap++; else if (q == 3) c.beat++; else { c.whoosh++; if (q == 2) c.chirp++; } }
    const double lib = nest - kLibrary - 9;                                  // a clock in the rooms, one tick every second and a quarter
    if (lib > 0 && nest < last - 2 && int(lib / 1.25) != int((lib - 0.012) / 1.25) && at - diving.tick > 0.5) { diving.tick = at; c.softBeat++; }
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
    if (diving.mode == 1 && at > kNestAt - 0.5) app.r.memFrozen = true;            // from here on the past stands still
    const double in = at - kLead - kToHorizon; const bool covered = m.c.fade >= 1 || (diving.mode == 2 ? at > 1 : in > 0);
    if (covered) app.size = 0.2f; else if (diving.mode == 2) app.size *= 0.93f; else app.size += (m.size - app.size) * 0.12f;
    DiveSound(sound, at, m);
    return covered;
}
