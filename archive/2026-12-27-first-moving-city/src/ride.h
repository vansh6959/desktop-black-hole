// The yank: one unbroken flight through world after world, then dragged back the whole way into your own desktop.
// Every world is a stretch of the same path, so there is nothing to cut between: each one opens inside the one before.
enum { R_THROAT, R_FLESH, R_CRYSTAL, R_DRUM, R_SEA, R_HALLS, R_CLOUD, R_DARK, R_GALAXIES, R_PLANETS, kRideWorlds };
struct RideLeg { int world; double secs, length, gate, tilt; };
static const RideLeg kLegs[] = {
    { R_THROAT, 1.7, 110, 2.6, 1 }, { R_PLANETS, 4.6, 150, 7, 0.6 }, { R_CLOUD, 3.0, 62, 6, 0.8 }, { R_GALAXIES, 3.6, 130, 7, 1 }, { R_CRYSTAL, 3.2, 56, 2.4, 1.4 }, { R_FLESH, 2.4, 40, 2.4, 1 },
    { R_SEA, 4.2, 190, 7, 0.25 }, { R_DRUM, 4.4, 128, 7, 0.7 }, { R_THROAT, 0.7, 60, 2.6, 1 }, { R_HALLS, 2.8, 76, 2.4, 1 }, { R_DARK, 3.0, 62, 2.6, 1 },
    { R_CRYSTAL, 1.1, 30, 2.4, 1.4 }, { R_SEA, 1.0, 70, 7, 0.4 }, { R_FLESH, 0.8, 24, 2.4, 1 }, { R_DRUM, 0.9, 46, 7, 1 }, { R_HALLS, 0.7, 30, 2.4, 1 }, { R_CLOUD, 0.8, 34, 6, 1 },      // and faster
    { R_GALAXIES, 5.2, 120, 0, 0.5 } };                                                 // the last one: every light goes out
constexpr int kLegCount = int(std::size(kLegs));
constexpr double kRideOut = 1.7 + 4.6 + 3.0 + 3.6 + 3.2 + 2.4 + 4.2 + 4.4 + 0.7 + 2.8 + 3.0 + 1.1 + 1.0 + 0.8 + 0.9 + 0.7 + 0.8 + 5.2, kRideDark = 0.8, kRideYank = 3.4, kRideSettle = 2.6;
constexpr double kSlamAt = kRideOut + kRideDark + kRideYank, kRide = kSlamAt + kRideSettle;
struct RideEye { V3 at, r, u, f; double tan, z, speed; int leg; double in; };

