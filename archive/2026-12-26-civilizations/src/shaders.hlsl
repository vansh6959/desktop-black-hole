// Units: 1 = Schwarzschild radius (rs). Light travels along real Schwarzschild null geodesics.
// The camera looks down -z with parallel rays; the desktop is a plane ZB behind the hole.

cbuffer CB : register(b0)
{
    float2 center;     // hole centre, target pixels
    float  pxPerRs;    // on-screen size of one rs
    float  time;       // seconds
    float2 screen;     // target size, pixels
    float  elevation;  // camera angle above the disk plane
    float  roll;       // disk rotation in the screen plane
    float2 srcTexel;   // bloom source texel size
    float  exposure;
    float  palette;    // 0 Gargantua, 1 blood, 2 quasar, 3 ash
    float4 past;       // x = delay at the hole in seconds, y = age of newest slice, z = its index, w = slices filled
    float  feed;       // 0..1, how violently it is feeding (jets)
    float  dread;      // 0..1, how much the rest of the screen darkens
    float  pulse;      // heartbeat
    float  shock;      // radius of the shock wave in rs, negative = none
    float  hq;         // 1 on a strong graphics card
    float  spin;       // spin of the hole in rs: 0 = still, 0.5 = the fastest possible
    float  isco;       // innermost stable orbit for that spin
    float  cbPad;
};

static const float PI = 3.14159265;
static const float R_INFL = 16.0;   // radius of the warped region
static const float ZB = 12.0;       // distance from hole to desktop
static const float DISK_IN = 3.0;   // where the gas has its reference brightness
static const float DISK_OUT = 9.5;
static const float R_MAP = 13.0;     // half-width of the gas image
static const float B_CRIT = 2.598;  // light aimed closer than this never escapes
static const float CLOCK = 11.5;    // light crosses this many rs per second here, as around a hole of about 9000 suns.
                                    // The orbiting gas and the late light both run on this one clock.

Texture2D t0 : register(t0);
Texture2D t1 : register(t1);
Texture2D t2 : register(t2);
SamplerState sClamp  : register(s0);
SamplerState sMirror : register(s1);
SamplerState sWrap   : register(s2);

struct VSOut { float4 pos : SV_Position; float2 uv : TEXCOORD0; };

VSOut VSMain(uint id : SV_VertexID)
{
    VSOut o;
    o.uv = float2((id << 1) & 2, id & 2);
    o.pos = float4(o.uv * float2(2, -2) + float2(-1, 1), 0, 1);
    return o;
}

// ---- Tracing light around a spinning hole (Kerr) ----
struct Path { float2 dispXY; float lambda, trip, reach; float3 when; float4 hit[3]; };   // trip, when = travel time of the light in rs/c

static const float ROOT = sqrt(max(1 - 4 * spin * spin, 1e-4));
static const float R_HOLE = 0.5 * (1 + ROOT), R_INNER = 0.5 * (1 - ROOT);     // outer and inner horizon

// How far around the spin drags things, summed from r outwards.
float Drag(float s, float r) { return s / ROOT * log((r - R_INNER) / (r - R_HOLE)); }
float Lag(float r) { return (R_HOLE * log(max(r - R_HOLE, 1e-4)) - R_INNER * log(max(r - R_INNER, 1e-4))) / ROOT; }
float Around(float3 x) { float a2 = spin * spin, w = dot(x, x) - a2; return sqrt(0.5 * (w + sqrt(w * w + 4 * a2 * x.z * x.z))); }
float2 Swing(float2 p, float a) { float s, c; sincos(a, s, c); return float2(p.x * c - p.y * s, p.x * s + p.y * c); }

// Hamilton's equations for light in Kerr-Schild coordinates, spin s along z.
void Slope(float3 x, float3 p, float E, float s, out float3 dx, out float3 dp, out float dt)
{
    float r = Around(x), r2 = r * r, a2 = s * s, A = r2 + a2, S = r2 * r2 + a2 * x.z * x.z, f = r2 * r / S;
    float3 l = float3((r * x.x + s * x.y) / A, (r * x.y - s * x.x) / A, x.z / r);
    float P = E + dot(l, p), flat = x.x * p.x + x.y * p.y;
    dx = p - f * P * l; dt = E + f * P;
    float3 dr = float3(x.x / A, x.y / A, x.z / r2) / (r * (x.x * x.x + x.y * x.y) / (A * A) + x.z * x.z / (r2 * r));
    float3 df = (3 * r2 * S - 4 * r2 * r2 * r2) / (S * S) * dr + float3(0, 0, -2 * a2 * x.z * r2 * r / (S * S));
    float N = r * flat + s * (x.y * p.x - x.x * p.y);
    float3 dL = float3((r * p.x - s * p.y) / A, (r * p.y + s * p.x) / A, p.z / r) + (flat / A - 2 * r * N / (A * A) - x.z * p.z / r2) * dr;
    dp = 0.5 * df * P * P + f * P * dL;
}

float3 IntoField(float3 X, float s) { float r = Around(X); return float3(Swing(X.xy, atan2(s, r) - Drag(s, r)), X.z); }

// b = where on the picture we look, y up, with the spin axis n leaning by the camera's elevation.
Path TraceRay(float2 b)
{
    Path o = (Path)0;
    float4 hits[3] = { (float4)0, (float4)0, (float4)0 };
    float when[3] = { 0, 0, 0 };
    int count = 0;
    float se, ce; sincos(elevation, se, ce);
    // picture axes written in the hole's own frame: x = right, y = away in the disk plane, z = spin axis
    const float3 ex = float3(1, 0, 0), ey = float3(0, se, ce), ez = float3(0, -ce, se);
    // Following light backwards is the same as sending it forwards past a hole that spins the other way.
    const float s = -spin;

    float3 X = b.x * ex + b.y * ey + 20 * ez, x = IntoField(X, s), v = (IntoField(X - 0.5 * ez, s) - IntoField(X + 0.5 * ez, s));
    float r = Around(x), rs0 = r, clock = 0;
    float3 p;
    {
        float A = r * r + s * s, f = r * r * r / (r * r * r * r + s * s * x.z * x.z);
        float3 l = float3((r * x.x + s * x.y) / A, (r * x.y - s * x.x) / A, x.z / r);
        float L = dot(l, v), vt = (f * L + sqrt(f * f * L * L + (1 - f) * (dot(v, v) + f * L * L))) / (1 - f);
        p = (v + f * (vt + L) * l) / (vt - f * (vt + L));
    }
    o.lambda = -(x.x * p.y - x.y * p.x);
    o.reach = -1;

    [loop] for (int i = 0; i < 420; i++)
    {
        float h = clamp(0.07 * r, 0.01, 0.7), t1, t2, t3, t4;
        float3 a1, a2, a3, a4, b1, b2, b3, b4;
        Slope(x, p, 1, s, a1, b1, t1);
        Slope(x + a1 * h * 0.5, p + b1 * h * 0.5, 1, s, a2, b2, t2);
        Slope(x + a2 * h * 0.5, p + b2 * h * 0.5, 1, s, a3, b3, t3);
        Slope(x + a3 * h, p + b3 * h, 1, s, a4, b4, t4);
        float3 y = x + h / 6 * (a1 + 2 * a2 + 2 * a3 + a4), q = p + h / 6 * (b1 + 2 * b2 + 2 * b3 + b4);
        float tick = h / 6 * (t1 + 2 * t2 + 2 * t3 + t4), rq = Around(y);

        if (x.z * y.z < 0 && count < 3)
        {
            float f = x.z / (x.z - y.z);
            float3 c = lerp(x, y, f), d = lerp(a1, a4, f);
            float rc = sqrt(max(dot(c.xy, c.xy) - s * s, 0.01));
            if (rc > R_HOLE * 1.03 && rc < DISK_OUT + 1)
            {
                // where it crosses the disk, turned into the frame that falls in with the gas, and how it slants through
                float turn = 2 * Drag(s, max(rc, R_HOLE + 0.08)) - atan2(s, rc);
                float2 slant = Swing(d.xy, turn) / max(abs(d.z), 1e-3);
                slant *= min(1, 5 / max(length(slant), 1e-3));
                hits[count] = float4(rc * normalize(Swing(c.xy, turn)), slant);
                when[count] = clock + tick * f - (Lag(rc) - Lag(rs0));
                count++;
            }
        }
        if (rq < R_HOLE * 1.015) break;                                     // swallowed
        float z0 = dot(x, ez), z1 = dot(y, ez);
        if (z1 < -ZB)                                                       // reached the screen
        {
            float f = (z0 + ZB) / (z0 - z1); float3 e = lerp(x, y, f); float re = Around(e);
            e.xy = Swing(e.xy, Drag(s, re) - atan2(s, re));
            o.dispXY = float2(dot(e, ex), dot(e, ey)) - b;
            o.trip = clock + tick * f - (Lag(re) - Lag(rs0)); o.reach = 1;
            break;
        }
        if (rq > 21.0 && dot(y, a4) > 0) { o.reach = 0; break; }            // flung sideways or back: meets no screen
        x = y; p = q; r = rq; clock += tick;
    }
    o.hit = hits; o.when = float3(when[0], when[1], when[2]);
    return o;
}

// The bent desktop: where each line of sight ends up, how late its light is, and whether it gets there (-1 = swallowed).
// Off-centre and lopsided, because space itself is dragged around. Only re-run when the angle or the spin changes.
float4 PSBend(VSOut i) : SV_Target
{
    Path p = TraceRay((i.uv * 2 - 1) * float2(R_INFL, -R_INFL));
    float late = max(p.trip - 33.4322, 0);
    if (p.reach > 0) return float4(clamp(p.dispXY, -200, 200), late, smoothstep(34, 18, late));
    return float4(0, 0, 0, p.reach);
}

struct TraceOut { float4 a : SV_Target0; float4 b : SV_Target1; float4 c : SV_Target2; float4 lambda : SV_Target3; };

// Where each sight line meets the gas. Only re-run when the angle or the spin changes.
TraceOut PSTrace(VSOut i)
{
    Path p = TraceRay((i.uv * 2 - 1) * float2(R_MAP, -R_MAP));
    TraceOut o;
    o.a = p.hit[0]; o.b = p.hit[1]; o.c = p.hit[2]; o.lambda = float4(p.lambda, p.when - 20);
    return o;
}

// ---- The gas ----
Texture2D tNoise : register(t3);
Texture2D<float4> tLambda : register(t4);

float3 Heat(float T)
{
    if (palette < 0.5)          // Gargantua: a cool disk, about as hot as the Sun's surface. Amber, cream, white.
    {
        float x = saturate(T / 8200);
        float3 c = lerp(float3(0.30, 0.10, 0.03), float3(0.95, 0.47, 0.19), smoothstep(0.08, 0.42, x));
        c = lerp(c, float3(1.0, 0.72, 0.45), smoothstep(0.38, 0.66, x));
        return lerp(c, float3(1.0, 0.91, 0.79), smoothstep(0.62, 1.0, x));
    }
    if (palette < 1.5)          // blood: black, dark red, ember, white-hot
    {
        float x = saturate(T / 8200);
        float3 c = lerp(float3(0.10, 0.000, 0.002), float3(0.62, 0.012, 0.006), smoothstep(0.10, 0.34, x));
        c = lerp(c, float3(1.0, 0.13, 0.015), smoothstep(0.30, 0.52, x));
        c = lerp(c, float3(1.0, 0.48, 0.13), smoothstep(0.50, 0.74, x));
        return lerp(c, float3(1.0, 0.90, 0.74), smoothstep(0.72, 1.0, x));
    }
    if (palette < 2.5)          // quasar: violet edges, electric blue, white
    {
        float x = saturate(T / 8200);
        float3 c = lerp(float3(0.10, 0.01, 0.28), float3(0.16, 0.16, 1.0), smoothstep(0.15, 0.5, x));
        return lerp(c, float3(0.72, 0.90, 1.0), smoothstep(0.5, 0.95, x));
    }
    return lerp(float3(0.35, 0.36, 0.40), 1, saturate(T / 8000));    // ash
}

float Grain(float2 uv, float2 freq, float footprint)
{
    return tNoise.SampleGrad(sWrap, uv, float2(freq.x * footprint, 0), float2(0, freq.y * footprint)).r;
}

// The gas as it really moves: circling outside the last stable orbit, and inside it plunging with the energy and spin it had there.
void Flow(float r, out float ut, out float uphi, out float ur)
{
    float a = spin, R = max(r, isco), k = a * 0.7071068 / (R * sqrt(R)), N = sqrt(max(1 - 1.5 / R + 2 * k, 1e-4));
    float E = (1 - 1 / R + k) / N, L = 0.7071068 * sqrt(R) * (1 - 2 * k + a * a / (R * R)) / N, D = max(r * r - r + a * a, 0.004);
    ut = ((r * r + a * a + a * a / r) * E - a / r * L) / D;
    uphi = ((1 - 1 / r) * L + a / r * E) / D;
    ur = r < isco ? -sqrt(max(E * E - 1 + 1 / r + (a * a * (E * E - 1) - L * L) / (r * r) + (L - a * E) * (L - a * E) / (r * r * r), 0)) : 0;
}
float Orbit(float r) { float t, p, q; Flow(max(r, R_HOLE * 1.02), t, p, q); return p / t; }       // turns seen from far away

// Turbulence dragged around by the orbit. Two layers trade places so the shear never winds up endlessly.
float Gas(float r, float phi, float z, float foot, float om, float now)
{
    const float T = 5.0;
    float shear = abs(Orbit(r + 0.02) - om) / 0.02 * CLOCK; om *= CLOCK; float fu0 = 1 / (2 * PI * r);
    float sum = 0, norm = 0;
    [unroll] for (int k = 0; k < 2; k++)
    {
        float ph = frac(now / T + 0.5 * k), w = 1 - abs(ph * 2 - 1), fu = fu0 + 0.5 * shear * abs(ph - 0.5) * T / (2 * PI);   // wound-up gas blurs into streaks
        float a = (phi - om * (ph - 0.5) * T) / (2 * PI), s = 0.37 * k;
        float warp = Grain(float2(a + s, r * 0.11 + s), float2(fu, 0.11), foot) - 0.5;
        float n1 = Grain(float2(a * 2 + warp * 0.10 + s, r * 0.27 + z * 0.5 + 0.21 * k), float2(2 * fu, 0.27), foot);
        float n2 = Grain(float2(a * 5 + warp * 0.16, r * 0.62 + warp * 0.3 + z * 1.1 + s), float2(5 * fu, 0.62), foot);
        float n3 = Grain(float2(a * 13 + 0.4, r * 1.1 + warp * 0.5 + z * 1.9 + s), float2(13 * fu, 1.1), foot);
        float ridge = 1 - abs(2 * n2 - 1);                      // sharp filaments
        sum += w * (n1 * 0.46 + ridge * 0.26 + n3 * 0.28 - 0.56);
        norm += w * w;
    }
    return sum / sqrt(norm) + 0.56;
}

// Gargantua's gas: old, calm and sheared into thousands of silky rings.
float Silk(float r, float phi, float z, float foot, float om, float now)
{
    const float T = 8.0;
    float shear = abs(Orbit(r + 0.02) - om) / 0.02 * CLOCK; om *= CLOCK; float fu0 = 1 / (2 * PI * r), sum = 0, norm = 0;
    [unroll] for (int k = 0; k < 2; k++)
    {
        float ph = frac(now / T + 0.5 * k), w = 1 - abs(ph * 2 - 1), fu = fu0 + 0.5 * shear * abs(ph - 0.5) * T / (2 * PI);   // wound-up gas blurs into streaks
        float a = (phi - om * (ph - 0.5) * T) / (2 * PI), s = 0.37 * k;
        float warp = Grain(float2(a + s, r * 0.09 + s), float2(fu, 0.09), foot) - 0.5;
        float n1 = Grain(float2(a + s, r * 0.21 + warp * 0.10 + z * 0.4), float2(fu, 0.21), foot);
        float n2 = Grain(float2(a * 2 + s, r * 0.83 + warp * 0.35 + z * 0.9), float2(2 * fu, 0.83), foot);
        float n3 = Grain(float2(a * 3 + 0.4, r * 2.30 + warp * 0.8 + z * 1.6 + s), float2(3 * fu, 2.30), foot);
        float n4 = Grain(float2(a * 9 + s, r * 1.30 + warp * 0.6 + z * 2.0), float2(9 * fu, 1.30), foot);
        sum += w * (n1 * 0.34 + n2 * 0.28 + n3 * 0.24 + n4 * 0.14 - 0.5);
        norm += w * w;
    }
    return sum / sqrt(norm) + 0.5;
}

float4 Disk(float4 hit, float lambda, float when, float b, int order, float dither)
{
    float now = time - when / CLOCK;                       // the light left the gas earlier: rings show an older disk
    float r0 = length(hit.xy);
    if (r0 < 0.5) return float4(0, 0, 0, 1);
    float foot = (2 * R_MAP / 2048.0) * (order == 0 ? 1.5 : order == 1 ? 4 : 10);
    int layers = hq > 0.5 ? (order == 0 ? 12 : order == 1 ? 7 : 2) : (order == 0 ? 3 : 1);
    float side = order == 1 ? 1 : -1, trans = 1;
    float3 col = 0;

    [loop] for (int i = 0; i < layers; i++)                     // front to back through the thickness
    {
        float s = layers == 1 ? 0 : ((i + dither) / layers) * 2 - 1;
        float H = (palette < 0.5 ? 0.024 : 0.05) * r0 * smoothstep(1.2, 4, r0) + 0.01;
        float2 q = hit.xy + hit.zw * s * H;
        float r = max(length(q), R_HOLE * 1.02);
        if (r > DISK_OUT || trans < 0.015) continue;             // nothing there, or nothing left to see
        float phi = atan2(q.y, q.x), z = side * s * H;

        // Exact shift of the light: gravity, motion and dragged space together.
        float ut, uphi, ur; Flow(r, ut, uphi, ur);
        float D = max(r * r - r + spin * spin, 0.004), se = sin(elevation), carter = b * b - lambda * lambda - spin * spin * se * se;
        float reach = r * r + spin * spin - spin * lambda;
        float kr = -sign(dot(hit.xy, hit.zw)) * sqrt(max(reach * reach - D * ((lambda - spin) * (lambda - spin) + carter), 0)) / D;   // climbing out or going round?
        float g = 1 / max(ut - lambda * uphi - kr * ur, 0.4);
        if (palette < 0.5)
        {
            // As in the film, the Doppler shift is mostly left out: true to life, one side would nearly vanish.
            float gs = lerp(sqrt(max(1 - 1 / r, 0)) * 1.12, g, 0.30);
            float n = saturate((Silk(r, phi, z, foot, Orbit(r), now) - 0.30) * 2.4);
            float body = smoothstep(isco * 0.86, isco * 1.05, r) * pow(smoothstep(DISK_OUT, DISK_OUT * 0.40, r), 1.3);
            float dn = body * (0.22 + 1.9 * n * n) * exp(-2.2 * s * s), al = 1 - exp(-dn * 6.0 / layers);
            float Tg = 7600.0 * pow(DISK_IN / r, 0.72) * gs * (0.84 + 0.28 * n);
            col += trans * al * 2.5 * pow(DISK_IN / r, 1.75) * gs * gs * (0.22 + 1.35 * n * n) * Heat(Tg);
            trans *= 1 - al;
            continue;
        }
        float wind = min(3 * r / isco, 2.4);
        float gas = Gas(r, phi + 3.4641 * sqrt(wind / (3 - wind)), z, foot, Orbit(r), now);

        float d = saturate((gas - 0.40) * 2.9);
        float dens = smoothstep(isco * 0.90, isco * 1.12, r) * smoothstep(DISK_OUT, DISK_OUT * 0.42, r) * (0.06 + 2.4 * d * d * (0.35 + d));
        // Threads of gas past the point of no return.
        float thread = saturate((gas - 0.60) * 5) * smoothstep(R_HOLE * 1.03, lerp(R_HOLE, isco, 0.4), r) * smoothstep(isco * 1.15, isco * 0.8, r);
        dens += 0.55 * thread;
        dens *= exp(-2.2 * s * s);

        float T = 6100.0 * pow(DISK_IN / max(r, 0.75 * isco), 0.55) * g * (0.72 + 0.55 * d);
        float I = 5.2 * pow(DISK_IN / max(r, 0.8 * isco), 2.1) * g * g * g * g * (0.12 + 1.5 * d * (0.4 + 0.6 * d));
        I /= 1 + 0.16 * I;                                       // the eye adjusts: keeps detail in the blinding inner gas
        float alpha = 1 - exp(-dens * 7.5 / layers);
        col += trans * alpha * I * Heat(T);
        trans *= 1 - alpha;
    }
    return float4(col, trans);
}

