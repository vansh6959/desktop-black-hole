// ---- The Mirror Dimension: New York City's own model of Midtown at dusk, bent, sliced and mirrored. All lengths in feet. ----
// VSCity + PSCity store what is seen in each pixel; PSCityLight works out what it is made of and lights it once;
// PSCityJoin joins it with earlier frames; PSMirror puts it behind the breaking glass of your screen.
cbuffer CityCB : register(b5)
{
    float4 kEye, kRt, kUp, kFw;        // camera; w: time, half width, half height of the view, -
    float4 kEye0, kRt0, kUp0, kFw0;    // the same one frame earlier
    float4 kBend, kBend0;              // where the fold starts, its radius (0 = flat), how far the slices slide, their clock
    float4 kSunU, kSunV, kSunW;        // shadow map axes, w = scale; kSunW points at the sun
    float4 kSunO;                      // shadow map offset, size of one of its pixels
    float4 kPix;                       // picture size, jitter
    float4 kMore;                      // frame, has history, lamps on, wide view of whole street 0..1
    float4 kWin[8];                    // your windows on the desktop
    float4 kWinN;                      // how many
    float4 kLive, kLive0;              // walls pushing out, street tiles rising, towers twisting, -
    float4 kTwist, kTwist0;            // corkscrew: turns per foot, where it starts, height of its axis, -
};
struct CityBuild { float2 at; float h, type; float2 half2; float rnd, cut; };
StructuredBuffer<CityBuild> gBuild : register(t16);
Texture2D gGround : register(t17), gShade : register(t18), gWords : register(t19);
Texture2D<float4> gPlace : register(t1), gData : register(t2), gMove : register(t4); Texture2D<uint> gInfo : register(t5); Texture2D gOld : register(t6);
SamplerComparisonState sShade : register(s3);
static const float3 SUNC = float3(1.0, 0.52, 0.22) * 9.5;
static const float CROSS[18] = { -663, -405, -143, 117, 377, 658, 936, 1194, 1451, 1709, 1967, 2224, 2483, 2759, 3036, 3293, 3552, 3808 };

float H1(float n) { return frac(sin(n * 12.9898) * 43758.547); }
float H2(float2 p) { float3 q = frac(p.xyx * float3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yzx + 33.33); return frac((q.x + q.y) * q.z); }
float3 SlideBy(uint info, float4 bend)
{
    uint s = info >> 20 & 255; if (s == 0 || bend.z <= 0) return 0;
    float b = info & 65535, side = gBuild[b].at.x < 0 ? 1 : -1, h = H1(b * 1.7 + s * 3.1), w = s & 1 ? 1 : -0.55;
    return float3(side * w * (12 + 26 * h) * (s == 1 ? 0.3 : 1) * (0.72 + 0.28 * sin(bend.w * 0.9 + s * 1.3 + b)), (H1(b + s * 7.7) - 0.5) * 44 * sin(bend.w * 0.55 + s), 0) * smoothstep(0, 1, saturate(bend.z * 1.9 - 0.9 * H1(b * 0.37 + s * 0.61)));
}
// The avenue as a corkscrew: the further ahead, the more it has rolled over. Then the fold over your head.
float Roll(float y, float4 tw) { float e = max(y - tw.y, 0); return tw.x * e * e / (e + 260); }
float3 RollBy(float3 p, float a, float h) { float s, c; sincos(a, s, c); p.z -= h; return float3(p.x * c - p.z * s, p.y, p.x * s + p.z * c + h); }
float3 BendAt(float3 p, float4 bend, float4 tw)
{
    if (tw.x != 0) p = RollBy(p, Roll(p.y, tw), tw.z); float R = bend.y; if (R <= 0 || p.y < bend.x) return p;
    float a = (p.y - bend.x) / R, s, c; if (a > PI) return float3(p.x, bend.x - (p.y - bend.x - PI * R), 2 * R - p.z);
    sincos(a, s, c); return float3(p.x, bend.x + (R - p.z) * s, R - (R - p.z) * c);
}
float3 Unbend(float3 p, float4 bend)
{
    float R = bend.y; if (R > 0) { float2 q = float2(p.y - bend.x, R - p.z);
    if (q.x <= 0) { if (q.y <= 0) p = float3(p.x, bend.x + PI * R - q.x, 2 * R - p.z); } else p = float3(p.x, bend.x + R * atan2(q.x, q.y), R - length(q)); }
    return kTwist.x != 0 ? RollBy(p, -Roll(p.y, kTwist), kTwist.z) : p;
}
float3 TurnBack(float3 d, float y, float4 bend) { if (bend.y > 0 && y >= bend.x) { float s, c; sincos(min(PI, (y - bend.x) / bend.y), s, c); d = float3(d.x, d.y * c + d.z * s, -d.y * s + d.z * c); } return kTwist.x != 0 ? RollBy(d, -Roll(y, kTwist), 0) : d; }
float3 TurnTo(float3 d, float y, float4 bend) { if (kTwist.x != 0) d = RollBy(d, Roll(y, kTwist), 0); if (bend.y <= 0 || y < bend.x) return d; float s, c; sincos(min(PI, (y - bend.x) / bend.y), s, c); return float3(d.x, d.y * c - d.z * s, d.y * s + d.z * c); }
// Towers turn floor block by floor block, a quarter at a time, like a combination lock
float TowerTurn(uint info, float4 bend, float4 live)
{
    uint s = info >> 20 & 255, b = info & 65535; if (s < 3 || live.z <= 0 || (info >> 16 & 15) == 4) return 0; float h = H1(b * 1.37 + s * 5.1), t = bend.w * 0.42 + h * 3 - s * 0.16, k = floor(t);
    return (k + smoothstep(0, 1, saturate((t - k) * 1.7 - 0.35)) + 0.0) * 1.5707963 * ((s ^ b) & 1 ? 1 : -1) * step(1, live.z) + (live.z < 1 ? smoothstep(0, 1, live.z) * 1.5707963 * (floor(bend.w * 0.42 + h * 3 - s * 0.16) + smoothstep(0, 1, saturate((t - k) * 1.7 - 0.35)) - 4 * floor(floor(t) / 4)) * ((s ^ b) & 1 ? 1 : -1) : 0);
}
float3 AboutZ(float3 p, float a) { float s, c; sincos(a, s, c); return float3(p.x * c - p.y * s, p.x * s + p.y * c, p.z); }
// Pieces of wall slide out of the front of the building in waves, and step sideways once they are out
float3 WallPush(float3 p, float4 bend, float4 live)
{
    float2 id = floor(float2(p.y / 14, p.z / 12)), big = floor(id / 2); float h = H2(big + 3.7), h2 = H2(id + 1.9), side = p.x > 0 ? -1 : 1, t = bend.w * 2.1 - id.y * 0.34 - id.x * 0.22;
    float w = smoothstep(-0.35, 0.75, sin(t + h * 1.6)), check = fmod(big.x + big.y + 4000, 2) < 1 ? 1 : 0.18, tall = saturate((id.y - 2) / 5), deep = (12 + 26 * tall) * check * (0.55 + 0.45 * h) + 7 * h2, step1 = smoothstep(0.55, 1.0, sin(t * 0.5 + h * 3)) * check * tall;
    return float3(side * (0.25 + live.x * deep * w), live.x * 28 * step1 * w * (frac(h * 7) > 0.5 ? 1 : -1), live.x * 12 * step1 * w * (frac(h * 13) > 0.5 ? 1 : 0));
}
float FloorPush(float2 at, float4 bend, float4 live)
{
    float2 id = floor(at / 10.2); if (live.y <= 0 || abs(at.x) > 51) return 0; float t = bend.w * 2.6 - id.y * 0.36, h = H2(id + 9.3);
    return live.y * (8.5 * pow(0.5 + 0.5 * sin(t + 0.5 * abs(id.x + 0.5)), 2) + 3.5 * h * smoothstep(0.2, 1, sin(t * 0.7 + h * 6)));
}
float3 MoverAt(float3 p, float4 d, float t)
{
    if (d.w > 0.5) { float x = d.y + d.z * t; x = x - 2800 * floor((x + 1400) / 2800); return float3(x + p.y, d.x - p.x, p.z); }
    float y = d.y + d.z * t; y = y - 4600 * floor((y + 700) / 4600); return d.z < 0 ? float3(d.x - p.x, y - p.y, p.z) : float3(d.x + p.x, y + p.y, p.z);
}
float4 ToView(float3 p, float4 eye, float4 r, float4 u, float4 f) { p -= eye.xyz; return float4(dot(p, r.xyz) / r.w, dot(p, u.xyz) / u.w, 1.0, dot(p, f.xyz)); }