static double RideStart(int leg) { double t = 0; for (int i = 0; i < leg; i++) t += kLegs[i].secs; return t; }
static double RideGate(int leg) { double z = 0; for (int i = 0; i < leg; i++) z += kLegs[i].length; return z; }
static V3 RideWay(double z) { return { 1.7 * std::sin(z * 0.043) + 0.8 * std::sin(z * 0.107 + 1), 1.3 * std::sin(z * 0.037 + 2) + 0.6 * std::sin(z * 0.091), z }; }
static double RideTime(double t)                    // which moment of the flight you are at: forward, a stop in the dark, then all of it backwards
{
    if (t < kRideOut) return t;
    const double x = std::clamp((t - kRideOut - kRideDark) / kRideYank, 0.0, 1.0); return kRideOut * (1 - (0.25 * x * x + 0.75 * x * x * (3 - 2 * x)));
}
static RideEye RideEyeAt(double t, double rush)
{
    RideEye e{}; t = std::clamp(t, 0.0, kRideOut - 1e-6); double from = 0, z = 0; int i = 0; while (i < kLegCount - 1 && t >= from + kLegs[i].secs) { from += kLegs[i].secs; z += kLegs[i++].length; }
    auto pace = [](int k) { k = std::clamp(k, 0, kLegCount - 1); return kLegs[k].length / kLegs[k].secs; };
    const double T = kLegs[i].secs, u = (t - from) / T, u2 = u * u, u3 = u2 * u, a = i ? 2 / (1 / pace(i - 1) + 1 / pace(i)) : pace(0), b = i < kLegCount - 1 ? 2 / (1 / pace(i) + 1 / pace(i + 1)) : pace(i) * 0.25;      // speed flows from one into the next
    e.leg = i; e.in = t - from; e.z = z + (u3 - 2 * u2 + u) * T * a + (-2 * u3 + 3 * u2) * kLegs[i].length + (u3 - u2) * T * b; e.speed = ((3 * u2 - 4 * u + 1) * T * a + (6 * u - 6 * u2) * kLegs[i].length + (3 * u2 - 2 * u) * T * b) / T;
    auto unit = [](V3 v) { return Mul(v, 1 / std::sqrt(Dot(v, v))); }; auto cross = [](V3 p, V3 q) { return V3{ p.y * q.z - p.z * q.y, p.z * q.x - p.x * q.z, p.x * q.y - p.y * q.x }; };
    const double ahead = 3 + 0.22 * e.speed; V3 at = RideWay(e.z), to = RideWay(e.z + ahead); const double tumble = std::exp(-t * 0.55), hit = 0.006 + 0.00022 * e.speed + 0.03 * std::exp(-std::fabs(e.in) * 4) * (i > 0);
    auto rattle = [&](double k) { return std::sin(t * 31 * k) * 0.5 + std::sin(t * 47.3 * k + 1) * 0.3 + std::sin(t * 73.1 * k + 2) * 0.2; };
    double tilt = kLegs[i].tilt; const double edge = 0.35; if (e.in < edge && i) tilt = kLegs[i - 1].tilt + (tilt - kLegs[i - 1].tilt) * Smooth(e.in / edge);      // (continuous through each opening)
    const double yaw = 0.24 * tilt * std::sin(t * 1.13) + 0.9 * tumble * std::sin(t * 3.1) + hit * rattle(1.0) + diving.mx * 0.45, pitch = 0.17 * tilt * std::sin(t * 0.87 + 1) + 0.6 * tumble * std::sin(t * 2.3 + 1) + hit * rattle(1.17) - diving.my * 0.35;
    const double roll = tilt * (0.55 * std::sin(t * 0.71) + 0.25 * std::sin(t * 1.9)) + 3.2 * tumble * std::sin(t * 1.3) + hit * rattle(0.83) * 1.5;
    V3 f = unit(Add(to, Mul(at, -1))), r = unit(cross({ 0, 1, 0 }, f)), up = cross(f, r); f = unit(Add(f, Add(Mul(r, yaw), Mul(up, pitch)))); r = unit(cross(up, f)); up = cross(f, r);
    e.f = f; e.r = Add(Mul(r, std::cos(roll)), Mul(up, std::sin(roll))); e.u = Add(Mul(up, std::cos(roll)), Mul(r, -std::sin(roll)));
    e.at = at; e.tan = 0.70 + 0.0035 * std::min(e.speed, 60.0) + 0.22 * rush; return e;
}
struct RideView { DiveConstants c; int world; };
// One picture needs the world you are in and, once its opening shows, the one behind it. Returns how many.
static int RideAt(double t, const DiveConstants& base, RideView out[2])
{
    if (t >= kSlamAt) return 0;
    const double now = RideTime(t), dt = 0.012, before = RideTime(std::max(0.0, t - dt)), rush = Smooth((t - kRideOut - kRideDark) / 0.8);
    const RideEye e = RideEyeAt(now, rush), was = RideEyeAt(before, rush); DiveConstants c = base; auto put = [](float* o, V3 v) { o[0] = float(v.x); o[1] = float(v.y); o[2] = float(v.z); };
    put(c.cam, e.at); put(c.rgt, e.r); put(c.upp, e.u); put(c.fwd, e.f); c.open[3] = float(e.tan); put(c.hyp[0], was.at); c.hyp[0][3] = float(was.tan); put(c.hyp[1], was.r); put(c.hyp[2], was.u); put(c.hyp[3], was.f);
    c.sun[3] = 1; c.force[2] = float(0.012 + 0.05 * rush); c.force[3] = float(0.10 + 0.25 * rush);
    const double last = RideStart(kLegCount - 1); const int n = e.leg < kLegCount - 1 ? 2 : 1;
    for (int k = 0; k < n; k++) {
        const int leg = e.leg + k; DiveConstants& d = out[k].c; d = c; out[k].world = kLegs[leg].world; const double open = k ? 0 : kLegs[leg].gate * Smooth((e.in / kLegs[leg].secs - 0.10) / 0.55);
        d.cos[0] = float(now + 20); d.cos[1] = leg == kLegCount - 1 ? float(std::clamp((now - last - 0.7) / 3.7, 0.0, 1.0)) : 0; d.cos[2] = leg < kLegCount - 1 ? float(RideGate(leg + 1)) : 1e6f; d.cos[3] = float(open);
        d.cos2[0] = float(RideGate(leg)); d.cos2[1] = float(leg); d.cos2[2] = float(k); d.cos2[3] = float(1 - (leg == kLegCount - 1 ? Smooth((now - kRideOut + 0.9) / 0.7) : 0.0));
        if (leg == 0) d.cos2[3] *= Smooth(t / 0.15);
    }
    return n;
}
static double RideWarp(double t)                    // the fall and the tesseract play faster than they were written; from the ride on, time is real
{
    double v = 0; for (double s = 0; s < t; s += 0.02) { const double h = std::min(0.02, t - s); v += h * (v >= kNestAt + kSwallow ? 1.0 : v >= kNestAt - 1.6 ? 1.75 : v < kLead ? 1.0 : 1 + 1.7 * Smooth((v - kLead) / 4)); if (v >= kNestAt + kSwallow) return v + (t - s - h); }
    return v;
}
static void RideSound(SoundControl& s, double t)
{
    const double now = RideTime(t), yank = Smooth((t - kRideOut - kRideDark) / 1.0) * (1 - Smooth((t - kSlamAt) / 0.08)), end = Smooth((t - RideStart(kLegCount - 1) - 0.8) / 3.0) * (t < kRideOut + kRideDark); const bool home = t >= kSlamAt;
    const RideEye e = RideEyeAt(now, 0); const float wind = float(home ? 0 : (0.25 + 0.012 * std::min(e.speed, 60.0)) * (1 - end));
    s.presence = home ? 0.f : float(0.8 * (1 - end) + 0.2 * yank); s.feed = float(std::max<double>(wind, yank)); s.ruin = float(std::max(0.55 * wind, yank)); s.pan = float(0.3 * e.f.x); s.hush = t > kRideOut - 0.3 && t < kRideOut + kRideDark ? 1.f : 0.f;
    s.organ = home ? 0.f : float(0.8 * (1 - end)); s.space = float(home ? 0 : 0.8 * (1 - end)); s.chord = e.leg + 1;
    static int leg; if (t < 0.3) leg = 0; if (!home && e.leg != leg) { leg = e.leg; if (t < kRideOut) { s.whoosh++; if (leg % 5 == 3) s.chirp++; } }
    static int step; if (t < 0.3) step = 0; if (step == 0 && t > 0.05) { step = 1; s.tear++; s.whoosh++; } if (step == 1 && t > kRideOut + kRideDark) { step = 2; s.tear++; s.whoosh++; } if (step == 2 && home) { step = 3; s.snap++; s.beat++; } if (step == 3 && t > kSlamAt + 0.9) { step = 4; s.beat++; } if (step == 4 && t > kSlamAt + 1.7) { step = 5; s.softBeat++; }
}

static RideFrame RidePlan(double t, const DiveConstants& base) { RideView v[2]; RideFrame f{}; f.n = RideAt(t, base, v); for (int k = 0; k < f.n; k++) { f.c[k] = v[k].c; f.world[k] = v[k].world; } return f; }
static bool RideHome(double t, DiveConstants& c)
{
    if (t < kSlamAt) return false;                  // you come out backwards through your own screen, and it settles
    const double n = t - kSlamAt; c.cos2[0] = float(1 + 7.0 * std::exp(-n * 5.2) - 0.05 * std::exp(-n * 3) * std::sin(n * 9)); if (n > 1.6) c.cos2[0] = float(1 + (c.cos2[0] - 1) * (1 - Smooth((n - 1.6) / 0.5))); c.cos2[1] = 0.4f; c.cos[3] = 1; return true;
}