float Hash(float2 p) { p = frac(p * float2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return frac((p.x + p.y) * p.x); }

float4 PSDisk(VSOut i) : SV_Target
{
    int3 px = int3(i.pos.xy, 0);
    float4 ray = tLambda.Load(px); float lambda = ray.x, dither = Hash(i.pos.xy), b = length(i.uv * 2 - 1) * R_MAP;
    float4 c = Disk(t0.Load(px), lambda, ray.y, b, 0, dither);
    float3 col = c.rgb; float trans = c.a;
    if (trans > 0.01) { c = Disk(t1.Load(px), lambda, ray.z, b, 1, dither); col += trans * c.rgb; trans *= c.a; }
    if (trans > 0.01) { c = Disk(t2.Load(px), lambda, ray.w, b, 2, dither); col += trans * c.rgb; trans *= c.a; }
    return float4(min(col, 60), trans);
}

// ---- Bloom ----
float4 PSDown(VSOut i) : SV_Target
{
    float3 c = 0;
    c += t0.Sample(sClamp, i.uv + srcTexel * float2(-1, -1)).rgb;
    c += t0.Sample(sClamp, i.uv + srcTexel * float2( 1, -1)).rgb;
    c += t0.Sample(sClamp, i.uv + srcTexel * float2(-1,  1)).rgb;
    c += t0.Sample(sClamp, i.uv + srcTexel * float2( 1,  1)).rgb;
    return float4(c * 0.25, 1);
}

float4 PSUp(VSOut i) : SV_Target
{
    float3 c = 0;
    [unroll] for (int y = -1; y <= 1; y++)
        [unroll] for (int x = -1; x <= 1; x++)
            c += t0.Sample(sClamp, i.uv + srcTexel * float2(x, y)).rgb * (2 - abs(x)) * (2 - abs(y));
    return float4(c / 16, 1);
}

// ---- Time: the screen's recent past, one slice every 1/PAST_HZ seconds ----
Texture2DArray tPast : register(t6);
static const float PAST_HZ = 15.0;      // must match kPastHz in main.cpp
static const int PAST_SLICES = 45;      // must match kPastSlices

float4 PSCopy(VSOut i) : SV_Target { return float4(t0.SampleLevel(sClamp, i.uv, 0).rgb, 1); }

float3 Slice(float2 uv, float2 gx, float2 gy, int back)
{
    uint s = uint((int)past.z - back + PAST_SLICES) % uint(PAST_SLICES);
    return tPast.SampleGrad(sMirror, float3(uv, s), gx, gy).rgb;
}

// The screen as it was `delay` seconds ago.
float3 Past(float3 live, float2 uv, float2 gx, float2 gy, float delay)
{
    if (delay < past.y) return lerp(live, Slice(uv, gx, gy, 0), delay / past.y);
    float p = min((delay - past.y) * PAST_HZ, past.w - 1);
    int i = (int)p;
    return lerp(Slice(uv, gx, gy, i), Slice(uv, gx, gy, min(i + 1, (int)past.w - 1)), smoothstep(0.25, 0.75, p - i));
}

// ---- A window being swallowed: a fine grid where every point falls on its own ----
cbuffer SpriteCB : register(b1)
{
    float4 sRect;      // pixels
    float2 sHole;
    float2 sShift;
    float2 sScreen;
    float  sTime;      // seconds since the fall began
    float  sRs;
    float  sMaxR;      // distance of the farthest corner
    float  sPad0;
    float2 sPad;
};
static const uint GRID_X = 128, GRID_Y = 96;    // must match kGrid in main.cpp
static const float T_NEAR = 0.45, T_FAR = 1.9;

// Gravitational redshift of something hovering at r: light loses energy climbing out, blue dies first.
float3 Sink(float r) { float g = sqrt(saturate(1 - 1 / max(r, 1.0001))); return float3(g * g, g * g * g * g, g * g * g * g * g * g); }

struct SpriteOut { float4 pos : SV_Position; float2 uv : TEXCOORD0; float3 fall : TEXCOORD1; };

SpriteOut VSSprite(uint id : SV_VertexID)
{
    uint cell = id / 6, c = id % 6;
    uint2 corner = uint2(c == 1 || c == 2 || c == 4, c == 2 || c == 4 || c == 5);
    float2 uv = float2(cell % GRID_X + corner.x, cell / GRID_X + corner.y) / float2(GRID_X, GRID_Y);

    float2 p = lerp(sRect.xy, sRect.zw, uv) + sShift - sHole;
    float r0 = length(p);
    // Near points drop first and fastest, which is what stretches things (tidal force).
    float u = saturate(sTime / lerp(T_NEAR, T_FAR, saturate(r0 / sMaxR)));
    float k = pow(saturate(1 - pow(u, 2.2)), 2.0 / 3.0);
    float a = 1.5 * log(max(k, 0.03));              // swirl the same way as the disk
    float2 q = k * float2(p.x * cos(a) - p.y * sin(a), p.x * sin(a) + p.y * cos(a));

    // Seen from outside nothing ever crosses the horizon: it slows, piles up there, reddens and fades.
    float L = length(q) / sRs, froze = 1 + 0.5 * log(1 + exp(min((L - 1) * 2, 40)));
    q *= lerp(1, froze / max(L, 1e-3), saturate((1 - k) * 4));

    SpriteOut o;
    o.pos = float4((q + sHole) / sScreen * float2(2, -2) + float2(-1, 1), 0, 1);
    o.uv = uv;
    o.fall = float3(k, length(q) / sRs, smoothstep(1.0, 0.80, u));
    return o;
}

float4 PSSprite(SpriteOut i) : SV_Target
{
    float3 c = t0.Sample(sClamp, i.uv).rgb;
    float falling = saturate((1 - i.fall.x) * 8);
    c *= lerp(1, Sink(i.fall.y), falling);
    float alpha = lerp(1, i.fall.z, falling);
    // Windows 11 rounded corners
    float2 size = sRect.zw - sRect.xy;
    float2 d = abs(i.uv - 0.5) * size - (size * 0.5 - 8);
    alpha *= saturate(8.5 - length(max(d, 0)));
    return float4(c * alpha, alpha);
}

struct DustOut { float4 pos : SV_Position; float4 col : COLOR; float2 uv : TEXCOORD0; };

float3 ToSrgb(float3 c)
{
    c = saturate(c);
    return c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1 / 2.4) - 0.055;
}

float3 ToLinear(float3 c) { return c <= 0.04045 ? c / 12.92 : pow(abs(c + 0.055) / 1.055, 2.4); }

float3 Tonemap(float3 x)
{
    return saturate((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14));
}

// ---- End of the World ----
cbuffer DoomCB : register(b2)
{
    float2 dScreen;
    float2 dHole;
    float  dRs;
    float  dFall;      // clock for the fall
    float  dHeal;      // 0 .. 1 while the real desktop fades back in
    float  dMaxR;
    float  dStars;
    float  dDot;
    float  dPad0;
    float  dClock;
    float  dHq;
    float  dPad1;
    float2 dPad;
};
Texture3D tVol : register(t8);

Texture2D<uint> tId : register(t7);     // which window owns each pixel

struct ShardIn
{
    float2 home : HOME; float2 center : CENTER; float onset : ONSET; float rnd : RND; uint group : GROUP;
};
struct ShardOut
{
    float4 pos : SV_Position; float2 home : TEXCOORD0; float3 fx : TEXCOORD1; nointerpolation uint group : GROUP;
};

float2 Turn(float2 p, float a) { float s, c; sincos(a, s, c); return float2(p.x * c - p.y * s, p.x * s + p.y * c); }

ShardOut VSShard(ShardIn i)
{
    ShardOut o;
    float2 q;
    {
        float tau = dFall - i.onset;
        float pre = smoothstep(-0.7, 0, tau);       // tremble and crack before letting go
        float2 shake = pre * 2.5 * float2(sin(dClock * 47 + i.rnd * 90), sin(dClock * 53 + i.rnd * 70));
        float2 p = i.center - dHole + shake
            + Turn(i.home - i.center, pre * 0.05 * (i.rnd - 0.5) + max(tau, 0) * (i.rnd - 0.5) * 2.6) * (1 - 0.03 * pre);
        float u = saturate(tau / (0.7 + 0.9 * saturate(length(p) / dMaxR)));
        float k = pow(saturate(1 - pow(u, 2.2)), 2.0 / 3.0);
        p = Turn(p * k, 1.3 * log(max(k, 0.03)));
        q = dHole + p;
        o.fx = float3(k, length(p) / dRs, 0);
    }
    o.pos = float4(q / dScreen * float2(2, -2) + float2(-1, 1), 0, 1);
    o.home = i.home;
    o.group = i.group;
    return o;
}

float4 PSShard(ShardOut i) : SV_Target
{
    if (tId.Load(int3(i.home, 0)) != i.group) discard;
    float3 c = t0.Sample(sClamp, i.home / dScreen).rgb;
    c *= lerp(1, Sink(i.fx.y), saturate((1 - i.fx.x) * 8));
    float alpha = lerp(1, smoothstep(0.2, 1.4, i.fx.y), saturate((1 - i.fx.x) * 8));
    return float4(c * alpha, alpha);
}

float3 Stars(float2 p, float cell, float density)
{
    float2 g = floor(p / cell), f = p / cell - g;
    float h = Hash(g + cell);
    if (h > density) return 0;
    float2 at = 0.2 + 0.6 * float2(Hash(g + 17.3), Hash(g + 41.7));
    float d = length(f - at) * cell, b = Hash(g + 5.1);
    float3 tint = lerp(float3(1, 0.8, 0.6), float3(0.65, 0.8, 1), Hash(g + 77.7));
    return tint * exp(-d * d / (0.7 + 1.4 * b)) * (0.45 + 1.1 * b * b) * (0.85 + 0.15 * sin(dClock * 3 + b * 60));
}

// Behind the dying screen: stars, the last dot, and finally the untouched desktop again.
float4 PSVoid(VSOut i) : SV_Target             // t0 = the real desktop
{
    float2 p = i.pos.xy;
    float d = length(p - dHole);
    float3 c = (Stars(p, 26, 0.22) + Stars(p + 300, 61, 0.35)) * dStars;
    c += dDot * (exp(-d * d / 7) + 0.16 * exp(-d / 14)) * float3(1, 0.93, 0.85);
    [branch] if (dHeal > 0)                       // light finds its way back, from the middle outward
    {
        float back = smoothstep(0, 1, saturate(dHeal * 1.5 - 0.5 * d / dMaxR));
        c = lerp(c, t0.SampleLevel(sClamp, p / dScreen, 0).rgb, back);
    }
    return float4(saturate(c), 1);
}

// ---- Final: t0 = bending, t1 = gas, t2 = bloom, t3 = desktop, t5 = noise, t6 = past. Premultiplied alpha. ----
// The desktop as light from it arrives here: bent, delayed, and with echoes near the hole.
float3 Desk(float2 uv, float2 gx, float2 gy, float b, float late)      // late = extra travel time in rs/c, from the traced rays
{
    float3 desk = tNoise.SampleGrad(sMirror, uv, gx, gy).rgb;
    float delay = past.x * late / CLOCK;
    [branch] if (delay > 0.001 && past.x > 0.001 && past.w >= 1)
    {
        float gap = 0.38 * smoothstep(0, 0.7, delay);          // the trailing ghosts are for show
        float3 sum = 0;
        float weight = 0.62;
        [unroll] for (int k = 0; k < 3; k++)
        {
            sum += weight * Past(desk, uv, gx, gy, delay + gap * k);
            weight *= 0.42;
        }
        desk = sum / (0.62 * (1 + 0.42 + 0.1764));
    }
    return desk;
}

Texture2D tJet : register(t5);
float3 Jets(float2 q, float veil)      // q = position in rs with the spin axis pointing up, veil = what the disk lets through
{
    float y = abs(q.y), wide = 0.30 + 0.12 * y;
    float n = tJet.SampleLevel(sWrap, float2(q.x * 0.10 / wide * 0.35 + 0.3, y * 0.07 - time * 0.55), 1).r;
    float m = tJet.SampleLevel(sWrap, float2(q.x * 0.22 / wide * 0.35 + 0.7, y * 0.19 - time * 1.1), 1).r;
    float x = (q.x + 0.10 * y * sin(y * 0.9 - time * 5) * 0.5) / wide + (n - 0.5) * 0.9;
    float body = exp(-x * x * 1.3) * (0.25 + 1.9 * n * m), core = exp(-x * x * 9);
    // Doppler beaming at 90% of light speed: the jet leaning towards us outshines the one leaning away.
    float lean = 0.9 * abs(sin(elevation)), away = pow((1 - lean) / (1 + lean), 3);
    bool nearer = q.y * sin(elevation) >= 0;
    float along = smoothstep(2.3, 5.0, y) * exp(-y / 7.5) * 1.5 * (nearer ? 1 : away * veil);
    return (body * Heat(4300) * 1.6 + core * Heat(8200) * 1.3) * along;
}

// The corona: thin gas at a billion degrees held above and below the inner disk by magnetic fields. Really X-rays, shown pale.
float3 Corona(float2 q, float b)
{
    float y = abs(q.y), cone = exp(-pow(abs(abs(q.x) - 1.1 - 0.55 * y) / (0.8 + 0.35 * y), 2)) * smoothstep(0.2, 1.4, y) * exp(-y / 1.9);
    float a = atan2(q.y, q.x) / (2 * PI);
    float n = tJet.SampleLevel(sWrap, float2(a * 2 + b * 0.06, b * 0.16 - time * 0.10), 1).r * tJet.SampleLevel(sWrap, float2(a * 5 - time * 0.03, b * 0.31 + 0.4), 1).r;
    return float3(0.72, 0.84, 1.0) * cone * (0.15 + 2.6 * n);
}

float4 PSComposite(VSOut i) : SV_Target
{
    float2 d = (i.pos.xy - center) / pxPerRs;          // rs, y down
    float b = length(d), rho = b / R_INFL;
    float2 dir = d / max(b, 1e-4);

    bool calm = palette < 0.5;                         // Gargantua is calm, every other look rages
    // Darkness spreading over the whole screen.
    float dark = dread * (0.16 + 0.34 * exp(-b * b / 500) + (calm ? 0.02 : 0.05) * pulse);
    if (rho >= 1) return float4(0, 0, 0, dark);

    float window = smoothstep(1.0, 0.45, rho);
    float2 q = Turn(float2(d.x, -d.y), -roll);          // the hole and its gas, turned to their current orientation
    float4 bend = t0.SampleLevel(sClamp, q / R_INFL * float2(0.5, -0.5) + 0.5, 0);
    float push = 0;
    if (shock > 0) push -= 1.3 * exp(-(b - shock) * (b - shock) * 2) * saturate(1.2 - shock / 14) * window;
    float2 uv = (center + (d + dir * push + Turn(bend.xy, roll) * float2(1, -1) * window) * pxPerRs) / screen;
    float2 gx = ddx(uv), gy = ddy(uv);
    // Gravity bends every colour alike and lensing keeps brightness, so light passing by is only bent and late, never tinted.
    float3 desk = Desk(uv, gx, gy, b, bend.z);
    float2 off = abs(uv - 0.5) - 0.5;                 // the tightly bent images near the shadow show nothing from beyond the screen
    desk *= lerp(1, smoothstep(0.03, 0, max(off.x, off.y)), smoothstep(6.0, 5.0, b));
    desk *= saturate(bend.w);                          // swallowed, or flung sideways so it never meets the screen

    float2 muv = float2(q.x, -q.y) / R_MAP * 0.5 + 0.5;
    float4 disk = t1.Sample(sClamp, muv);
    float3 glow = t2.SampleLevel(sClamp, muv, 0).rgb * smoothstep(R_MAP, R_MAP * 0.55, b);
    float hollow = lerp(0.04, 1, smoothstep(-1.0, -0.1, bend.w));   // keep the horizon truly black

    float3 light = calm ? disk.rgb * (1 + 0.5 * feed) + glow * 0.075 * (1 + feed) * hollow
                        : disk.rgb + glow * 0.045 * hollow + Jets(q, disk.a) * feed * smoothstep(1.0, 0.7, rho);
    light += Corona(q, b) * (calm ? 0.10 : 0.34) * disk.a * smoothstep(-0.3, 0.6, bend.w);
    float3 col = ToLinear(ToSrgb(desk) * (1 - dark)) * disk.a + Tonemap(light * exposure * (1 + (calm ? 0.04 : 0.16) * pulse));

    float alpha = smoothstep(1.0, 0.97, rho);
    float3 o = ToSrgb(col);
    o += (Hash(i.pos.xy + frac(time) * 91) - 0.5) * (1 / 255.0 + (calm ? 0.030 : 0.0) * sqrt(saturate(dot(light, 0.33))) * disk.a);   // film grain in the glow
    return float4(o * alpha, alpha + (1 - alpha) * dark);
}

// ---- Dust: your own pixels, peeled off the screen and falling in ----
DustOut VSDust(uint id : SV_VertexID)                 // t0 = desktop
{
    uint n = id / 6, c = id % 6;
    float2 corner = float2(c == 1 || c == 2 || c == 4, c == 2 || c == 4 || c == 5) * 2 - 1;
    float h1 = Hash(float2(n, 3.7)), h2 = Hash(float2(n, 11.3)), life = 2.2 + 3.5 * h1;
    float clock = time / life + h2, ph = frac(clock), turn = floor(clock);
    float h3 = Hash(float2(n + 0.5, turn * 7.1 + 1.9)), h4 = Hash(float2(n + 0.5, turn * 3.3 + 5.2));

    float r0 = lerp(3.5, 14.5, sqrt(h3)), a0 = h4 * 2 * PI;
    float k = pow(saturate(1 - pow(ph, 1.7)), 0.667), a = a0 + 1.9 * log(max(k, 0.02));
    float2 start = center + r0 * pxPerRs * float2(cos(a0), sin(a0));
    float2 dir = float2(cos(a), sin(a)), along = normalize(dir + 0.9 * float2(-dir.y, dir.x) * 1.0);
    float2 p = center + r0 * k * pxPerRs * dir;
    float size = (0.45 + 0.75 * h1 * h1 * h1) * clamp(pxPerRs / 34, 0.4, 1.6), stretch = 1 + 16 * ph * ph;
    p += (along * corner.x * stretch + float2(-along.y, along.x) * corner.y) * size;

    float3 own = t0.SampleLevel(sClamp, start / screen, 0).rgb;
    float3 ember = pow(abs(Heat(2500 + 5000 * ph)), 1 / 2.2);
    DustOut o;
    o.pos = float4(p / screen * float2(2, -2) + float2(-1, 1), 0, 1);
    o.col = float4(lerp(own * 1.25 + 0.05, ember, saturate(0.25 + 1.2 * ph)), smoothstep(0, 0.15, ph) * smoothstep(2.0, 6.0, r0 * k) * (0.35 + 0.65 * h1));
    o.uv = corner;
    return o;
}

float4 PSDust(DustOut i) : SV_Target
{
    float a = i.col.a * saturate(1.6 - 1.6 * dot(i.uv, i.uv) * 0.6);
    return float4(i.col.rgb * a, a);
}