struct CityIn { float3 p : PLACE; float4 d : DATA; float4 n : NORMAL; uint info : INFO; };
struct CityOut { float4 pos : SV_Position; float3 flat3 : TEXCOORD0; float3 seen : TEXCOORD1; float4 d : TEXCOORD2; float4 was : TEXCOORD3; float4 now : TEXCOORD4; nointerpolation float3 n : TEXCOORD5; nointerpolation uint info : TEXCOORD6; };
float3 Live(float3 p, uint info, float2 mid, float4 bend, float4 live)
{
    const uint kind = info >> 16 & 15, part = info >> 28 & 7;
    if (kind == 0 && part == 1) p += WallPush(p, bend, live); else if (kind == 3 && part == 1) p.z += FloorPush(p.xy, bend, live); else if (kind == 4 || kind == 5) p.z += FloorPush(mid, bend, live);
    float a = TowerTurn(info, bend, live); if (a != 0) { float2 at = gBuild[info & 65535].at; p = AboutZ(p - float3(at, 0), a) + float3(at, 0); }
    return p + SlideBy(info, bend);
}
CityOut VSCity(CityIn i)
{
    CityOut o; const uint kind = i.info >> 16 & 15; float3 p = i.p, q = i.p; o.d = i.d; o.n = i.n.xyz;
    if (kind == 4) { p = MoverAt(i.p, i.d, kEye.w); q = MoverAt(i.p, i.d, kEye0.w); if (abs(p.y - q.y) + abs(p.x - q.x) > 60) q = p; o.d = float4(i.p, i.d.w); if (i.d.w > 0.5) o.n = float3(i.n.y, -i.n.x, i.n.z); else if (i.d.z < 0) o.n.xy = -o.n.xy; }
    o.flat3 = p; const uint part = i.info >> 28 & 7; const float2 mid = kind == 4 ? MoverAt(0, i.d, kEye.w).xy : float2(p.x > 0 ? 29.5 : -29.5, p.y);
    float3 a = Live(p, i.info, mid, kBend, kLive), a0 = Live(q, i.info, mid, kBend0, kLive0); o.n = AboutZ(o.n, TowerTurn(i.info, kBend, kLive));
    o.seen = BendAt(a, kBend, kTwist); o.now = ToView(o.seen, kEye, kRt, kUp, kFw); o.was = ToView(BendAt(a0, kBend0, kTwist0), kEye0, kRt0, kUp0, kFw0);
    o.pos = o.now; o.pos.xy += kPix.zw * o.now.w; o.info = i.info; return o;
}
struct CityStore { float4 place : SV_Target0; float4 data : SV_Target1; float4 move : SV_Target2; uint info : SV_Target3; };
CityStore PSCity(CityOut i)
{
    if ((i.info >> 16 & 15) == 7 && (i.info >> 28) == 4 && frac(i.d.y * 4) > max(0.42, saturate(fwidth(i.d.y) * 4 - 0.4))) discard;
    CityStore o; o.place = float4(i.flat3, length(i.seen - kEye.xyz)); o.data = i.d;
    o.move = float4(normalize(i.n).xy, (i.was.xy / i.was.w - i.now.xy / i.now.w) * float2(0.5, -0.5)); o.info = i.info & 0x7FFFFFFF | (i.n.z < 0 ? 0x80000000 : 0); return o;
}
float4 VSCityShade(CityIn i) : SV_Position
{
    float3 p = i.p; if ((i.info >> 16 & 15) == 4) p = MoverAt(i.p, i.d, kEye.w); p = Live(p, i.info, (i.info >> 16 & 15) == 4 ? MoverAt(0, i.d, kEye.w).xy : float2(p.x > 0 ? 29.5 : -29.5, p.y), kBend, kLive);
    return float4(dot(p, kSunU.xyz) * kSunU.w + kSunO.x, dot(p, kSunV.xyz) * kSunV.w + kSunO.y, dot(p, kSunW.xyz) * kSunW.w + kSunO.z, 1);
}
float Lit(float3 p) { float3 s = float3(dot(p, kSunU.xyz) * kSunU.w + kSunO.x, dot(p, kSunV.xyz) * kSunV.w + kSunO.y, dot(p, kSunW.xyz) * kSunW.w + kSunO.z); return any(abs(s.xy) > 1) ? 1 : gShade.SampleCmpLevelZero(sShade, s.xy * float2(0.5, -0.5) + 0.5, s.z); }
float SoftLit(float3 p, float dither)
{
    float a = dither * 6.2832, s, c; sincos(a, s, c); float l = 0; const float2 k[5] = { float2(0, 0), float2(0.9, 0.3), float2(-0.4, 0.85), float2(-0.8, -0.5), float2(0.45, -0.9) };
    [unroll] for (int i = 0; i < 5; i++) { float2 q = float2(k[i].x * c - k[i].y * s, k[i].x * s + k[i].y * c) * 1.5; l += Lit(p + kSunU.xyz * q.x + kSunV.xyz * q.y); } return l / 5;
}

// ---- sky ----
float3 CitySky(float3 d)
{
    float up = saturate(d.z), s = saturate(dot(d, kSunW.xyz)), side = saturate(dot(normalize(d.xy + 1e-4), normalize(kSunW.xy)) * 0.5 + 0.5);
    float3 low = lerp(float3(0.16, 0.19, 0.30), float3(1.15, 0.46, 0.18), side * side * side), high = float3(0.055, 0.095, 0.22);
    float3 c = lerp(low, high, pow(up, 0.42)); c += float3(1.0, 0.55, 0.25) * (0.55 * pow(s, 8) + 1.2 * pow(s, 60));
    if (d.z > 0.02)
    {   // thin high cloud, lit from below by the last sun
        float2 q = d.xy / (d.z + 0.12); float n = tVol.SampleLevel(sWrap, float3(q * 0.10 + kEye.w * 0.0006, 0.3), 0).r * 0.6 + tVol.SampleLevel(sWrap, float3(q * float2(0.33, 0.21) + 0.4, 0.6), 0).r * 0.28 + tVol.SampleLevel(sWrap, float3(q * 0.9, 0.1), 0).r * 0.12;
        c = lerp(c, lerp(float3(0.20, 0.15, 0.20), float3(1.5, 0.55, 0.24), side * side), smoothstep(0.47, 0.64, n) * 0.62 * smoothstep(0.02, 0.2, d.z));
    }
    return c;
}
// What a pane of glass or a puddle mirrors when it can't be read off the picture: sky above a skyline of lit windows
float3 CityRound(float3 p, float3 r, float rough)
{
    float3 sky = CitySky(normalize(r + float3(0, 0, 1e-3))); float a = atan2(r.y, r.x) * 9 + p.y * 0.0022, e = r.z / max(length(r.xy), 1e-3), k = floor(a);
    float top = (0.25 + 0.95 * H1(k * 1.31)) * (1 - saturate(p.z / 1100)) - p.z * 0.0008, in1 = smoothstep(top + 0.02 + rough, top - 0.02 - rough, e); float2 g = float2(frac(a) * 9, (e + 4) * 34), id = floor(g);
    float on = step(0.62, H2(id + k * 7)) * step(0.2, frac(g.x)) * step(0.25, frac(g.y)); float3 wall = float3(0.055, 0.050, 0.060) + float3(0.30, 0.13, 0.05) * smoothstep(top - 0.5, top, e) * step(0.5, H1(k * 2.7)) + float3(1.0, 0.62, 0.28) * on * 0.16;
    return lerp(sky, wall, in1);
}

// ---- walls ----
struct Skin { float3 col; float3 n; float3 glow; float gloss, shade; };        // shade: hidden in a recess
float3 Lamp(float h) { return h < 0.55 ? float3(1.0, 0.63, 0.30) : h < 0.85 ? float3(1.0, 0.80, 0.55) : float3(0.75, 0.88, 1.0); }

