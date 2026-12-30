// Midtown Manhattan, from New York City's own open 3D model (city/midtown.bin, see city/CREDITS.txt). All in feet.
// Here: +y runs down Fifth Avenue toward the Empire State Building, +x is to the right, +z is up. The walls and roofs are real;
// ledges, tanks, lamps, cars, people and screens are added here, and what everything is made of is in city.hlsl.
#pragma once

struct V3 { double x, y, z; };
static double Dot(V3 a, V3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static V3 Mul(V3 a, double k) { return { a.x * k, a.y * k, a.z * k }; }
static V3 Add(V3 a, V3 b) { return { a.x + b.x, a.y + b.y, a.z + b.z }; }

struct CityV { float x, y, z, u, w, z0, z1; signed char n[4]; UINT info; };           // info: building, kind << 16, slab << 20, part << 28
struct CityB { float x, y, h, type, hx, hy, rnd, cut; };
enum CityKind { CK_WALL, CK_ROOF, CK_CAP, CK_GROUND, CK_MOVER, CK_LAMP, CK_SCREEN, CK_PROP, CK_CORNICE, CK_RUBBLE };
struct CityMesh { std::vector<CityV> v; std::vector<UINT> i; std::vector<CityB> b; std::vector<BYTE> ground; int gw = 0, gh = 0, screens = 0; size_t solid = 0; std::atomic<bool> done{ false }; };
constexpr float kSlab = 78, kSlabFrom = 34;                       // how tall the pieces are that slide

static float CityHash(float n) { const float s = std::sin(n * 12.9898f) * 43758.547f; return s - std::floor(s); }
static void LoadCity(std::shared_ptr<CityMesh> to)
{
    CityMesh& m = *to; HRSRC r = FindResourceW(nullptr, MAKEINTRESOURCEW(105), MAKEINTRESOURCEW(10)); if (!r) { m.done = true; return; }
    const BYTE* p = static_cast<const BYTE*>(LockResource(LoadResource(nullptr, r))); int head[8]; memcpy(head, p, 32); p += 32; if (head[0] != 0x4359594E) { m.done = true; return; }
    const int nb = head[1], nw = head[2], nv = head[3], ni = head[4]; m.gw = head[5]; m.gh = head[6];
    unsigned seed = 5; auto rnd = [&] { seed = seed * 1664525u + 1013904223u; return (seed >> 8) / 16777216.f; };
    auto X = [](short y) { return y * 0.2f + 48; }; auto Y = [](short x) { return 1700 - x * 0.2f; };
    struct FileB { short cx, cy, hx, hy; WORD h, pad; }; struct FileW { short x0, y0, x1, y1; WORD z0, z1, b, pad; }; struct FileP { short x, y; WORD z, b; };
    const FileB* fb = reinterpret_cast<const FileB*>(p); p += sizeof(FileB) * nb; const FileW* fw = reinterpret_cast<const FileW*>(p); p += sizeof(FileW) * nw; const FileP* fp = reinterpret_cast<const FileP*>(p); p += sizeof(FileP) * nv;
    const UINT* fi = reinterpret_cast<const UINT*>(p); p += 4ull * ni; const WORD* runs = reinterpret_cast<const WORD*>(p);
    for (int k = 0; k < nb; k++) {
        CityB b{}; b.x = X(fb[k].cy); b.y = Y(fb[k].cx); b.h = fb[k].h * 0.05f; b.hx = fb[k].hy * 0.2f; b.hy = fb[k].hx * 0.2f; b.rnd = rnd(); const float q = rnd();
        b.type = b.h > 1400 ? 4.f : b.h > 500 ? (q < 0.35f ? 2.f : q < 0.68f ? 3.f : 0.f) : b.h > 200 ? (q < 0.18f ? 2.f : q < 0.42f ? 3.f : q < 0.78f ? 0.f : 1.f) : (q < 0.42f ? 1.f : q < 0.88f ? 0.f : 3.f);
        b.cut = std::abs(b.x) < 430 && b.y > 120 && b.y < 3300 && b.h > 150 ? 1.f : 0.f; m.b.push_back(b);
    }
    m.v.reserve(900000); m.i.reserve(1500000);
    auto info = [](int b, int kind, int slab = 0, int part = 0) { return UINT(b) | UINT(kind) << 16 | UINT(slab) << 20 | UINT(part) << 28; };
    auto quad = [&](const V3 (&c)[4], V3 n, const float (&uw)[4][4], UINT what) {
        const UINT o = UINT(m.v.size()); for (int k = 0; k < 4; k++) m.v.push_back({ float(c[k].x), float(c[k].y), float(c[k].z), uw[k][0], uw[k][1], uw[k][2], uw[k][3], { (signed char)(n.x * 127), (signed char)(n.y * 127), (signed char)(n.z * 127), 0 }, what });
        for (UINT k : { 0u, 1u, 2u, 0u, 2u, 3u }) m.i.push_back(o + k); };
    auto flat = [&](const V3 (&c)[4], V3 n, float a, float b, float d, float e, UINT what) { const float uw[4][4] = { { a, b, d, e }, { a, b, d, e }, { a, b, d, e }, { a, b, d, e } }; quad(c, n, uw, what); };
    auto box = [&](V3 lo, V3 hi, float a, float b, float d, float e, UINT what, float taper = 0) {
        const V3 c[8] = { { lo.x, lo.y, lo.z }, { hi.x, lo.y, lo.z }, { hi.x, hi.y, lo.z }, { lo.x, hi.y, lo.z }, { lo.x + taper * 0.35, lo.y + taper, hi.z }, { hi.x - taper * 0.35, lo.y + taper, hi.z }, { hi.x - taper * 0.35, hi.y - taper, hi.z }, { lo.x + taper * 0.35, hi.y - taper, hi.z } };
        const int f[5][4] = { { 0, 1, 5, 4 }, { 1, 2, 6, 5 }, { 2, 3, 7, 6 }, { 3, 0, 4, 7 }, { 4, 5, 6, 7 } }; const V3 n[5] = { { 0, -1, 0 }, { 1, 0, 0 }, { 0, 1, 0 }, { -1, 0, 0 }, { 0, 0, 1 } };
        for (int k = 0; k < 5; k++) { const V3 q[4] = { c[f[k][0]], c[f[k][1]], c[f[k][2]], c[f[k][3]] }; flat(q, n[k], a, b, d, e, what); } };

    // ---- walls, cut into slabs where the towers will come apart, with a ledge on top of the old ones
    std::vector<V3> hung;
    for (int k = 0; k < nw; k++) {
        const FileW& f = fw[k]; const CityB& b = m.b[f.b]; const float x0 = X(f.y0), y0 = Y(f.x0), x1 = X(f.y1), y1 = Y(f.x1); const int cuts = 1 + int(std::abs(y1 - y0) / 90); float L = std::hypot(x1 - x0, y1 - y0); if (L < 0.4f) continue;
        const V3 n{ (y1 - y0) / L, -(x1 - x0) / L, 0 }; const float z0 = f.z0 * 0.05f; float z1 = f.z1 * 0.05f; const bool near1 = std::abs(x0) < 900 && y0 > -900 && y0 < 4200; const float real = z1; if (near1 && z1 - z0 > 14 && b.type != 2) z1 += 3.2f;
        float a = z0; int s = b.cut > 0 && z0 > kSlabFrom ? 1 + int((z0 - kSlabFrom) / kSlab) : 0;
        while (a < z1 - 0.01f) {
            float e = b.cut > 0 ? std::min(z1, kSlabFrom + s * kSlab) : z1; if (z1 - e < 4) e = z1;
            for (int g = 0; g < cuts; g++) {
                const float p = float(g) / cuts, q = float(g + 1) / cuts, xa = x0 + (x1 - x0) * p, ya = y0 + (y1 - y0) * p, xb = x0 + (x1 - x0) * q, yb = y0 + (y1 - y0) * q;
                const V3 c[4] = { { xa, ya, a }, { xb, yb, a }, { xb, yb, e }, { xa, ya, e } }; const float uw[4][4] = { { L * p, L, z0, z1 }, { L * q, L, z0, z1 }, { L * q, L, z0, z1 }, { L * p, L, z0, z1 } }; quad(c, n, uw, info(f.b, CK_WALL, s));
            }
            a = e; s++;
        }
        if (near1 && z1 - z0 > 22 && L > 9 && (b.type < 1.5f || b.type > 3.5f)) {
            const float t = std::min(3.0f, 1.0f + L * 0.02f), hi = z1 + 0.4f, lo = z1 - 3.4f - 1.5f * b.rnd; const int sl = b.cut > 0 && z1 > kSlabFrom ? 1 + int((real - kSlabFrom - 0.01f) / kSlab) : 0; const V3 dx{ (x1 - x0) / L * t * 0.98, (y1 - y0) / L * t * 0.98, 0 };
            const V3 A{ x0 - dx.x, y0 - dx.y, 0 }, B{ x1 + dx.x, y1 + dx.y, 0 }; auto at = [&](V3 q, double out, double z) { return V3{ q.x + n.x * out, q.y + n.y * out, z }; }; const UINT w = info(f.b, CK_CORNICE, sl);
            const float uw[4][4] = { { 0, L, z0, z1 }, { L, L, z0, z1 }, { L, L, z0, z1 }, { 0, L, z0, z1 } }; const V3 front[4] = { at(A, t, hi - 1.7), at(B, t, hi - 1.7), at(B, t, hi), at(A, t, hi) }, under[4] = { at(A, 0.1, lo), at(B, 0.1, lo), at(B, t, hi - 1.7), at(A, t, hi - 1.7) }, topq[4] = { at(A, t, hi), at(B, t, hi), at(B, 0, hi), at(A, 0, hi) };
            quad(front, n, uw, w); quad(under, { n.x * 0.6, n.y * 0.6, -0.8 }, uw, w); quad(topq, { 0, 0, 1 }, uw, w);
        }
        const float cy = (y0 + y1) * 0.5f;
        if (near1 && b.type > 0.5f && b.type < 1.5f && L > 24 && L < 130 && z0 < 6 && real > 44 && std::abs(x0) < 260 && y0 > -400 && y0 < 1250 && rnd() < 0.7f) {
            const float mx = (x0 + x1) / 2, tx = (x1 - x0) / L, ty = (y1 - y0) / L, wd = std::min(L * 0.38f, 17.f), fl = 10.6f + 1.8f * CityHash(b.rnd * 91.7f + f.b * 0.37f + 7.7f), out = 3.6f; auto at = [&](float u, float o, float z) { return V3{ mx + tx * u * wd + n.x * o, cy + ty * u * wd + n.y * o, z }; };
            for (float z = 18 + fl; z < std::min(real - 8, 150.f); z += fl) {
                const int sl = b.cut > 0 && z > kSlabFrom ? 1 + int((z - kSlabFrom) / kSlab) : 0; const UINT iron = info(f.b, CK_PROP, sl, 1), slats = info(f.b, CK_PROP, sl, 4); auto bar = [&](V3 p, V3 q, float t) { const V3 u1[4] = { p, q, { q.x, q.y, q.z + t }, { p.x, p.y, p.z + t } }, u2[4] = { p, q, { q.x + n.x * t, q.y + n.y * t, q.z }, { p.x + n.x * t, p.y + n.y * t, p.z } }; flat(u1, n, 0, 0, 0, 0, iron); flat(u2, { 0, 0, 1 }, 0, 0, 0, 0, iron); };
                const V3 deck[4] = { at(-0.5f, 0, z), at(0.5f, 0, z), at(0.5f, out, z), at(-0.5f, out, z) }; const float uv[4][4] = { { 0, 0, 0, 0 }, { wd, 0, 0, 0 }, { wd, out, 0, 0 }, { 0, out, 0, 0 } }; quad(deck, { 0, 0, 1 }, uv, slats);
                for (float h : { 0.f, 1.6f, 3.2f }) { bar(at(-0.5f, out, z + h), at(0.5f, out, z + h), 0.16f); bar(at(-0.5f, 0, z + h), at(-0.5f, out, z + h), 0.16f); bar(at(0.5f, 0, z + h), at(0.5f, out, z + h), 0.16f); }
                for (int p = 0; p <= 8; p++) { const V3 a = at(p / 8.f - 0.5f, out, z), e = at(p / 8.f - 0.5f, out, z + 3.2f); const float t = 0.05f; const V3 q[4] = { { a.x - tx * t, a.y - ty * t, a.z }, { a.x + tx * t, a.y + ty * t, a.z }, { e.x + tx * t, e.y + ty * t, e.z }, { e.x - tx * t, e.y - ty * t, e.z } }; flat(q, n, 0, 0, 0, 0, iron); }
                if (z + fl < std::min(real - 8, 150.f)) { const float d = int(z / fl) & 1 ? 1.f : -1.f; for (float o : { 1.1f, 2.7f }) bar(at(-0.36f * d, o, z), at(0.30f * d, o, z + fl), 0.45f); for (int p = 1; p < 11; p++) { const float q = p / 11.f; bar(at((-0.36f + 0.66f * q) * d, 1.1f, z + fl * q), at((-0.36f + 0.66f * q) * d, 2.7f, z + fl * q), 0.10f); } }
            }
        }                                                    // your windows, on the avenue
        if (m.screens < 14 && std::abs(n.x) > 0.95 && std::abs(x0) < 72 && L > 44 && real - z0 > 80 && z0 < 60 && cy > 130 && cy < 2300 && b.cut > 0) {
            bool free = true; for (const V3& q : hung) free &= !(std::abs(q.y - cy) < 120 && q.x * x0 > 0);
            if (free) {
                hung.push_back({ x0, cy, 0 });
                const float wd = std::min(L - 6, 74.f), hg = wd * 0.5625f, zb = std::max(z0 + 26, 40 + 34 * rnd()), out = 1.6f, mx = (x0 + x1) * 0.5f, tx = (x1 - x0) / L, ty = (y1 - y0) / L; const float zc = zb + hg < kSlabFrom + kSlab - 2 ? zb : kSlabFrom + kSlab - hg - 3;
                auto at = [&](float u, float v, float o) { return V3{ mx + tx * (u - 0.5f) * wd + n.x * o, cy + ty * (u - 0.5f) * wd + n.y * o, zc + v * hg }; }; const UINT w = info(f.b, CK_SCREEN, 1, m.screens % 8);
                const V3 face[4] = { at(0, 0, out), at(1, 0, out), at(1, 1, out), at(0, 1, out) }; const float uv[4][4] = { { 0, wd, 0, 1 }, { 1, wd, 0, 1 }, { 1, wd, 1, 1 }, { 0, wd, 1, 1 } }; quad(face, n, uv, w);
                const float g = 0.012f; const V3 e1[4] = { at(-g, -g, 0), at(1 + g, -g, 0), at(1 + g, -g, out), at(-g, -g, out) }, e2[4] = { at(-g, 1 + g, 0), at(1 + g, 1 + g, 0), at(1 + g, 1 + g, out), at(-g, 1 + g, out) }, e3[4] = { at(-g, -g, 0), at(-g, -g, out), at(-g, 1 + g, out), at(-g, 1 + g, 0) }, e4[4] = { at(1 + g, -g, 0), at(1 + g, -g, out), at(1 + g, 1 + g, out), at(1 + g, 1 + g, 0) }, bk[4] = { at(-g, -g, out - 0.3f), at(1 + g, -g, out - 0.3f), at(1 + g, 1 + g, out - 0.3f), at(-g, 1 + g, out - 0.3f) };
                const UINT fr = info(f.b, CK_PROP, 1, 1); flat(e1, { 0, 0, -1 }, 0, 0, 0, 0, fr); flat(e2, { 0, 0, 1 }, 0, 0, 0, 0, fr); flat(e3, { -tx, -ty, 0 }, 0, 0, 0, 0, fr); flat(e4, { tx, ty, 0 }, 0, 0, 0, 0, fr); flat(bk, n, 0, 0, 0, 0, fr); m.screens++;
            }
        }
    }
    // ---- the fronts along the avenue again as thousands of separate blocks, and the street as tiles: these are what moves
    for (int k = 0; k < nw; k++) {
        const FileW& f = fw[k]; const CityB& b = m.b[f.b]; const float x0 = X(f.y0), y0 = Y(f.x0), x1 = X(f.y1), y1 = Y(f.x1), L = std::hypot(x1 - x0, y1 - y0); if (L < 12) continue; const float nx = (y1 - y0) / L, z0 = f.z0 * 0.05f, top = f.z1 * 0.05f - 3;
        if (std::abs(nx) < 0.985f || std::abs(x0) > 95 || nx * x0 > 0 || y0 < -420 || y0 > 3700) continue; const float yl = std::min(y0, y1), yh = std::max(y0, y1);
        for (int cy = int(std::floor(yl / 14)); cy * 14 < yh; cy++) for (int cz = std::max(2, int(std::floor(z0 / 12))); cz * 12 < std::min(top, 330.f); cz++) {
            const float a = std::max(yl, cy * 14.f) + 0.06f, e = std::min(yh, cy * 14.f + 14) - 0.06f, lo = std::max(z0, cz * 12.f) + 0.06f, hi = std::min(top, cz * 12.f + 12) - 0.06f, mid = (a + e) / 2; if (e - a < 3 || hi - lo < 3) continue; bool taken = false; for (const V3& q : hung) taken |= std::abs(q.y - mid) < 46 && q.x * x0 > 0 && lo < 125; if (taken) continue;
            const float side = x0 > 0 ? 1.f : -1.f, xf = x0 + (x1 - x0) * (mid - y0) / (y1 - y0), xb = xf + side * 24; const int s = b.cut > 0 && lo > kSlabFrom ? 1 + int((lo - kSlabFrom) / kSlab) : 0; const UINT w = info(f.b, CK_WALL, s, 1); auto U = [&](float y) { return std::abs(y - y0); };
            const V3 fr[4] = { { xf, a, lo }, { xf, e, lo }, { xf, e, hi }, { xf, a, hi } }; const float uf[4][4] = { { U(a), L, z0, top }, { U(e), L, z0, top }, { U(e), L, z0, top }, { U(a), L, z0, top } }; quad(fr, { -side, 0, 0 }, uf, w);
            for (int q = 0; q < 2; q++) { const float y = q ? e : a; const V3 sd[4] = { { xf, y, lo }, { xb, y, lo }, { xb, y, hi }, { xf, y, hi } }; const float us[4][4] = { { 0, 24, z0, top }, { 24, 24, z0, top }, { 24, 24, z0, top }, { 0, 24, z0, top } }; quad(sd, { 0, q ? 1. : -1., 0 }, us, w); }
            for (int q = 0; q < 2; q++) { const float z = q ? hi : lo; const V3 sd[4] = { { xf, a, z }, { xb, a, z }, { xb, e, z }, { xf, e, z } }; flat(sd, { 0, 0, q ? 1. : -1. }, 0, 24, z0, z, info(f.b, q ? CK_ROOF : CK_CAP, s, 0) | 0); const UINT o = UINT(m.v.size()) - 4; for (int v = 0; v < 4; v++) m.v[o + v].info = info(f.b, CK_WALL, s, 1); }
        }
    }
    for (int gy = -40; gy < 360; gy++) for (int gx = -5; gx < 5; gx++) box({ gx * 10.2 + 0.01, gy * 10.2 + 0.01, -16 }, { gx * 10.2 + 10.19, gy * 10.2 + 10.19, 0.03 }, 0, 0, 0, 0, info(0, CK_GROUND, 0, 1));
    // ---- roofs, and the floors and ceilings you see when a tower slides apart
    for (int k = 0; k + 2 < ni; k += 3) {
        const FileP* q[3] = { &fp[fi[k]], &fp[fi[k + 1]], &fp[fi[k + 2]] }; const CityB& b = m.b[q[0]->b]; float x[3], y[3], z[3]; for (int c = 0; c < 3; c++) { x[c] = X(q[c]->y); y[c] = Y(q[c]->x); z[c] = q[c]->z * 0.05f; }
        V3 n{ (y[1] - y[0]) * (z[2] - z[0]) - (z[1] - z[0]) * (y[2] - y[0]), (z[1] - z[0]) * (x[2] - x[0]) - (x[1] - x[0]) * (z[2] - z[0]), (x[1] - x[0]) * (y[2] - y[0]) - (y[1] - y[0]) * (x[2] - x[0]) }; const double area = std::sqrt(Dot(n, n)); if (area < 0.02) continue; n = Mul(n, (n.z < 0 ? -1 : 1) / area);
        const float hi = std::max({ z[0], z[1], z[2] }), lo = std::min({ z[0], z[1], z[2] }); auto tri = [&](float zz, bool level, V3 nn, UINT w) { for (int c = 0; c < 3; c++) { m.i.push_back(UINT(m.v.size())); m.v.push_back({ x[c], y[c], level ? zz : z[c], x[c], y[c], 0, hi, { (signed char)(nn.x * 127), (signed char)(nn.y * 127), (signed char)(nn.z * 127), 0 }, w }); } };
        tri(0, false, n, info(q[0]->b, CK_ROOF, b.cut > 0 && hi > kSlabFrom ? 1 + int((hi - kSlabFrom - 0.01f) / kSlab) : 0));
        if (b.cut > 0) for (int s = 1; kSlabFrom + (s - 1) * kSlab < lo - 4; s++) { const float at = kSlabFrom + (s - 1) * kSlab; tri(at, true, { 0, 0, -1 }, info(q[0]->b, CK_CAP, s)); tri(at - 0.05f, true, { 0, 0, 1 }, info(q[0]->b, CK_CAP, s - 1)); }
        // what stands on roofs
        const float cx = (x[0] + x[1] + x[2]) / 3, cy = (y[0] + y[1] + y[2]) / 3; if (n.z > 0.99 && area > 700 && std::abs(cx) < 1000 && cy > -500 && cy < 4200 && hi > 40 && hi < 900) {
            const int sl = b.cut > 0 && hi > kSlabFrom ? 1 + int((hi - kSlabFrom - 0.01f) / kSlab) : 0; const float s = std::min(9.f, 0.10f * std::sqrt(float(area))); const UINT w = info(q[0]->b, CK_PROP, sl);
            if (b.type < 1.5f && hi < 420 && rnd() < 0.45f) {                                               // a wooden water tank on legs
                const float R = 4.6f + rnd() * 1.6f, base = hi + 9, top = base + 11; const int N = 14; const UINT t = info(q[0]->b, CK_PROP, sl, 2);
                for (int c = 0; c < 4; c++) { const float lx = cx + (c & 1 ? 3.2f : -3.2f), ly = cy + (c & 2 ? 3.2f : -3.2f); box({ lx - 0.3f, ly - 0.3f, hi }, { lx + 0.3f, ly + 0.3f, base }, 0, 0, 0, 0, info(q[0]->b, CK_PROP, sl, 1)); }
                for (int c = 0; c < N; c++) { const double a0 = 6.2831853 * c / N, a1 = 6.2831853 * (c + 1) / N, am = (a0 + a1) / 2; const V3 p0{ cx + R * std::cos(a0), cy + R * std::sin(a0), base }, p1{ cx + R * std::cos(a1), cy + R * std::sin(a1), base }; const V3 sd[4] = { p0, p1, { p1.x, p1.y, top }, { p0.x, p0.y, top } }, rf[4] = { { cx + 1.08 * (p0.x - cx), cy + 1.08 * (p0.y - cy), top }, { cx + 1.08 * (p1.x - cx), cy + 1.08 * (p1.y - cy), top }, { cx, cy, top + 5 }, { cx, cy, top + 5 } }; flat(sd, { std::cos(am), std::sin(am), 0 }, float(c), 0, 0, 0, t); flat(rf, { std::cos(am) * 0.7, std::sin(am) * 0.7, 0.7 }, float(c), 1, 0, 0, info(q[0]->b, CK_PROP, sl, 3)); }
            }
            else if (hi > 330 && rnd() < 0.5f) { const float hm = 28 + 40 * rnd(); box({ cx - 0.7f, cy - 0.7f, hi }, { cx + 0.7f, cy + 0.7f, hi + hm }, 0, 0, 0, 0, info(q[0]->b, CK_PROP, sl, 1), 0.5f); box({ cx - 0.8f, cy - 0.8f, hi + hm }, { cx + 0.8f, cy + 0.8f, hi + hm + 1.6f }, 0, 0, 0, 0, info(q[0]->b, CK_PROP, sl, 5)); }
            else if (rnd() < 0.8f) { const int c = 1 + int(rnd() * 3); for (int g = 0; g < c; g++) { const float ox = cx + (g - (c - 1) * 0.5f) * s * 1.35f, hz = 4 + rnd() * 7, wx = s * (0.35f + 0.25f * rnd()), wy = s * (0.4f + 0.4f * rnd()); box({ ox - wx, cy - wy, hi }, { ox + wx, cy + wy, hi + hz }, ox, 0, 0, 0, w); } }
        }
    }
    // ---- the ground, fine enough to bend
    for (int gy = 0; gy < 150; gy++) for (int gx = 0; gx < 40; gx++) { const float y = -1200.f + gy * 62; float a = -2000.f + gx * 100, e = a + 100; if (y > -400 && y < 3600) { if (gx == 19) e = -51; if (gx == 20) a = 51; } const V3 c[4] = { { a, y, 0 }, { e, y, 0 }, { e, y + 62, 0 }, { a, y + 62, 0 } }; flat(c, { 0, 0, 1 }, 0, 0, 0, 0, info(0, CK_GROUND)); }
    // ---- lamps
    static const float cross[] = { -663, -405, -143, 117, 377, 658, 936, 1194, 1451, 1709, 1967, 2224, 2483, 2759, 3036, 3293, 3552, 3808 };
    for (float y = -340; y < 3600; y += 104) for (int s = -1; s <= 1; s += 2) {
        float yy = y + (s > 0 ? 52.f : 0.f); bool at = false; for (float c : cross) at |= std::abs(yy - c) < 24; if (at) continue; const float x = s * 29.5f, in = -s * 8.f; const UINT w = info(0, CK_LAMP);
        box({ x - 0.55f, yy - 0.55f, 0 }, { x + 0.55f, yy + 0.55f, 3 }, 0, 0, 0, 0, w, 0.15f); box({ x - 0.24f, yy - 0.24f, 3 }, { x + 0.24f, yy + 0.24f, 27 }, 0, 0, 0, 0, w); box({ std::min(x, x + in), yy - 0.16f, 26.4f }, { std::max(x, x + in), yy + 0.16f, 26.8f }, 0, 0, 0, 0, w);
        const float hx = x + in; box({ hx - 1.3f, yy - 0.6f, 25.9f }, { hx + 1.3f, yy + 0.6f, 26.5f }, 0, 0, 0, 0, w); const V3 l[4] = { { hx - 1.1, yy - 0.5, 25.85 }, { hx + 1.1, yy - 0.5, 25.85 }, { hx + 1.1, yy + 0.5, 25.85 }, { hx - 1.1, yy + 0.5, 25.85 } }; flat(l, { 0, 0, -1 }, 0, 0, 0, 0, info(0, CK_LAMP, 0, 1));
    }
    for (float c : cross) for (int s = -1; s <= 1; s += 2) {
        const float x = s * 28.6f, y = c + 18.5f, in = -s * 15.f; const UINT w = info(0, CK_LAMP); box({ x - 0.4f, y - 0.4f, 0 }, { x + 0.4f, y + 0.4f, 19 }, 0, 0, 0, 0, w); box({ std::min(x, x + in), y - 0.2f, 18.2f }, { std::max(x, x + in), y + 0.2f, 18.7f }, 0, 0, 0, 0, w);
        for (float hx : { x + in, x + in * 0.45f }) { box({ hx - 0.6f, y - 0.5f, 14.9f }, { hx + 0.6f, y + 0.4f, 18.6f }, 0, 0, 0, 0, info(0, CK_LAMP, 0, 2)); for (int q = 0; q < 3; q++) { const float z = 17.95f - q * 1.15f; const V3 l[4] = { { hx - 0.42, y - 0.52, z - 0.42 }, { hx + 0.42, y - 0.52, z - 0.42 }, { hx + 0.42, y - 0.52, z + 0.42 }, { hx - 0.42, y - 0.52, z + 0.42 } }; const float uv[4][4] = { { -1, -1, float(q), c }, { 1, -1, float(q), c }, { 1, 1, float(q), c }, { -1, 1, float(q), c } }; quad(l, { 0, -1, 0 }, uv, info(0, CK_LAMP, 0, 3)); } }
    }
    // ---- cars, all going the way Fifth Avenue really goes; and people. They are modelled at the origin and moved while drawing
    auto car = [&](float lane, float phase, float speed, float across, int id) {
        const bool cab = rnd() < 0.36f, van = !cab && rnd() < 0.16f; const float w = 3.0f, l = van ? 10.5f : 7.8f + rnd() * 0.8f, h = van ? 8.2f : 2.95f; auto W = [&](int part) { return info(cab ? 60000 : id, CK_MOVER, 0, part); };
        // a body drawn over ribs from bumper to bumper, round in every direction, with a glass house on top
        struct Rib { float y, w, lo, hi; };
        auto skin = [&](const Rib* rib, int n, float square, int part) {
            const int K = phase > 1100 || across > 0.5f ? 8 : 16; auto pt = [&](int a, int q) { const Rib& r = rib[a]; const double t = 6.2831853 * q / K, cx = std::cos(t), cz = std::sin(t), e = 2 / square; const double px = (cx < 0 ? -1 : 1) * std::pow(std::fabs(cx), e), pz = (cz < 0 ? -1 : 1) * std::pow(std::fabs(cz), e); const double up = pz * 0.5 + 0.5; return V3{ r.w * px * (part == 1 ? 1 - 0.20 * up : 1 - 0.07 * up * up), r.y, r.lo + (r.hi - r.lo) * up }; };
            auto nrm = [&](int a, int q) { const V3 u = Add(pt(a, q + 1), Mul(pt(a, q - 1), -1)), v = Add(pt(std::min(a + 1, n - 1), q), Mul(pt(std::max(a - 1, 0), q), -1)); V3 c{ u.y * v.z - u.z * v.y, u.z * v.x - u.x * v.z, u.x * v.y - u.y * v.x }; const double len = std::sqrt(Dot(c, c)); c = len > 1e-9 ? Mul(c, -1 / len) : V3{ 0, 0, 1 }; const Rib& r = rib[a]; const V3 p = pt(a, q), o{ p.x, 0, p.z - (r.lo + r.hi) / 2 }; return Dot(c, o) < 0 ? Mul(c, -1) : c; };
            const UINT o = UINT(m.v.size()); for (int a = 0; a < n; a++) for (int q = 0; q <= K; q++) { const V3 p = pt(a, q), u = nrm(a, q); m.v.push_back({ float(p.x), float(p.y), float(p.z), lane, phase, speed, across, { (signed char)(u.x * 127), (signed char)(u.y * 127), (signed char)(u.z * 127), 0 }, W(part) }); }
            for (int a = 0; a + 1 < n; a++) for (int q = 0; q < K; q++) for (int c : { 0, 1, K + 2, 0, K + 2, K + 1 }) m.i.push_back(o + a * (K + 1) + q + c); };
        if (!van) {
            const Rib body[] = { { -l, 0.1f, 1.4f, 1.5f }, { -l + 0.02f, 2.3f, 0.95f, 2.45f }, { -l + 0.35f, 2.72f, 0.75f, 2.95f }, { -l * 0.80f, 2.92f, 0.62f, 3.12f }, { -l * 0.45f, 3.0f, 0.60f, 3.10f }, { 0, 3.0f, 0.60f, 3.05f }, { l * 0.35f, 3.0f, 0.60f, 3.0f }, { l * 0.62f, 2.94f, 0.62f, 2.82f }, { l * 0.86f, 2.75f, 0.68f, 2.55f }, { l - 0.25f, 2.35f, 0.80f, 2.2f }, { l, 1.7f, 1.0f, 1.9f }, { l + 0.02f, 0.1f, 1.4f, 1.5f } };
            const Rib house[] = { { -l * 0.80f, 2.3f, 2.6f, 2.9f }, { -l * 0.64f, 2.55f, 2.6f, 3.75f }, { -l * 0.46f, 2.62f, 2.6f, 4.45f }, { -l * 0.24f, 2.66f, 2.6f, 4.78f }, { -l * 0.02f, 2.66f, 2.6f, 4.80f }, { l * 0.12f, 2.62f, 2.6f, 4.55f }, { l * 0.27f, 2.56f, 2.6f, 3.80f }, { l * 0.42f, 2.4f, 2.6f, 2.95f } };
            skin(body, 12, 3.6f, 0); skin(house, 8, 3.2f, 1);
        } else {
            const Rib body[] = { { -l, 0.1f, 3, 3.1f }, { -l + 0.02f, 2.75f, 0.9f, 8.0f }, { -l + 0.4f, 3.0f, 0.8f, 8.3f }, { 0, 3.05f, 0.8f, 8.35f }, { l * 0.45f, 3.0f, 0.8f, 8.2f }, { l * 0.62f, 2.95f, 0.8f, 6.9f }, { l * 0.74f, 2.9f, 0.8f, 4.7f }, { l * 0.93f, 2.7f, 0.8f, 3.9f }, { l, 2.3f, 0.9f, 3.2f }, { l + 0.02f, 0.1f, 1.8f, 1.9f } };
            const Rib house[] = { { l * 0.28f, 2.3f, 4.6f, 5.0f }, { l * 0.30f, 3.12f, 4.6f, 7.4f }, { l * 0.50f, 3.08f, 4.6f, 7.5f }, { l * 0.64f, 3.0f, 4.5f, 6.75f }, { l * 0.75f, 2.7f, 4.4f, 4.8f } }; skin(body, 10, 5.0f, 0); skin(house, 5, 4.0f, 1);
        }
        for (int s = -1; s <= 1; s += 2) { box({ s * 1.85 - 0.45, l - 0.42, 1.65 }, { s * 1.85 + 0.45, l - 0.04, 2.02 }, lane, phase, speed, across, W(2)); box({ s * 1.95 - 0.50, -l - 0.03, 2.0 }, { s * 1.95 + 0.42, -l + 0.4, 2.34 }, lane, phase, speed, across, W(3)); if (s > 0) box({ -1.2, -l - 0.03, 2.12 }, { 1.2, -l + 0.4, 2.22 }, lane, phase, speed, across, W(3));
            for (int e = -1; e <= 1; e += 2) { const int N = phase > 1100 || across > 0.5f ? 6 : 14; const float R = 1.12f, cy = e * 4.85f, xi = s * 2.2f, xo = s * 3.02f; for (int q = 0; q < N; q++) { const double a0 = 6.2831853 * q / N, a1 = 6.2831853 * (q + 1) / N, am = (a0 + a1) / 2; const V3 p0{ 0, cy + R * std::cos(a0), 1.1 + R * std::sin(a0) }, p1{ 0, cy + R * std::cos(a1), 1.1 + R * std::sin(a1) }; const V3 tr[4] = { { xi, p0.y, p0.z }, { xi, p1.y, p1.z }, { xo, p1.y, p1.z }, { xo, p0.y, p0.z } }, cp[4] = { { xo, cy, 1.1 }, { xo, p0.y, p0.z }, { xo, p1.y, p1.z }, { xo, p1.y, p1.z } }; flat(tr, { 0, std::cos(am), std::sin(am) }, lane, phase, speed, across, W(4)); flat(cp, { double(s), 0, 0 }, lane, phase, speed, across, W(4)); } } }
        if (cab) box({ -0.8, -1.5, 4.70 }, { 0.8, -1.0, 5.25 }, lane, phase, speed, across, W(5)); };
    for (int k = 0; k < 190; k++) { const int lane = k % 5; const float ph = -700 + 4600 * (k + 0.75f * rnd()) / 190, sp = lane == 0 || lane == 4 ? 0.f : 13.f + lane * 2.2f; if ((lane == 1 || lane == 2) && ph + sp * 9 < 150 && ph + sp * 19 > -90) continue; car(-20.5f + lane * 10.2f, ph, sp, 0, 100 + k); }
    for (int k = 0; k < 90; k++) car(cross[3 + k % 13] + (k % 2 ? 6.f : -6.f), -1400 + 2800 * rnd(), k % 3 ? 11.f + 3 * rnd() : 0.f, 1, 400 + k);
    struct Hoop { double x, y, z, a, b; };
    auto tube = [&](std::initializer_list<Hoop> rings, int N, const float (&d)[4], UINT what) {
        const std::vector<Hoop> r(rings); const UINT o = UINT(m.v.size()); const int R = int(r.size());
        for (int k = 0; k < R; k++) for (int q = 0; q <= N; q++) { const double t = 6.2831853 * q / N, cx = std::cos(t), sx = std::sin(t); const Hoop& e = r[std::min(k + 1, R - 1)], &f = r[std::max(k - 1, 0)]; const double dz = e.z - f.z, da = (e.a + e.b - f.a - f.b) / 2; V3 u{ cx * r[k].b, sx * r[k].a, 0 }; const double l = std::max(std::hypot(u.x, u.y), 1e-6); u = { u.x / l * dz, u.y / l * dz, -da }; const double g = std::max(std::sqrt(Dot(u, u)), 1e-6); u = Mul(u, 1 / g);
            m.v.push_back({ float(r[k].x + r[k].a * cx), float(r[k].y + r[k].b * sx), float(r[k].z), d[0], d[1], d[2], d[3], { (signed char)(u.x * 127), (signed char)(u.y * 127), (signed char)(u.z * 127), 0 }, what }); }
        for (int k = 0; k + 1 < R; k++) for (int q = 0; q < N; q++) for (int c : { 0, 1, N + 2, 0, N + 2, N + 1 }) m.i.push_back(o + k * (N + 1) + q + c); };
    for (int k = 0; k < 430; k++) {
        const float side = k & 1 ? 1.f : -1.f; const float d[4] = { side * (32 + 14 * rnd()), -420 + 1560 * rnd(), (rnd() < 0.5f ? 1 : -1) * (3.4f + 1.8f * rnd()), 0 }; const double w = 0.88 + 0.24 * rnd(), coat = rnd() < 0.45f ? 1.5 : 2.4; const UINT body = info(1000 + k, CK_MOVER, 0, 6), head = info(1000 + k, CK_MOVER, 0, 7);
        for (int s = -1; s <= 1; s += 2) { const double x = s * 0.24 * w; tube({ { x, 0.12, 0, 0.15, 0.40 }, { x, 0.12, 0.16, 0.17, 0.43 }, { x, 0.02, 0.33, 0.14, 0.24 }, { x, 0, 0.5, 0.13, 0.16 }, { x, 0, 1.4, 0.18 * w, 0.21 }, { x, 0, 2.7, 0.27 * w, 0.30 } }, 7, d, body);
            const double a = s * 0.76 * w; tube({ { a * 0.92, 0, 4.72, 0.05, 0.08 }, { a, 0, 4.62, 0.16, 0.19 }, { a * 1.05, 0, 3.7, 0.14, 0.16 }, { a * 1.07, 0.05, 2.72, 0.11, 0.13 }, { a * 1.07, 0.06, 2.6, 0.08, 0.11 }, { a * 1.07, 0.08, 2.32, 0.07, 0.13 }, { a * 1.07, 0.08, 2.24, 0.01, 0.02 } }, 6, d, body); }
        tube({ { 0, 0, coat, 0.60 * w, 0.42 }, { 0, 0, 2.9, 0.56 * w, 0.40 }, { 0, 0, 3.45, 0.50 * w, 0.35 }, { 0, 0.02, 4.1, 0.62 * w, 0.42 }, { 0, 0, 4.5, 0.70 * w, 0.37 }, { 0, 0, 4.72, 0.52 * w, 0.29 }, { 0, 0, 4.86, 0.24, 0.23 }, { 0, 0, 5.02, 0.19, 0.20 } }, 10, d, body);
        tube({ { 0, 0.02, 4.95, 0.15, 0.17 }, { 0, 0.07, 5.05, 0.21, 0.27 }, { 0, 0.05, 5.22, 0.27, 0.35 }, { 0, 0.02, 5.45, 0.30, 0.38 }, { 0, 0, 5.65, 0.27, 0.34 }, { 0, -0.02, 5.80, 0.16, 0.20 }, { 0, -0.02, 5.85, 0.01, 0.01 } }, 10, d, head);
    }
    // ---- awnings over the shops, and what stands on a pavement: bare trees with small lights, bins, hydrants, post boxes
    for (int k = 0; k < nw; k++) {
        const FileW& f = fw[k]; const CityB& b = m.b[f.b]; const float x0 = X(f.y0), y0 = Y(f.x0), x1 = X(f.y1), y1 = Y(f.x1), L = std::hypot(x1 - x0, y1 - y0); if (L < 14 || f.z0 * 0.05f > 6 || std::abs(x0) > 95 || y0 < -420 || y0 > 3700) continue; const float nx = (y1 - y0) / L, ny = -(x1 - x0) / L; if (std::abs(nx) < 0.985f || nx * x0 > 0) continue;
        const float seed = b.rnd * 91.7f + f.b * 0.37f, bay = L / std::max(1.f, std::round(L / (17 + 9 * CityHash(seed)))); const int n = int(L / bay + 0.5f);
        for (int s = 0; s < n; s++) { const float r = CityHash(seed + s * 5.3f); if (CityHash(r * 37.1f) > 0.55f) continue; auto at = [&](float u, float o, float z) { return V3{ x0 + (x1 - x0) * u / L + nx * o, y0 + (y1 - y0) * u / L + ny * o, z }; }; const float a = s * bay + 1.6f, e = (s + 1) * bay - 1.6f, o = 3.6f + 1.4f * r, lo = 9.1f; const UINT w = info(f.b, CK_PROP, 0, 6);
            const V3 top[4] = { at(a, 0.1f, 12), at(e, 0.1f, 12), at(e, o, lo), at(a, o, lo) }, val[4] = { at(a, o, lo), at(e, o, lo), at(e, o, lo - 0.9f), at(a, o, lo - 0.9f) }, s1[4] = { at(a, 0.1f, 12), at(a, o, lo), at(a, 0.1f, lo), at(a, 0.1f, lo) }, s2[4] = { at(e, 0.1f, 12), at(e, o, lo), at(e, 0.1f, lo), at(e, 0.1f, lo) }; const float uv[4][4] = { { a, r * 50, 0, 0 }, { e, r * 50, 0, 0 }, { e, r * 50, 0, 0 }, { a, r * 50, 0, 0 } };
            quad(top, { nx * 0.62, ny * 0.62, 0.78 }, uv, w); quad(val, { nx, ny, 0 }, uv, w); quad(s1, { 0, -1, 0 }, uv, w); quad(s2, { 0, 1, 0 }, uv, w); }
    }
    auto nearCross = [&](float y, float d) { for (float c : cross) if (std::abs(y - c) < d) return true; return false; };
    for (float y = -300; y < 1500; y += 52) for (int s = -1; s <= 1; s += 2) {
        const float yy = y + (s > 0 ? 13.f : 39.f) + 8 * rnd(), x = s * 31.5f; if (nearCross(yy, 34)) continue; const float pick = rnd();
        if (pick < 0.52f) {
            const float d[4] = { x, yy, 0, 0 }; const UINT bark = info(0, CK_LAMP, 0, 5), bulb = info(0, CK_LAMP, 0, 4); struct Limb { V3 at, dir; double len, r; int lvl; }; std::vector<Limb> todo{ { { x, yy, 0 }, { 0.03 * (rnd() - 0.5), 0.05 * (rnd() - 0.5), 1 }, 8 + 2.0 * rnd(), 0.42, 0 } };
            while (!todo.empty()) {
                Limb l = todo.back(); todo.pop_back(); const double g = std::sqrt(Dot(l.dir, l.dir)); l.dir = Mul(l.dir, 1 / g); const V3 end = Add(l.at, Mul(l.dir, l.len)), side = std::abs(l.dir.z) > 0.9 ? V3{ 1, 0, 0 } : V3{ 0, 0, 1 }; V3 u{ l.dir.y * side.z - l.dir.z * side.y, l.dir.z * side.x - l.dir.x * side.z, l.dir.x * side.y - l.dir.y * side.x }; u = Mul(u, 1 / std::sqrt(Dot(u, u))); const V3 w{ l.dir.y * u.z - l.dir.z * u.y, l.dir.z * u.x - l.dir.x * u.z, l.dir.x * u.y - l.dir.y * u.x };
                const int N = l.lvl == 0 ? 8 : l.lvl < 3 ? 5 : 3; const UINT o = UINT(m.v.size()); for (int k = 0; k < 2; k++) for (int q = 0; q <= N; q++) { const double t = 6.2831853 * q / N; const V3 n = Add(Mul(u, std::cos(t)), Mul(w, std::sin(t))), p = Add(k ? end : l.at, Mul(n, l.r * (k ? 0.66 : l.lvl ? 1 : 1.25))); m.v.push_back({ float(p.x), float(p.y), float(p.z), d[0], d[1], 0, 0, { (signed char)(n.x * 127), (signed char)(n.y * 127), (signed char)(n.z * 127), 0 }, bark }); }
                for (int q = 0; q < N; q++) for (int c : { 0, 1, N + 2, 0, N + 2, N + 1 }) m.i.push_back(o + q + c);
                if (l.lvl >= 1) for (int q = 0; q < 3; q++) { const V3 p = Add(l.at, Mul(l.dir, l.len * (q + rnd()) / 3)); const double z = 0.055; box({ p.x - z, p.y - z, p.z - z }, { p.x + z, p.y + z, p.z + z }, d[0], d[1], 0, 0, bulb); }
                if (l.lvl < 4) { const int n = l.lvl == 0 ? 4 : l.lvl == 3 ? 2 : 3; for (int q = 0; q < n; q++) { const double t = 6.2831853 * (q + 0.7 * rnd()) / n, open = 0.42 + 0.30 * rnd(); V3 dir = Add(l.dir, Add(Mul(u, std::cos(t) * open), Mul(w, std::sin(t) * open))); dir.z += 0.10; todo.push_back({ Add(l.at, Mul(l.dir, l.len * (q == 0 ? 1.0 : 0.72 + 0.28 * rnd()))), dir, l.len * (l.lvl == 0 ? 0.52 : 0.70) * (0.8 + 0.4 * rnd()), l.r * 0.58, l.lvl + 1 }); } }
            }
            box({ x - 2.3, yy - 2.3, 0.05 }, { x + 2.3, yy + 2.3, 0.22 }, d[0], d[1], 3, 0, info(0, CK_LAMP, 0, 6));
        }
        else if (pick < 0.70f) { const float d[4] = { x, yy, 0, 0 }; tube({ { x, yy, 0.05, 0.95, 0.95 }, { x, yy, 0.2, 1.0, 1.0 }, { x, yy, 3.1, 1.2, 1.2 }, { x, yy, 3.25, 1.32, 1.32 }, { x, yy, 3.4, 1.15, 1.15 }, { x, yy, 3.3, 0.02, 0.02 } }, 14, d, info(0, CK_LAMP, 0, 6)); }
        else if (pick < 0.84f) { const float d[4] = { x, yy, 1, 0 }; const UINT w = info(0, CK_LAMP, 0, 6); tube({ { x, yy, 0.05, 0.62, 0.62 }, { x, yy, 0.25, 0.60, 0.60 }, { x, yy, 0.3, 0.40, 0.40 }, { x, yy, 1.7, 0.40, 0.40 }, { x, yy, 1.75, 0.52, 0.52 }, { x, yy, 1.95, 0.50, 0.50 }, { x, yy, 2.3, 0.34, 0.34 }, { x, yy, 2.5, 0.14, 0.14 }, { x, yy, 2.6, 0.01, 0.01 } }, 12, d, w); box({ x - 0.75, yy - 0.2, 1.2 }, { x + 0.75, yy + 0.2, 1.6 }, d[0], d[1], 1, 0, w); box({ x - 0.22, yy - 0.7, 1.15 }, { x + 0.22, yy + 0.7, 1.65 }, d[0], d[1], 1, 0, w); }
        else { const float d[4] = { x, yy, 2, 0 }; const UINT w = info(0, CK_LAMP, 0, 6); box({ x - 1.0, yy - 0.9, 0.5 }, { x + 1.0, yy + 0.9, 3.7 }, d[0], d[1], 2, 0, w); box({ x - 1.0, yy - 0.9, 3.7 }, { x + 1.0, yy + 0.9, 4.4 }, d[0], d[1], 2, 0, w, 0.5f); for (int q = 0; q < 4; q++) { const double px = x + (q & 1 ? 0.8 : -0.8), py = yy + (q & 2 ? 0.7 : -0.7); box({ px - 0.12, py - 0.12, 0 }, { px + 0.12, py + 0.12, 0.5 }, d[0], d[1], 2, 0, w); } }
    }
    // ---- what breaks off when the second city hits: it starts on the fronts of the towers, from their tops down
    for (int k = 0; k < 7000; k++) {
        const float s = k + 0.5f, side = k & 1 ? 1.f : -1.f, x = side * (50 + 26 * rnd()), y = -200 + 1500 * rnd(), z = 55 + 560 * std::pow(rnd(), 1.5f), big = 0.35f + 5.5f * std::pow(rnd(), 5.f); const bool pane = [&] { const float w = s * 7.31f - std::floor(s * 7.31f); return w > 0.72f && w < 0.88f; }(); const V3 e{ big * (0.5 + rnd()), big * (0.5 + rnd()), pane ? 0.05 : big * (0.3 + 0.7 * rnd()) };
        V3 c[8]; for (int q = 0; q < 8; q++) c[q] = { (q & 1 ? 1 : -1) * e.x * (0.55 + 0.6 * rnd()), (q & 2 ? 1 : -1) * e.y * (0.55 + 0.6 * rnd()), (q & 4 ? 1 : -1) * e.z * (pane ? 1 : 0.55 + 0.6 * rnd()) };
        const int f[6][4] = { { 0, 1, 3, 2 }, { 4, 5, 7, 6 }, { 0, 1, 5, 4 }, { 2, 3, 7, 6 }, { 0, 2, 6, 4 }, { 1, 3, 7, 5 } }; for (auto& t : f) { const V3 q[4] = { c[t[0]], c[t[1]], c[t[2]], c[t[3]] }; const V3 a = Add(q[1], Mul(q[0], -1)), d = Add(q[2], Mul(q[0], -1)); V3 n{ a.y * d.z - a.z * d.y, a.z * d.x - a.x * d.z, a.x * d.y - a.y * d.x }; n = Mul(n, (Dot(n, Add(q[0], q[2])) < 0 ? -1 : 1) / std::max(std::sqrt(Dot(n, n)), 1e-6)); flat(q, n, x, y, z, s, info(0, CK_RUBBLE)); }
    }
    m.ground.resize(size_t(m.gw) * m.gh); size_t o = 0; for (int k = 0; k < head[7]; k++) { const int n = runs[k] & 0x3FFF; const BYTE v = BYTE((runs[k] >> 14) * 100); for (int c = 0; c < n && o < m.ground.size(); c++) m.ground[o++] = v; }
    // what casts a shadow worth seeing goes first
    std::vector<UINT> rest; size_t to1 = 0; for (size_t t = 0; t + 2 < m.i.size(); t += 3) { const UINT w = m.v[m.i[t]].info, kind = w >> 16 & 15, part = w >> 28 & 7; const bool light = (kind == CK_MOVER && part >= 6) || kind == CK_RUBBLE || (kind == CK_LAMP && part >= 4) || kind == CK_CAP || (kind == CK_PROP && (part == 1 || part == 4)); for (int c = 0; c < 3; c++) { if (light) rest.push_back(m.i[t + c]); else m.i[to1++] = m.i[t + c]; } }
    m.i.resize(to1); m.solid = to1; m.i.insert(m.i.end(), rest.begin(), rest.end());
    m.done = true;
}

struct CityConstants { float eye[4], rt[4], up[4], fw[4], eye0[4], rt0[4], up0[4], fw0[4], bend[4], bend0[4], sunU[4], sunV[4], sunW[4], sunO[4], pix[4], more[4], win[8][4], winN[4], live[4], live0[4], twist[4], twist0[4], rift[4], rift0[4], clash[4], clash0[4]; };
constexpr int kShadeW = 6144, kShadeH = 2560;

// Everything the city needs on the graphics card. Made the first time the Mirror Dimension opens.
struct CityGpu {
    template <class T> using Ptr = Microsoft::WRL::ComPtr<T>;
    std::shared_ptr<CityMesh> mesh; bool ready = false; UINT count = 0, solid = 0; int w = 0, h = 0, now = 0; double last = -1; CityConstants c{};
    Ptr<ID3D11Buffer> vb, ib, build, cb; Ptr<ID3D11ShaderResourceView> buildV, ground, shade, words, depthV; Ptr<ID3D11DepthStencilView> depth, shadeD; Ptr<ID3D11InputLayout> layout; Ptr<ID3D11VertexShader> vs, vsShade; Ptr<ID3D11PixelShader> ps, light, join, blur;
    Ptr<ID3D11SamplerState> cmp; Ptr<ID3D11DepthStencilState> ds, dsShade; Ptr<ID3D11RasterizerState> rsShade; Ptr<ID3D11RenderTargetView> g[4], litR, sum[2]; Ptr<ID3D11ShaderResourceView> gv[4], litV, sumV[2];
    static void Must(HRESULT hr, const char* what) { if (FAILED(hr)) throw std::runtime_error(std::string("city: ") + what); }

    void Begin() { if (!mesh && !ready) { mesh = std::make_shared<CityMesh>(); std::thread(LoadCity, mesh).detach(); } }
    // Signs over the shops: plain words, drawn with Windows' own fonts
    static std::vector<BYTE> Words()
    {
        static const wchar_t* text[16] = { L"HOTEL", L"BOOKS", L"DELI", L"FLOWERS", L"JAZZ CLUB", L"PIZZA", L"BAKERY", L"PHARMACY", L"THEATRE", L"COFFEE", L"RECORDS", L"DINER", L"TAILOR", L"NOODLES", L"CAMERAS", L"BARBER" }; static const wchar_t* face[4] = { L"Impact", L"Georgia", L"Segoe UI", L"Arial Black" };
        const int W = 512, H = 1024; BITMAPINFO bi{}; bi.bmiHeader = { sizeof(BITMAPINFOHEADER), W, -H, 1, 32, BI_RGB }; void* bits = nullptr; HDC dc = CreateCompatibleDC(nullptr); HBITMAP bm = CreateDIBSection(dc, &bi, DIB_RGB_COLORS, &bits, nullptr, 0); HGDIOBJ was = SelectObject(dc, bm); SetTextColor(dc, RGB(255, 255, 255)); SetBkMode(dc, TRANSPARENT);
        for (int k = 0; k < 16; k++) { HFONT f = CreateFontW(-46, 0, 0, 0, FW_BOLD, k % 4 == 1, 0, 0, DEFAULT_CHARSET, 0, 0, ANTIALIASED_QUALITY, 0, face[k % 4]); HGDIOBJ o = SelectObject(dc, f); RECT r{ 4, k * 64, W - 4, k * 64 + 64 }; DrawTextW(dc, text[k], -1, &r, DT_CENTER | DT_VCENTER | DT_SINGLELINE | DT_NOPREFIX); SelectObject(dc, o); DeleteObject(f); }
        GdiFlush(); std::vector<BYTE> out(W * H); for (int k = 0; k < W * H; k++) out[k] = static_cast<BYTE*>(bits)[k * 4 + 1]; SelectObject(dc, was); DeleteObject(bm); DeleteDC(dc); return out;
    }
    bool Ready(ID3D11Device* dev, ID3D11DeviceContext* ctx, const void* vsCode, size_t vsSize)
    {
        if (ready) return true; Begin(); if (!mesh->done || mesh->i.empty()) return false; CityMesh& m = *mesh; count = UINT(m.i.size()); solid = UINT(m.solid);
        auto buffer = [&](const void* p, size_t bytes, UINT bind, Ptr<ID3D11Buffer>& to, UINT misc = 0, UINT stride = 0) { CD3D11_BUFFER_DESC d(UINT(bytes), bind, D3D11_USAGE_IMMUTABLE, 0, misc, stride); D3D11_SUBRESOURCE_DATA s{ p, 0, 0 }; Must(dev->CreateBuffer(&d, &s, &to), "buffer"); };
        buffer(m.v.data(), m.v.size() * sizeof(CityV), D3D11_BIND_VERTEX_BUFFER, vb); buffer(m.i.data(), m.i.size() * 4, D3D11_BIND_INDEX_BUFFER, ib); buffer(m.b.data(), m.b.size() * sizeof(CityB), D3D11_BIND_SHADER_RESOURCE, build, D3D11_RESOURCE_MISC_BUFFER_STRUCTURED, sizeof(CityB));
        Must(dev->CreateShaderResourceView(build.Get(), nullptr, &buildV), "buildings"); CD3D11_BUFFER_DESC cd(sizeof(CityConstants), D3D11_BIND_CONSTANT_BUFFER); Must(dev->CreateBuffer(&cd, nullptr, &cb), "constants");
        auto picture = [&](const BYTE* p, int w, int h, Ptr<ID3D11ShaderResourceView>& to) { CD3D11_TEXTURE2D_DESC d(DXGI_FORMAT_R8_UNORM, w, h, 1, 0, D3D11_BIND_SHADER_RESOURCE | D3D11_BIND_RENDER_TARGET, D3D11_USAGE_DEFAULT, 0, 1, 0, D3D11_RESOURCE_MISC_GENERATE_MIPS); Ptr<ID3D11Texture2D> t; Must(dev->CreateTexture2D(&d, nullptr, &t), "picture"); ctx->UpdateSubresource(t.Get(), 0, nullptr, p, w, 0); Must(dev->CreateShaderResourceView(t.Get(), nullptr, &to), "picture view"); ctx->GenerateMips(to.Get()); };
        picture(m.ground.data(), m.gw, m.gh, ground); picture(Words().data(), 512, 1024, words);
        const D3D11_INPUT_ELEMENT_DESC el[] = { { "PLACE", 0, DXGI_FORMAT_R32G32B32_FLOAT, 0, 0, D3D11_INPUT_PER_VERTEX_DATA, 0 }, { "DATA", 0, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, 12, D3D11_INPUT_PER_VERTEX_DATA, 0 }, { "NORMAL", 0, DXGI_FORMAT_R8G8B8A8_SNORM, 0, 28, D3D11_INPUT_PER_VERTEX_DATA, 0 }, { "INFO", 0, DXGI_FORMAT_R32_UINT, 0, 32, D3D11_INPUT_PER_VERTEX_DATA, 0 } };
        Must(dev->CreateInputLayout(el, 4, vsCode, vsSize, &layout), "layout");
        CD3D11_TEXTURE2D_DESC sd(DXGI_FORMAT_R32_TYPELESS, kShadeW, kShadeH, 1, 1, D3D11_BIND_DEPTH_STENCIL | D3D11_BIND_SHADER_RESOURCE); Ptr<ID3D11Texture2D> st; Must(dev->CreateTexture2D(&sd, nullptr, &st), "shadow map"); CD3D11_DEPTH_STENCIL_VIEW_DESC dv(D3D11_DSV_DIMENSION_TEXTURE2D, DXGI_FORMAT_D32_FLOAT); CD3D11_SHADER_RESOURCE_VIEW_DESC sv(D3D11_SRV_DIMENSION_TEXTURE2D, DXGI_FORMAT_R32_FLOAT);
        Must(dev->CreateDepthStencilView(st.Get(), &dv, &shadeD), "shadow map"); Must(dev->CreateShaderResourceView(st.Get(), &sv, &shade), "shadow map");
        CD3D11_SAMPLER_DESC cs{ CD3D11_DEFAULT() }; cs.Filter = D3D11_FILTER_COMPARISON_MIN_MAG_LINEAR_MIP_POINT; cs.ComparisonFunc = D3D11_COMPARISON_GREATER_EQUAL; Must(dev->CreateSamplerState(&cs, &cmp), "sampler");
        CD3D11_DEPTH_STENCIL_DESC dd{ CD3D11_DEFAULT() }; dd.DepthFunc = D3D11_COMPARISON_GREATER; Must(dev->CreateDepthStencilState(&dd, &ds), "depth");
        CD3D11_RASTERIZER_DESC rd{ CD3D11_DEFAULT() }; rd.CullMode = D3D11_CULL_NONE; rd.DepthClipEnable = FALSE; rd.SlopeScaledDepthBias = -1.5f; Must(dev->CreateRasterizerState(&rd, &rsShade), "rasterizer");
        mesh.reset(); return ready = true;
    }
    void Release() { w = h = 0; last = -1; for (auto& q : g) q.Reset(); for (auto& q : gv) q.Reset(); litR.Reset(); litV.Reset(); depth.Reset(); for (int k = 0; k < 2; k++) { sum[k].Reset(); sumV[k].Reset(); } }
    void Size(ID3D11Device* dev, int nw, int nh)
    {
        if (nw == w && nh == h) return; w = nw; h = nh; last = -1; const DXGI_FORMAT f[7] = { DXGI_FORMAT_R32G32B32A32_FLOAT, DXGI_FORMAT_R32G32B32A32_FLOAT, DXGI_FORMAT_R16G16B16A16_FLOAT, DXGI_FORMAT_R32_UINT, DXGI_FORMAT_R16G16B16A16_FLOAT, DXGI_FORMAT_R16G16B16A16_FLOAT, DXGI_FORMAT_R16G16B16A16_FLOAT };
        for (int k = 0; k < 7; k++) { CD3D11_TEXTURE2D_DESC d(f[k], w, h, 1, 1, D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE); Ptr<ID3D11Texture2D> t; auto& r = k < 4 ? g[k] : k == 4 ? litR : sum[k - 5]; auto& v = k < 4 ? gv[k] : k == 4 ? litV : sumV[k - 5]; r.Reset(); v.Reset(); Must(dev->CreateTexture2D(&d, nullptr, &t), "picture"); Must(dev->CreateRenderTargetView(t.Get(), nullptr, &r), "picture"); Must(dev->CreateShaderResourceView(t.Get(), nullptr, &v), "picture"); }
        CD3D11_TEXTURE2D_DESC d(DXGI_FORMAT_D32_FLOAT, w, h, 1, 1, D3D11_BIND_DEPTH_STENCIL); Ptr<ID3D11Texture2D> t; Must(dev->CreateTexture2D(&d, nullptr, &t), "depth"); Must(dev->CreateDepthStencilView(t.Get(), nullptr, &depth), "depth");
    }
    // Draws the city as the constants of this moment say.
    void Draw(ID3D11Device* dev, ID3D11DeviceContext* ctx, const DiveConstants& d, double time, int nw, int nh)
    {
        Size(dev, nw, nh); CityConstants n{}; const double cy = std::cos(d.rot[0]), sy = std::sin(d.rot[0]), cp = std::cos(d.rot[1]), sp = std::sin(d.rot[1]), cr = std::cos(d.rot[2]), sr = std::sin(d.rot[2]);
        const V3 f{ sy * cp, cy * cp, sp }, r0{ cy, -sy, 0 }, u0{ -sy * sp, -cy * sp, cp }, r = Add(Mul(r0, cr), Mul(u0, sr)), u = Add(Mul(u0, cr), Mul(r0, -sr)); auto put = [](float (&o)[4], V3 v, double w) { o[0] = float(v.x); o[1] = float(v.y); o[2] = float(v.z); o[3] = float(w); };
        put(n.eye, { d.cam[0], d.cam[1], d.cam[2] }, time); put(n.rt, r, d.tan * w / h); put(n.up, u, d.tan); put(n.fw, f, 0); memcpy(n.bend, d.slit, 16); memcpy(n.live, d.five, 16); memcpy(n.twist, d.rock, 16); memcpy(n.rift, d.hyp[0], 16); memcpy(n.clash, d.hyp[1], 16);
        const V3 sw = [] { const double e = 0.165, a = 0.022; return V3{ std::cos(e) * std::cos(a), std::cos(e) * std::sin(a), std::sin(e) }; }(), su{ -sw.y / std::hypot(sw.x, sw.y), sw.x / std::hypot(sw.x, sw.y), 0 }, sv{ sw.y * su.z - sw.z * su.y, sw.z * su.x - sw.x * su.z, sw.x * su.y - sw.y * su.x };
        // the map looks along the light: wide along the avenue, tall enough for the Empire State Building
        const double mid = 1700, halfU = 2900, low = -260, high = 1560; put(n.sunU, su, 1 / halfU); put(n.sunV, sv, 2 / (high - low)); put(n.sunW, sw, 1 / 6000.0); n.sunO[0] = float(-(mid * su.y) / halfU); n.sunO[1] = float(-(high + low) / (high - low)); n.sunO[2] = 0.5f;
        const bool fresh = last < 0 || time <= last || time - last > 0.25; auto halton = [](int i, int b) { float f = 1, r = 0; for (; i; i /= b) { f /= b; r += f * (i % b); } return r; };
        if (!fresh) { memcpy(n.eye0, c.eye, 64); memcpy(n.bend0, c.bend, 16); memcpy(n.live0, c.live, 16); memcpy(n.twist0, c.twist, 16); memcpy(n.rift0, c.rift, 16); memcpy(n.clash0, c.clash, 16); } else { memcpy(n.rift0, n.rift, 16); memcpy(n.clash0, n.clash, 16); memcpy(n.eye0, n.eye, 64); memcpy(n.bend0, n.bend, 16); memcpy(n.live0, n.live, 16); memcpy(n.twist0, n.twist, 16); }
        now++; n.pix[0] = float(w); n.pix[1] = float(h); n.pix[2] = (halton(now % 16 + 1, 2) - 0.5f) * 2 / w; n.pix[3] = (halton(now % 16 + 1, 3) - 0.5f) * 2 / h; n.more[0] = float(now % 1024); n.more[1] = fresh ? 0.f : 1.f; n.more[2] = 1; n.more[3] = fresh ? 0.f : float(std::clamp(0.011 / (time - last), 0.2, 3.0)); memcpy(n.win, d.rects, sizeof n.win); n.winN[0] = d.mir2[3]; c = n; last = time;
        ctx->UpdateSubresource(cb.Get(), 0, nullptr, &n, 0, 0); ID3D11ShaderResourceView* none[20] = {}; ctx->PSSetShaderResources(0, 8, none); ctx->PSSetShaderResources(16, 4, none);
        const UINT stride = sizeof(CityV), zero = 0; ctx->IASetVertexBuffers(0, 1, vb.GetAddressOf(), &stride, &zero); ctx->IASetIndexBuffer(ib.Get(), DXGI_FORMAT_R32_UINT, 0); ctx->IASetInputLayout(layout.Get()); ctx->VSSetConstantBuffers(5, 1, cb.GetAddressOf()); ctx->PSSetConstantBuffers(5, 1, cb.GetAddressOf()); ctx->VSSetShaderResources(16, 1, buildV.GetAddressOf());
        Ptr<ID3D11RasterizerState> rs; ctx->RSGetState(&rs); ctx->OMSetBlendState(nullptr, nullptr, ~0u); ctx->OMSetDepthStencilState(ds.Get(), 0);
        CD3D11_VIEWPORT sv1(0.f, 0.f, float(kShadeW), float(kShadeH)), vp(0.f, 0.f, float(w), float(h)); ctx->RSSetState(rsShade.Get()); ctx->RSSetViewports(1, &sv1); ctx->OMSetRenderTargets(0, nullptr, shadeD.Get()); ctx->ClearDepthStencilView(shadeD.Get(), D3D11_CLEAR_DEPTH, 0, 0); ctx->VSSetShader(vsShade.Get(), nullptr, 0); ctx->PSSetShader(nullptr, nullptr, 0); ctx->DrawIndexed(solid, 0, 0);
        ID3D11RenderTargetView* rt[4] = { g[0].Get(), g[1].Get(), g[2].Get(), g[3].Get() }; const float empty[4] = {}; for (auto* q : rt) ctx->ClearRenderTargetView(q, empty); ctx->ClearDepthStencilView(depth.Get(), D3D11_CLEAR_DEPTH, 0, 0); ctx->OMSetRenderTargets(4, rt, depth.Get()); ctx->RSSetState(rs.Get()); ctx->RSSetViewports(1, &vp); ctx->VSSetShader(vs.Get(), nullptr, 0); ctx->PSSetShader(ps.Get(), nullptr, 0); ctx->DrawIndexedInstanced(count, n.clash[0] > 0 ? 2 : 1, 0, 0, 0);
        ctx->OMSetRenderTargets(0, nullptr, nullptr); ctx->OMSetDepthStencilState(nullptr, 0); ctx->IASetInputLayout(nullptr);
    }
};