// Deep space: a milky way and its stars.
float3 FarSky(float3 n, float foot, float rush)
{
    float3 g = float3(dot(n, normalize(float3(0.30, 0.86, 0.41))), dot(n, normalize(float3(0.95, -0.28, -0.10))), 0);
    float band = exp(-g.x * g.x * 13);
    float lod = clamp(log2(max(foot, 1e-4) * 60), 0, 5);
    float3 w = float3(tVol.SampleLevel(sWrap, n * 0.45 + 0.1, lod).r, tVol.SampleLevel(sWrap, n * 0.45 + 0.6, lod).r, 0.5) - 0.5;
    float n1 = tVol.SampleLevel(sWrap, n * 0.70 + w * 0.5 + 0.21, lod).r, n2 = tVol.SampleLevel(sWrap, n * 2.1 + w * 0.6, lod).r;
    float cloud = n1 * 0.62 + n2 * 0.38, dust = smoothstep(0.46, 0.70, tVol.SampleLevel(sWrap, n * 1.5 + w * 0.8 + 0.5, lod).r + 0.12 * band - 0.05);
    float3 c = lerp(float3(0.42, 0.52, 0.72), float3(1.0, 0.80, 0.58), saturate(band * 0.8 + (n1 - 0.5))) * (0.035 + 2.4 * band) * cloud * cloud * (1 - 0.82 * dust * band);
    c += float3(1.0, 0.84, 0.64) * exp(-g.x * g.x * 40) * exp(-(g.y - 0.2) * (g.y - 0.2) * 5) * 1.1 * cloud * (1 - 0.8 * dust);
    // stars: cells on a cube around us; they blur away where they would be smaller than a pixel
    [unroll] for (int k = 0; k < 2; k++)
    {
        float3 a = abs(n); float2 f = a.x > a.y && a.x > a.z ? n.yz / a.x : a.y > a.z ? n.xz / a.y + 3.3 : n.xy / a.z + 7.7;
        float cells = k ? 46 : 21; float2 q = f * cells, id = floor(q); q -= id;
        float h = Hash(id + 31 * k); float2 at = 0.2 + 0.6 * float2(Hash(id + 17.3), Hash(id + 41.7));
        float size = max(0.030, foot * cells * 0.75), d = length(q - at) / size;
        float mag = pow(Hash(id + 5.1), 6) * 5 + 0.25;
        if (h < (k ? 0.13 : 0.24)) c += exp(-d * d) * mag * min(1, 0.0022 / (size * size) + 0.01) * lerp(float3(1, 0.80, 0.62), float3(0.72, 0.84, 1), Hash(id + 77.7));
    }
    return c * (1 + 1.5 * rush);
}

// ---- Creation: cloud, star, supernova. The black hole itself is drawn afterwards, over this ----
cbuffer BirthCB : register(b3)
{
    float2 bScreen; float2 bHole;
    float  bTime;      // seconds since it began
    float  bHq;
    float  bCloud;     // 0 .. 1 how much gas there is
    float  bCloudR;    // its size, in half screen heights like every length here
    float  bStar;      // radius of the star
    float  bTemp;      // its surface temperature in kelvin
    float  bPuff;      // 0 = compact, 1 = swollen red supergiant
    float  bLight;
    float  bBlast;     // seconds since the shock broke out, negative before
    float  bDissolve;  // 0 .. 1 the desktop turning to gas
    float  bBack;      // 0 .. 1 the desktop returning
    float  bEmber;     // the hot core that is left
};

// The colour of something glowing at T kelvin, from a dull red ember to a blue giant.
float3 Glow(float T)
{
    float3 c = lerp(float3(0.55, 0.05, 0.01), float3(1.0, 0.27, 0.06), smoothstep(1500, 3000, T));
    c = lerp(c, float3(1.0, 0.56, 0.24), smoothstep(2900, 4300, T));
    c = lerp(c, float3(1.0, 0.87, 0.70), smoothstep(4200, 6200, T));
    return lerp(c, float3(0.58, 0.74, 1.0), smoothstep(6200, 14000, T));
}
float Vol(float3 p) { return tVol.SampleLevel(sWrap, p, 0).r; }

// A slowly turning cloud falling together, made of the colours that were on the screen.
float4 Cloud(float2 v, float2 pixel)
{
    if (bCloud <= 0.001) return float4(0, 0, 0, 1);
    float3 ro = float3(0, 0, -3.4), rd = normalize(float3(v, 3.4));
    float R = bCloudR, m = dot(ro, rd), disc = m * m - dot(ro, ro) + R * R;
    if (disc <= 0) return float4(0, 0, 0, 1);
    disc = sqrt(disc);
    float near = max(-m - disc, 0.1), far = -m + disc;
    int steps = bHq > 0.5 ? 44 : 10;
    float dt = (far - near) / steps, t = near + dt * frac(Hash(pixel) + bTime * 7.13), trans = 1;
    float s, c; sincos(1.12, s, c);
    float fall = smoothstep(0.5, 4.6, bTime), young = exp(-0.9 * max(bTime - 3.6, 0) * 0.4);
    float3 col = 0;
    [loop] for (int k = 0; k < steps && trans > 0.02; k++, t += dt)
    {
        float3 P = ro + rd * t; P.xy = Turn(P.xy, 0.22);
        float3 q = float3(P.x, P.y * c - P.z * s, P.y * s + P.z * c);           // y = spin axis
        float rho = length(q.xz), H = lerp(0.75, 0.10, fall) + 0.16 * rho;
        float2 w = Turn(q.xz, 1.9 * fall * log(rho + 0.10) + bTime * 0.30 / (rho + 0.35));
        float3 g = float3(w.x, q.y * 1.4, w.y) * (0.8 + 0.5 * fall);
        float n0 = Vol(g * 0.33 + 0.2), n1 = Vol(g * 0.95 + n0 * 0.5), n2 = Vol(g * 2.9 + n1 * 0.4);
        float n = n0 * 0.40 + n1 * 0.38 + n2 * 0.22;
        float body = exp(-q.y * q.y / (H * H)) * smoothstep(1, 0.45, length(P) / R);
        float dens = body * smoothstep(0.42, 0.72, n + 0.10 * exp(-rho * 3)) * bCloud;
        if (dens < 0.002) continue;
        float a = 1 - exp(-dens * dt * 7.5);
        float3 own = ToLinear(t0.SampleLevel(sClamp, 0.5 + w * float2(0.30, 0.42) + 0.03 * n2, 0).rgb);
        float3 dust = lerp(float3(0.30, 0.13, 0.07), float3(0.16, 0.22, 0.34), smoothstep(0.35, 0.65, n0));
        float core = (0.10 + 1.1 * fall) / (0.05 + 3.2 * dot(P, P));                  // lit from inside as the middle heats up
        float3 lit = lerp(float3(1.0, 0.50, 0.24), float3(0.75, 0.86, 1.0), smoothstep(4.2, 6.0, bTime));
        col += trans * a * (lerp(dust, own * 0.9 + dust * 0.25, 0.55) * 0.55 + lit * core * 0.30 * (0.3 + 1.4 * n2) * lerp(1, own + 0.4, 0.4));
        trans *= 1 - a;
    }
    return float4(col, trans);
}

// The star: boiling cells, darker towards the rim, wrapped in streaming gas.
float4 Star(float2 v)
{
    if (bLight <= 0.001) return float4(0, 0, 0, 1);
    float r = length(v); float2 dir = v / max(r, 1e-4);
    float lump = (Vol(float3(dir * 0.22, bTime * 0.012)) - 0.5) * 0.16 * bPuff;
    float R = bStar * (1 + lump), x = r / R, px = 2 / bScreen.y / R;
    float3 hot = Glow(bTemp);
    float cover = smoothstep(1 + px + 0.012 * bPuff, 1 - px - 0.012 * bPuff, x);
    float3 col = 0;
    [branch] if (cover > 0)
    {
        float2 f = v / R * min(1, 0.999 / x); float mu = sqrt(saturate(1 - dot(f, f)));
        float3 n = float3(f, -mu); n.xz = Turn(n.xz, bTime * 0.10);
        float t = bTime * 0.018;
        float3 warp = float3(Vol(n * 0.45 + t), Vol(n * 0.45 + 0.37 - t), Vol(n * 0.45 + 0.71)) - 0.5;
        float small = Vol(n * 1.25 + warp * 0.5 + t) * 0.6 + Vol(n * 3.4 + warp + t * 2) * 0.4;
        float big = Vol(n * 0.30 + warp * 0.30 + t) * 0.62 + Vol(n * 0.95 + warp * 0.6 - t) * 0.26 + Vol(n * 3.2 + warp) * 0.12;
        float g = lerp(small, big, bPuff);
        float cell = smoothstep(0.30, 0.72, g), lane = pow(saturate(1 - abs(g - 0.47) * 9), 2);     // bright rising gas, dark sinking lanes
        float limb = lerp(lerp(0.22, 0.42, bPuff), 1, pow(mu, 0.75));
        float3 here = Glow(bTemp * (0.78 + 0.32 * cell) * lerp(0.86, 1, mu));
        float power = lerp(0.75 + 0.7 * cell, 0.13 + 0.95 * cell * cell, bPuff) * (1 - 0.35 * lane * bPuff);
        col = here * power * limb * lerp(3.4, 0.95, bPuff) * bLight;
    }
    float e = max(x - 1, 0);
    float stream = Vol(float3(dir * 0.9, 0.35 * log(x + 0.2) - bTime * 0.05)) * 0.65 + Vol(float3(dir * 2.6, 0.8 * log(x + 0.2) - bTime * 0.10)) * 0.35;
    float wisp = pow(saturate(stream * 1.75 - 0.45), 2);
    float3 halo = hot * bLight * (0.62 * exp(-e * lerp(5.0, 9.0, bPuff)) * (0.35 + 1.5 * wisp) + 0.16 * exp(-e * 1.25) * (0.35 + 1.3 * wisp));
    float arch = Vol(float3(v / R * 0.85, bTime * 0.02)) - 0.5;                    // loops of gas standing on the rim
    halo += Glow(3200) * pow(saturate(1 - abs(arch) * 14), 3) * exp(-e * 22) * smoothstep(0, 0.02, e) * 0.55 * bLight * (0.3 + bPuff);
    halo += hot * bLight * 0.012 / (r + 0.06) * (1 - bPuff);                       // glare in the lens
    float solid = cover * saturate(bLight * 1.6 + step(5.0, bTime));                // still a glow in the fog before it ignites
    return float4(lerp(halo, col, cover), 1 - solid);
}

float BlastR(float b) { return 0.50 + 3.1 * (1 - exp(-0.62 * b)); }

// What the explosion throws out: long radial fingers of gas, hollowing out from the middle.
float4 Ejecta(float2 v, float2 pixel)
{
    float b = bBlast, clear = 1 - smoothstep(2.6, 6.2, b);
    if (b <= 0 || clear <= 0) return float4(0, 0, 0, 1);
    float R = BlastR(b);
    float3 ro = float3(0, 0, -2.9), rd = normalize(float3(v, 2.9));
    float m = dot(ro, rd), disc = m * m - dot(ro, ro) + R * R * 1.1;
    if (disc <= 0) return float4(0, 0, 0, 1);
    disc = sqrt(disc);
    float near = max(-m - disc, 0.15), far = -m + disc;
    int steps = bHq > 0.5 ? 60 : 12;
    float dt = (far - near) / steps, t = near + dt * frac(Hash(pixel) + bTime * 7.13), trans = 1;
    float hollow = 0.10 + 0.68 * smoothstep(0.1, 2.8, b), hot = exp(-0.85 * b);
    float3 col = 0;
    [loop] for (int k = 0; k < steps && trans > 0.02; k++, t += dt)
    {
        float3 P = ro + rd * t; float r = length(P); float3 u = P / max(r, 1e-3); float x = r / R;
        float n0 = Vol(u * 0.42 + 0.31), n1 = Vol(u * 1.05 + n0 * 0.35 + x * 0.32), n2 = Vol(u * 2.9 + n1 * 0.7 + x * 0.95);
        float y = x / (0.74 + 0.22 * n0 + 0.24 * n1);                         // some directions fly farther
        float shell = smoothstep(1.02, 0.90, y) * smoothstep(hollow * 0.6, hollow * 1.1 + 0.02, y);
        if (shell < 0.002) continue;
        float n3 = Vol(u * 6.5 + n2 * 0.5 + x * 1.9);
        // A web of thin glowing strands with dark gaps between them.
        float web = pow(saturate(1 - abs(n1 * 0.55 + n2 * 0.45 - 0.51) * 10), 2), fine = pow(saturate(1 - abs(n2 * 0.5 + n3 * 0.5 - 0.51) * 9), 2);
        float strand = web * (0.35 + 1.1 * n3) + 0.55 * fine * smoothstep(0.40, 0.62, n1), smoke = smoothstep(0.50, 0.78, n1 * 0.6 + n2 * 0.4);
        float dens = shell * (2.2 * hot * hot + 0.32 * smoke + 2.4 * strand) * clear * smoothstep(0.15, 1.2, t) / (0.6 + 0.62 * b);
        float a = 1 - exp(-dens * dt * 4.2);
        float heat = saturate(hot * (1.15 - 0.55 * y) * (0.55 + 0.9 * n2) + 0.10 * strand);
        float3 glow = Glow(1900 + 12000 * heat * heat) * (0.015 + 2.6 * heat * heat + 1.25 * strand * exp(-0.40 * b));
        // Later the gas shines in the lines of its elements: hydrogen and sulphur red, oxygen blue-green.
        float3 lines = lerp(float3(0.95, 0.15, 0.05), float3(0.05, 0.30, 0.42), smoothstep(0.54, 0.66, n0 + 0.30 * (0.75 - y)));
        glow += lines * smoothstep(0.8, 2.6, b) * (0.02 + 1.9 * strand) * exp(-0.20 * b);
        col += trans * a * glow;
        trans *= 1 - a;
    }
    // Many layers average out to haze, so pull light and dark apart again: strands bright, gaps black.
    float lum = dot(col, float3(0.35, 0.5, 0.15)), ref = 0.20 + 1.4 * exp(-1.15 * b);
    float k1 = lum / ref; k1 = k1 * k1 / (1 + k1 * k1);
    col = max(lerp(lum, col, 1.25), 0) * (0.06 + 1.75 * k1) * lerp(0.42, 1, smoothstep(0.2, 1.6, b)) * lerp(1, 0.5, smoothstep(1.2, 2.8, b));
    return float4(col, trans);
}

float4 PSBirth(VSOut i) : SV_Target                  // t0 = the real desktop, t3 = noise, t8 = 3D noise
{
    float2 p = i.pos.xy, v = (p - bHole) / (bScreen.y * 0.5);
    float r = length(v); float2 dir = v / max(r, 1e-4);

    // The shock front bends whatever is behind it.
    float push = 0, front = 0;
    if (bBlast > 0)
    {
        float w = (r - BlastR(bBlast) * 1.10) * 7;
        push = w * exp(-w * w) * 0.11 * exp(-0.45 * bBlast); front = exp(-w * w * 3) * exp(-1.1 * bBlast);
    }
    float2 bent = v + dir * push;

    // The desktop lets go, streams inward and thins out into gas.
    float D = bDissolve, keep = 0; float3 desk = 0;
    [branch] if (D < 1 || bBack > 0)
    {
        float2 q = bent; float gone = 0;
        if (D < 1)
        {
            float n = Vol(float3(v * 0.35, 0.3 + D * 0.12)) * 0.6 + Vol(float3(v * 1.3, 0.7 + D * 0.2)) * 0.4, pull = D * D;
            q = Turn(bent, -pull * 1.5 / (r + 0.45)) * (1 + 0.75 * pull) + (n - 0.5) * pull * 0.8 * dir;
            gone = smoothstep(-0.15, 0.15, D * 1.45 - 0.15 - n * 0.75 - 0.18 * saturate(1 - r * 0.6));
            if (D <= 0) gone = 0;
        }
        float2 uv = (bHole + q * bScreen.y * 0.5) / bScreen;
        desk = ToLinear(t0.SampleLevel(sMirror, uv, 0).rgb);
        keep = D < 1 ? (1 - gone) * (1 - 0.75 * smoothstep(0.1, 0.9, D)) : bBack;
    }

    float3 n3 = normalize(float3(bent, 2.4)); n3.xz = Turn(n3.xz, 0.7);
    float3 light = FarSky(n3, 2 / bScreen.y / 2.4, 0) * float3(0.17, 0.19, 0.23) * saturate(D * 1.6 - 0.5) * (1 - bBack);
    float4 s = Star(v), g = Cloud(v, p), e = Ejecta(bent, p);
    // The star sits in the middle of the cloud, so the near half of the gas veils it.
    float veil = lerp(1, sqrt(g.a), smoothstep(0.05, 0.5, bCloud));
    light = light * s.a * g.a * e.a + g.rgb * lerp(1, s.a, 0.6) + s.rgb * veil * e.a + e.rgb;
    keep *= s.a * g.a * e.a;

    // The hot core left behind, for the moment before gravity closes over it.
    light += bEmber * float3(0.72, 0.85, 1.0) * (1.6 * exp(-r * r * 9000) + 0.0022 / (r * r * 6 + 0.004) * 0.5);
    // Breakout: the first light, brighter than a galaxy.
    if (bBlast > 0)
    {
        float f = smoothstep(0, 0.07, bBlast);
        light += f * float3(0.80, 0.90, 1.0) * (7 * exp(-bBlast * 7.5) * (0.22 + exp(-r * 1.3)) + 0.9 * exp(-bBlast * 1.5) * exp(-r * (3.0 + bBlast)));
        light += f * float3(0.62, 0.78, 1.0) * exp(-abs(v.y) * 60) * exp(-abs(v.x) * 1.0) * 1.1 * exp(-bBlast * 2.4);   // lens streak
        light += front * float3(1.0, 0.72, 0.45) * 0.10;
    }
    float3 o = ToSrgb(desk * keep + Tonemap(light * 0.85));
    float dirt = saturate(dot(light, 0.4));
    return float4(o + (Hash(p + frac(bTime) * 91) - 0.5) * (dirt > 0.0005 ? 0.016 * sqrt(dirt) + 1 / 255.0 : 0), 1);
}

cbuffer DiveCB : register(b4)
{
    float4 vU, vE1, vE2, vE3;     // the falling observer's own clock and axes (right, up, ahead), as covectors: xyz = space, w = time
    float4 vAt;                   // where they are
    float2 vScreen;               // size of the image being traced
    float  vTan;                  // half height of the view
    float  vPitch;                // 0 = looking down into the hole, pi = looking back up
    float  vPx;                   // pixels of the desktop per rs
    float  vNest;                 // >= -2: the universes inside universes
    float  vFlash, vFade;
    float  vHq, vTest, vGlow, vDark;
    float4 vCam;                  // tesseract: place in 4D. mirror: xyz
    float4 vRot;                  // yaw, pitch, roll, 4D turn (x-w)
    float4 vTess;                 // on, raw, which space the camera is in, film bars
    float4 vMem;                  // moments kept, newest slot, block that shows the present, how many of your files and folders are loaded
    float4 vMir;                  // rise, fold radius (0 = flat), crack, kaleidoscope
    float4 vMir2;                 // gear angle, fold start, crack reach, number of windows
    float4 vRects[8];             // windows, topmost first (0..1)
    float4 vRgt, vUpp, vFwd;      // tesseract camera, in 4D
    float4 vHyp[16];              // hypercube corners, before the divide: xyz, distance in 4D
    float4 vHypOn;                // how much of the picture it is, clock, -, -
    float4 vJit;                  // where in the pixel, lens size, frame
    float4 vMir3;                 // first mirror, moving facades, second mirror, -
    float4 vLes;                  // understanding 4D: camera swing, cube visible, how far through (-1..1), side by side
    float4 vLes2;                 // the 4D one visible, view angle, brightness, -
    float4 vGrow;                 // how far the hypercube is drawn out along each of its four directions
    float4 vWorld;                // which civilization the camera is in (-1 = the grid), 1 = small picture of it, 4D: place and turn of our slice
};

float3 Shift(float3 c, float g)   // light gains or loses energy
{
    float up = saturate(log2(max(g, 1e-3)) * 0.5), down = saturate(-log2(max(g, 1e-3)) * 0.6);
    float lum = dot(c, float3(0.21, 0.72, 0.07));
    c = lerp(c, lum * float3(0.62, 0.84, 1.25), 0.65 * up);
    c = lerp(c, lum * float3(1.45, 0.62, 0.22), 0.75 * down);
    return c * min(pow(max(g, 0), 1.25), 3);
}