// A room behind the glass: back wall, side walls, floor, ceiling with its lights, furniture and people as dark shapes
float3 Room(float2 at, float3 d, float2 size, float seed, float deep)
{
    float3 t = float3((d.x > 0 ? size.x - at.x : -at.x) / (abs(d.x) < 1e-4 ? 1e-4 * (d.x < 0 ? -1 : 1) : d.x), (d.y > 0 ? size.y - at.y : -at.y) / (abs(d.y) < 1e-4 ? 1e-4 * (d.y < 0 ? -1 : 1) : d.y), deep / max(d.z, 1e-3));
    float m = min(t.x, min(t.y, t.z)); float3 h = float3(at, 0) + d * m; float3 paint = lerp(float3(0.62, 0.55, 0.46), float3(0.45, 0.50, 0.55), H1(seed * 3.3)), light = Lamp(H1(seed * 5.1)); float3 c;
    if (m == t.y) c = d.y > 0 ? paint * 0.55 + 5.0 * step(abs(frac(h.x / size.x * 2) - 0.5), 0.16) * step(abs(frac(h.z / 6) - 0.5), 0.22) : float3(0.22, 0.15, 0.10);
    else { c = paint * (0.45 + 0.65 * saturate(h.y / size.y)); if (m == t.z) { float2 pic = abs(float2(frac(h.x / 5.0) - 0.5, h.y / size.y - 0.55)); if (pic.x < 0.22 && pic.y < 0.14) c *= 0.35 + 0.8 * H2(floor(h.xy * 1.5) + seed); } }
    float2 q = at + d.xy / max(d.z, 1e-3) * deep * 0.45; float cell = floor(q.x / 3.4), fh = 2.4 + 3.2 * step(0.62, H1(cell + seed)) * step(abs(frac(q.x / 3.4) - 0.5), 0.2); if (deep * 0.45 / max(d.z, 1e-3) < m && q.y < fh && abs(frac(q.x / 3.4) - 0.5) < 0.42) c = float3(0.05, 0.04, 0.035) * (1 + 2 * H1(cell));
    return c * light;
}
Skin Facade(float3 p, float3 v, float3 n, float4 d, uint info, float t, bool shopSide)
{
    const uint b = info & 65535; const CityBuild B = gBuild[b]; const float3 T = float3(-n.y, n.x, 0); const float L = d.y, u = d.x, z = p.z, seed = B.rnd * 91.7 + b * 0.37; const int type = int(B.type + 0.5);
    const float3 l = float3(dot(v, T), v.z, max(-dot(v, n), 0.02)); const float2 foot = float2(1 / max(l.z, 0.08), 1 / max(l.z, 0.25)) * t * kUp.w * 2 / kPix.y * float2(max(l.z, abs(l.x)), 1);      // feet per pixel along and up the wall
    Skin s; s.n = n; s.glow = 0; s.gloss = 0.04; s.shade = 1; const float h1 = H1(seed), h2 = H1(seed + 3.1), h3 = H1(seed + 7.7);
    float grit = Fb(float3(u + p.x * 0.3, p.y * 0.3 + seed * 7, z) * 0.021, 4, foot.y * 0.021), fine1 = tVol.SampleLevel(sWrap, float3(u, z, seed) * 0.11, log2(max(foot.y * 14, 1))).r;
    float3 stone = type == 1 ? (h1 < 0.35 ? float3(0.215, 0.092, 0.062) : h1 < 0.6 ? float3(0.165, 0.100, 0.072) : h1 < 0.8 ? float3(0.34, 0.235, 0.155) : float3(0.235, 0.125, 0.085)) : type == 4 ? float3(0.52, 0.47, 0.40) : type == 3 ? lerp(float3(0.42, 0.40, 0.38), float3(0.20, 0.19, 0.19), h1) : lerp(float3(0.50, 0.43, 0.34), float3(0.36, 0.33, 0.31), h1);
    if (type == 0 && h2 > 0.8) stone = float3(0.62, 0.58, 0.52); stone *= 0.72 + 0.56 * grit; stone *= 0.86 + 0.28 * fine1;
    const bool shop = shopSide && z < 17 && d.z < 6;
    // sizes: each building has its own bay, floor height and window
    float pitch = type == 2 ? 5.0 + 1.2 * floor(h1 * 3) : type == 3 ? 7.5 + 7 * h2 : type == 4 ? 7.6 : 6.6 + 4.2 * h1, floorH = type == 2 ? 13.2 : type == 4 ? 12.2 : 10.6 + 1.8 * h3, base = 18.0;
    float N = max(1, round(L / pitch)); pitch = L / N; float iu = floor(u / pitch), x = u - iu * pitch, fz = (z - base) / floorH, iz = floor(fz), y = (fz - iz) * floorH;
    float wx = type == 2 ? 0.22 : type == 3 ? pitch * (0.06 + 0.10 * h1) + 0.35 : pitch * (0.20 + 0.10 * h2), lo = type == 2 ? 0.35 : type == 3 ? 2.6 : 2.9, hi = type == 2 ? floorH - 0.35 : type == 3 ? floorH - 1.3 : floorH - 1.7 - h1, deep = type == 2 ? 0.25 : type == 3 ? 0.5 + 1.2 * h1 : 1.15;
    const float toTop = d.w - z; const bool crown = toTop < 6.5, band = type < 2 && !shop && (fmod(iz + 1000, 4 + floor(h3 * 4)) < 0.5) && y < 1.5; if (type == 3 && h3 > 0.72) { wx = 0.0; }         // ribbon windows
    const float far1 = saturate(max(foot.x / pitch, foot.y / floorH) * 2.2 - 0.55);
    if (shop)
    {   // street level: shop windows in deep frames, a sign over each, awnings, doors
        float bay = L / max(1, round(L / (17 + 9 * h1))), ib = floor(u / bay), k = H1(seed + ib * 5.3), bx = u - ib * bay; float3 frame = lerp(float3(0.035, 0.035, 0.04), float3(0.22, 0.10, 0.05), step(0.6, H1(k * 9.1))); s.col = stone * 0.8;
        if (z > 12.2 && z < 15.6 && bx > 1.4 && bx < bay - 1.4)
        {
            float3 board = k < 0.3 ? float3(0.05, 0.07, 0.10) : k < 0.55 ? float3(0.16, 0.03, 0.03) : k < 0.8 ? float3(0.03, 0.08, 0.05) : float3(0.07, 0.06, 0.05), tone = k < 0.35 ? float3(1.0, 0.86, 0.62) : k < 0.6 ? float3(1.0, 0.30, 0.16) : k < 0.85 ? float3(0.45, 0.85, 1.0) : float3(1.0, 0.95, 0.85); s.col = board; s.gloss = 0.3;
            float wide = min(bay - 4, 15.0), w = (bx - bay * 0.5) / wide + 0.5, q = (z - 12.5) / 2.8; if (w > 0 && w < 1 && q > 0 && q < 1) { float id = floor(H1(k * 17.7) * 16); s.glow = tone * gWords.SampleLevel(sClamp, float2(w, (id + 1 - q) / 16), log2(max(foot.y * 23, 1))).r * 3.4; }
        }
        else if (z > 1.6 && z < 11.6 && bx > 1.1 && bx < bay - 1.1)
        {
            float2 g = float2(bx, z) + l.xy / l.z * 1.0; bool in1 = g.x > 1.1 && g.x < bay - 1.1 && g.y > 1.6 && g.y < 11.6; bool door = bx > bay * 0.5 - 2.2 && bx < bay * 0.5 + 2.2;
            if (!in1) { s.col = frame * 0.6; s.shade = 0.5; }
            else if (abs(frac((g.x - 1.1) / ((bay - 2.2) / 3)) - 0.5) > 0.485 || abs(g.y - 9.0) < 0.14 || (door && abs(g.x - bay * 0.5) < 0.1)) s.col = frame;
            else { s.col = 0.02; s.gloss = 1; float open = step(0.12, k); s.glow = Room(g, l, float2(bay, 12), seed + ib, 16) * open * (0.32 + 0.35 * H1(k * 3)) + float3(1, 0.7, 0.4) * 0.02;
                float2 q = g + l.xy / l.z * 2.2; float2 cell2 = float2(2.1 + 1.6 * H1(k * 5), 2.4), id = floor(float2(q.x / cell2.x, (q.y - 1.6) / cell2.y)), f = frac(float2(q.x / cell2.x, (q.y - 1.6) / cell2.y)) * cell2; float e = H2(id + k * 91), tall = (0.35 + 0.6 * e) * cell2.y; float3 hue = 0.5 + 0.5 * cos(6.2832 * (e * 3 + k + float3(0, 0.33, 0.67)));
                if (id.y < 2 && id.y >= 0) { if (f.y < 0.10) s.glow = float3(0.30, 0.22, 0.15); else if (f.y < tall && abs(f.x - cell2.x * 0.5) < cell2.x * (0.18 + 0.2 * frac(e * 7)) * (frac(e * 13) > 0.5 ? 1 : saturate(1.25 - f.y / tall))) s.glow = lerp(0.42, hue, 0.22) * lerp(float3(1.0, 0.80, 0.58), float3(0.8, 0.9, 1.0), step(0.75, k)) * (0.45 + 0.65 * f.y / tall) * open; } }
        }
        else if (z <= 1.6) s.col = float3(0.10, 0.095, 0.09);
        if (abs(z - 11.9) < 0.3) s.col *= 1.5;
        return s;
    }
    if (type == 2 && z < d.w - 1.0)
    {   // glass towers: thin metal, a dark band at each floor, everything mirrors the sky
        float spand = step(y, 2.4), bar = max(smoothstep(0.24, 0.12, min(x, pitch - x) - foot.x * 0.4), smoothstep(0.30, 0.15, min(y, abs(y - 2.4)) - foot.y * 0.4)) * (1 - far1); float2 id = float2(iu, iz); float room = floor(iu / 3), on = step(0.60 + 0.25 * sin(iz * 1.7 + seed), H2(float2(room, iz) + seed)) * (1 - spand);
        float3 tint = lerp(float3(0.030, 0.045, 0.060), float3(0.050, 0.045, 0.040), h3); s.col = lerp(tint * (1 + spand), float3(0.30, 0.30, 0.32) * (0.5 + h2), bar); s.gloss = lerp(1.0, 0.25, bar); s.n = normalize(n + (T * (H2(id + 3) - 0.5) + float3(0, 0, H2(id + 9) - 0.5)) * 0.022);
        float3 inside = Room(float2(u - room * 3 * pitch, y), l, float2(pitch * 3, floorH), H2(float2(room, iz) + seed), 18), mean = float3(1.0, 0.74, 0.46) * 0.42; s.glow = lerp(inside, mean, saturate(far1 * 1.4)) * lerp(on, 0.30, far1) * (1 - bar) * 0.62; return s;
    }
    s.col = stone;
    // masonry: brick courses or cut stone, with soot running down
    if (type == 1 && foot.y < 0.25) { float r = z / 0.24, c = u / 0.72 + 0.5 * fmod(floor(r) + 1e4, 2); float2 e = abs(frac(float2(c, r)) - 0.5); s.col *= lerp(1, (0.82 + 0.4 * H2(floor(float2(c, r)))) * (max(e.x + 0.02, e.y * 0.86) > 0.43 ? 1.35 : 1), saturate(1.2 - foot.y * 6)); }
    else if (type != 1 && type != 3 && foot.y < 0.8) { float r = z / 2.1, c = u / 4.4 + 0.5 * fmod(floor(r) + 1e4, 2); float2 e = abs(frac(float2(c, r)) - 0.5); s.col *= lerp(1, (0.90 + 0.2 * H2(floor(float2(c, r)))) * (e.x > 0.485 || e.y > 0.465 ? 0.62 : 1), saturate(1.2 - foot.y * 2)); }
    float soot = tVol.SampleLevel(sWrap, float3(u * 0.09, z * 0.004, seed), 1).r; s.col *= 1 - 0.42 * smoothstep(0.48, 0.66, soot) * saturate(0.35 + y / floorH);
    if (crown) { float c = toTop > 4.6 ? 0.6 : 1.12; if (type < 2) c *= abs(frac(u / 2.2) - 0.5) < 0.24 && toTop > 1.5 && toTop < 4 ? 0.62 : 1; s.col *= lerp(c, 0.95, far1); return s; }
    if (band) { s.col *= y < 0.35 ? 0.45 : y > 1.25 ? 1.3 : 1.12; return s; }
    if (type == 4 || (type == 3 && h2 > 0.55) || (type == 0 && h3 > 0.6)) { float e = min(x, pitch - x) - wx * 0.62; if (e < 0) { float r = smoothstep(-0.5, 0, e); s.n = normalize(n + T * (x < pitch * 0.5 ? 1 : -1) * r * 0.8 * (1 - far1)); s.col *= 1.1; return s; } }         // piers standing proud of the wall
    float2 a = float2(x, y); const float2 mn = float2(wx, lo), mx = float2(pitch - wx, hi); const float area = saturate((mx.x - mn.x) * (mx.y - mn.y) / (pitch * floorH)); float2 id = float2(iu, iz); float rnd = H2(id + seed * 3.3);
    const float onP = type == 3 ? 0.42 : type == 4 ? 0.36 : 0.34, on = step(1 - onP, H2(float2(type == 3 ? floor(iu / 2) : iu, iz) + seed)); Skin w = s;
    if (all(a > mn - foot) && all(a < mx + foot))
    {
        float2 g = a + l.xy / l.z * deep; float2 cov = saturate((min(a - mn, mx - a)) / foot + 0.5); float in1 = cov.x * cov.y;
        if (any(g < mn) || any(g > mx)) { w.col = s.col * (g.y < mn.y ? 1.15 : 0.7); w.shade = g.y < mn.y ? 0.85 : 0.45; w.n = g.y < mn.y ? float3(0, 0, 1) : g.y > mx.y ? float3(0, 0, -1) : T * (g.x < mn.x ? 1 : -1); }        // the side of the opening
        else
        {
            float2 f = (g - mn) / (mx - mn); float sash = min(min(g.x - mn.x, mx.x - g.x), min(g.y - mn.y, mx.y - g.y)), mid = type == 3 ? min(abs(f.x - 0.5) * (mx.x - mn.x), 9) : min(abs(f.y - 0.52) * (mx.y - mn.y), h1 > 0.5 ? abs(f.x - 0.5) * (mx.x - mn.x) : 9);
            if (sash < 0.22 || mid < 0.11) { w.col = h3 > 0.5 ? float3(0.36, 0.34, 0.30) : float3(0.05, 0.055, 0.05); w.shade = 0.6; }
            else if (rnd > 0.93 && f.y < 0.42 && type < 2) { w.col = float3(0.30, 0.30, 0.29) * (abs(frac(g.y * 3.2) - 0.5) < 0.22 ? 0.45 : 1); w.shade = 0.8; }            // an air conditioner
            else
            {
                float blind = frac(rnd * 7.3), down = 1 - f.y; w.col = 0.018; w.gloss = 1; w.shade = 0.8; w.n = normalize(n + (T * (rnd - 0.5) + float3(0, 0, frac(rnd * 19) - 0.5)) * 0.03);
                if (blind < 0.45 && down < blind * 1.9) { float3 cloth = lerp(float3(0.50, 0.45, 0.36), float3(0.42, 0.44, 0.46), frac(rnd * 31)) * (0.8 + 0.2 * step(0.3, frac(g.y * 4))); w.col = cloth * 0.35; w.gloss = 0.6; w.glow = cloth * Lamp(frac(rnd * 53)) * on * 0.42; }
                else if (blind > 0.80 && abs(f.x - 0.5) > 0.29) { float3 cloth = lerp(float3(0.48, 0.30, 0.20), float3(0.46, 0.44, 0.40), frac(rnd * 41)); cloth *= 0.65 + 0.35 * sin(g.x * 14); w.col = cloth * 0.35; w.gloss = 0.6; w.glow = cloth * Lamp(frac(rnd * 53)) * on * 0.5; }
                else w.glow = Room(g, l, float2(pitch, floorH), rnd * 77, 12) * (on * (0.55 + 0.6 * frac(rnd * 23)) + 0.012);
            }
        }
        Skin m = s; m.col = lerp(s.col, w.col, in1); m.n = normalize(lerp(s.n, w.n, in1)); m.glow = w.glow * in1; m.gloss = lerp(s.gloss, w.gloss, in1); m.shade = lerp(1, w.shade, in1); w = m;
    }
    else { if (y < lo && y > lo - 0.55 && x > wx - 0.4 && x < pitch - wx + 0.4) w.col *= 1.35; else if (y < lo - 0.55 && y > lo - 1.3 && x > wx - 0.4 && x < pitch - wx + 0.4) w.col *= 0.60; else if (y > hi && y < hi + 0.9 && x > wx - 0.3 && x < pitch - wx + 0.3) w.col *= 1.22; }       // sill, its shadow, lintel
    // so far away that one pixel holds whole windows
    w.col = lerp(w.col, lerp(s.col, 0.03, area), far1); w.glow = lerp(w.glow, float3(1.0, 0.68, 0.36) * area * onP * 0.34 * (0.6 + 0.8 * H2(floor(id / 3) + seed)), far1); w.gloss = lerp(w.gloss, 0.04 + area * 0.75, far1); w.n = normalize(lerp(w.n, n, far1)); w.shade = lerp(w.shade, 0.9, far1);
    if (type == 4 && z > 1010) { w.glow += float3(1.0, 0.78, 0.50) * 0.55 * smoothstep(1010, 1250, z); }      // the Empire State Building's crown is lit at dusk
    return w;
}

// ---- streets ----
Skin Street(float3 p, float t, out float wet)
{
    Skin s; s.n = float3(0, 0, 1); s.glow = 0; s.shade = 1; s.gloss = 0.04; const float foot = t * 2 * kUp.w / kPix.y; float2 g = float2((1700 - p.y + 6240) / 11800, (p.x - 48 + 1600) / 4400); float m = gGround.SampleLevel(sClamp, g, log2(max(foot * 0.5, 1))).r * 2.55;
    if (any(g < 0) || any(g > 1)) m = 0; float n1 = Fb(p * 0.013 + 0.3, 5, foot * 0.013), n2 = tVol.SampleLevel(sWrap, p * 0.23, log2(max(foot * 30, 1))).r; const float walk = smoothstep(0.42, 0.58, m) * (1 - smoothstep(1.4, 1.6, m)), park = smoothstep(1.4, 1.6, m);
    float3 tar = float3(0.040, 0.041, 0.045) * (0.65 + 0.9 * n2) * (0.8 + 0.5 * n1); float2 patch1 = floor(p.xy / float2(10.2, 34)); if (H2(patch1 + 5) > 0.82) tar *= 0.62; tar *= 1 - 0.35 * smoothstep(0.018, 0.0, abs(tVol.SampleLevel(sWrap, float3(p.xy * 0.017, 0.2), 0).r - 0.5)) * saturate(1.5 - foot * 2);       // patches and cracks
    float near1 = 1e4; [unroll] for (int k = 0; k < 18; k++) near1 = min(near1, abs(p.y - CROSS[k])); const float inRoad = step(abs(p.x), 25.6), aa = foot * 0.7 + 0.03;
    float wear = 0.45 + 0.55 * smoothstep(0.40, 0.56, n1 + 0.25 * (n2 - 0.5)); float paint = 0;
    if (inRoad > 0) { float lx = frac((p.x + 25.6) / 10.2 + 0.5) - 0.5; if (near1 > 34 && abs(p.x) < 21) paint = saturate((0.22 - abs(lx) * 10.2) / aa + 0.5) * step(frac(p.y / 40), 0.27); if (near1 > 19 && near1 < 29) paint = max(paint, saturate((abs(frac(p.x / 4.0) - 0.5) * 4.0 - 1.0) / aa + 0.5)); if (near1 > 32 && near1 < 33.6) paint = 1; }
    else if (near1 < 15 && abs(p.x) > 30 && abs(p.x) < 40) paint = saturate((abs(frac(p.y / 4.0) - 0.5) * 4.0 - 1.0) / aa + 0.5);
    tar = lerp(tar, float3(0.50, 0.49, 0.45), saturate(paint) * wear * 0.8); float2 mh = float2(frac(p.x / 20.4 + 0.25) - 0.5, frac(p.y / 87.0) - 0.5) * float2(20.4, 87); float r = length(mh); if (r < 1.35) tar = float3(0.055, 0.05, 0.045) * (r > 1.15 ? 0.4 : 0.7 + 0.6 * step(0.5, frac(r * 3)));
    float2 sl = abs(frac(p.xy / 5.0) - 0.5) * 5.0; float joint = saturate((max(sl.x, sl.y) - 2.44) / 0.05) * saturate(1.3 - foot * 4); float3 slab = float3(0.20, 0.19, 0.18) * (0.78 + 0.3 * H2(floor(p.xy / 5.0))) * (0.72 + 0.6 * n1) * (0.85 + 0.3 * n2) * (1 - 0.6 * joint);
    float gum = tVol.SampleLevel(sWrap, float3(p.xy * 0.9, 0.7), 0).r; slab *= 1 - 0.35 * smoothstep(0.66, 0.70, gum) * saturate(1.2 - foot * 6); if (abs(abs(p.x) - 40) < 2.6 && frac(p.y / 61) < 0.17) slab = float3(0.05, 0.05, 0.055) * (0.4 + 1.2 * step(0.45, frac(p.y * 2.2)));        // grates over the subway
    float kerb = saturate(1 - abs(m - 0.5) * 2.6) * step(foot, 1.2); s.col = lerp(lerp(tar, slab, walk), lerp(float3(0.010, 0.018, 0.008), float3(0.034, 0.040, 0.018), saturate(n1 * 2.4 - 0.7)) * (0.3 + 1.4 * n2), park); s.col = lerp(s.col, float3(0.30, 0.29, 0.27), kerb * 0.7 * (1 - park));
    float pool = Fb(float3(p.xy * 0.0085, 0.55), 4, foot * 0.0085) + 0.05 * (1 - walk) + 0.05 * exp(-abs(abs(p.x) - 25) * 0.4); wet = smoothstep(0.50, 0.565, pool) * (1 - park) * (1 - 0.55 * walk); s.col *= lerp(1, 0.42, max(wet, 0.55 * (1 - park))); s.gloss = lerp(0.22 * (1 - park), 0.95, wet);
    s.n = normalize(float3((n2 - 0.5) * 0.10 * (1 - wet * 0.96), (tVol.SampleLevel(sWrap, p * 0.23 + 0.5, log2(max(foot * 30, 1))).r - 0.5) * 0.10 * (1 - wet * 0.96), 1)); return s;
}