// The world outside: your screen hanging in space beyond the hole, and again behind you, seen from its other side.
float3 World(float3 x, float3 d, float foot)
{
    float se, ce; sincos(elevation, se, ce);
    float3 ey = float3(0, se, ce), ez = float3(0, -ce, se);
    float vz = dot(d, ez), z = dot(x, ez), t = ((vz < 0 ? -13 : 52) - z) / vz;
    float3 sky = FarSky(float3(d.x, dot(d, ey), vz), foot, 0) * 0.45;
    if (t <= 0) return sky;
    float3 h = x + d * t;
    float2 uv = float2(h.x, -dot(h, ey)) * vPx / screen + 0.5, e = abs(uv - 0.5) - 0.5;
    float edge = max(e.x * screen.x, e.y * screen.y) / vPx;
    if (edge > 0) return sky + float3(0.30, 0.42, 0.62) * 0.10 * exp(-edge * 2.5);
    return t0.SampleLevel(sClamp, uv, clamp(log2(max(foot * t * vPx / max(abs(vz), 0.2), 1)), 0, 6)).rgb;
}

float3 FallView(float2 pixel, float2 uv, out float seen)
{
    float2 v = (uv * 2 - 1) * float2(vScreen.x / vScreen.y, -1) * vTan;
    float sp, cp; sincos(vPitch, sp, cp);
    float3 look = normalize(float3(v.x, v.y * cp + sp, cp - v.y * sp));
    float4 k = vU - look.x * vE1 - look.y * vE2 - look.z * vE3;            // the light arriving from there
    float E = -k.w;                                                      // its energy far away, where ours is 1
    float3 x = vAt.xyz, p = k.xyz, col = 0;
    float r = Around(x), trans = 1, foot = 2 * vTan / vScreen.y, dither = Hash(pixel);
    const int most = vHq > 0.5 ? 150 : 80; const float fine = vHq > 0.5 ? 0.085 : 0.16;
    int order = 0; seen = 0;
    [loop] for (int i = 0; i < most; i++)
    {
        float3 a1, a2, a3, a4, b1, b2, b3, b4; float t1, t2, t3, t4;
        Slope(x, p, E, spin, a1, b1, t1);
        float speed = length(a1);
        // Light that would have to come out of the hole: there is none. Followed backwards it piles up at the horizon.
        if (E < 0.004 || dot(p, p) > 1e5 || r < 0.06) break;
        if (r < R_HOLE * 1.05 && dot(p, p) > 60 * max(E * E, 0.1)) break;
        float h = -clamp(fine * r, 0.012, 1.6) / max(speed, 1e-4) / (1 + 0.25 * length(b1) * r / max(length(p), 1e-3) / max(speed, 1));
        Slope(x + a1 * h * 0.5, p + b1 * h * 0.5, E, spin, a2, b2, t2);
        Slope(x + a2 * h * 0.5, p + b2 * h * 0.5, E, spin, a3, b3, t3);
        Slope(x + a3 * h, p + b3 * h, E, spin, a4, b4, t4);
        float3 y = x + h / 6 * (a1 + 2 * a2 + 2 * a3 + a4), q = p + h / 6 * (b1 + 2 * b2 + 2 * b3 + b4);
        float rq = Around(y);
        if (rq < r && rq < R_HOLE * 1.04) break;
        {   // light always keeps one quantity at exactly zero; a path that no longer does is an error, not light
            float A = rq * rq + spin * spin, f = rq * rq * rq / (rq * rq * rq * rq + spin * spin * y.z * y.z);
            float P = E + dot(float3((rq * y.x + spin * y.y) / A, (rq * y.y - spin * y.x) / A, y.z / rq), q);
            if (abs(dot(q, q) - E * E - f * P * P) > 0.05 * E * E + 1e-5 * dot(q, q)) break;
        }
        if (x.z * y.z < 0 && E > 0.01 && order < 3 && trans > 0.02 && vTest < 0.5)
        {
            float f = x.z / (x.z - y.z); float3 c = lerp(x, y, f), d = -lerp(a1, a4, f), m = lerp(p, q, f);
            float rc = sqrt(max(dot(c.xy, c.xy) - spin * spin, 0.01));
            if (rc > R_HOLE * 1.03 && rc < DISK_OUT + 1)
            {
                float turn = -atan2(spin, rc), se = sin(elevation), lambda = (c.x * m.y - c.y * m.x) / E;
                float2 slant = Swing(d.xy, turn) / max(abs(d.z), 1e-3); slant *= min(1, 5 / max(length(slant), 1e-3));
                float b = sqrt(rc * rc * m.z * m.z / (E * E) + lambda * lambda + spin * spin * se * se);
                float4 gas = Disk(float4(rc * normalize(Swing(c.xy, turn)), slant), lambda, 0, b, order, dither);
                col += trans * Shift(gas.rgb, 1 / E) * vGlow; trans *= gas.a;
            }
            order++;
        }
        x = y; p = q; r = rq;
        if (r > 16 && dot(x, -a4) > 0)
        {
            if (E > 0) { seen = 1; col += trans * Shift(World(x, normalize(-a4), foot), 1 / E); }
            break;
        }
    }
    return col;
}

// One guess about what is beyond: a universe inside every black hole, with black holes of its own.
float3 Nested(float2 uv, float u)
{
    const float F = 12, H = 0.15; const int LAST = 3;
    float asp = vScreen.x / vScreen.y;
    float2 p = (uv - 0.5) * float2(asp, 1);
    float3 col = 0;
    [loop] for (int j = 0; j <= LAST; j++)
    {
        float s = pow(F, u - j);
        float2 q = Turn(p, (u - j) * 0.55) / s;
        float rad = length(q), px = 1 / (vScreen.y * s);
        bool hole = j < LAST;
        if (hole)
        {
            float w = rad / H, soft = px / H;
            col += (float3(1.0, 0.70, 0.38) * (2.2 * exp(-pow((w - 1.03) / (0.012 + soft), 2)) + 0.30 * exp(-abs(w - 1.05) * 9))) * saturate(0.02 / soft);
            if (rad < H) continue;
        }
        float2 b = hole ? q * (1 - 1.9 * H * H / (rad * rad)) : q;
        float2 at = float2(b.x / asp, b.y) + 0.5, e = abs(at - 0.5) - 0.5;
        float edge = max(e.x * asp, e.y);
        float3 c = FarSky(normalize(float3(b.x, -b.y, -1.1)), min(px, 1), 0) + float3(0.30, 0.42, 0.62) * 0.35 * exp(-max(edge, 0) * 14);
        float3 d = t0.SampleLevel(sClamp, at, clamp(log2(max(px * screen.y, 1)), 0, 9)).rgb;
        col += lerp(d, c, smoothstep(0, max(px * 1.5, 1e-5), edge));
        break;
    }
    return col;
}

// ---- The tesseract: a 3D slice through a 4D grid of blocks. Each block is a piece of your screen's last minute:
// across and up are your screen, depth is time. Turning the slice in 4D makes blocks shrink, split and vanish.
Texture2DArray tMem : register(t9);
static const float MEM = 40;
float3 Memory(float2 uv, float idx, float lod)
{
    float n = max(vMem.x, 1), p = max(2 * (n - 1), 1), m = idx - p * floor(idx / p);
    idx = clamp(m <= n - 1 ? m : p - m, 0, n - 1);
    float a = floor(idx), b = min(a + 1, n - 1);
    float sa = fmod(vMem.y - (n - 1 - a) + 2 * MEM, MEM), sb = fmod(vMem.y - (n - 1 - b) + 2 * MEM, MEM);
    return lerp(tMem.SampleLevel(sClamp, float3(uv, sa), lod).rgb, tMem.SampleLevel(sClamp, float3(uv, sb), lod).rgb, idx - a);
}

// ---- Small pictures: your folders and files (mirror city, things.h), or moments of the three civilizations (tesseract)
Texture2DArray tThing : register(t10);
float3 Thing(float k, float2 at, float lod) { return tThing.SampleLevel(sClamp, float3(at, k), max(lod, 0)).rgb; }
static float gFlip = 1;                                   // -1 when this face is seen in a mirror
bool Filed(float3 id) { return vMem.w > 0.5 && Hash(id.yx * 2.3 + id.z * 1.9) < 0.80; }
float3 FileAt(float3 id, float2 at, float lod)            // a square picture on a wide face, on a blurred copy of itself
{
    float k = floor(Hash(id.zx * 1.3 + id.y * 4.1) * vMem.w); if (vTess.x > 0) return Thing(k, at, lod - 0.45) * 1.15; float2 q = (at - 0.5) * float2(1.7778, 1) * 1.05 + 0.5;
    float o = max(abs(q.x - 0.5), abs(q.y - 0.5)) - 0.5;
    return lerp(Thing(k, q, lod - 0.45), Thing(k, (at - 0.5) * 0.7 + 0.5, 5) * 0.6, smoothstep(-0.003, 0.003, o));
}

static const float3 GOLD = float3(1.0, 0.72, 0.42), BLUE = float3(0.30, 0.62, 1.25);        // blue always means the 4th direction

// ---- Three civilizations, each with one more direction to live in than the last ----
static const float3 WE[3] = { float3(0, 0, 2.1), float3(0, 0, 0.42), float3(0, 0, 0.55) };       // where you come in (same numbers in dive.h)
static const float3 WG[3] = { float3(0, 9, 0.95), float3(0, 15.5, 1.10), float3(0, 8.5, 1.0) };  // the frame that leads on
static const float WP[3] = { 0.75, 0, 0 };                                                       // how steeply you look down when you arrive

float Inked(float d, float w, float px) { float k = max(w, px * 0.7); return saturate((k - d) / max(px, 1e-6) + 0.5) * (w / k); }
float Ngon(float2 p, float r, float n) { float a = atan2(p.y, p.x), s = 6.2832 / n; return cos(floor(0.5 + a / s) * s - a) * length(p) - r * cos(3.14159 / n); }

// A flat person: from above you see skin, heart and thoughts at once.
float4 Being(float2 p, float seed, float r, float px)
{
    float l = length(p); if (l > r * 1.5) return 0;
    float n = 3 + floor(seed * 4.99); p = Turn(p, seed * 40 + 0.5 * sin(time * 0.6 + seed * 30)); float d = Ngon(p, r, n);
    float in1 = saturate(0.5 - d / px), beat = pow(0.5 + 0.5 * sin(time * 6 + seed * 50), 6), fine = saturate(1.6 - px / r * 6);
    float3 c = float3(0.13, 0.065, 0.035);
    c += float3(1.0, 0.16, 0.07) * (0.5 + 1.5 * beat) * saturate(0.5 - (length(p - float2(0.25, 0.05) * r) - 0.17 * r) / px);
    c += float3(1.0, 0.85, 0.6) * (0.5 + 0.7 * Hash(floor(p / r * 9) + floor(time * 5))) * saturate(0.5 - (length(p + float2(0.28, 0.1) * r) - 0.24 * r) / px) * fine;
    c += float3(0.9, 0.35, 0.2) * Inked(abs(abs(p.y) - 0.12 * r - 0.1 * r * sin(p.x / r * 9)), 0.02 * r, px) * 0.6 * fine;
    c = lerp(c, float3(1.0, 0.86, 0.62) * 1.5, Inked(abs(d + 0.06 * r), 0.07 * r, px));
    return float4(c, in1);
}

float3 FlatCity(float2 p, float px)         // everything on the sheet: streets, houses, rooms, people. Nothing has a height
{
    const float P1 = 1.2, LO = 0.075, HI = 1.125; float2 g = floor(p / P1), q = p - g * P1; float kind = Hash(g * 1.7 + 3.1), far = saturate(px * 22);
    float3 ink = float3(1.0, 0.74, 0.44), c = float3(0.018, 0.019, 0.023); float4 who;
    float2 out2 = max(LO - q, q - HI); float curb = max(out2.x, out2.y);
    c += ink * 0.30 * Inked(abs(curb), 0.003, px);
    if (curb > 0)
    {   // the streets, with people walking in both directions
        bool up = out2.x > 0; float along = up ? p.y : p.x, across = up ? (q.x > 0.6 ? q.x - P1 : q.x) : (q.y > 0.6 ? q.y - P1 : q.y), id = up ? g.x + (q.x > 0.6) : g.y + (q.y > 0.6) + 71, side = across > 0 ? 1 : -1;
        c += float3(0.012, 0.011, 0.010) + ink * 0.10 * Inked(abs(across), 0.0015, px) * step(0.5, frac(along * 14));
        float s = along / 0.15 + side * time * (0.22 + 0.1 * Hash(float2(id, side))), k = floor(s), h = Hash(float2(k, id * 3.3 + side * 7));
        if (h < 0.62) { who = Being(float2(across - side * 0.036, (s - k - 0.5) * 0.15), Hash(float2(k * 1.9, id + side)), 0.024, px); c = lerp(c, who.rgb, who.a); }
        return c + ink * 0.02 * far;
    }
    if (kind < 0.13)
    {   // a round theatre: rows of people, all looking at the one in the middle
        float2 a = q - 0.6; float r = length(a), row = floor((r - 0.13) / 0.062); c += ink * (0.10 * exp(-r * 6) + 0.6 * Inked(abs(r - 0.50), 0.006, px));
        if (r < 0.50 && row >= 0 && row < 6) { float n = floor((row + 2) * 6.5), w = (atan2(a.y, a.x) / 6.2832 + 0.5) * n, k = floor(w); float rr = 0.13 + (row + 0.5) * 0.062, dir = ((k + 0.5) / n - 0.5) * 6.2832; if (Hash(float2(k, row) + g) < 0.85) { who = Being(a - rr * float2(cos(dir), sin(dir)), Hash(float2(row, k) + g * 3), 0.023, px); c = lerp(c, who.rgb, who.a); } }
        who = Being(a, 0.99, 0.055, px); return lerp(c + ink * 0.25 * exp(-r * 14), who.rgb * 1.6, who.a);
    }
    if (kind < 0.26)
    {   // a wood: a flat tree is all rings
        float2 k = floor(q / 0.15), a = q - (k + 0.5) * 0.15; float h = Hash(k + g * 9), r = length(a - 0.03 * (float2(h, Hash(k + g * 5)) - 0.5)), R = 0.035 + 0.032 * h; c += float3(0.004, 0.009, 0.007);
        if (r < R) c = float3(0.020, 0.036, 0.024) * (0.6 + 0.8 * h) * (0.6 + 0.9 * lerp(smoothstep(0.2, 0.8, 0.5 + 0.5 * sin(r * 700)), 0.5, saturate(px * 300))); return c + float3(0.24, 0.30, 0.17) * 0.35 * Inked(abs(r - R), 0.0022, px);
    }
    // houses: a block is cut into plots, each plot into rooms
    float2 a = LO + 0.012, b = HI - 0.012, ha = a, hb = b; float seed = Hash(g + 0.7), wall = 9, house = seed; const float gap = 0.020;
    [loop] for (int i = 0; i < 6; i++)
    {
        float2 z = b - a; bool x = z.x * (0.8 + 0.4 * seed) > z.y; float len = x ? z.x : z.y; if (len < (i < 2 ? 0.4 : 0.155)) continue;
        float cut = (x ? a.x : a.y) + len * (0.36 + 0.28 * Hash(float2(seed * 91, i))), d = (x ? q.x : q.y) - cut;
        if (i < 2 && abs(d) < gap) return c + ink * 0.05 * far;                       // an alley between plots
        float door = (x ? a.y : a.x) + (x ? z.y : z.x) * (0.25 + 0.5 * Hash(float2(seed * 57, i + 3))), m = abs((x ? q.y : q.x) - door) - 0.022;
        if (i > 1) wall = min(wall, length(float2(d, min(m, 0))));
        float half1 = i < 2 ? gap : 0; if (d > 0) { if (x) a.x = cut + half1; else a.y = cut + half1; } else { if (x) b.x = cut - half1; else b.y = cut - half1; }
        seed = Hash(float2(seed * 131 + (d > 0 ? 7.7 : 1.3), i * 3.1)); if (i < 2) { ha = a; hb = b; house = seed; }
    }
    float2 e = min(q - ha, hb - q), mid = (a + b) * 0.5, z1 = b - a; float outer = min(e.x, e.y); if (outer < 0) return c;
    float lit = Hash(float2(seed * 77, 2)) < 0.42 ? 1 : 0.07, lamp = length(q - mid); float3 light = lerp(float3(1.0, 0.60, 0.28), float3(1.0, 0.82, 0.58), Hash(float2(house * 33, 5)));
    c = light * lit * (0.018 + 0.30 * exp(-lamp * 17)) * (0.86 + 0.14 * step(0.08, frac(((house > 0.5) ? q.x : q.y) * 90)) * saturate(1 - px * 200));
    {   // a bed or a table, and whoever is home
        float h = Hash(float2(seed * 19, 9)); float2 s = float2(0.028, 0.044) * (h > 0.5 ? 1 : 0.8), at = q - (a + s + 0.016 + (z1 - 2 * s - 0.032) * float2(step(0.5, frac(h * 7)), step(0.5, frac(h * 13)))), k = abs(at) - s; float d = max(k.x, k.y);
        c = lerp(c, light * lit * float3(0.17, 0.12, 0.09), saturate(0.5 - d / px)); c += ink * lit * (0.35 * Inked(abs(d), 0.0015, px) + 0.25 * Inked(abs(at.y - s.y * 0.45), 0.0012, px) * step(d, 0));
        if (frac(h * 31) < 0.6) { float t1 = time * 0.13 + h * 60; who = Being(q - mid - (z1 * 0.5 - 0.045) * 0.7 * float2(sin(t1), cos(t1 * 0.73)), frac(h * 53), 0.026, px); c = lerp(c, who.rgb * (0.35 + 0.65 * lit), who.a); }
    }
    float inner = Inked(wall, 0.0035, px), shell = Inked(outer, 0.009, px), shut = step(abs(q.x - lerp(ha.x, hb.x, 0.3 + 0.4 * house)), 0.026) * step(q.y - ha.y, 0.02);
    c = lerp(c, float3(0.21, 0.155, 0.105), inner); return lerp(c, shut > 0.5 ? float3(1.7, 0.80, 0.22) : float3(0.50, 0.37, 0.24), shell);       // the front door is shut. It doesn't help
}

float3 World2D(float3 o, float3 d, float foot, out float T)
{
    T = 60; float3 sky = FarSky(d, foot, 0) * 0.55, c = sky; float open = 1;
    if (abs(d.z) > 1e-5) { float t = -o.z / d.z; if (t > 0) {
        float2 p = o.xy + d.xy * t; float px = foot * t / max(sqrt(abs(d.z)), 0.12), r = length(p - float2(0, 6)); T = t;
        float3 s = FlatCity(p, px); float town = smoothstep(16, 7, r + 2 * tVol.SampleLevel(sWrap, float3(p * 0.09, 0.4), 0).r);
        s = s * lerp(0.12, 1, town) * 1.25 * (0.55 + 0.45 * exp(-t * 0.12)) + float3(0.10, 0.062, 0.034) * (1 - exp(-t * t * 0.006)) * town; float f = pow(1 - abs(d.z), 5);
        // the ball that is passing through: all they ever see of it is a circle
        float3 C = float3(0.62, 5.0, 0.36 * sin(time * 0.75)); float cutR = sqrt(max(0.46 * 0.46 - C.z * C.z, 0)), k = length(p - C.xy) - cutR;
        s = lerp(s, float3(0.30, 0.21, 0.13) * (0.8 + 0.4 * tVol.SampleLevel(sWrap, float3(p * 0.7, C.z), 0).r), saturate(0.5 - k / px) * 0.93) + float3(1.0, 0.78, 0.5) * (2.2 * Inked(abs(k), 0.008, px) + 0.20 * exp(-max(k, 0) * 6));
        float edge = smoothstep(22, 17, r); c = lerp(sky, s + FarSky(reflect(d, float3(0, 0, 1)), foot, 0) * (0.05 + 0.6 * f), edge); } }
    float3 q = o - float3(0.62, 5.0, 0.36 * sin(time * 0.75)); float b = dot(q, d), h = b * b - dot(q, q) + 0.46 * 0.46;
    if (h > 0) { h = sqrt(h); [unroll] for (int i = 1; i >= 0; i--) { float t = i ? -b + h : -b - h; if (t < 0 || t > T) continue; float3 n = (q + d * t) / 0.46; float fr = pow(1 - abs(dot(n, d)), 3), lat = abs(frac(n.z * 6) - 0.5), lon = abs(frac(atan2(n.y, n.x) * 2.5465) - 0.5);
        c = c * 0.90 + float3(1.0, 0.80, 0.55) * (0.02 + 0.45 * fr + 0.10 * smoothstep(0.47, 0.5, max(lat, lon * min(1, length(n.xy) * 1.4))) + 0.9 * pow(saturate(dot(reflect(d, n), normalize(float3(-0.4, 0.5, 0.75)))), 60)); } }
    return c;
}