float3 YourWindow(float2 uv, uint k)
{   // one of your open windows, live, on a screen made of small lamps
    int n = int(kWinN.x + 0.5); float4 r = n > 0 ? kWin[k % (uint)n] : float4(0, 0, 1, 1); float2 a = lerp(r.xy, r.zw, float2(uv.x, 1 - uv.y)); return t0.SampleLevel(sClamp, a, 0.5).rgb;
}

float4 PSCityLight(VSOut i) : SV_Target
{
    int3 px = int3(i.pos.xy, 0); float4 P = gPlace[px.xy]; const float dither = frac(52.9829189 * frac(dot(i.pos.xy + 5.588 * fmod(kMore.x, 64), float2(0.06711056, 0.00583715))));
    float2 v = i.uv * 2 - 1; v.y = -v.y; v -= kPix.zw; const float3 ray = normalize(kFw.xyz + v.x * kRt.w * kRt.xyz + v.y * kUp.w * kUp.xyz); float3 c; const float far = P.w > 0 ? P.w : 9000;
    if (P.w <= 0) c = CitySky(ray);
    else
    {
        float4 D = gData[px.xy], M = gMove[px.xy]; const uint info = gInfo[px.xy]; const uint kind = info >> 16 & 15, part = info >> 28 & 7, b = info & 65535; float3 n = float3(M.xy, sqrt(saturate(1 - dot(M.xy, M.xy))) * (info & 0x80000000 ? -1 : 1));
        const float turn = TowerTurn(info & 0x7FFFFFFF, kBend, kLive); const float2 mid = float2(P.x > 0 ? 29.5 : -29.5, P.y); const float3 q = Live(P.xyz, info & 0x7FFFFFFF, mid, kBend, kLive), view = TurnBack(ray, P.y, kBend); if (kind != 0 && dot(n, view) > 0 && kind != 3) n = -n;
        Skin s; s.n = n; s.glow = 0; s.gloss = 0.04; s.shade = 1; s.col = 0.2; float wet = 0; const float foot = P.w * 2 * kUp.w / kPix.y;
        [branch] if (kind == 0) { s = Facade(P.xyz, AboutZ(view, -turn), AboutZ(n, -turn), D, info, P.w, abs(P.x) < 1200 && part == 0); s.n = AboutZ(s.n, turn); }
        else if (kind == 8) { const CityBuild B = gBuild[b]; s.col = (B.type > 0.5 && B.type < 1.5 ? float3(0.36, 0.25, 0.18) : float3(0.46, 0.41, 0.34)) * (0.7 + 0.6 * Fb(P.xyz * 0.03, 3, foot * 0.03)); if (n.z < -0.3 && foot < 0.7) { float k = abs(frac(D.x / 2.4) - 0.5); s.col *= k < 0.22 ? 1.15 : 0.45; } else if (abs(n.z) < 0.3) s.col *= 1.1; }
        else if (kind == 1) { float k = Fb(P.xyz * 0.02 + b, 4, foot * 0.02); s.col = lerp(float3(0.10, 0.10, 0.105), float3(0.24, 0.22, 0.20), H1(b * 1.9)) * (0.55 + 0.9 * k); float2 e = abs(frac(P.xy / 11.0) - 0.5); if (max(e.x, e.y) > 0.485) s.col *= 0.7; s.gloss = 0.15 * smoothstep(0.52, 0.6, k); }
        else if (kind == 2)
        {   // a tower cut open: floors with rooms and corridors, or the steel and lights of a ceiling
            float2 g = P.xy / 14.0, e = abs(frac(g) - 0.5); float wall1 = max(e.x, e.y) > 0.478 ? 1 : 0, room = H2(floor(g) + b);
            if (n.z > 0) { s.col = lerp(lerp(float3(0.24, 0.13, 0.07), float3(0.16, 0.17, 0.19), step(0.5, room)) * (0.8 + 0.4 * H2(floor(P.xy / float2(0.7, 6)))), float3(0.60, 0.57, 0.52), wall1); if (H2(floor(P.xy / 4.0) + 3) > 0.78 && wall1 < 0.5) s.col *= 0.35; s.glow = s.col * Lamp(room) * 0.75 * step(0.4, room); }
            else { s.col = lerp(float3(0.10, 0.10, 0.11), float3(0.20, 0.10, 0.07), max(step(0.46, e.x), step(0.47, e.y))); float2 f = abs(frac(P.xy / 7.0) - 0.5); s.glow = step(f.x, 0.10) * step(f.y, 0.30) * Lamp(room) * 3.2 * step(0.35, room); }
        }
        else if (kind == 3) { s = Street(P.xyz, P.w, wet); if (abs(n.z) < 0.5) { s.n = n; wet = 0; s.gloss = 0.1; float k = Fb(P.xyz * 0.05, 4, foot * 0.05); s.col = float3(0.17, 0.15, 0.13) * (0.4 + 1.1 * k) * (abs(frac(P.z / 2.7) - 0.5) < 0.03 ? 0.3 : 1); } }
        else if (kind == 4)
        {
            float k = H1(b * 0.731); float3 paint = b == 60000 ? float3(0.62, 0.32, 0.015) : k < 0.40 ? 0.012 : k < 0.56 ? float3(0.42, 0.42, 0.41) : k < 0.74 ? float3(0.10, 0.105, 0.115) : k < 0.82 ? float3(0.12, 0.010, 0.012) : k < 0.92 ? float3(0.012, 0.022, 0.065) : float3(0.20, 0.19, 0.17); const float px1 = saturate(1.6 - foot * 6);
            if (part == 0) { s.col = paint; s.gloss = 0.9; float z = D.z, y = D.y; if (z < 1.05) { s.col = 0.012; s.gloss = 0.1; } if (abs(n.z) < 0.75 && abs(D.x) > 2) { float2 a = float2(abs(y) - 4.85, z - 1.1); float r = length(a); if (r < 1.36) { s.col = 0.004; s.gloss = 0; s.shade = 0.3; } else { if (min(min(abs(y - 0.6), abs(y + 2.3)), abs(y - 3.1)) < 0.045 && z > 1.2) s.col *= lerp(1, 0.15, px1); if (abs(z - 2.62) < 0.10 && min(abs(y - 0.1), abs(y + 2.9)) < 0.32) s.col = lerp(s.col, 0.45, px1); } } if (abs(y) > 6.9 && z > 1.0 && z < 1.55 && abs(D.x) < 1.6) s.col = lerp(s.col, y > 0 ? 0.006 : 0.5, px1); }
            else if (part == 1) { s.col = 0.008; s.gloss = 1; if (n.z > 0.80 && D.z > 4.2) { s.col = paint; s.gloss = 0.9; } else if (min(abs(D.y - 0.1 - (D.z - 3) * 0.25), abs(D.y + 2.6)) < 0.11) s.col = 0.01; else s.glow = float3(1.0, 0.7, 0.45) * 0.012; }
            else if (part == 2) s.glow = float3(1.0, 0.92, 0.78) * 16; else if (part == 3) s.glow = float3(1.0, 0.045, 0.02) * 5.5; else if (part == 4) { s.col = 0.010; float2 a = float2(abs(D.y) - 4.85, D.z - 1.1); float r = length(a); if (abs(n.x) > 0.5 && r < 0.78) { float sp = abs(frac(atan2(a.y, a.x) / 6.2832 * 5) - 0.5); s.col = r > 0.68 || r < 0.2 || sp < 0.17 ? 0.35 : 0.01; s.gloss = 0.7; } }
            else if (part == 5) s.glow = float3(1.0, 0.80, 0.45) * 3.2;
            else { float3 coat = k < 0.4 ? 0.025 : k < 0.6 ? float3(0.16, 0.12, 0.08) : k < 0.75 ? float3(0.05, 0.07, 0.13) : k < 0.95 ? 0.12 : float3(0.16, 0.03, 0.025); s.col = part == 7 ? (D.z > 5.2 ? float3(0.05, 0.03, 0.02) : float3(0.36, 0.22, 0.15)) : D.z < 2.5 ? float3(0.03, 0.035, 0.05) * (abs(D.x) < 0.09 ? 0.2 : 1) : coat; s.n = normalize(n + float3(D.x, D.y, 0) * 0.9); }
        }
        else if (kind == 5)
        {
            s.col = float3(0.035, 0.05, 0.045); s.gloss = 0.35; if (part == 1) s.glow = float3(1.0, 0.72, 0.40) * 22; if (part == 2) s.col = float3(0.035, 0.034, 0.03);
            if (part == 3) { float at = frac((kEye.w + D.w * 0.013) / 24), on = at < 0.52 ? 2 : at < 0.60 ? 1 : 0; float3 hue = D.z < 0.5 ? float3(1.0, 0.05, 0.02) : D.z < 1.5 ? float3(1.0, 0.5, 0.05) : float3(0.05, 1.0, 0.45); float disc = smoothstep(1.0, 0.8, length(D.xy)); s.col = 0.02; s.glow = hue * disc * (abs(D.z - on) < 0.5 ? 9 : 0.03); }
        }
        else if (kind == 6) { float2 px2 = D.xz * float2(D.y, D.y * 0.5625) / 0.22; float3 w = YourWindow(D.xz, part); float dots = lerp(1.35 - 0.9 * dot(frac(px2) - 0.5, frac(px2) - 0.5) * 2.2, 1, saturate(foot * 5)); s.col = 0.01; s.gloss = 0.35; s.glow = w * 2.1 * dots; }
        else { float k = H1(b * 3.7 + floor(D.x)); s.col = part == 1 ? float3(0.05, 0.052, 0.055) : part == 2 ? float3(0.21, 0.125, 0.07) * (0.6 + 0.5 * H1(D.x * 3 + b)) * (abs(frac(P.z / 2.6) - 0.5) < 0.035 ? 0.25 : 1) : part == 3 ? float3(0.12, 0.10, 0.09) : part == 4 ? 0.045 : part == 5 ? 0.02 : float3(0.30, 0.31, 0.32) * (0.55 + 0.5 * k); if (part == 0 && abs(n.z) < 0.5) s.col *= abs(frac(P.z / 0.7) - 0.5) < 0.2 ? 0.55 : 1; s.gloss = part == 0 ? 0.25 : 0.05; if (part == 5) s.glow = float3(1.0, 0.03, 0.01) * 9 * (0.35 + 0.65 * smoothstep(0.2, 0.8, 0.5 + 0.5 * sin(kEye.w * 2.4 + b))); }

        // ---- light: the last sun, the sky, the street's own glow
        const float3 N = s.n; float ndl = saturate(dot(N, kSunW.xyz)); float lit = ndl > 0.001 ? SoftLit(q + n * 1.6 + kSunW.xyz * 1.5, dither) : 0; const float open = kind == 2 ? 0.35 : lerp(0.34, 1.0, saturate(q.z / 340)); float ao = 1;
        {   // corners and creases, from what is stored in nearby pixels
            float hid = 0; const float reach = clamp(P.w * 0.035, 2.5, 26); float3 here = kEye.xyz + ray * P.w, NN = TurnTo(n, P.y, kBend); [unroll] for (int k = 0; k < 7; k++) { float a = (k + dither) * 2.39996, r = sqrt((k + 0.5) / 7.0) * reach / (P.w * kUp.w * 2); float2 uv = i.uv + float2(cos(a) * kPix.y / kPix.x, sin(a)) * r; float w = gPlace[int2(uv * kPix.xy)].w; if (w <= 0) continue; float2 e = float2(uv.x * 2 - 1, 1 - uv.y * 2); float3 to = kEye.xyz + normalize(kFw.xyz + e.x * kRt.w * kRt.xyz + e.y * kUp.w * kUp.xyz) * w - here; float l = length(to); hid += saturate(dot(to / max(l, 1e-3), NN) - 0.06) * saturate(1.6 - l / reach); } ao = saturate(1 - hid / 7 * 1.9);
        }
        float3 skyl = lerp(float3(0.10, 0.10, 0.14), float3(0.17, 0.25, 0.46), saturate(N.z * 0.5 + 0.5)) * open; skyl += float3(0.34, 0.16, 0.07) * open * saturate(0.25 + 0.75 * dot(N.xy, kSunW.xy)) * 0.8; float3 L = skyl * ao * s.shade * 0.85 + SUNC * ndl * lit * s.shade; float3 shine = SUNC * lit * pow(saturate(dot(N, normalize(kSunW.xyz - view))), lerp(12, 260, s.gloss)) * s.gloss * 1.2;
        if (q.z < 60 && abs(q.x) < 80)
        {   // street lamps and shop light
            [unroll] for (int k = 0; k < 4; k++) { float side = k & 1 ? 1 : -1, base1 = side > 0 ? -288 : -340, y = base1 + 104 * (round((q.y - base1) / 104 - 0.5) + (k >> 1)); float3 to = float3(side * 21.5, y, 25.4) - q; float l2 = dot(to, to), nl = saturate(dot(N, to) / sqrt(l2)); float cone = smoothstep(0.05, 0.55, to.z / sqrt(l2)); L += float3(1.0, 0.62, 0.30) * nl * cone * 520 / (l2 + 40) * kMore.z * ao; float3 hv = normalize(to / sqrt(l2) - view); shine += float3(1.0, 0.66, 0.34) * pow(saturate(dot(N, hv)), lerp(20, 380, s.gloss)) * s.gloss * cone * 300 / (l2 + 60) * kMore.z; }
            float shopd = 50 - abs(q.x); L += float3(1.0, 0.66, 0.36) * 0.75 * exp(-abs(shopd) * 0.09) * exp(-q.z * 0.10) * (0.4 + 0.6 * smoothstep(0.35, 0.65, tNoise.SampleLevel(sWrap, float2(q.y * 0.004, q.x > 0 ? 0.3 : 0.7), 2).r)) * ao;
        }
        const float bentBy = saturate(abs(Roll(P.y, kTwist)) * 1.2 + (kBend.y > 0 ? max(P.y - kBend.x, 0) / kBend.y : 0)); shine = min(shine, lerp(12, 0.8, bentBy));
        c = s.col * L + shine + s.glow;
        [branch] if (s.gloss > 0.12)
        {   // mirrors: first look for the reflected thing in the picture itself, then fall back on sky and skyline
            float3 r = reflect(view, N); float fres = lerp(0.045, 1, pow(1 - saturate(-dot(view, N)), 5)); if (gBuild[b].type > 1.5 && gBuild[b].type < 2.5 && kind == 0) fres = max(fres, 0.30); float3 ref = CityRound(q, r, 0.03 + 0.2 * (1 - s.gloss)); const float block = kind == 3 ? 1 : saturate(q.z / 200 + 0.35); ref *= block;
            if (kind == 3 || kind == 4 || (kind == 0 && P.w < 700))
            {
                float3 rw = TurnTo(r, P.y, kBend), o = kEye.xyz + ray * P.w + TurnTo(n, P.y, kBend) * 0.15; float st = 1.0 + 0.5 * dither, l = st; [loop] for (int k = 0; k < 26; k++)
                {
                    float4 h = ToView(o + rw * l, kEye, kRt, kUp, kFw); if (h.w < 1) break; float2 uv = h.xy / h.w * float2(0.5, -0.5) + 0.5; if (any(uv < 0) || any(uv > 1)) break; float w = gPlace[int2(uv * kPix.xy)].w, me = length(o + rw * l - kEye.xyz);
                    if (w > 0 && me > w + 0.05 && me < w + st * 1.7 + 1.5) { float2 e = min(uv, 1 - uv); ref = lerp(ref, min(gOld.SampleLevel(sClamp, uv + gMove[int2(uv * kPix.xy)].zw, 0).rgb, 14), kMore.y * saturate(min(e.x, e.y) * 9)); break; }
                    st *= 1.24; l += st;
                }
            }
            ref = min(ref, lerp(14, 1.1, bentBy)); c += ref * fres * s.gloss * (kind == 3 ? 1.25 : 1) * lerp(1, s.shade, 0.5);
        }
    }
    // ---- air: haze that glows toward the sun, with real shafts where the light comes through between the towers
    { float shaft = 0; const float reach = min(far, 2600); const int K = 14; [loop] for (int k = 0; k < K; k++) { float t = reach * pow((k + dither) / K, 1.5); shaft += Lit(Unbend(kEye.xyz + ray * t, kBend)) * sqrt((k + dither) / K); } shaft *= 1.5 / K * (kBend.y > 0 ? lerp(0.35, 1, saturate(kBend.y / 9000)) : 1);
      float high = saturate(1 - (kEye.z + ray.z * min(far, 1500) * 0.5) / 2600), fog = 1 - exp(-far * 0.00016 * (0.35 + high) * (kBend.y > 0 ? lerp(0.55, 1, saturate(kBend.y / 9000)) : 1)); float g = saturate(dot(ray, kSunW.xyz)); float3 tone = lerp(float3(0.060, 0.080, 0.135), float3(0.60, 0.27, 0.11), 0.10 + 0.90 * g * g);
      if (P.w > 0) c = lerp(c, tone * 1.0, fog); c += float3(1.0, 0.52, 0.22) * shaft * (1 - exp(-reach * 0.0005)) * (0.16 + 0.75 * pow(g, 6)); }
    return float4(min(c, 40), 1);
}

// ---- joins this frame with the ones before it, following each thing as it moves
float4 PSCityJoin(VSOut i) : SV_Target       // t0 = this frame, t4 = movement, t6 = joined so far
{
    int2 p = int2(i.pos.xy); float3 c = t0[p].rgb, m1 = 0, m2 = 0; int2 best = p; float near1 = 1e9; [unroll] for (int k = 0; k < 9; k++) { int2 q = clamp(p + int2(k % 3 - 1, k / 3 - 1), 0, int2(kPix.xy) - 1); float3 s = t0[q].rgb; s /= 1 + max(s.r, max(s.g, s.b)); m1 += s; m2 += s * s; float w = gPlace[q].w; if (w > 0 && w < near1) { near1 = w; best = q; } }
    m1 /= 9; float3 sd = sqrt(max(m2 / 9 - m1 * m1, 0)); c /= 1 + max(c.r, max(c.g, c.b)); float2 mv; if (near1 < 1e8) mv = gMove[best].zw; else { float2 v = i.uv * 2 - 1; v.y = -v.y; float3 r = kFw.xyz + v.x * kRt.w * kRt.xyz + v.y * kUp.w * kUp.xyz; float4 o = float4(dot(r, kRt0.xyz) / kRt0.w, dot(r, kUp0.xyz) / kUp0.w, 1, dot(r, kFw0.xyz)); mv = (o.xy / max(o.w, 1e-3) - v) * float2(0.5, -0.5); }
    float2 uv = i.uv + mv; if (kMore.y < 0.5 || any(uv < 0) || any(uv > 1)) return float4(t0[p].rgb, 1); float3 h = gOld.SampleLevel(sClamp, uv, 0).rgb; h /= 1 + max(h.r, max(h.g, h.b)); h = clamp(h, m1 - sd * 1.25, m1 + sd * 1.25);
    c = lerp(h, c, 0.11 + 0.10 * saturate(length(mv * kPix.xy) / 24)); return float4(c / max(1 - max(c.r, max(c.g, c.b)), 0.02), 1);
}