// ---- 3D: one street, from its first fires to its last towers. Forward is later. ----
float Age(float y) { return saturate(y / 16.5); }
float3 Dawn(float3 d, float foot)
{
    float up = saturate(d.z), s = saturate(dot(d, normalize(float3(0.06, 1, 0.075)))); float3 c = lerp(float3(0.30, 0.165, 0.085), float3(0.010, 0.018, 0.042), pow(up, 0.32)) * (0.35 + 0.65 * saturate(d.y * 0.5 + 0.5));
    c += float3(1.0, 0.62, 0.30) * (0.45 * pow(s, 14) + 5 * pow(s, 2500)) + FarSky(d, foot, 0) * 0.35 * smoothstep(0.05, 0.4, up);
    float3 n = normalize(float3(0.72, -0.18, 0.40)); float k = abs(dot(d, n) - 0.20), a = atan2(d.z, d.y);             // what they built around their planet in the end
    return c + float3(1.0, 0.80, 0.56) * (0.55 * exp(-pow(k / 0.0035, 2)) * (0.4 + 0.6 * step(0.35, frac(a * 40))) + 0.14 * exp(-pow((k - 0.012) / 0.002, 2))) * smoothstep(0.02, 0.25, d.z);
}
bool House(float3 o, float3 d, float g, float h, float s, out float t, out float3 n)      // a box with a sloping roof, or none
{
    float3 i = 1 / d, sg = sign(d); float2 t1 = (-sg.xy * g - o.xy) * i.xy, t2 = (sg.xy * g - o.xy) * i.xy; t = max(t1.x, t1.y); float e = min(t2.x, t2.y); n = t1.x > t1.y ? float3(-sg.x, 0, 0) : float3(0, -sg.y, 0);
    [unroll] for (int k = 0; k < 4; k++)
    {
        float3 N = float3(k < 2 ? (k ? s : -s) : 0, k < 2 ? 0 : k == 2 ? s : -s, g); float den = dot(N, d), num = dot(N, o) - g * h;
        if (abs(den) < 1e-7) { if (num > 0) e = -1; continue; }
        float q = -num / den; if (den < 0) { if (q > t) { t = q; n = normalize(N); } } else e = min(e, q);
        if (s < 1e-4) break;
    }
    return t < e && t > 1e-4;
}
float3 World3D(float3 o, float3 d, float foot, out float T)
{
    const float P1 = 0.5; d += (step(0, d) * 2 - 1) * 1e-6; T = d.z < 0 ? -o.z / d.z : 80; float ground = T; T = min(T, 40); float3 hitN = 0; float2 cell = floor(o.xy / P1), sg = sign(d.xy), hitC = 0; float hitH = 0, hitG = 0, t = 0; bool hit = false;
    const int most = vHq > 0.5 ? 84 : 44;
    [loop] for (int i = 0; i < most; i++)
    {
        float2 tn = ((cell + 0.5 + 0.5 * sg) * P1 - o.xy) / d.xy; float next = min(tn.x, tn.y); float2 m = cell - 6 * floor(cell / 6);
        if (m.x > 0.5 && m.x < 4.5 && m.y > 0.5)
        {
            float2 mid = (cell + 0.5) * P1; float age = Age(mid.y), r = Hash(cell + 3.3), r2 = Hash(cell * 1.3 + 8.1); 
            if (r2 < 0.45 + 2.5 * age)
            {
                float h = lerp(0.11 + 0.05 * r, 0.24 + 0.16 * r, smoothstep(0.10, 0.28, age)); h = lerp(h, 0.45 + 0.6 * r, smoothstep(0.34, 0.52, age)); h = lerp(h, 0.8 + 2.4 * r * r, smoothstep(0.55, 0.78, age)); h = lerp(h, 1.2 + 5 * r * r * r, smoothstep(0.82, 1.0, age));
                float g = lerp(0.10 + 0.04 * r2, 0.205, smoothstep(0.05, 0.4, age)) , roof = lerp(0.075, 0, smoothstep(0.30, 0.44, age)); float3 q = o - float3(mid, 0), n; float a;
                [unroll] for (int k = 0; k < 3; k++)
                {
                    if (k && h < 0.7) break; float hh = k == 0 ? (h < 0.7 ? h : h * 0.55) : k == 1 ? h * 0.82 : h, gg = g * (k == 0 ? 1 : k == 1 ? 0.74 : 0.46);
                    if (House(q, d, gg, hh, roof, a, n) && a < T) { T = a; hit = true; hitN = n; hitC = cell; hitH = hh; hitG = gg; }
                }
            }
        }
        if (T < next || next > 36 || (d.z > 0 && o.z + d.z * next > 6.3)) break; t = next; cell += sg * (tn.x < tn.y ? float2(1, 0) : float2(0, 1));
    }
    float3 sky = Dawn(d, foot), c = sky; const float3 L = normalize(float3(0.25, 0.92, 0.32));
    if (hit)
    {
        float3 p = o + d * T; float2 l = p.xy - (hitC + 0.5) * P1; float age = Age((hitC.y + 0.5) * P1), size = foot * T / max(abs(dot(d, hitN)), 0.15), r = Hash(hitC + 5.5);
        float3 stuff = lerp(float3(0.14, 0.085, 0.05), float3(0.20, 0.17, 0.14), smoothstep(0.1, 0.3, age)); stuff = lerp(stuff, float3(0.070, 0.072, 0.080), smoothstep(0.42, 0.65, age)) * (0.75 + 0.5 * r); float3 glow = 0, lamp = age < 0.3 ? float3(1.0, 0.46, 0.16) : lerp(float3(1.0, 0.68, 0.36), float3(0.85, 0.90, 1.0), saturate(Hash(hitC + 1.9) * 0.6 + age * 1.2 - 0.9));
        if (hitN.z < 0.3)
        {
            float2 w = float2((abs(hitN.x) > 0.5 ? l.y : l.x) / lerp(0.085, 0.026, smoothstep(0.1, 0.7, age)) + 0.5, p.z / lerp(0.085, 0.036, smoothstep(0.1, 0.7, age))), id = floor(w), f = w - id; float seen = saturate(1.7 - size * 45);
            float in1 = smoothstep(0.16, 0.22, f.x) * smoothstep(0.84, 0.78, f.x) * smoothstep(0.22, 0.28, f.y) * smoothstep(0.86, 0.80, f.y), on = Hash(id + hitC * 7.7 + hitN.x * 3), share = lerp(0.55, 0.42, age); float b = step(on, share) * (0.3 + 1.1 * Hash(id * 1.9 + hitC));
            glow = lamp * lerp(0.36 * share * 0.8, in1 * b * (0.55 + 0.6 * f.y), seen) * 1.15; stuff *= lerp(0.85, lerp(1.0 + 0.25 * step(0.93, f.y), 0.35, in1), seen); if (age > 0.7) glow += lamp * 0.5 * Inked(abs(abs(l.x) + abs(l.y) - hitG * 2), 0.002, size);
        }
        else { float tile = abs(frac((abs(hitN.x) > abs(hitN.y) ? l.y : l.x) * 70) - 0.5) * 2; stuff *= lerp(0.8, 0.55 + 0.5 * tile, saturate(1.5 - size * 90)); }
        float shade = 0.35 + 0.65 * saturate(p.z / 0.35); c = stuff * (float3(2.6, 1.55, 0.80) * saturate(dot(hitN, L)) + float3(0.25, 0.30, 0.42) * (0.5 + 0.5 * hitN.z) * shade + lamp * 0.45 * exp(-p.z * 9)) + glow;
        c += (0.04 + 0.6 * pow(1 - saturate(-dot(hitN, d)), 5)) * smoothstep(0.5, 0.75, age) * Dawn(reflect(d, hitN), 0.05) * 0.8;
    }
    else if (ground < 40)
    {
        float2 p = o.xy + d.xy * ground; float age = Age(p.y), px = foot * ground / max(-d.z, 0.06), x = p.x - 3 * floor(p.x / 3 + 0.5); float n = tVol.SampleLevel(sWrap, float3(p * 0.8, 0.3), 0).r;
        c = lerp(float3(0.050, 0.036, 0.024), float3(0.020, 0.020, 0.023), smoothstep(0.1, 0.5, age)) * (0.5 + n); float2 st = abs(frac(p * float2(14, 9)) - 0.5); c *= 1 - 0.5 * smoothstep(0.42, 0.5, max(st.x, st.y)) * saturate(1 - px * 25) * smoothstep(0.12, 0.3, age);
        c += float3(1.0, 0.45, 0.16) * 0.5 * (1 - smoothstep(0.0, 0.25, age)) * exp(-length(float2(abs(x) - 0.36, frac(p.y) - 0.5)) * 14) * (0.8 + 0.2 * sin(time * 9 + floor(p.y) * 5));
        float3 r = float3(d.xy, -d.z); c += Dawn(r, 0.05) * (0.03 + 0.5 * pow(1 - saturate(-d.z), 5)) * smoothstep(0.3, 0.6, age);
    }
    float fog = exp(-T * 0.055 - T * T * 0.0016); c = lerp(Dawn(normalize(float3(d.xy, max(d.z, 0.02) * 0.6)), 1) * 0.9, c, T < 39 ? fog : 0); if (!hit && ground >= 40) c = sky;
    // world lines: everyone's whole life at once, a thread from where it starts to where it ends
    [unroll] for (int k = 0; k < 6; k++)
    {
        const bool high = k > 3; float z = high ? 0.9 + 0.7 * (k - 4) : 0.035 + 0.045 * k, a = (z - o.z) / d.z; if (a < 0.02 || a > T) continue;
        float2 p = o.xy + d.xy * a; float x = p.x - 3 * floor(p.x / 3 + 0.5), age = Age(p.y); if (abs(x) > 0.40 || (high && age < 0.6)) continue;
        const float lane = high ? 0.13 : 0.036; float w = x + 0.020 * sin(p.y * 1.7 + k * 2.1) + 0.012 * sin(p.y * 4.3 + k), q = w / lane, id = floor(q), f = abs(q - id - 0.5) * lane, h = Hash(float2(id, k * 5 + floor(p.x / 3 + 0.5) * 13)), len = 2.2 + 3 * h, s = p.y / len + h * 9, life = frac(s), alive = step(Hash(float2(floor(s), h * 77)), 0.30 + 0.45 * age);
        float px = foot * a, on = alive * smoothstep(0, 0.02, life) * smoothstep(0.96, 0.94, life), run = pow(0.5 + 0.5 * sin(p.y * 3.2 - time * 3.4 + h * 40), 14); float3 tint = lerp(float3(1.0, 0.50, 0.20), float3(1.0, 0.88, 0.70), frac(h * 17));
        c += tint * on * (Inked(f, 0.0016, px) * (0.55 + 2.2 * run) + 0.05 * exp(-f * 90)) * exp(-a * 0.10) * smoothstep(0.02, 0.5, a) * 0.9;
    }
    return c;
}

// ---- 4D: their city has three directions along the ground and one up. We only ever get a slice of it. ----
void Slice(out float4 ex, out float4 ey, out float4 ez)
{
    float sa, ca, sb, cb; sincos(vWorld.w, sa, ca); sincos(0.42, sb, cb); ex = float4(ca, 0, 0, sa); ey = float4(0, 1, 0, 0); ez = float4(0, 0, cb, sb); ez = normalize(ez - dot(ez, ex) * ex);
}
float3 Deep(float3 d, float foot)
{
    float up = saturate(d.z); return lerp(float3(0.040, 0.050, 0.070), float3(0.003, 0.005, 0.011), pow(up, 0.4)) + float3(0.55, 0.72, 1.0) * 0.10 * pow(saturate(dot(d, normalize(float3(-0.35, 0.9, 0.30)))), 12) + FarSky(d.yzx, foot, 0) * float3(0.55, 0.75, 1.1) * 0.40 * smoothstep(0.0, 0.3, up);
}
float3 World4D(float3 o, float3 d, float foot, out float T)
{
    float4 ex, ey, ez; Slice(ex, ey, ez); float4 O = ex * o.x + ey * o.y + ez * o.z, D = ex * d.x + ey * d.y + ez * d.z; O.w += vWorld.z; D += (step(0, D) * 2 - 1) * 1e-6;
    float ground = d.z < 0 ? -o.z / d.z : 80; T = min(ground, 26); float3 c3 = floor(float3(O.xy, O.w)), sg = sign(float3(D.xy, D.w)); float4 N = 0, Q = 0; int kind = 0; float3 hitC = 0; float hitR = 1, hitG = 1, hitH = 1; int hitA = 0;
    const int most = vHq > 0.5 ? 54 : 30;
    [loop] for (int i = 0; i < most; i++)
    {
        float3 tn = (c3 + 0.5 + 0.5 * sg - float3(O.xy, O.w)) / float3(D.xy, D.w); float next = min(tn.x, min(tn.y, tn.z)); float r = Hash(c3.xy + c3.z * 7.3), r2 = Hash(c3.yx * 1.7 + c3.z * 3.9); float3 mid = c3 + 0.5; bool lane = abs(c3.x + 0.5) < 1;
        if (!lane && r2 < 0.86)
        {   // a tower with eight sides walls, turned its own way in 4D, stepped twice
            float s1, k1, s2, k2; sincos(r * 1.5708, s1, k1); sincos(r2 * 1.5708, s2, k2); float4 q = O, e = D; q.xy -= mid.xy; q.w -= mid.z;
            q.xw = float2(q.x * k1 - q.w * s1, q.x * s1 + q.w * k1); e.xw = float2(e.x * k1 - e.w * s1, e.x * s1 + e.w * k1); q.yw = float2(q.y * k2 - q.w * s2, q.y * s2 + q.w * k2); e.yw = float2(e.y * k2 - e.w * s2, e.y * s2 + e.w * k2); e += (step(0, e) * 2 - 1) * 1e-6;
            float h = 0.45 + 2.3 * r * r; float4 se = sign(e);
            [unroll] for (int k = 0; k < 3; k++)
            {
                float g = k == 0 ? 0.285 : k == 1 ? 0.21 : 0.12, hh = h * (k == 0 ? 0.55 : k == 1 ? 0.85 : 1.15); float4 H = float4(g, g, hh, g), a1 = (-se * H - q) / e, a2 = (se * H - q) / e; float a = max(max(a1.x, a1.y), max(a1.z, a1.w)), b = min(min(a2.x, a2.y), min(a2.z, a2.w));
                if (a < b && a > 1e-3 && a < T)
                {
                    T = a; kind = 1; hitC = c3; hitG = g; hitH = hh; hitR = r; hitA = a1.x >= a ? 0 : a1.y >= a ? 1 : a1.z >= a ? 2 : 3; Q = q + e * a; float4 u = hitA == 0 ? float4(-se.x, 0, 0, 0) : hitA == 1 ? float4(0, -se.y, 0, 0) : hitA == 2 ? float4(0, 0, -se.z, 0) : float4(0, 0, 0, -se.w);
                    u.yw = float2(u.y * k2 + u.w * s2, -u.y * s2 + u.w * k2); u.xw = float2(u.x * k1 + u.w * s1, -u.x * s1 + u.w * k1); N = u;
                }
            }
        }
        if (lane ? r < 0.62 : r < 0.20)
        {   // the people: round in all four directions, so they swell out of nothing and are gone again
            float t1 = time * (0.25 + 0.2 * r2) + r * 60, R = 0.10 + 0.09 * r2; float4 C = float4(mid.xy, 0, mid.z) + float4(0.28 * sin(t1 * 0.8), 0.26 * sin(t1 * 0.63 + 2), 0, 0.27 * sin(t1)); C.z = lane ? 0.30 + 0.9 * frac(r * 23) : 1.5 + r2; if (lane) C.x += C.x > 0 ? 0.12 : -0.12; float4 q = O - C; float b = dot(q, D), h = b * b - dot(q, q) + R * R;
            if (h > 0) { float a = -b - sqrt(h); if (a > 1e-3 && a < T) { T = a; kind = 2; N = (q + D * a) / R; hitR = r2; hitC = c3; } }
        }
        if (T < next || next > 24 || (d.z > 0 && o.z + d.z * next > 4.5)) break; c3 += sg * step(tn, next + 1e-6);
    }
    float3 sky = Deep(d, foot), c = sky, n = normalize(float3(dot(N, ex), dot(N, ey), dot(N, ez)) + 1e-6), p = o + d * T; const float3 L = normalize(float3(-0.52, 0.45, 0.72)); float size = foot * T / max(abs(dot(n, d)), 0.15);
    if (kind == 1)
    {
        float3 tone = hitA == 3 ? float3(0.34, 0.58, 1.0) : float3(0.94, 0.90, 0.84); float3 base = tone * (hitA == 3 ? 0.13 : 0.15) * (0.75 + 0.5 * hitR); float4 q = Q / hitG; q.z = Q.z / 0.14;
        float4 near = 0; near.x = hitA == 0 ? 9 : 1 - abs(q.x); near.y = hitA == 1 ? 9 : 1 - abs(q.y); near.w = hitA == 3 ? 9 : 1 - abs(q.w); near.z = 9; float rim = min(near.x, min(near.y, near.w)) * hitG;
        const float4 many = float4(4.5, 4.5, 1, 4.5); q.z *= 2; float4 qs = q * many; if (hitA == 0) qs.x = 0.5; if (hitA == 1) qs.y = 0.5; if (hitA == 3) qs.w = 0.5; float4 w = abs(frac(qs) - 0.5) * 2; if (hitA == 0) w.x = 0; if (hitA == 1) w.y = 0; if (hitA == 3) w.w = 0; float bars = max(w.x, max(w.y, w.w)), seen = saturate(1.6 - size * 34); float4 id = floor(qs); float on = Hash(id.xy + id.zw * 3.7 + hitC.xy * 9 + hitA), pane = smoothstep(0.80, 0.70, bars) * smoothstep(0.82, 0.70, w.z);
        float3 glow = 0; if (hitA != 2) { glow = lerp(float3(0.75, 0.86, 1.0), float3(1.0, 0.84, 0.62), step(0.75, frac(on * 7))) * lerp(0.13, step(on, 0.30) * pane * (0.4 + 0.9 * frac(on * 13)), seen); base *= lerp(0.85, lerp(1, 0.42, pane), seen); }
        float low = 0.35 + 0.65 * saturate(p.z / 0.6); c = base * (float3(2.6, 2.5, 2.4) * saturate(dot(n, L)) + float3(0.30, 0.38, 0.55) * (0.6 + 0.4 * n.z) * low) + glow + tone * (0.35 * Inked(rim, 0.004, size) + 0.03 * exp(-rim * 40)) + Deep(reflect(d, n), 0.05) * (0.05 + 0.7 * pow(1 - saturate(-dot(n, d)), 5));
    }
    else if (kind == 2)
    {   // no skin can hide the inside from the 4th direction, and none of ours hides us from them
        float f = saturate(-dot(n, d)), beat = pow(0.5 + 0.5 * sin(time * 3 + hitR * 40), 4); float inside = tVol.SampleLevel(sWrap, N.xyw * 0.35 + hitR * 5, 0).r; float3 warm = float3(1.0, 0.62, 0.34);
        c = lerp(warm, BLUE, saturate(abs(N.w) * 1.1)) * (0.10 + 0.9 * pow(1 - f, 3) + 0.55 * inside * inside) + warm * pow(f, 5) * (0.35 + 0.7 * beat) + 0.6 * pow(saturate(dot(reflect(d, n), L)), 50);
    }
    else if (ground < 26)
    {
        float4 X = O + D * ground; float px = foot * ground / max(-d.z, 0.08); float3 g = abs(frac(float3(X.xy, X.w)) - 0.5), g2 = abs(frac(float3(X.xy, X.w) * 8) - 0.5); float a = 0.5 - max(g.x, g.y), b = 0.5 - g.z; c = float3(0.026, 0.030, 0.038) * (0.6 + 0.8 * tVol.SampleLevel(sWrap, float3(X.xy, X.w) * 0.5, 0).r);
        c += GOLD * 0.35 * Inked(a, 0.004, px) + BLUE * 0.75 * Inked(b, 0.005, px) + 0.012 * smoothstep(0.44, 0.5, max(g2.x, max(g2.y, g2.z))) * saturate(1 - px * 20); c += Deep(float3(d.xy, -d.z), 0.05) * (0.10 + 0.6 * pow(1 - saturate(-d.z), 4));
    }
    float fog = exp(-T * 0.085); return lerp(Deep(normalize(float3(d.xy, max(d.z, 0.0) * 0.5 + 0.02)), 1), c, kind || ground < 26 ? fog : 1);
}