// ---- a real shutter: everything smears along the way it moved
float4 PSCityBlur(VSOut i) : SV_Target       // t0 = joined picture, t4 = movement
{
    float2 mv = 0; float l0 = 0; [unroll] for (int k = 0; k < 9; k++) { float2 m = gMove[clamp(int2(i.pos.xy) + int2(k % 3 - 1, k / 3 - 1) * 9, 0, int2(kPix.xy) - 1)].zw; float l = dot(m, m); if (l > l0) { l0 = l; mv = m; } } float2 own = gMove[int2(i.pos.xy)].zw; mv = lerp(own, mv, 0.35) * kMore.w; float len = length(mv * float2(kPix.x / kPix.y, 1)); mv *= min(1, 0.09 / max(len, 1e-5));
    float3 c = 0; float j = frac(52.9829189 * frac(dot(i.pos.xy + 5.588 * fmod(kMore.x, 64), float2(0.06711056, 0.00583715)))) - 0.5; [loop] for (int s = 0; s < 12; s++) c += t0.SampleLevel(sMirror, i.uv + mv * ((s + 0.5 + j) / 12 - 0.5), 0).rgb; return float4(c / 12, 1);
}

// ---- the glass between you and it. t0 = desktop, t1 = the city
float3 CityBehind(float2 v, float2 size) { float2 uv = float2(v.x / size.x, -v.y) * 0.5 + 0.5; return t1.SampleLevel(sMirror, uv, 0).rgb; }
float4 PSMirror(VSOut i) : SV_Target
{
    float2 uv = i.uv + vJit.xy * 0.5 / vScreen; const float asp = vScreen.x / vScreen.y; float2 v = (uv * 2 - 1) * float2(asp, -1), w = v; float glint = 0, seam = 0;
    // mirrors that meet in the line you look along, so the city repeats around it: first two cities, then six
    const float2 hub = float2(0, 0.10) + float2(vMir2.x, vMir2.y);
    if (vMir3.x > 0.001) { float2 q = w - hub; float s = q.x + 2.6 * (1 - vMir3.x); if (s < 0) { q.x -= 2 * s; } seam = max(seam, vMir3.x * exp(-abs(s) * 700) * 0.4); w = q + hub; }
    if (vMir3.z > 0.001) { float2 q = Turn(w - hub, -vMir3.w); [unroll] for (int k = 0; k < 3; k++) { float a = (k == 1 ? -1 : 1) * 1.0472 + (k == 2 ? 1.0472 : 0); float2 n = float2(cos(a), sin(a)); float s = dot(q, n) + 2.6 * (1 - vMir3.z); if (s < 0) { q -= 2 * s * n; } seam = max(seam, vMir3.z * 0.7 * exp(-abs(s) * 700) * 0.4); } w = Turn(q, vMir3.w) + hub; }
    float3 c = CityBehind(w, float2(asp, 1)); c = lerp(c, c * float3(0.90, 0.97, 1.06), saturate(vMir3.x)); c += seam * float3(0.75, 0.85, 1.0) * 0.35;
    const float go = vMir.z, crack = vMir.x; if (go >= 0.999) return float4(c, 1); if (go <= 0.001 && crack <= 0.001) return float4(t0.SampleLevel(sClamp, i.uv, 0).rgb, 1);
    // your screen: a sheet of glass. Cracks run out from the middle, then pane after pane tips over and drops into the city
    float2 q = v * 2.7; q += (float2(tVol.SampleLevel(sWrap, float3(v * 0.7, 0.2), 0).r, tVol.SampleLevel(sWrap, float3(v * 0.7, 0.7), 0).r) - 0.5) * 0.9; float2 g = floor(q); float top = 0; float4 pane = 0; float edge = 9; float2 lean = 0;
    [loop] for (int k = 0; k < 25; k++)
    {
        float2 id = g + float2(k % 5 - 2, k / 5 - 2), o = id + 0.12 + 0.76 * float2(Hash(id + 1.3), Hash(id + 9.1)); float when = 0.08 + 0.55 * saturate(length(o) / 5.4) + 0.20 * Hash(id + 4.7), u = saturate((go - when * 0.8) / 0.30); if (u >= 1) continue;
        float drop = u * u, size = 1 - 0.92 * drop; float a = (Hash(id + 2.2) - 0.5) * 5 * drop; float2 tip = float2(cos(3.5 * drop * (Hash(id + 5.5) - 0.2)), cos(4.2 * drop * (Hash(id + 6.5) - 0.2))), at = o + float2(-o.x * 0.10, -0.9) * drop, l = Turn(q - at, -a) / (size * max(abs(tip), 0.08));
        if (dot(l, l) > 3.4) continue; float e = 9; [unroll] for (int j = 0; j < 9; j++) { if (j == 4) continue; float2 id2 = id + float2(j % 3 - 1, j / 3 - 1), o2 = id2 + 0.12 + 0.76 * float2(Hash(id2 + 1.3), Hash(id2 + 9.1)) - o; e = min(e, dot(0.5 * o2 - l, normalize(o2))); }
        if (e > 0 && 1 - drop > top) { top = 1 - drop; edge = e * size; lean = (float2(Hash(id + 21.7), Hash(id + 47.3)) - 0.5) * (0.05 * smoothstep(0, 0.4, crack * 6 - length(o)) + u); float2 back = v + (l - (q - o)) / 2.7; pane = float4(back, u, Hash(id + 63.1)); }
    }
    if (top <= 0) return float4(c, 1);
    float2 at = pane.xy + lean * 0.22; float3 d = t0.SampleLevel(sClamp, float2(at.x / asp, -at.y) * 0.5 + 0.5, 0).rgb; float run = smoothstep(0, 0.35, crack * 6.5 - length(q)), th = 2.4 / vScreen.y * 2.7; d *= 1 - 0.55 * smoothstep(0, 0.9, pane.z);
    d = lerp(d, c * 0.8 + d * 0.25, 0.65 * smoothstep(0.05, 0.8, pane.z)); d += run * (float3(0.70, 0.82, 0.95) * (0.08 + 0.55 * pane.w * pane.w) * exp(-edge / (th * 0.55)) + 0.018 * exp(-edge * 22) + pow(saturate(0.5 + 0.5 * sin(lean.x * 90 + v.x * 3 + v.y * 2 + time)), 14) * 0.035); d -= run * 0.22 * d * exp(-edge / (th * 4));
    return float4(d, 1);
}