// Through the frame at the end of each world lies the next one. The last opens onto the endless fall.
float3 Worlds(int k, float3 o, float3 d, float foot, float2 uv)
{
    [loop] for (int hop = 0; hop < 4; hop++)
    {
        if (k > 2) return Nested(uv, vNest);
        float T; float3 c; [branch] if (k == 0) c = World2D(o, d, foot, T); else if (k == 1) c = World3D(o, d, foot, T); else c = World4D(o, d, foot, T);
        float3 G = WG[k]; float t = (G.y - o.y) / (abs(d.y) < 1e-6 ? 1e-6 : d.y); if (t <= 0 || t > T || d.y < 0) return c;
        float2 X = float2(o.x + d.x * t, o.z + d.z * t) - G.xz, e = abs(X) - float2(0.70, 0.45); float b = max(e.x, e.y), size = foot * t; float3 brass = float3(1.0, 0.72, 0.42);
        if (b > 0.055) return c + brass * 0.05 * exp(-(b - 0.055) * 14);
        if (b > 0) { float ridge = 0.5 + 0.5 * cos(b * 340), tick = smoothstep(0.1, 0.25, abs(frac((e.x > e.y ? X.y : X.x) * 24) - 0.5)); return brass * (0.05 + 0.13 * ridge * tick + 0.5 * exp(-abs(b - 0.004) / (0.003 + size))); }
        k++; if (k > 2) return Nested(uv, vNest);
        float s1, c1; sincos(WP[k], s1, c1); float3 F = float3(0, c1, -s1), U = float3(0, s1, c1); o = WE[k] + float3(X.x, 0, 0) + X.y * U; d = normalize(float3(d.x, 0, 0) + d.z * U + d.y * F);
    }
    return 0;
}

static const float4 TP = float4(2.4, 1.6, 2.4, 1.0), TH = float4(0.8, 0.45, 0.7, 0.42);

// How far the surface stands out at this point of a face, 0..1. p = position on the block, -1..1.
// Fronts: your screen in relief. Sides: threads of time at different depths, notched at every moment.
float Relief(float3 p, float3 n, float3 id, float when, float lod, out float3 c)
{
    if (n.z > 0.5)
    {   // a machined frame around every picture
        float2 f = (1 - abs(p.xy)) * float2(0.8, 0.45); float b = min(f.x, f.y), along = f.x < f.y ? p.y * 0.45 : p.x * 0.8;
        if (b < 0.052)
        {
            float step1 = smoothstep(0.001, 0.010, b) * (1 - smoothstep(0.040, 0.050, b)), slot = smoothstep(0.010, 0.013, abs(b - 0.026)), tick = smoothstep(0.02, 0.05, abs(frac(along * 20) - 0.5)), bolt = 1 - smoothstep(0.006, 0.008, length(f - 0.026));
            c = float3(0.115, 0.098, 0.082) * (0.55 + 0.9 * slot * tick) + float3(1, 0.72, 0.42) * 0.10 * (1 - slot) * saturate(1 - lod * 0.4);
            return step1 * (0.62 + 0.26 * slot * lerp(1, tick, 0.5)) + 0.25 * bolt;
        }
    }
    float2 at = float2(p.x, -p.y) * 0.5 + 0.5; const bool filed = Filed(id); if (n.z > 0.5 && gFlip < 0) at.x = 1 - at.x;
    if (n.z > 0.5) { c = filed ? FileAt(id, saturate(at), lod) : Memory(saturate(at), when, lod); return saturate(dot(c, float3(0.4, 0.8, 0.3)) * 1.3); }
    float across = n.x > 0.5 ? p.y * 0.45 : p.x * 0.8, th = floor(across * 95), f = abs(frac(across * 95) - 0.5) * 2;
    if (n.x > 0.5) at.x = 0.08 + 0.84 * Hash(id.yz + 3.1 * id.x);
    if (n.y > 0.5) at.y = 0.08 + 0.84 * Hash(id.xz + 5.7 * id.y);
    float r = Hash(float2(th, id.x + id.y * 3)), step8 = frac(p.z * 4), notch = smoothstep(0.02, 0.07, min(step8, 1 - step8));
    float broken = step(0.16, Hash(float2(th + 7, floor(p.z * 4) + id.z * 9)));          // some threads are missing for a moment
    if (filed) { at.x = 0.5 + (at.x - 0.5) * 0.52; c = FileAt(id, saturate(at), lod) * (0.55 + 1.3 * r); }
    else c = Memory(saturate(at), when, lod) * (0.45 + 1.1 * r);
    // threads are bound into cables, each thread is twisted from finer ones, and clamps hold them at every fourth moment
    float cable = abs(frac(across * 11.875) - 0.5) * 2, near = saturate(1.6 - lod * 0.55), clamp1 = abs(frac(p.z * 1.0 + 0.5) - 0.5) * 2, held = 1 - smoothstep(0.024, 0.044, clamp1);
    float twist = 0.86 + 0.14 * sin((across * 95 * 3 + p.z * 26) * 6.2832);
    float high = (0.22 + 0.62 * r * r) * sqrt(saturate(1 - f * f * 0.9)) * lerp(0.25, 1, notch) * broken * (1 - 0.8 * smoothstep(0.88, 0.97, cable)) * lerp(1, twist, near);
    if (held > 0) { float rivet = 1 - smoothstep(0.20, 0.30, length(float2(cable - 0.0, clamp1 * 10))); c = lerp(c, float3(0.16, 0.13, 0.105) * (0.7 + 0.6 * smoothstep(0.008, 0.016, clamp1)) + float3(1, 0.72, 0.42) * 0.12 * rivet, saturate(held * 2)); high = lerp(high, 0.90 + 0.1 * rivet, held); }
    return high;
}

float Strand(float2 at, float2 d, float foot, out float s)     // light on a thin string running along the third axis
{
    s = dot(at, d) / max(dot(d, d), 1e-5);
    float miss = length(at - d * s), wide = 0.0010 + foot * max(s, 0) * 0.7;
    return exp(-miss * miss / (wide * wide)) * (0.0010 / wide) + exp(-miss * 30) * 0.0016;
}

float3 Tone(int room)                       // every space has its own light
{
    room = room % 4;
    return room == 0 ? float3(1, 1, 1) : room == 1 ? float3(0.62, 0.84, 1.22) : room == 2 ? float3(1.30, 0.74, 0.52) : float3(0.80, 1.02, 0.94);
}

float3 EndOfTime(float4 D)                  // the light straight ahead down every lane
{
    float ahead = saturate(D.z / length(D));
    return float3(0.007, 0.005, 0.004) + float3(1.0, 0.72, 0.44) * (0.05 * pow(ahead, 14) + 0.55 * pow(ahead, 220) + 3.0 * pow(ahead, 6000));
}

float3 Tesseract(float2 uv)
{
    const float jitter = 0.85 + 0.15 * Hash(uv * vScreen + vJit.w * 7.13);
    const float4 P = TP, H = TH;
    float2 v = (uv * 2 - 1) * float2(vScreen.x / vScreen.y, -1) * vTan;
    float4 D = normalize(vFwd + v.x * vRgt + v.y * vUpp), O = vCam;       // the camera's own axes, already turned in 4D
    {   // a real lens: only one distance is sharp
        float2 l = Turn(float2(vJit.z * sqrt(Hash(uv * vScreen + vJit.w * 3.7 + 11)), 0), 6.2832 * Hash(uv * vScreen + vJit.w * 5.3 + 47));
        float4 to = O + D * 3.4; O += l.x * vRgt + l.y * vUpp; D = normalize(to - O);
    }
    D += (step(0, D) * 2 - 1) * 1e-6;
    const float foot = 2 * vTan / vScreen.y; const bool fine = vHq > 0.5;
    const int most = fine ? 72 : 34;
    float3 col = 0, beams = 0; float gone = 0, near = 0, scale = 1, t = 0; int deep = 0, hops = 0; int room = (int)vTess.z; float3 tint = Tone(room);
    float4 inv = 1 / D, cell = floor(O / P + 0.5), dir = sign(D); float hand = sign(dot(cross(vRgt.xyz, vUpp.xyz), vFwd.xyz));
    float3 metal = float3(1.0, 0.70, 0.40);
    float3 distant = EndOfTime(D);
    [loop] for (int i = 0; i < most; i++)
    {
        float4 mid = cell * P, t1 = (mid - dir * H - O) * inv, t2 = (mid + dir * H - O) * inv, tn = (mid + dir * P * 0.5 - O) * inv;
        float a = max(max(t1.x, t1.y), max(t1.z, t1.w)), b = min(min(t2.x, t2.y), min(t2.z, t2.w)), next = min(min(tn.x, tn.y), min(tn.z, tn.w));
        bool gate = room == 0 && deep == 0 && all(abs(cell - float4(1, 1, 2, 0)) < 0.5), solid = a < b && a > 0;
        float stop = solid ? a : next;
        // strings of light: along time, and across it both ways, so the space between blocks is woven too
        float3 ctr = mid.xyz - O.xyz; float s, g; float dim = exp(-gone * 0.30);
        [unroll] for (int k = 0; k < 4; k++)
        {
            float2 o = float2(k & 1 ? 1 : -1, k & 2 ? 1 : -1); float seed = Hash(cell.xy + o * 3.7 + room * 11);
            g = Strand(ctr.xy + o * float2(0.94, 0.59), D.xy, foot, s);
            if (s > t && s < stop) { float bead = pow(saturate(tVol.SampleLevel(sWrap, float3((O.z + D.z * s) * 0.5 - time * (0.2 + 0.3 * seed), seed, cell.y * 0.31), 0).r), 3); beams += tint * metal * g * (0.16 + 4 * bead) * dim * exp(-s * 0.30) * smoothstep(0.1, 1.2, s); }
            if (!fine && k > 1) continue;
            g = k & 1 ? Strand(ctr.yz + float2(o.y * 0.63, 0.92), D.yz, foot, s) : Strand(ctr.xz + float2(o.y * 1.02, -0.94), D.xz, foot, s);
            if (s > t && s < stop) { float bead = pow(saturate(tVol.SampleLevel(sWrap, float3(((k & 1) ? O.x + D.x * s : O.y + D.y * s) * 0.6 + time * (0.1 + 0.2 * seed), seed, cell.z * 0.23), 0).r), 3); beams += tint * lerp(metal, float3(0.75, 0.86, 1), 0.7) * g * (0.04 + 2.4 * bead) * dim * exp(-s * 0.34) * smoothstep(0.2, 1.4, s); }
        }
        // drifting dust that catches the light
        [unroll] for (int m = 0; m < 2; m++)
        {
            float3 h = float3(Hash(cell.xy + m * 17 + cell.z * 3.1), Hash(cell.yz + m * 29 + 4.7), Hash(cell.xz + m * 41 + 8.3)) - 0.5;
            float3 at = ctr + (h + 0.05 * sin(time * 0.3 + h.yzx * 40)) * P.xyz; float q = dot(at, D.xyz);
            if (q > t && q < stop) { float w = 0.0022 + foot * q, e = length(at - D.xyz * q); beams += tint * metal * exp(-e * e / (w * w)) * (0.0022 / w) * 0.5 * dim * exp(-q * 0.25); }
        }
        // real rails run beside the blocks, for ever
        if (fine)
        {
            float rail = 1e6; float3 rn = 0; float ra = 0;
            [unroll] for (int y = 0; y < 4; y++)
            {
                float2 o = float2(y & 1 ? 1 : -1, y & 2 ? 1 : -1), A, B; const bool across = y > 3;
                if (across) { A = ctr.yz + o * float2(0.60, 0.92); B = D.yz; } else { A = ctr.xy + o * float2(0.98, 0.62); B = D.xy; }
                float2 h2 = float2(0.0042, 0.0042), u1 = (A - sign(B) * h2) / B, u2 = (A + sign(B) * h2) / B; float en = max(u1.x, u1.y), ex = min(u2.x, u2.y);
                if (en < ex && en > max(t, 0.02) && en < stop && en < rail) { rail = en; float2 m = u1.x > u1.y ? float2(-sign(B.x), 0) : float2(0, -sign(B.y)); rn = across ? float3(0, m) : float3(m, 0); ra = across ? O.x + D.x * en : O.z + D.z * en; }
            }
            if (rail < 1e5)
            {
                float dist = near + rail, bead = abs(frac(ra / 0.3) - 0.5) * 2, pulse = pow(0.5 + 0.5 * sin(ra * 1.1 - time * 2.1), 24), lit = saturate(dot(rn, normalize(float3(0.42, 0.62, 0.62))));
                float3 m = float3(0.13, 0.105, 0.085) * (0.35 + 1.6 * lit) * lerp(1, 0.45, (1 - smoothstep(0.03, 0.06 + foot * dist * 8, bead))) + metal * (0.02 + 0.9 * pulse) + metal * pow(saturate(dot(reflect(D.xyz, rn), normalize(float3(0.42, 0.62, 0.62)))), 20) * 0.5;
                float clear = exp(-(gone + rail) * 0.115); col = tint * (m * clear + distant * (1 - clear)); gone += rail; t = -1; break;
            }
        }
        if (solid)
        {
            float4 X = O + D * a, q = (X - mid) / H, n = step(a - 1e-5, t1);
            float3 id = cell.xyz + cell.w * 7.3 + room * 13; float roll = Hash(id.xy * 1.7 + id.z * 5.3);
            float4 e4 = (1 - abs(q)) * H + n * 9; float e = min(min(e4.x, e4.y), min(e4.z, e4.w));
            float dist = near + a * scale, cosv = max(dot(n, abs(D)), 0.10);
            if ((gate ? true : deep < (fine ? 3 : 1) && roll < 0.30) && e > 0.055)
            {   // this panel is a way into another space, bigger than its frame and facing another way
                if (gate)
                {   // the first civilization: sideways becomes forward, and you look down on it
                    float3 q = (X - mid).xyz, F = float3(0, cos(WP[0]), -sin(WP[0])), U = float3(0, sin(WP[0]), cos(WP[0]));
                    col = Worlds(0, WE[0] + q.y * U - float3(q.z, 0, 0), normalize(D.y * U - float3(D.z, 0, 0) + D.x * F), foot, uv); beams += tint * metal * exp(-(e - 0.055) * 90) * 0.05; gone += a; t = -1; break;
                }
                beams += tint * metal * exp(-(e - 0.055) * 90) * 0.05 * exp(-gone * 0.2 - a * 0.13);
                float4 L = (X - mid) * (1 - n); float turn = gate ? 0 : Hash(id.yz + 2.9);
                gone += a; near = dist; if (gate) hops++; else deep++; room++;       // so nothing changes at the moment you cross
                O = float4(turn < 0.5 ? L.yzx : L.zxy, L.w * 0.5) * 0.28 + float4(1.2, 0.8, floor(turn * 40) * 2.4, 0);
                D = float4(turn < 0.5 ? D.yzx : D.zxy, D.w);
                if (!gate && roll < 0.15) { O.x = 2.4 - O.x; D.x = -D.x; hand = -hand; }                 // and some are mirrored
                inv = 1 / D; dir = sign(D); cell = floor(O / P + 0.5); t = 0;
                tint = Tone(room); distant = EndOfTime(D);
                continue;
            }
            // carve into the face
            gFlip = hand * dir.z;
            float plays = (Hash(id.xz + 1.3) - 0.4) * 1.6 * time;        // panels replay the past, some backwards
            float when0 = MEM * 25 + vMem.x - 1 - vMem.z * 8 + floor(Hash(id.xy + cell.w) * 6) - MEM * 25 + plays + H.z / P.z * 8;
            float lod = clamp(log2(max(foot * dist * 600 / cosv, 1)), 0, 8);
            float depth = (n.z > 0.5 ? 0.030 : 0.055) * (n.w > 0.5 ? 0 : 1) * saturate(1.4 - dist * 0.10);
            float3 c = 0, pos = q.xyz, go = D.xyz / H.xyz; float hgt = 1, level = 1, before = 1;
            const int cuts = depth > 0.001 ? (fine ? 28 : 7) : 1; float go1 = depth / max(cosv, 0.30) / cuts;
            [loop] for (int z = 0; z < cuts; z++)
            {
                hgt = Relief(pos, n.xyz, id, when0 + (mid.z + pos.z * H.z) / P.z * 8, lod, c); level = 1 - float(z) / cuts;
                if (hgt >= level || cuts == 1) break;
                before = level - hgt; pos += go * go1 * (z ? 1 : jitter); if (any(abs(pos) > 1.03)) break;
            }
            if (cuts > 1 && hgt >= level)
            {   // close in on the exact surface, so there are no steps
                float3 lo = pos - go * go1, hi = pos; float llo = level + 1.0 / cuts, lhi = level;
                [loop] for (int y = 0; y < (fine ? 5 : 3); y++)
                {
                    pos = (lo + hi) * 0.5; level = (llo + lhi) * 0.5; hgt = Relief(pos, n.xyz, id, when0 + (mid.z + pos.z * H.z) / P.z * 8, lod, c);
                    if (hgt >= level) { hi = pos; lhi = level; } else { lo = pos; llo = level; }
                }
            }
            float shade = 1;
            if (depth > 0.001)
            {
                float3 c2, la = n.x > 0.5 ? float3(0, 0.012, 0.004) : n.y > 0.5 ? float3(0.008, 0, 0.004) : float3(0.006, 0.010, 0);
                float slope = hgt - Relief(pos + la, n.xyz, id, when0 + (mid.z + pos.z * H.z) / P.z * 8, lod, c2);
                float blur = saturate(1.3 - foot * dist * 400 / cosv * 0.25);
                shade = lerp(1, (0.30 + 0.85 * level) * clamp(1 + slope * 1.7, 0.35, 1.9), blur);
            }
            bool front = n.z > 0.5;
            float3 warm = dot(c, float3(0.25, 0.60, 0.15)) * float3(1.18, 0.95, 0.68), film = lerp(c, warm, Filed(id) ? 0.26 : 0.40) * (front ? 1.05 : 1.1) * shade;
            if (!front) film += metal * 0.020 * shade * (0.4 + 0.6 * saturate(level));
            // light in 4D works as in 3D: how squarely a face meets the light, now with four axes to face along
            float4 N = -dir * n, L = normalize(float4(0.42, 0.62, 0.62, 0.25)); float key = saturate(dot(N, L));
            float zed = mid.z + pos.z * H.z, wave = pow(0.5 + 0.5 * sin(zed * 1.1 - time * 2.1 + id.x * 1.7 + id.y * 2.3), 24);
            film *= 0.50 + 1.15 * key + (front ? 0.45 : 0);
            if (!front) film += (c * 1.6 + metal * 0.05) * wave * saturate(level) * shade;                       // moments travelling along the threads of time
            film += c * pow(saturate(dot(reflect(D, N), L)), 18) * 0.9 * shade;
            if (n.w > 0.5)
            {   // cut open along the 4th direction: you see its inside, and blue marks the cut, as in the lesson
                float3 k = abs(frac(q.xyz * float3(4, 2.25, 4)) - 0.5) * 2, k2 = abs(frac(q.xyz * float3(32, 18, 32)) - 0.5) * 2; float w = foot * dist * 10, l1 = smoothstep(0.93 - w, 1, max(k.x, max(k.y, k.z))), l2 = smoothstep(0.7, 1, max(k2.x, max(k2.y, k2.z))) * saturate(1 - w * 3);
                film = c * 0.35 + float3(0.05, 0.13, 0.30) * (0.35 + 1.5 * l1 + 0.5 * l2) + float3(0.30, 0.62, 1.25) * exp(-e * 45) * 0.5;
            }
            float sheen = pow(1 - cosv, 4); film += metal * sheen * 0.05 * shade;
            float wide = 0.0016 + foot * dist * 0.8;
            film *= 0.40 + 0.60 * smoothstep(0, 0.14, e);
            film += metal * (exp(-e / wide) * 0.22 * (0.0016 / wide) + exp(-e * 24) * 0.006);
            float clear = exp(-(gone + a) * 0.115);
            col = tint * (film * 1.25 * clear + distant * (1 - clear));
            gone += a; a = -1; t = -1; break;
        }
        t = next;
        cell += dir * step(tn, next + 1e-6);
        if (gone + t > 30) break;
    }
    if (t >= 0)
    {   // nothing in the way, for ever: stars and glowing dust far beyond the grid
        float3 look = normalize(D.xyz);
        col = tint * (distant + FarSky(look, foot, 0) * float3(0.95, 0.75, 0.62) * 0.28);
    }
    // light hanging in the dust of the lanes
    float3 mist = 0; float far = min(gone - near + max(t, 0), 14);
    [loop] for (int f = 0; f < 6; f++) { float s = far * (f + jitter) / 6; float3 at = O.xyz + D.xyz * s; float w = tVol.SampleLevel(sWrap, at * 0.11 + float3(0, time * 0.006, -time * 0.012), 0).r; mist += w * w * exp(-s * 0.16); }
    return col + beams + mist * (far / 6) * tint * (0.006 + 0.6 * distant) * float3(1, 0.80, 0.58);
}

// ---- The hypercube itself: all 8 rooms and 24 faces, turned in 4D, projected from 4D to 3D and then to your screen.
// Faces stay flat under that projection, so each is hit exactly: h0 + s h1 + t h2 has to lie along the ray.
float Grown(int b, int skip) { float g = 1; [unroll] for (int k = 0; k < 4; k++) if ((b & (1 << k)) && k != skip) g *= saturate(vGrow[k] * 6); return g; }
float3 Hyper(float2 uv)
{
    float2 v = (uv * 2 - 1) * float2(vScreen.x / vScreen.y, -1) * vTan; float3 d = normalize(float3(v, 1)); const float foot = 2 * vTan / vScreen.y;
    float4 pane[14]; float away[14]; [unroll] for (int y0 = 0; y0 < 14; y0++) { pane[y0] = 0; away[y0] = 0; } int n = 0; float3 light = 0; int face = 0;
    static const int FI[6] = { 0, 0, 0, 1, 1, 2 }, FJ[6] = { 1, 2, 3, 2, 3, 3 };
    [loop] for (int z0 = 0; z0 < 96; z0++)
    {
        const int i = FI[z0 >> 4], j = FJ[z0 >> 4], b = z0 & 15;
        if (b & ((1 << i) | (1 << j))) continue;
        const float there = Grown(b, -1) * saturate(vGrow[i] * 3) * saturate(vGrow[j] * 3); if (there < 0.002) { face++; continue; }
        float who = face++; float4 h0 = vHyp[b], h1 = vHyp[(b | (1 << i)) & 15] - h0, h2 = vHyp[(b | (1 << j)) & 15] - h0;
        float3 q = cross(h1.xyz, h2.xyz); float det = dot(q, d); if (abs(det) < 1e-7) continue;
        float s = dot(cross(d, h2.xyz), h0.xyz) / det, t = dot(cross(h1.xyz, d), h0.xyz) / det, lam = dot(q, h0.xyz) / det, w = h0.w + s * h1.w + t * h2.w;
        if (s < 0 || t < 0 || s > 1 || t > 1 || w < 0.02 || lam / w < 0.01 || n > 13) continue;
        float T = lam / w, e = min(min(s, 1 - s), min(t, 1 - t)); float3 a3 = h0.xyz / h0.w, nrm = normalize(cross((h0 + h1).xyz / (h0 + h1).w - a3, (h0 + h2).xyz / (h0 + h2).w - a3)); float c = dot(nrm, d); float2 at = float2(c > 0 ? s : 1 - s, 1 - t); c = abs(c);        // names read the right way from both sides
        float lod = log2(max(foot * T * 384 / max(c, 0.12) / max(length((h0 + h1).xyz / (h0 + h1).w - a3), 0.05), 1));
        float2 in2 = (at - 0.5) / 0.90 + 0.5; bool pic = all(in2 > 0) && all(in2 < 1);
        float3 k = pic ? (vMem.w > 0.5 ? Thing(fmod(who * 7 + 3, vMem.w), (in2 - 0.5) * float2(0.5625, 1) + 0.5, lod - 0.4) : Memory(in2, who * 1.6, lod + 1)) : 0;
        float fres = 0.05 + 0.95 * pow(1 - c, 5), sweep = pow(saturate(0.5 + 0.5 * sin(dot(nrm, float3(3, 5, 4)) + vHypOn.y * 0.8)), 20);
        float3 col = k * (0.55 + 0.9 * sweep) + float3(1, 0.80, 0.55) * (fres * 0.16 + sweep * 0.05) + float3(1, 0.72, 0.42) * 0.05 * exp(-e * 40);
        if (j == 3) col = col * float3(0.72, 0.86, 1.15) + float3(0.10, 0.24, 0.50) * (0.03 + 0.10 * exp(-e * 30));      // stretched along the 4th direction
        float4 got = float4(col, pic ? 0.62 : 0.14) * there;
        int z = n++; [loop] for (int y = 13; y > 0; y--) if (y <= z && away[y - 1] > T) { away[y] = away[y - 1]; pane[y] = pane[y - 1]; z = y - 1; }
        away[z] = T; pane[z] = got;
    }
    float open = 1; float3 col = 0;
    [loop] for (int p = 0; p < 14 && p < n; p++) { float fog = exp(-away[p] * 0.02); col += open * pane[p].rgb * lerp(1, pane[p].a, 0.4) * fog; open *= 1 - pane[p].a; }
    [loop] for (int z1 = 0; z1 < 64; z1++)
    {   const int a = z1 >> 4, g = z1 & 15;   // the 32 edges, thin lines of light
        if (g & (1 << a)) continue;
        float4 A = vHyp[g], B = vHyp[(g | (1 << a)) & 15]; if (A.w < 0.02 || B.w < 0.02) continue;
        float3 P = A.xyz / A.w, E = B.xyz / B.w - P; float ee = dot(E, E), ed = dot(E, d), pd = dot(P, d), pe = dot(P, E);
        float m = saturate((ed * pd - pe) / max(ee - ed * ed, 1e-6)); float3 X = P + E * m; float s = dot(X, d); if (s < 0.03) continue;
        float miss = length(X - d * s), wide = 0.0022 + foot * s, hid = 1;
        [loop] for (int p2 = 0; p2 < 14 && p2 < n; p2++) if (away[p2] < s - 0.02) hid *= 1 - 0.7 * pane[p2].a;
        hid *= Grown(g, a) * saturate(vGrow[a] * 6);
        float run = pow(0.5 + 0.5 * sin(m * 6.2832 - vHypOn.y * 2.4 + g), 10);
        light += hid * (a == 3 ? float3(0.45, 0.95, 2.0) : float3(1, 0.76, 0.48)) * (exp(-miss * miss / (wide * wide)) * (0.0022 / wide) * (0.9 + 2.5 * run) + 0.0005 / (miss + 0.03) * exp(-miss * 5));
    }
    { float3 P = vHyp[0].xyz / vHyp[0].w; float s = dot(P, d), miss = length(P - d * s); light += float3(1, 0.85, 0.65) * exp(-miss * miss * 900) * 2 * saturate(1 - vGrow.w); }     // everything starts as one point
    float dust = pow(saturate(tVol.SampleLevel(sWrap, d * 0.7 + float3(0, 0, vHypOn.y * 0.01), 0).r), 3);
    col += open * (Stars(v * 1.4, 26, 0.05) * 0.5 + float3(0.020, 0.015, 0.012) * dust);
    return col + light;
}

// ---- The Mirror Dimension: your desktop as a city that folds over itself
float Tower(float2 g)                       // how tall the building on this part of the screen is
{
    float2 m = (g + 0.5) / float2(16, 9); m = m - 2 * floor(m / 2); m = m > 1 ? 2 - m : m;
    float h = Hash(floor(m * float2(16, 9)) + 3.7), tall = 0.035 + 0.10 * h * h;
    [loop] for (int k = 0; k < (int)vMir2.w; k++)
        if (all(m > vRects[k].xy) && all(m < vRects[k].zw)) { tall = 0.10 + 0.05 * (vMir2.w - k) / vMir2.w + 0.34 * h * h; break; }
    return tall * vMir.x;
}

float3 Unfold(float3 p, out float k)        // from the folded world back to the flat one
{
    k = 1;
    if (vMir3.x > 0.001)
    {   // one mirror slides in: two cities. A second one: six, because each also reflects the other
        float zc = 0.64; float2 q = float2(p.x - vCam.x * 0.5, p.z - zc);
        [unroll] for (int m = 0; m < 6; m++) { float on = m & 1 ? vMir3.z : vMir3.x; if (on < 0.001) continue; float2 n = m & 1 ? float2(-0.8660254, -0.5) : float2(0.8660254, -0.5); float s = dot(q, n) + 3.0 * (1 - on); if (s < 0) q -= 2 * s * n; }
        p.x = q.x + vCam.x * 0.5; p.z = q.y + zc;
    }
    float R = vMir.y, y0 = vMir2.y;
    if (R <= 0) return p;
    if (p.y > y0) { float2 q = float2(p.y - y0, R - p.z); float r = length(q); k = clamp(r / R, 0.08, 1); return float3(p.x, y0 + atan2(q.x, q.y) * R, R - r); }
    if (p.z > R) return float3(p.x, y0 + 3.14159265 * R + y0 - p.y, 2 * R - p.z);
    return p;
}

struct Block { float2 g, l; float h, gap; };                    // which building, where on it, how tall, how wide there

float Box(float2 l, float z, float gap, float h) { float3 b = float3(abs(l) - gap, z - h); return length(max(b, 0)) + min(max(b.x, max(b.y, b.z)), 0); }

float City(float3 p, out Block c)
{
    float asp = screen.x / screen.y; float2 w = p.xy; float room = 9;
    float2 tile = floor(float2(w.x / asp, w.y) + 0.5);
    if (vMir2.x > 0.001 && vMir2.x < 6.2822)
    {   // whole districts turn like gears
        float2 o = w - tile * float2(asp, 1); float r = length(o), side = fmod(abs(tile.x + tile.y), 2) < 0.5 ? 1 : -1;
        if (r < 0.46) w = Turn(o, vMir2.x * side) + tile * float2(asp, 1);
        room = abs(r - 0.46) + 0.004;
    }
    float2 a = float2(w.x / asp + 0.5, 0.5 - w.y) * float2(16, 9);
    c.g = floor(a); c.l = (a - c.g - 0.5) / 9; c.h = Tower(c.g); c.gap = 0.0555 - 0.0075 * saturate(vMir.x * 3);
    float top = 0.56 * vMir.x; if (p.z > top + 0.05) return p.z - top;
    float box;
    if (c.h > 0.13)
    {   // tall ones step back twice, like real skyscrapers
        box = min(Box(c.l, p.z, c.gap, c.h * 0.62), min(Box(c.l, p.z, c.gap * 0.76, c.h * 0.86), Box(c.l, p.z, c.gap * 0.46, c.h)));
        c.gap *= p.z < c.h * 0.62 + 1e-4 ? 1 : p.z < c.h * 0.86 + 1e-4 ? 0.76 : 0.46;
    }
    else box = Box(c.l, p.z, c.gap, c.h);
    if (c.h > 0.045 * vMir.x && vMir.x > 0.05)
    {   // machine rooms, tanks and masts on the roofs
        float roof = c.h > 0.13 ? 0.0221 : 0.048; float2 at = (float2(Hash(c.g + 2.2), Hash(c.g + 6.1)) - 0.5) * roof;
        box = min(box, min(Box(c.l - at, p.z, roof * 0.30, c.h + 0.010 * vMir.x), Box(c.l + at * 0.9, p.z, roof * 0.15, c.h + 0.016 * vMir.x)));
        if (c.h > 0.2 && Hash(c.g + 8.8) > 0.35) box = min(box, Box(c.l, p.z, 0.0012, c.h + 0.055 * vMir.x));
    }
    if (vMir3.y > 0.001 && box < 0.012 && c.h > 0.06)
    {   // floors slide in and out by themselves
        float f = p.z / 0.0222, layer = floor(f), r = Hash(c.g * 1.7 + layer * 5.1), rest = min(f - layer, 1 - f + layer) * 0.0222;
        box = min(box + 0.0085 * vMir3.y * step(0.5, r) * saturate(0.5 + 1.2 * sin(time * 0.9 + r * 60)), max(box, rest + 0.0012));
    }
    float next = 0.0556 - max(abs(c.l.x), abs(c.l.y)) + 0.004 + 0.003 * saturate(vMir.x * 3);
    return min(min(box, p.z), min(next, room));
}

static const float3 SUN = float3(0.755, 0.352, 0.553);
float3 Dusk(float3 d)
{
    float up = saturate(abs(d.z)), s = saturate(dot(d, SUN));
    return lerp(float3(0.270, 0.170, 0.115), float3(0.030, 0.055, 0.110), pow(up, 0.40)) + float3(1.0, 0.58, 0.28) * (0.28 * pow(s, 10) + 2.2 * pow(s, 700));
}

bool Walk(float3 o, float3 d, inout float t, float far, int most, float foot, out float3 flat, out Block b)
{
    b = (Block)0; flat = 0; float k, m = 1;
    [loop] for (int s = 0; s < most && t < far; s++)
    {
        flat = Unfold(o + d * t, k); m = City(flat, b) * k;
        if (m < max(foot * t * 0.5, 2e-4)) return true;
        t += m * 0.92;
    }
    return t < min(far, 5) && m < 0.006 && flat.z < b.h + 0.001;                         // out of steps deep in a street still counts as the street
}

// Colour of a surface. p = place in the flat city, n = its normal there. glass = how much it reflects.
float3 Surface(float3 p, float3 n, Block b, float size, out float3 glow, out float glass)
{
    float2 cen = (b.g + 0.5) / float2(16, 9); glow = 0; glass = 0.02;
    float3 own = t0.SampleLevel(sMirror, cen, 6.5).rgb;
    if (n.z > 0.6)
    {
        float2 at = cen + float2(b.l.x * 9 / 16, b.l.y); float3 c = t0.SampleLevel(sMirror, at, clamp(log2(max(size * screen.y, 1)), 0, 8)).rgb;
        if (b.h > 0.02 && p.z < b.h * 0.3 && max(abs(b.l.x), abs(b.l.y)) > 0.0475) 
        {   // wet streets with traffic: white coming, red going
            glass = 0.10; float2 room = 0.0556 - abs(b.l); bool up = room.x < room.y; float side = (up ? b.l.x : b.l.y) > 0 ? 1 : -1, lane = up ? room.x : room.y;
            float go = up ? (b.g.y + 0.5) / 9 + b.l.y : (b.g.x + 0.5) / 9 + b.l.x, id = (up ? b.g.x : b.g.y + 57) + (side > 0 ? 1 : 0), s = go * 16 + side * time * 0.55 + Hash(float2(id, side)) * 9, k = floor(s), f = s - k;
            float w = max(0.0011, size * 0.6), wl = max(0.030, size * 9), on = step(0.42, Hash(float2(k, id * 3.1 + side))) * exp(-pow((lane - 0.0036) / w, 2)) * (0.0011 / w) * saturate(vMir.x * 2 - 1);
            glow = on * (float3(1.0, 0.92, 0.78) * 2.6 * exp(-pow((f - 0.40) / wl, 2)) + float3(1.0, 0.06, 0.03) * 2.2 * exp(-pow((f - 0.60) / wl, 2)));
            return c * 0.35 + 0.012 + 0.05 * (1 - smoothstep(0.0003, 0.0006 + size * 0.5, lane)) * step(0.5, frac(go * 60));
        }
        glow = c * 0.30; return c;
    }
    bool side = abs(b.l.x) > abs(b.l.y), plus = (side ? b.l.x : b.l.y) > 0; float along = side ? (plus ? -b.l.y : b.l.y) : (plus ? b.l.x : -b.l.x), turn = (side ? 2 : 0) + (plus ? 1 : 0);   // left to right, seen from the street
    float h0 = b.h > 0.13 ? b.h * 0.62 : b.h, wide = 2 * b.gap, row = (h0 - p.z) / wide; float2 cell = float2(floor(row), turn);
    if (p.z > b.h + 5e-4) { if (p.z > b.h + 0.047 * vMir.x && max(abs(b.l.x), abs(b.l.y)) < 0.004) glow = float3(1.6, 0.05, 0.03) * (0.3 + 1.7 * pow(0.5 + 0.5 * sin(time * 2.2 + b.g.x * 2.1 + b.g.y), 6)); return float3(0.10, 0.095, 0.09); }
    // two kinds of building: walls of your folders and files, and glass offices
    float3 wall = own * 0.35 + float3(0.085, 0.078, 0.070) * (0.5 + Hash(b.g + 33.1));
    float fl = p.z / 0.0148, co = along / 0.0120, seen = saturate(1.6 - size / 0.0055); float2 w = abs(frac(float2(co, fl)) - 0.5);
    wall *= 1 - 0.45 * seen * smoothstep(0.42, 0.47, w.y) + 0.25 * seen * smoothstep(0.44, 0.48, w.x);          // ledges and pillars
    float pane = lerp(0.55, smoothstep(0.40, 0.40 - max(size / 0.0135, 0.02), w.x) * smoothstep(0.36, 0.36 - max(size / 0.0148, 0.02), w.y), seen);
    if (vMem.w > 0.5 && b.h > 0.075 && Hash(b.g + 71.3) < 0.66 && p.z < h0 && row < floor(h0 / wide) && row >= 0)
    {
        float2 uv = float2(along / wide + 0.5, frac(row)), in2 = (uv - 0.5) / 0.93 + 0.5; float e = min(min(in2.x, 1 - in2.x), min(in2.y, 1 - in2.y));
        if (e > 0)
        {
            float3 pic = Thing(floor(Hash(b.g * 1.9 + cell * 7.7 + 3.1) * vMem.w), in2, log2(max(size / wide * 384, 1)));
            glow = pic * 0.85; glass = 0.07; return pic * 0.5;
        }
        glass = 0.05; return wall;
    }
    float r = Hash(floor(float2(co, fl)) + b.g * 13.7 + turn * 3), lit = lerp(0.30, step(0.76, r), seen);
    glow = pane * lit * lerp(float3(1.0, 0.68, 0.36), own * 2.2 + float3(0.25, 0.32, 0.42), saturate(Hash(b.g + 5.5) * 1.4 - 0.4)) * (0.35 + 0.65 * Hash(floor(float2(co, fl)) + 9.1));
    glow *= lerp(1, 0.45 + 0.9 * frac(fl), seen) * (1 - 0.55 * seen * step(frac(co), Hash(floor(float2(co, fl)) + 4.4) * 0.6));     // ceilings are bright, some curtains are half drawn
    glass = lerp(0.03, 0.22, pane);
    return lerp(wall, float3(0.020, 0.026, 0.034), pane);
}

float4 PSMirror(VSOut i) : SV_Target
{
    float2 uv = i.uv + vJit.xy / vScreen; const bool fine = vHq > 0.5;
    float asp = vScreen.x / vScreen.y; float2 v = (uv * 2 - 1) * float2(asp, -1);
    float3 shine = 0;
    // the picture itself is flat at the start and the end
    if (vMir.z > 0.001)
    {   // the glass between you and the world breaks into tilted panes
        float2 q = v * 3.1, id = floor(q); float best = 9, second = 9; float2 who = 0, to = 0, to2 = 0;
        [loop] for (int k = 0; k < 9; k++)
        {
            float2 c = id + float2(k % 3 - 1, k / 3 - 1), o = c + 0.15 + 0.7 * float2(Hash(c + 1.3), Hash(c + 9.1)) - q; float dd = dot(o, o);
            if (dd < best) { second = best; to2 = to; best = dd; who = c; to = o; } else if (dd < second) { second = dd; to2 = o; }
        }
        float on = vMir.z * smoothstep(0, 0.25, vMir2.z - length(to + q) / 3.1);
        float edge = dot(0.5 * (to + to2), normalize(to2 - to + 1e-5)) / 3.1, thin = 1.3 / vScreen.y;
        float2 lean = float2(Hash(who + 21.7), Hash(who + 47.3)) - 0.5;
        v += (lean * 0.42 + to * 0.06 * sin(time + who.x)) * on;
        float glint = pow(saturate(0.5 + 0.5 * sin(lean.x * 40 + v.x * 2.0 + v.y * 1.3 + time * 0.7)), 10);
        shine = on * (float3(0.75, 0.86, 1.0) * ((0.05 + 0.75 * pow(Hash(who + 63.1), 3)) * exp(-edge / thin) + 0.02 * exp(-edge * 60)) + glint * 0.05) - on * 0.10 * exp(-edge / thin * 0.4);
    }
    if (vMir.w > 0.001)
        [unroll] for (int k = 0; k < 3; k++)
        {   // mirrors slide in from outside the picture and reflect it into itself
            float a = k * 1.0472 + 0.35 + time * 0.05; float2 n = float2(cos(a), sin(a)); float o = -2.4 * (1 - vMir.w) - 0.04, s = dot(v, n) - o;
            if (s < 0) v -= 2 * s * n;
        }
    v = Turn(v * vTan, vRot.z);
    float cp = cos(vRot.y), sp = sin(vRot.y);
    float3 d = normalize(float3(0, sp, -cp) + v.x * float3(1, 0, 0) + v.y * float3(0, cp, sp));
    d.xy = Turn(d.xy, vRot.x);
    const float3 o = vCam.xyz; float3 haze = Dusk(d), c = haze;
    float t = max(0, (o.z - 0.62 * vMir.x) / max(-d.z, 1e-4)); if (vMir.y > 0 || vMir3.x > 0.001 || d.z >= 0) t = 0;
    const float foot = 2 * vTan / vScreen.y; float3 p; Block b;
    if (Walk(o, d, t, 16, fine ? 200 : 100, foot, p, b))
    {
        const float flat1 = 1 - saturate(vMir.x * 8); float3 n = 0, w = 0; const float2 q = float2(1, -1); const float eps = max(foot * t, 6e-4);
        [loop] for (int s = 0; s < 4; s++)
        {   // which way the surface faces, in the flat city and in the folded world
            float3 a = s == 0 ? q.xyy : s == 1 ? q.yyx : s == 2 ? q.yxy : q.xxx; Block e; float k;
            n += a * City(p + a * eps * 0.5, e); float3 f = Unfold(o + d * t + a * eps * 0.5, k); w += a * City(f, e) * k;
        }
        n = normalize(n + float3(0, 0, 1e-6)); w = normalize(w + float3(0, 0, 1e-6)); if (vMir.x < 0.001) { n = w = float3(0, 0, 1); }
        float size = foot * t / max(abs(dot(d, w)), 0.2), glass; float3 glow, base = Surface(p, n, b, size, glow, glass);
        float sun = saturate(dot(w, SUN));
        if (fine && sun > 0.01 && t < 7) { float st = 0.004; float3 p2; Block b2; if (Walk(o + d * t + w * 0.002, SUN, st, 0.7, 26, 0.002, p2, b2)) sun *= 0.12; }
        float deep = saturate(p.z / max(b.h * 0.7, 0.03)); if (n.z > 0.6 && p.z > 0.02) deep = 1;
        float3 lit = base * (sun * float3(6.4, 3.9, 2.1) + float3(0.36, 0.44, 0.60) * (0.55 + 0.45 * w.z) * (0.25 + 0.75 * deep)) + glow;
        float f = glass + (1 - glass) * pow(1 - saturate(-dot(d, w)), 5) * (glass > 0.025 ? 0.75 : 0.15); float3 r = reflect(d, w), seen = Dusk(r) * (0.35 + 0.65 * deep);
        if (fine && f > 0.05 && t < 5 && flat1 < 0.5)
        {   // glass and wet streets show the rest of the city
            float rt = 0.004; float3 p3; Block b3;
            if (Walk(o + d * t + w * 0.002, r, rt, 2.5, 40, 0.004, p3, b3)) { float3 g3, n3 = p3.z > b3.h - 0.004 || p3.z < 0.004 ? float3(0, 0, 1) : abs(b3.l.x) > abs(b3.l.y) ? float3(sign(b3.l.x), 0, 0) : float3(0, -sign(b3.l.y), 0); float x; float3 s3 = Surface(p3, n3, b3, 0.004 + foot * (t + rt) * 2, g3, x); seen = lerp(Dusk(r), s3 * 0.55 + g3, exp(-rt * 0.5)); }
        }
        lit = lerp(lit, seen, saturate(f));
        float3 raw = t0.SampleLevel(sMirror, (b.g + 0.5) / float2(16, 9) + float2(b.l.x * 9 / 16, b.l.y), clamp(log2(max(foot * t * screen.y, 1)), 0, 8)).rgb;
        c = lerp(lerp(haze, lit, exp(-t * 0.10 - t * t * 0.050)), raw, flat1);
    }
    if (vMir3.x > 0.001) [unroll] for (int g = 0; g < 2; g++)
    {   // the mirrors themselves: faint glass, and a bright line where they cut the city
        float on = g ? vMir3.z : vMir3.x; if (on < 0.001) continue; float2 n = g ? float2(-0.8660254, -0.5) : float2(0.8660254, -0.5), q = float2(o.x - vCam.x * 0.5, o.z - 0.64);
        float s0 = dot(q, n) + 3.0 * (1 - on), sd = dot(d.xz, n), cut = -s0 / (abs(sd) < 1e-5 ? 1e-5 : sd), s1 = s0 + sd * t, show = smoothstep(0, 0.05, on);
        c += float3(0.62, 0.82, 1.15) * show * exp(-abs(s1) / (0.0010 + foot * t * 0.7)) * 0.34 * exp(-t * 0.15);
        if (cut > 0 && cut < t) { float3 x = o + d * cut; float2 k = abs(frac(x.yz * float2(2, 2)) - 0.5); c = c * 0.93 + float3(0.55, 0.78, 1.15) * show * (0.012 + 0.05 * smoothstep(0.497 - foot * cut, 0.5, max(k.x, k.y))) * exp(-cut * 0.25); }
    }
    return float4(clamp(c + shine, 0, 60), 1);
}

float4 PSWorld(VSOut i) : SV_Target
{
    float2 uv = i.uv + vJit.xy / vScreen, v = (uv * 2 - 1) * float2(vScreen.x / vScreen.y, -1) * vTan;
    float3 c = Worlds((int)vWorld.x, vCam.xyz, normalize(vFwd.xyz + v.x * vRgt.xyz + v.y * vUpp.xyz), 2 * vTan / vScreen.y, uv);
    return float4(vWorld.y > 0.5 ? Tonemap(c * 1.3) : clamp(c, 0, 60), 1);
}
float4 PSDive(VSOut i) : SV_Target
{
    float seen = 1;
    float2 uv = i.uv + vJit.xy / vScreen;
    if (vTess.x > 0.5)
    {
        float3 c = 0;
        if (vDark < 0.999) c = Tesseract(uv) * (1 - vDark);
        if (vHypOn.x > 0.001) c += Hyper(uv) * vHypOn.x;
        return float4(clamp(c, 0, 60), 1);
    }
    if (vNest > -2) return float4(clamp(Nested(uv, vNest), 0, 60), 1);
    float3 c = vDark < 1 ? FallView(i.pos.xy, i.uv, seen) : 0;
    if (vTest > 0.5) return float4(seen.xxx, 1);
    c /= 1 + 0.30 * dot(c, float3(0.3, 0.5, 0.2));                       // the eye adjusts
    return float4(clamp(c, 0, 60) * (1 - vDark), 1);
}

// ---- Understanding 4D. First a cube passes through your flat screen, which only ever sees a slice of it. Then the same
// thing one dimension up: a 4D cube passes through our 3D space. Both are cut exactly, corner first, at the same height.
float2 Slab(float3 o, float3 d, float h, out float3 t1) { float3 i = 1 / d, s = sign(d); t1 = (-s * h - o) * i; float3 t2 = (s * h - o) * i; return float2(max(t1.x, max(t1.y, t1.z)), min(t2.x, min(t2.y, t2.z))); }


// The slice of a 4D cube by our space: a ray in 3D is a ray in 4D that never leaves the slice.
bool Cut4(float3 o, float3 d, float off, out float t, out float3 n, out float4 q, out int axis)
{
    const float H = 0.36; float4 e1 = float4(1, 1, -1, -1) * 0.5, e2 = float4(1, -1, 1, -1) * 0.5, e3 = float4(1, -1, -1, 1) * 0.5;
    float4 O = e1 * o.x + e2 * o.y + e3 * o.z + 0.5 * off * 2 * H, D = e1 * d.x + e2 * d.y + e3 * d.z; D += (step(0, D) * 2 - 1) * 1e-6;
    float4 s = sign(D), t1 = (-s * H - O) / D, t2 = (s * H - O) / D; float a = max(max(t1.x, t1.y), max(t1.z, t1.w)), b = min(min(t2.x, t2.y), min(t2.z, t2.w));
    t = a; axis = t1.x >= a ? 0 : t1.y >= a ? 1 : t1.z >= a ? 2 : 3; float4 u = axis == 0 ? float4(1, 0, 0, 0) : axis == 1 ? float4(0, 1, 0, 0) : axis == 2 ? float4(0, 0, 1, 0) : float4(0, 0, 0, 1);
    n = normalize(float3(dot(e1, u), dot(e2, u), dot(e3, u)) * -dot(s, u)); q = (O + D * a) / H; return a < b && a > 0.001;
}

float3 Solid(float3 p, float3 d, float3 n, float4 q, int axis, float wide)
{   // engraved metal: the lines are the cube's own 4D grid
    float4 u = abs(q); if (axis == 0) u.x = 0; if (axis == 1) u.y = 0; if (axis == 2) u.z = 0; if (axis == 3) u.w = 0;
    float e = 1 - max(max(u.x, u.y), max(u.z, u.w)); float4 g = abs(frac(q * 4) - 0.5); if (axis == 0) g.x = 0; if (axis == 1) g.y = 0; if (axis == 2) g.z = 0; if (axis == 3) g.w = 0;
    float4 fine4 = abs(frac(q * 16) - 0.5); if (axis == 0) fine4.x = 0; if (axis == 1) fine4.y = 0; if (axis == 2) fine4.z = 0; if (axis == 3) fine4.w = 0;
    float line1 = smoothstep(0.5 - 0.02 - wide * 14, 0.5, max(max(g.x, g.y), max(g.z, g.w))), line2 = smoothstep(0.36, 0.5, max(max(fine4.x, fine4.y), max(fine4.z, fine4.w))) * saturate(1 - wide * 60);
    float3 tone = axis == 3 ? BLUE : GOLD, L = normalize(float3(-0.45, 0.80, -0.55)), r = reflect(d, n);
    float key = saturate(dot(n, L)), spec = pow(saturate(dot(r, L)), 40), rim = pow(1 - saturate(-dot(n, d)), 4);
    float3 c = lerp(0.20, tone, 0.55) * (0.07 + 0.75 * key) * (1 - 0.45 * line2) + tone * (0.10 * line1 + spec * 0.8 + rim * 0.25);
    return c + tone * exp(-e / (0.010 + wide * 3)) * 0.9;
}

float4 PSLesson(VSOut i) : SV_Target
{
    float2 v = ((i.uv + vJit.xy / vScreen) * 2 - 1) * float2(vScreen.x / vScreen.y, -1); const float foot = 2 * vTan / vScreen.y;
    const float swing = vLes.x, ghost = vLes.y, split = vLes.w; float3 col = 0;
    // ---- your flat world
    {
        float yaw = 0.92 * swing, pit = 0.30 * swing, dist = lerp(0.5 / vTan, 1.42, swing) + 0.40 * split; float2 q = (v + float2(0.92 * split, 0)) * vTan;
        float3 f = float3(-sin(yaw) * cos(pit), -sin(pit), cos(yaw) * cos(pit)), r = normalize(float3(f.z, 0, -f.x)), u = cross(f, r);
        float3 d = normalize(f + q.x * r + q.y * u), o = -f * dist;
        // the cube stands on its corner: its long diagonal points straight through the screen
        const float H = 0.20; float3 a1 = float3(0.70710678, -0.40824829, 0.57735027), a2 = float3(-0.70710678, -0.40824829, 0.57735027), a3 = float3(0, 0.81649658, 0.57735027);
        float3 c = float3(0, 0, vLes.z * H * 1.7320508), lo = o - c, L = float3(dot(lo, a1), dot(lo, a2), dot(lo, a3)), D = float3(dot(d, a1), dot(d, a2), dot(d, a3)), t1; D += (step(0, D) * 2 - 1) * 1e-6;
        float2 hit = Slab(L, D, H, t1); float tp = -o.z / d.z, open = 1; bool cube = hit.x < hit.y && hit.x > 0;
        float4 pane[3]; float away[3];
        [unroll] for (int k = 0; k < 2; k++)
        {   // near and far side of the cube, as glass
            float t = k ? hit.y : hit.x; float3 p = (L + D * t) / H, m = abs(p); float e; float2 at;
            if (m.x > m.y && m.x > m.z) { at = p.yz; } else if (m.y > m.z) { at = p.xz; } else { at = p.xy; }
            e = 1 - max(abs(at.x), abs(at.y)); float2 g = abs(frac(at * 4) - 0.5); float wide = foot * t / H, li = smoothstep(0.47 - wide * 4, 0.5, max(g.x, g.y));
            away[k] = cube ? t : 1e6; pane[k] = cube ? float4(GOLD * (0.05 + 0.10 * li + 1.1 * exp(-e / (0.012 + wide))), 0.10 + 0.5 * exp(-e / 0.02)) * ghost : 0;
        }
        float3 x = o + d * tp; float2 at = float2(x.x / (vScreen.x / vScreen.y) + 0.5, 0.5 - x.y); away[2] = 1e6; pane[2] = 0;
        if (tp > 0 && all(at > 0) && all(at < 1))
        {
            float lod = clamp(log2(max(foot * tp * vScreen.y / max(abs(d.z), 0.2), 1)), 0, 8); float3 s = t0.SampleLevel(sClamp, at, lod).rgb;
            float3 y = x - c, p = abs(float3(dot(y, a1), dot(y, a2), dot(y, a3))) / H; float in1 = 1 - max(p.x, max(p.y, p.z)), wide = foot * tp / H * 1.3;
            float3 g = abs(frac(float3(dot(y, a1), dot(y, a2), dot(y, a3)) / H * 4) - 0.5);
            float inside = smoothstep(-wide, wide, in1); s *= 1 - 0.35 * swing;
            s = lerp(s, GOLD * (0.42 + 0.25 * smoothstep(0.44, 0.5, max(g.x, max(g.y, g.z)))), inside * 0.92) + GOLD * (1.6 * exp(-abs(in1) / (0.012 + wide)) + 0.16 * exp(-max(-in1, 0) * 5) * step(in1, 0)) * smoothstep(-0.6, -0.1, in1);
            float rim = min(min(at.x, 1 - at.x) * 1.78, min(at.y, 1 - at.y)); s += float3(0.8, 0.9, 1) * swing * 0.5 * exp(-rim / 0.0015);
            away[2] = tp; pane[2] = float4(s, lerp(1, 0.90, swing));
        }
        [unroll] for (int w = 0; w < 3; w++)
        {
            int n = away[0] <= away[1] && away[0] <= away[2] ? 0 : away[1] <= away[2] ? 1 : 2;
            if (away[n] < 1e5) { col += open * pane[n].rgb * (n == 2 ? pane[n].a : 1); open *= 1 - pane[n].a; } away[n] = 1e6 + 1;
        }
    }
    // ---- our world, and something from the 4th direction
    if (vLes2.x > 0.001)
    {
        float yaw = vLes2.y, pit = 0.24; float2 q = (v - float2(0.92, 0)) * vTan; float3 f = float3(sin(yaw) * cos(pit), -sin(pit), cos(yaw) * cos(pit)), r = normalize(float3(f.z, 0, -f.x)), u = cross(f, r);
        float3 d = normalize(f + q.x * r + q.y * u), o = -f * 2.7, n; float t; float4 p; int axis; float3 c = 0; float cover = 0;
        if (Cut4(o, d, vLes.z, t, n, p, axis)) { c = Solid(o + d * t, d, n, p, axis, foot * t); cover = 1; }
        else if (d.y < -1e-3)
        {   // a dark polished floor, so you can judge its size
            float tf = (-0.80 - o.y) / d.y; float3 x = o + d * tf, m = float3(d.x, -d.y, d.z); float rad = length(x.xz), fade = exp(-rad * rad * 0.9) * smoothstep(1.7, 0.9, rad), wide = foot * tf / max(-d.y, 0.1);
            float2 g = abs(frac(x.xz * 4) - 0.5); c = GOLD * 0.03 * fade * (1 + 2.0 * smoothstep(0.495 - wide * 2, 0.5, max(g.x, g.y)));
            float ts; float3 ns; float4 ps; int as; float3 L = normalize(float3(-0.45, 0.80, -0.55)); if (Cut4(x, L, vLes.z, ts, ns, ps, as)) c *= 0.25;
            if (Cut4(x, m, vLes.z, ts, ns, ps, as)) c += Solid(x + m * ts, m, ns, ps, as, foot * (tf + ts)) * 0.22 * fade;
            cover = smoothstep(1.7, 0.9, rad) * 0.9;
        }
        col = lerp(col, c, cover * vLes2.x);
    }
    return float4(clamp(col, 0, 60) * vLes2.z, 1);
}

float4 PSDiveShow(VSOut i) : SV_Target      // t0 = traced view with mips
{
    if (vTest > 0.5) return t0.Load(int3(i.pos.xy, 0));
    float3 c = t0.SampleLevel(sClamp, i.uv, 0).rgb;
    float3 glow = 0; [unroll] for (int m = 2; m < 7; m++)
    {
        float2 e = exp2(m) / vScreen;                                    // a soft tent at every size, so the glow has no blocks
        [unroll] for (int k = 0; k < 9; k++) { float2 o = float2(k % 3 - 1, k / 3 - 1); glow += t0.SampleLevel(sClamp, i.uv + o * e * 0.9, m).rgb * (2 - abs(o.x)) * (2 - abs(o.y)) / 16; }
    }
    [unroll] for (int q = -6; q <= 6; q++) glow += max(t0.SampleLevel(sClamp, i.uv + float2(q * 0.022, 0), 4).rgb - 0.7, 0) * float3(1.0, 0.85, 0.75) * (0.9 * (1 - abs(q) / 7.0));     // streaks of a wide film lens
    float raw = vNest > -2 ? smoothstep(2.4, 3.0, vNest) : vTess.y;             // at the very end it is exactly your screen
    float2 v = i.uv * 2 - 1;
    float3 film = Tonemap((c + glow * 0.035) * 0.95) * (1 - 0.22 * dot(v, v) * 0.5);
    c = lerp(film, c, raw);
    c += vFlash * vFlash * float3(0.78, 0.88, 1.0) * (0.5 + 1.2 * exp(-dot(v, v) * 1.2));
    c = ToSrgb(c) + (Hash(i.pos.xy + frac(time) * 91) - 0.5) * 0.012 * (1 - raw);
    float bar = vTess.w * 0.5 * (1 - vScreen.x / vScreen.y / 2.39); c *= smoothstep(-0.0008, 0.0008, min(i.uv.y, 1 - i.uv.y) - bar + (bar < 1e-4 ? 1 : 0));
    return float4(saturate(c), 1) * vFade;
}
