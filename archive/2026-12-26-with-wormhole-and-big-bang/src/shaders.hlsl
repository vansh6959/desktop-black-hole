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
    float  sClean;     // 1 = through a wormhole: no reddening, little swirl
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
    float a = lerp(1.5, 0.4, sClean) * log(max(k, 0.03));              // swirl the same way as the disk
    float2 q = k * float2(p.x * cos(a) - p.y * sin(a), p.x * sin(a) + p.y * cos(a));

    // Seen from outside nothing ever crosses the horizon: it slows, piles up there, reddens and fades.
    float L = length(q) / sRs, froze = 1 + 0.5 * log(1 + exp(min((L - 1) * 2, 40)));
    q *= lerp(1, froze / max(L, 1e-3), saturate((1 - k) * 4) * (1 - sClean));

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
    c *= lerp(1, Sink(i.fall.y), falling * (1 - sClean));
    float alpha = lerp(1, lerp(i.fall.z, smoothstep(0.2, 1.4, i.fall.y), sClean), falling);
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
    float  dBang;      // seconds since the Big Bang, negative before it
    float  dMaxR;
    float  dStars;
    float  dDot;
    float  dFlash;
    float  dClock;
    float  dHq;
    float  dTrail;     // 1 = drawing the fire trails behind flying things
    float2 dPad;
};
Texture3D tVol : register(t8);

Texture2D<uint> tId : register(t7);     // which window owns each pixel

struct ShardIn
{
    float2 home : HOME; float2 center : CENTER; float onset : ONSET; float rnd : RND; uint group : GROUP;
    float2 body : BODY; float launch : LAUNCH; float land : LAND; float seed : SEED; float heavy : HEAVY;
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

// Colour of plasma as it cools: blue-white, white, gold, orange, deep red, violet dark.
float3 Plasma(float h)
{
    float3 c = lerp(float3(0.05, 0.006, 0.06), float3(0.36, 0.07, 0.035), smoothstep(0.02, 0.20, h));
    c = lerp(c, float3(0.85, 0.30, 0.09), smoothstep(0.18, 0.38, h));
    c = lerp(c, float3(1.0, 0.68, 0.38), smoothstep(0.36, 0.60, h));
    c = lerp(c, float3(1.0, 0.95, 0.86), smoothstep(0.58, 0.88, h));
    return lerp(c, float3(0.70, 0.83, 1.0), smoothstep(0.85, 1.5, h));
}

// ---- Thrown out by the Big Bang: every window, the taskbar, and chunks of wallpaper and icons, as solid things in 3D ----
struct ThrowOut
{
    float4 pos : SV_Position; sample float2 home : TEXCOORD0; float4 fx : TEXCOORD1; float3 light : TEXCOORD2;
    nointerpolation uint group : GROUP; nointerpolation float layer : LAYER; sample float rim : TEXCOORD3; float near : TEXCOORD4;   // pixels to the broken edge
};

float3 Spin(float3 p, float3 axis, float a) { float s, c; sincos(a, s, c); return p * c + cross(axis, p) * s + axis * dot(axis, p) * (1 - c); }

ThrowOut VSThrow(ShardIn i, uint inst : SV_InstanceID)
{
    ThrowOut o = (ThrowOut)0;
    float b = dBang - (dTrail > 0.5 ? 0.022 * (inst + 1) : 0), tau = b - i.launch;
    float h1 = Hash(float2(i.seed, 3.7)), h2 = Hash(float2(i.seed, 11.3)), h3 = Hash(float2(i.seed, 27.1)), h4 = Hash(float2(i.seed, 41.9)), h5 = Hash(float2(i.seed, 57.3));
    float F = dScreen.x * 0.9, trip = 1.25, x = saturate((b - i.land + trip) / trip), home = x * x * lerp(x, 1, 0.35 * (1 - x));
    if (tau <= 0) { o.pos = float4(0, 0, 0, -1); return o; }

    // Blasted outward from the centre. Most pieces are hurled straight at the viewer and out past the camera,
    // the rest are left drifting through the depth. On the way home they rush in from behind the camera.
    bool atYou = h3 < 0.62;
    float2 want = i.body - dHole;
    float az = atan2(want.y, want.x + 0.01) + (h1 - 0.5) * 2.4, blast = 1 - exp(-1.7 * tau);
    float3 P;
    P.xy = float2(cos(az), sin(az) * 0.72) * dScreen.x * ((atYou ? lerp(0.13, 0.36, h2) : lerp(0.18, 0.72, h2)) * blast + 0.022 * tau);
    P.z = F * (1.1 * exp(-2.4 * tau) + (atYou ? lerp(-1.75, -1.10, h4) : lerp(-0.62, 0.9, h5)) * blast);
    P = lerp(P, float3(want, 0), home);
    P.z -= F * 0.14 * sin(PI * home);                    // everything arrives from the front and slams in

    float3 axis = normalize(float3(h3 - 0.5, h4 - 0.5, (h5 - 0.5) * 0.7) + 0.001);
    float spin = (h5 > 0.5 ? 1 : -1) * lerp(lerp(1.2, 4.0, h2), lerp(0.8, 2.6, h2), i.heavy) * (tau + 0.5) * (1 - x * sqrt(x));
    float layer = dTrail > 0.5 ? 0 : inst, thick = 0.8 * layer * (1 - x);
    float grow = smoothstep(0, 0.30, tau);
    float3 n = Spin(float3(0, 0, -1), axis, spin);
    float2 arm = i.home - i.body, seal = x >= 1 ? arm / max(length(arm), 1) * 0.75 : 0;      // landed pieces overlap a hair, so no seams
    P += Spin(float3(arm * grow + seal, thick), axis, spin);

    float w = 1 + P.z / F;
    o.pos = float4((dHole * w + P.xy) / dScreen * float2(2, -2) + float2(-1, 1) * w, saturate(w / 4) * w - 0.0004, w);      // still right as it crosses the camera
    o.near = smoothstep(0.14, 0.34, 1 + (P.z - thick) / F);                       // passes the lens without blocking the view
    o.home = i.home + seal; o.rim = i.onset;
    o.fx = float4(exp(-1.05 * tau) * (1 - 0.8 * x), b > i.land ? exp(-5.5 * (b - i.land)) : 0, x, smoothstep(0, 0.10, tau));
    // The fireball is the lamp.
    float3 L = normalize(float3(0, 0, 0.12 * F) - P), V = normalize(float3(0, 0, -F) - P);
    float face = dot(n, V) >= 0 ? 1 : -1; n *= face;
    float glow = exp(-0.30 * dBang);
    o.light = float3(0.55 + 0.30 * saturate(n.z * -1) + 1.3 * glow * saturate(dot(n, L)), pow(saturate(dot(n, normalize(L + V))), 22) * 1.3 * glow, face);
    o.group = i.group; o.layer = dTrail > 0.5 ? inst + 1 : inst;
    return o;
}

float3 Lava(float h)
{
    float3 c = lerp(float3(0.28, 0.02, 0.01), float3(0.95, 0.20, 0.03), smoothstep(0.0, 0.45, h));
    c = lerp(c, float3(1.0, 0.52, 0.10), smoothstep(0.4, 0.8, h));
    return lerp(c, float3(1.0, 0.86, 0.52), smoothstep(0.85, 1.25, h));
}

float4 PSThrow(ThrowOut i) : SV_Target
{
    int3 px = int3(i.home, 0);
    if (tId.Load(px) != i.group) discard;
    if (i.near <= 0.004) discard;
    float heat = i.fx.x, x = i.fx.z;
    float2 u = i.home / dScreen.x;
    float n = tVol.SampleLevel(sWrap, float3(u * 3.1, 0.1 + dClock * 0.05), 0).r * 0.6 + tVol.SampleLevel(sWrap, float3(u * 11, 0.5 - dClock * 0.09), 0).r * 0.4;
    if (dTrail > 0.5)                                     // hot vapour streaming off
    {
        float a = saturate(n * 2.4 - 0.95) * heat * (1 - x) * i.fx.w / (1 + 0.35 * i.layer) * 0.16;
        return float4(Lava(heat * 1.1) * a * 1.4 * i.near, 0);
    }
    float edge = 0.8 * exp(-max(i.rim, 0) / (2.5 + 5 * n));                             // freshly broken edges
    if (heat > 0.01 || i.fx.y > 0.01)
    {
        static const float2 around[8] = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 0.7, 0.7 }, { -0.7, 0.7 }, { 0.7, -0.7 }, { -0.7, -0.7 } };
        [unroll] for (int k = 0; k < 8; k++)
        {
            int2 e = int2(i.home + around[k] * (k & 1 ? 3 : 7) * (0.6 + n));
            if (any(e < 0) || any(e >= int2(dScreen)) || tId.Load(int3(e, 0)) != i.group) edge += 0.125;
        }
    }
    float3 c = x >= 1 ? t0.Load(px).rgb : t0.Sample(sClamp, i.home / dScreen).rgb;
    c = lerp(c * i.light.x + i.light.y * float3(1.0, 0.86, 0.68) * 0.5, c, smoothstep(0.75, 1, x));
    if (i.light.z < 0) c *= 0.62;
    if (i.layer > 0) c = float3(0.05, 0.043, 0.04) + 0.22 * c + Lava(heat * 0.9) * 0.75 * saturate(heat * 1.7 - 0.10);      // the thickness of the slab, still red-hot
    // Burning: embers eat across the surface and cool, edges stay lit longest.
    float crack = 1 - abs(2 * n - 1.04) * 5.5, wide = lerp(0.80, 0.10, saturate(heat * 1.15));
    float glowing = smoothstep(wide, wide + 0.55, crack) * saturate(heat * 2.2), char1 = smoothstep(wide - 1.1, wide + 0.1, crack) * saturate(heat * 1.8);
    c *= 1 - 0.75 * char1;                                                            // scorched around every glowing crack
    c = lerp(c, Lava(heat * 0.75 + 0.45 * glowing), glowing * saturate(0.35 + heat));
    c += float3(1.0, 0.90, 0.74) * exp(-7 * (1 - i.fx.w)) * saturate(heat * 4 - 3.1);       // white-hot as it leaves the core
    c += Lava(0.25 + heat * 0.8) * edge * saturate(heat * 1.8 - 0.06) * (0.5 + n);
    c += i.fx.y * (edge * float3(1.0, 0.70, 0.40) * 1.3 + 0.10 * float3(1, 0.88, 0.72));      // the slam
    return float4(saturate(c), 1) * i.fx.w * i.near;
}

float4 PSLayer(VSOut i) : SV_Target { return t0.Load(int3(i.pos.xy, 0)); }

float FrontRadius(float t) { return 2.3 * (1 - exp(-0.95 * max(t, 0))); }      // in half screen widths

// A ball of turbulent plasma, marched through in 3D. The turbulence stretches with the expansion of space.
float4 Fireball(float2 v, float2 pixel)
{
    float b = dBang, R = FrontRadius(b) * 1.05 + 0.02, grow = 0.16 + 0.80 * pow(b, 0.75);
    float clear = 1 - smoothstep(2.6, 6.9, b);
    if (clear <= 0) return float4(0, 0, 0, 1);
    float3 ro = float3(0, 0, -2.2), rd = normalize(float3(v, 2.2));
    // only the part of the ray inside the ball
    float m = dot(ro, rd), disc = m * m - dot(ro, ro) + R * R;
    if (disc <= 0) return float4(0, 0, 0, 1);
    disc = sqrt(disc);
    float near = max(-m - disc, 0.05), far = min(-m + disc, 4.6);
    int steps = dHq > 0.5 ? 56 : 12;
    float dt = (far - near) / steps, t = near + dt * frac(Hash(pixel) + dClock * 7.13), trans = 1;
    float3 col = 0;
    [loop] for (int k = 0; k < steps && trans > 0.02; k++, t += dt)
    {
        float3 P = ro + rd * t; float r = length(P);
        float3 q = P / grow;
        float3 warp = float3(tVol.SampleLevel(sWrap, q * 0.21 + 0.13, 0).r, tVol.SampleLevel(sWrap, q * 0.21 + 0.57, 0).r, tVol.SampleLevel(sWrap, q * 0.21 + 0.83, 0).r) - 0.5;
        q += warp * 1.5 + b * 0.05;
        float n1 = tVol.SampleLevel(sWrap, q * 0.55, 0).r, n2 = tVol.SampleLevel(sWrap, q * 1.6 + warp * 0.5, 0).r;
        float n = n1 * 0.62 + n2 * 0.38;
        float fil = pow(saturate(1 - abs(2 * n - 1.04) * 2.6), 4);                // glowing filaments
        float x = r / R;
        float shell = smoothstep(1, 0.90 - 0.25 * n, x) * (0.30 + 1.1 * exp(-(x - 0.82) * (x - 0.82) * 26));
        // Sound waves in the plasma: ringing shells of pressure.
        float ring = sin(r * 17 / (0.55 + 0.45 * b) - b * 8.5 + n1 * 2.0);
        float press = 1 + 0.75 * ring * smoothstep(0.15, 0.7, b);
        float dens = shell * press * (0.03 + 1.6 * saturate(n * 3.2 - 1.75) + 1.5 * fil) * clear * smoothstep(0.1, 1.3, t);
        float heat = 1.25 * exp(-0.72 * b) * (1.45 - 1.28 * x) + 0.50 * fil * exp(-0.30 * b) + 0.10 * ring * exp(-0.3 * b) + (0.55 + 1.5 * exp(-0.9 * b)) * (n - 0.56);
        float a = 1 - exp(-dens * dt * 5.0);
        col += trans * a * Plasma(max(heat, 0)) * (0.16 + 1.5 * heat * heat + 1.5 * fil * exp(-0.35 * b));
        // Ionised gas at the rim shines in its own colours, as in photographs of supernova remnants.
        float rim = smoothstep(0.55, 0.95, x) * smoothstep(0.25, 1.4, b);
        col += trans * a * rim * (0.25 + 2.2 * fil) * lerp(float3(0.10, 0.42, 0.62), float3(0.85, 0.10, 0.12), smoothstep(0.42, 0.62, n1)) * exp(-0.28 * b) * (1.1 + 1.6 * exp(-0.8 * b));
        trans *= 1 - a;
    }
    return float4(col, trans);
}

// Newborn galaxies, seen for a moment before the desktop forms.
float3 Galaxies(float2 v)
{
    float3 sum = 0; float show = smoothstep(2.0, 3.2, dBang) * (1 - smoothstep(2.9, 3.7, dBang));
    if (show <= 0) return 0;
    [loop] for (int k = 0; k < 11; k++)
    {
        float2 at = (float2(Hash(float2(k, 3.1)), Hash(float2(k, 8.7))) * 2 - 1) * float2(0.95, 0.52);
        float size = 0.022 + 0.055 * Hash(float2(k, 5.5)), spin = Hash(float2(k, 1.3)) * 6.28;
        float2 d = Turn(v - at * lerp(0.6, 1, smoothstep(2, 5, dBang)), spin); d.y *= 1.6 + 2.2 * Hash(float2(k, 9.9)); d /= size;
        float r = length(d); if (r > 3) continue;
        float arm = 0.5 + 0.5 * cos(2 * atan2(d.y, d.x) + 5.5 * log(r + 0.12) - dClock * 0.8);
        float3 tint = lerp(float3(0.62, 0.75, 1), float3(1, 0.72, 0.50), Hash(float2(k, 6.6)));
        sum += (exp(-r * 5) * float3(1, 0.92, 0.8) * 1.6 + tint * arm * arm * exp(-r * 1.7) * 0.55) * show;
    }
    return sum;
}

// What is behind reality: stars, the last dot, and the birth of everything.
float4 PSVoid(VSOut i) : SV_Target
{
    float2 p = i.pos.xy;
    float2 v = p - dHole;
    float d = length(v);
    if (dBang < 0)
    {
        float3 c = (Stars(p, 26, 0.22) + Stars(p + 300, 61, 0.35)) * dStars;
        c += dDot * (exp(-d * d / 7) + 0.16 * exp(-d / 14)) * float3(1, 0.93, 0.85);
        return float4(saturate(c), 1);
    }
    float2 h = v / (dScreen.x * 0.5);
    float x = length(h), b = dBang;
    float2 dir = h / max(x, 1e-4);
    // Shock fronts bend what is behind them.
    float push = 0;
    [unroll] for (int k = 0; k < 3; k++) { float w = (x - FrontRadius(b - 0.55 * k)) * 15; push += w * exp(-w * w) * (b > 0.55 * k ? 1 : 0); }
    float2 hb = h + dir * push * 0.05;

    float4 fire = Fireball(hb, p);
    float3 back = (Stars(p, 26, 0.22) + Stars(p + 300, 61, 0.35)) * dStars + Galaxies(h);
    float3 c = back * back * fire.a + fire.rgb;

    // Beams of raw energy from the first instant.
    float a = atan2(h.y, h.x) / (2 * PI);
    float n1 = tNoise.SampleLevel(sWrap, float2(a * 2, 0.31 + b * 0.05), 3).r, n2 = tNoise.SampleLevel(sWrap, float2(a * 7, 0.77 - b * 0.09), 2).r;
    float beam = pow(saturate(n1 * 0.62 + n2 * 0.55 - 0.10), 5) * 4.5;
    c += beam * exp(-x * (0.9 + b * 0.5)) * exp(-1.05 * b) * smoothstep(0, 0.08, b) * lerp(float3(1, 0.75, 0.45), float3(0.7, 0.85, 1), exp(-b)) * 1.1;
    // The core
    float core = 0.02 + 0.10 * b;
    c += (core / (x + core)) * (core / (x + core)) * exp(-1.9 * b) * 5 * float3(0.85, 0.92, 1);
    float lum = dot(c, float3(0.3, 0.55, 0.15));
    c = max(lerp(lum, c, 1.18 + 0.9 * exp(-0.9 * b)), 0);
    c *= 0.05 + 1.5 * smoothstep(0.10, 1.5, lum / lerp(lerp(1, 0.12, smoothstep(0.7, 2.8, b)), 0.04, smoothstep(2.8, 5.0, b))) * lerp(0.75, 2.3, smoothstep(0.8, 2.8, b));       // dark lanes truly dark, light truly bright
    c *= lerp(0.24, 1, smoothstep(0.1, 1.7, b)) * (1 - 0.30 * smoothstep(2.4, 5.5, b)) * (1 - 0.35 * smoothstep(0.5, 1.2, x));
    float3 o = ToSrgb(Tonemap(c * 0.60));
    return float4(o + (Hash(p + frac(dClock) * 91) - 0.5) * 0.018, 1);
}

// ---- Sparks: matter thrown out by the blast, flying past you ----
DustOut VSSpark(uint id : SV_VertexID)
{
    uint n = id / 6, c = id % 6;
    float2 corner = float2(c == 1 || c == 2 || c == 4, c == 2 || c == 4 || c == 5) * 2 - 1;
    float h1 = Hash(float2(n * 0.731, 3.7)), h2 = Hash(float2(n * 0.417, 11.3)), h3 = Hash(float2(n * 0.293, 27.1)), h4 = Hash(float2(n * 0.619, 41.9));
    float cz = h1 * 2 - 1, az = h2 * 2 * PI, sz = sqrt(1 - cz * cz);
    float speed = 0.25 + 2.6 * h3 * h3, b = max(dBang - 0.04 - 0.35 * h4 * h4, 0);
    float dist = speed * (1 - exp(-0.85 * b)) * 1.5, before = speed * (1 - exp(-0.85 * max(b - 0.035, 0))) * 1.5;
    float3 dir = float3(sz * cos(az + 0.25 * b * h4), sz * sin(az + 0.25 * b * h4), cz);
    float zA = 2.2 + dir.z * dist, zB = 2.2 + dir.z * before;
    float2 A = dir.xy * dist * 2.2 / max(zA, 0.1), B = dir.xy * before * 2.2 / max(zB, 0.1);
    float2 pa = dHole + A * dScreen.x * 0.5, pb = dHole + B * dScreen.x * 0.5;
    float2 along = pa - pb; float len = length(along); along = len > 0.01 ? along / len : float2(1, 0);
    float size = min((0.40 + 0.65 * h4 * h4 * h4) * 2.2 / max(zA, 0.35), 1.7);
    float2 p = lerp(pb, pa, corner.x * 0.5 + 0.5) + along * corner.x * size + float2(-along.y, along.x) * corner.y * size;

    float heat = 1.5 * exp(-0.55 * b) * (0.65 + 0.5 * h4), fade = exp(-0.55 * b) * smoothstep(0, 0.05, b) * (1 - smoothstep(3.6, 5.2, dBang)) * (0.7 + 0.3 * sin(dClock * 9 + h2 * 80));
    DustOut o;
    o.pos = float4(p / dScreen * float2(2, -2) + float2(-1, 1), 0, zA > 0.12 && b > 0 ? 1 : -1);
    o.col = float4(pow(abs(Plasma(heat)), 1 / 2.2), 1) * fade * (0.25 + 0.75 * h3) * 0.42 * h4 / (1 + len * 0.03);
    o.uv = corner;
    return o;
}

float4 PSSpark(DustOut i) : SV_Target { return float4(i.col.rgb * saturate(1.5 - 1.5 * i.uv.y * i.uv.y) , 0); }

// Added on top of everything: the first flash and the shock fronts.
float4 PSFlash(VSOut i) : SV_Target
{
    float2 h = (i.pos.xy - dHole) / (dScreen.x * 0.5);
    float d = length(h), a = atan2(h.y, h.x) / (2 * PI);
    float3 c = dFlash * (0.45 * dFlash * dFlash + 0.6 * exp(-d * 2.4)) * float3(0.72, 0.86, 1.0);
    // The lens can't take it: a long horizontal flare, as on film.
    float blaze = exp(-1.5 * dBang) * smoothstep(0, 0.05, dBang);
    c += blaze * (exp(-abs(h.y) * 95) * exp(-abs(h.x) * 1.5) * 0.85 + exp(-abs(h.y) * 16) * exp(-abs(h.x) * 2.2) * 0.13) * float3(0.62, 0.80, 1.0);
    float n = tNoise.SampleLevel(sWrap, float2(a * 5, dBang * 0.10), 1).r;
    [unroll] for (int k = 0; k < 3; k++)
    {
        float t = dBang - 0.55 * k; if (t <= 0) continue;
        float w = d - FrontRadius(t) * (1 + 0.10 * (n - 0.5));
        float line1 = exp(-abs(w) * 22) * 0.10, skirt = w < 0 ? exp(w * 7) : exp(-w * 24);
        c += (line1 * 0.8 + skirt * 0.03 * (0.4 + 1.2 * n)) * exp(-1.15 * t) * (1 - 0.22 * k) * lerp(float3(1, 0.55, 0.25), float3(0.75, 0.88, 1), exp(-1.3 * t));
    }
    return float4(c, 0);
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

// ---- Wormhole: two mouths of an Ellis wormhole, the simplest exact one ----
// Light aimed at x = (distance from centre) / (throat radius):
//   x < 1 goes through and leaves the other mouth at angle 2 x K(x)
//   x > 1 stays on this side, bent by 2 K(1/x) - pi          (K = complete elliptic integral)
cbuffer WormCB : register(b3)
{
    float2 wA;
    float2 wB;
    float2 wScreen;
    float  wRadius;    // throat radius, pixels
    float  wTime;
    float  wFlare;
    float  wHq;
    float  wBirth;     // seconds since space tore open, negative = not yet
    float  wPulse;     // seconds since a window shot out; negative while it is still on its way
    float  wFrom;      // 1 = it entered at mouth B
    float  wCollapse;  // 0 open .. 1 gone
    float  wArc;       // strength of the lightning between the mouths
    float  wSeed;      // shape of that lightning
    float2 wDir;       // flight direction of the window
    float2 wPad;
};
float Charge() { return wPulse < 0 ? smoothstep(-1.0, -0.05, wPulse) : exp(-1.8 * wPulse); }

// Gravitational ripples: a passing mass makes the sphere swing between slightly tall and slightly wide.
float2 Slit(float2 d)
{
    float b = max(wBirth, 0), e = 0.05 * sin(b * 7) * exp(-1.6 * b);
    if (wPulse > 0) e += 0.045 * sin(wPulse * 11) * exp(-2.2 * wPulse);
    float2 q = Turn(d, 0.35) * float2(1 - e, 1 + e);
    return Turn(q, -0.35);
}
static const float W_INFL = 4.5;

float EllipticK(float k)
{
    float a = 1, g = sqrt(max((1 - k) * (1 + k), 1e-7));
    [unroll] for (int i = 0; i < 5; i++) { float n = 0.5 * (a + g); g = sqrt(a * g); a = n; }
    return PI / (2 * a);
}

float2 BendAround(float2 d, float x)
{
    if (x <= 1 || x >= W_INFL) return 0;
    float delta = 2 * EllipticK(1 / x) - PI;
    return -d / x * 2.4 * tan(min(delta * 0.5, 1.45)) * smoothstep(W_INFL, 2.2, x);
}

float2 GoThrough(float2 d, float x)
{
    float angle = 2 * x * EllipticK(x);
    return d / max(x, 1e-3) * 0.84 * tan(angle * 0.5);     // stereographic, so the whole far side fits
}

float2 WormSource(float2 p)
{
    float2 dA = Slit(p - wA), dB = Slit(p - wB);
    float xA = length(dA) / wRadius, xB = length(dB) / wRadius;
    if (xA < 1) return wB + GoThrough(dA, xA);
    if (xB < 1) return wA + GoThrough(dB, xB);
    return p + BendAround(dA, xA) + BendAround(dB, xB);
}

// The space on the far side, seen where the other desktop ends: a milky way and its stars.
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

// Everything seen through a mouth: the other desktop, hanging in the space of the far side.
// Like the film's, this throat is short and wide, so the far side fills the sphere instead of crowding at its rim.
float3 Through(float2 d, float2 centre, float rush, float smear)
{
    float x = min(length(d) / wRadius, 0.9995);
    float2 dir = d / max(length(d), 1e-3);
    float angle = 2.6 * asin(x), foot = 2.6 / sqrt(max(1 - x * x, 0.004)) / wRadius;      // radians per pixel
    // Passing through: the whole sky wheels past, drawn out by the speed.
    float sa, ca; sincos(angle * (1 + 0.55 * smear * rush) + 0.30 * smear * rush, sa, ca);
    float3 n = float3(dir * sa, ca);
    n.xz = Turn(n.xz, 0.6 + 2 * PI * smoothstep(-1.0, 1.1, wPulse) + wTime * 0.006 + 0.35 * smear * rush);
    float3 sky = FarSky(n, foot, rush);

    float k = 3.1 * tan(min(angle, 3.0) * 0.5);
    float2 s = (centre + dir * wRadius * k) / wScreen;
    float2 edge = min(s, 1 - s) * float2(wScreen.x / wScreen.y, 1);
    float on = angle < 3.0 ? smoothstep(0, 0.16, min(edge.x, edge.y)) * (1 - 0.9 * rush) : 0;
    [branch] if (on > 0)
    {
        float px = wRadius * 3.1 * foot * 0.5 / pow(max(cos(min(angle, 3.0) * 0.5), 0.05), 2);
        sky = lerp(sky, t0.SampleLevel(sMirror, s, max(log2(max(px, 1)) - 1.6, 0)).rgb, on);
    }
    return sky * lerp(1, 0.55, pow(x, 6));
}

// Shock front leaving a mouth: bends whatever it crosses.
float2 Front(float2 raw, float t, float power, inout float band)
{
    if (t <= 0 || t > 2.4) return 0;
    float r = length(raw), R = 0.72 * wScreen.x * (1 - exp(-1.25 * t)), w = (r - R) / (34 + 70 * t);
    float g = exp(-w * w) * exp(-1.5 * t) * (1 - smoothstep(1.7, 2.4, t)) * power;
    band += g;
    return -raw / max(r, 1) * w * g * 40;
}

float4 PSWorm(VSOut i) : SV_Target             // t0 = desktop, t3 = noise
{
    float2 p = i.pos.xy, rawA = p - wA, rawB = p - wB, dA = Slit(rawA), dB = Slit(rawB);
    float xA = length(dA) / wRadius, xB = length(dB) / wRadius, x = min(xA, xB);

    float band = 0; float2 push = 0;
    [unroll] for (int f = 0; f < 3; f++)
    {
        float t = wBirth - 0.16 - 0.28 * f, s = 1 - 0.28 * f;
        push += Front(rawA, t, s, band) + Front(rawB, t, s, band);
    }
    float2 rawOut = wFrom > 0.5 ? rawA : rawB, rawIn = wFrom > 0.5 ? rawB : rawA;
    push += Front(rawOut, wPulse, 1.15, band) + Front(rawOut, wPulse - 0.22, 0.6, band) + Front(rawIn, wPulse + 0.35, 0.5, band);

    float charge = Charge(), dim = 0.16 * (wBirth >= 0 ? smoothstep(0, 1.2, wBirth) : 0) + 0.22 * charge;
    dim = saturate(dim) * (1 - wCollapse);
    float lens = smoothstep(W_INFL, W_INFL - 0.9, x), cover = max(lens, saturate(band * 9));
    float3 light = 0;

    float3 c = 0;
    if (cover > 0.001)
    {
        // Fine detail piles up at the rim, so take more samples there.
        int count = wHq > 0.5 ? ((x > 0.45 && x < 1.5) || (x < 1 && charge > 0.02) ? 16 : 5) : (x < 1.3 ? 2 : 1);
        [loop] for (int k = 0; k < count; k++)
        {
            float2 j = count == 1 ? 0 : frac(float2(0.5, 0.5) + k * float2(0.7549, 0.5698)) - 0.5;
            float2 at = p + j + push, eA = Slit(at - wA), eB = Slit(at - wB);
            if (length(eA) < wRadius) c += Through(eA, wB, charge, (k + 0.5) / count - 0.5);
            else if (length(eB) < wRadius) c += Through(eB, wA, charge, (k + 0.5) / count - 0.5);
            else
            {
                float step = 1 / sqrt((float)count);
                float soft = 1 + 2.5 * smoothstep(1.25, 1.0, x);
                float2 s = WormSource(at), sx = (WormSource(at + float2(step, 0)) - s) / wScreen, sy = (WormSource(at + float2(0, step)) - s) / wScreen;
                c += t0.SampleGrad(sMirror, s / wScreen, clamp(sx * soft, -0.2, 0.2), clamp(sy * soft, -0.2, 0.2)).rgb;
            }
        }
        c /= count;
        if (x > 1) c *= lerp(0.55, 1, smoothstep(1, 2.6, x));                  // light spread thin around the throat
        c *= 1 + 0.10 * exp(-abs(x - 1) * 14);
    }
    // Soft lens glow, only when something happens.
    float seen = wBirth >= 0 ? exp(-2.2 * wBirth) * smoothstep(0, 0.25, wBirth) : 0;
    float2 power = 0.30 * seen + 0.35 * charge + (wPulse > 0 ? 0.55 * exp(-2.4 * wPulse) * smoothstep(0, 0.10, wPulse) : 0) * (wFrom > 0.5 ? float2(1, 0) : float2(0, 1));
    float2 far = float2(length(rawA), length(rawB)) / max(wRadius, 30);
    float2 veil = power * (0.65 * exp(-far * far * 1.1) + 0.20 * exp(-far * 0.8));
    light += (veil.x + veil.y) * float3(1.0, 0.90, 0.78) * (1 - wCollapse);

    if (cover <= 0.001 && dim < 0.002 && light.r < 0.002) discard;
    float grain = (Hash(p + frac(wTime) * 91) - 0.5) * (x < 1 ? 0.012 : 1 / 255.0);
    float3 o = (ToSrgb(c) + grain) * cover * (1 - dim * smoothstep(1, 2, x));
    float shade = 1 - (1 - cover) * (1 - dim);
    light = 1 - exp(-light);
    return float4(o + light * (1 - 0.7 * o), shade);      // light is added without covering anything
}


// ---- Falling in: what someone in free fall really sees, outside the horizon and inside it ----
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
    float4 vTess;                 // on, raw, which space the camera is in, -
    float4 vMem;                  // moments kept, newest slot, block that shows the present, -
    float4 vMir;                  // rise, fold radius (0 = flat), crack, kaleidoscope
    float4 vMir2;                 // gear angle, fold start, crack reach, number of windows
    float4 vRects[8];             // windows, topmost first (0..1)
    float4 vRgt, vUpp, vFwd;      // tesseract camera, in 4D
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

static const float4 TP = float4(2.4, 1.6, 2.4, 1.0), TH = float4(0.8, 0.45, 0.7, 0.42);

// How far the surface stands out at this point of a face, 0..1. p = position on the block, -1..1.
// Fronts: your screen in relief. Sides: threads of time at different depths, notched at every moment.
float Relief(float3 p, float3 n, float3 id, float when, float lod, out float3 c)
{
    float2 at = float2(p.x, -p.y) * 0.5 + 0.5;
    if (n.z > 0.5) { c = Memory(saturate(at), when, lod); return saturate(dot(c, float3(0.4, 0.8, 0.3)) * 1.3); }
    float across = n.x > 0.5 ? p.y * 0.45 : p.x * 0.8, th = floor(across * 95), f = abs(frac(across * 95) - 0.5) * 2;
    if (n.x > 0.5) at.x = 0.08 + 0.84 * Hash(id.yz + 3.1 * id.x);
    if (n.y > 0.5) at.y = 0.08 + 0.84 * Hash(id.xz + 5.7 * id.y);
    float r = Hash(float2(th, id.x + id.y * 3)), step8 = frac(p.z * 4), notch = smoothstep(0.02, 0.07, min(step8, 1 - step8));
    float broken = step(0.16, Hash(float2(th + 7, floor(p.z * 4) + id.z * 9)));          // some threads are missing for a moment
    c = Memory(saturate(at), when, lod) * (0.45 + 1.1 * r);
    return (0.25 + 0.75 * r * r) * sqrt(saturate(1 - f * f * 0.9)) * lerp(0.25, 1, notch) * broken;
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
    return float3(0.020, 0.013, 0.010) + float3(1.0, 0.72, 0.44) * (0.05 * pow(ahead, 14) + 0.55 * pow(ahead, 220) + 3.0 * pow(ahead, 6000));
}

float3 Tesseract(float2 uv)
{
    const float jitter = 0.5 + 0.5 * Hash(uv * vScreen);
    const float4 P = TP, H = TH;
    float2 v = (uv * 2 - 1) * float2(vScreen.x / vScreen.y, -1) * vTan;
    float4 D = normalize(vFwd + v.x * vRgt + v.y * vUpp), O = vCam;       // the camera's own axes, already turned in 4D
    D += (step(0, D) * 2 - 1) * 1e-6;
    const float foot = 2 * vTan / vScreen.y; const bool fine = vHq > 0.5;
    const int most = fine ? 72 : 34;
    float3 col = 0, beams = 0; float gone = 0, near = 0, scale = 1, t = 0; int deep = 0; int room = (int)vTess.z; float3 tint = Tone(room);
    float4 inv = 1 / D, cell = floor(O / P + 0.5), dir = sign(D);
    float3 metal = float3(1.0, 0.70, 0.40);
    float3 distant = EndOfTime(D);
    [loop] for (int i = 0; i < most; i++)
    {
        float4 mid = cell * P, t1 = (mid - dir * H - O) * inv, t2 = (mid + dir * H - O) * inv, tn = (mid + dir * P * 0.5 - O) * inv;
        float a = max(max(t1.x, t1.y), max(t1.z, t1.w)), b = min(min(t2.x, t2.y), min(t2.z, t2.w)), next = min(min(tn.x, tn.y), min(tn.z, tn.w));
        bool gate = room < 4 && all(abs(cell - float4(1, 1, 2, 0)) < 0.5), solid = a < b && a > 0;
        float stop = solid ? a : next;
        // strings of light: along time, and across it both ways, so the space between blocks is woven too
        float3 ctr = mid.xyz - O.xyz; float s, g; float dim = exp(-gone * 0.30);
        [unroll] for (int k = 0; k < 4; k++)
        {
            float2 o = float2(k & 1 ? 1 : -1, k & 2 ? 1 : -1); float seed = Hash(cell.xy + o * 3.7 + room * 11);
            g = Strand(ctr.xy + o * float2(0.94, 0.59), D.xy, foot, s);
            if (s > t && s < stop) { float bead = pow(saturate(tVol.SampleLevel(sWrap, float3((O.z + D.z * s) * 0.5 - time * (0.2 + 0.3 * seed), seed, cell.y * 0.31), 0).r), 3); beams += tint * metal * g * (0.35 + 5 * bead) * dim * exp(-s * 0.30) * smoothstep(0.1, 1.2, s); }
            if (!fine && k > 1) continue;
            g = k & 1 ? Strand(ctr.yz + float2(o.y * 0.63, 0.92), D.yz, foot, s) : Strand(ctr.xz + float2(o.y * 1.02, -0.94), D.xz, foot, s);
            if (s > t && s < stop) { float bead = pow(saturate(tVol.SampleLevel(sWrap, float3(((k & 1) ? O.x + D.x * s : O.y + D.y * s) * 0.6 + time * (0.1 + 0.2 * seed), seed, cell.z * 0.23), 0).r), 3); beams += tint * lerp(metal, float3(0.75, 0.86, 1), 0.7) * g * (0.15 + 3.5 * bead) * dim * exp(-s * 0.34) * smoothstep(0.2, 1.4, s); }
        }
        // drifting dust that catches the light
        [unroll] for (int m = 0; m < 2; m++)
        {
            float3 h = float3(Hash(cell.xy + m * 17 + cell.z * 3.1), Hash(cell.yz + m * 29 + 4.7), Hash(cell.xz + m * 41 + 8.3)) - 0.5;
            float3 at = ctr + (h + 0.05 * sin(time * 0.3 + h.yzx * 40)) * P.xyz; float q = dot(at, D.xyz);
            if (q > t && q < stop) { float w = 0.0022 + foot * q, e = length(at - D.xyz * q); beams += tint * metal * exp(-e * e / (w * w)) * (0.0022 / w) * 0.5 * dim * exp(-q * 0.25); }
        }
        if (solid)
        {
            float4 X = O + D * a, q = (X - mid) / H, n = step(a - 1e-5, t1);
            float3 id = cell.xyz + cell.w * 7.3 + room * 13; float roll = Hash(id.xy * 1.7 + id.z * 5.3);
            float4 e4 = (1 - abs(q)) * H + n * 9; float e = min(min(e4.x, e4.y), min(e4.z, e4.w));
            float dist = near + a * scale, cosv = max(dot(n, abs(D)), 0.10);
            if ((gate ? deep < 4 : deep < (fine ? 3 : 1) && roll < 0.30) && e > 0.055)
            {   // this panel is a way into another space, bigger than its frame and facing another way
                if (gate && room == 3) { col = Nested(uv, vNest); t = -1; break; }        // the last one opens onto the endless fall
                beams += tint * metal * exp(-(e - 0.055) * 90) * 0.05 * exp(-gone * 0.2 - a * 0.13);
                float4 L = (X - mid) * (1 - n); float turn = gate ? 0 : Hash(id.yz + 2.9);
                gone += a; near = dist; deep++; room++;
                O = float4(turn < 0.5 ? L.yzx : L.zxy, L.w * 0.5) * 0.28 + float4(1.2, 0.8, floor(turn * 40) * 2.4, 0);
                D = float4(turn < 0.5 ? D.yzx : D.zxy, D.w);
                if (!gate && roll < 0.15) { O.x = 2.4 - O.x; D.x = -D.x; }                 // and some are mirrored
                inv = 1 / D; dir = sign(D); cell = floor(O / P + 0.5); t = 0;
                tint = Tone(room); distant = EndOfTime(D);
                continue;
            }
            // carve into the face
            float plays = (Hash(id.xz + 1.3) - 0.4) * 1.6 * time;        // panels replay the past, some backwards
            float when0 = MEM * 25 + vMem.x - 1 - vMem.z * 8 + floor(Hash(id.xy + cell.w) * 6) - MEM * 25 + plays + H.z / P.z * 8;
            float lod = clamp(log2(max(foot * dist * 600 / cosv, 1)), 0, 8);
            float depth = (n.z > 0.5 ? 0.030 : 0.055) * (n.w > 0.5 ? 0 : 1) * saturate(1.4 - dist * 0.10);
            float3 c = 0, pos = q.xyz, go = D.xyz / H.xyz; float hgt = 1, level = 1, before = 1;
            const int cuts = depth > 0.001 ? (fine ? 28 : 7) : 1; float go1 = depth / cosv / cuts;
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
            float3 warm = dot(c, float3(0.25, 0.60, 0.15)) * float3(1.18, 0.95, 0.68), film = lerp(c, warm, 0.42) * (front ? 1.05 : 1.1) * shade;
            if (!front) film += metal * 0.020 * shade * (0.4 + 0.6 * saturate(level));
            float sheen = pow(1 - cosv, 4); film += metal * sheen * 0.05 * shade;
            float wide = 0.0016 + foot * dist * 0.8;
            film *= 0.40 + 0.60 * smoothstep(0, 0.14, e);
            film += metal * (exp(-e / wide) * 0.5 * (0.0016 / wide) + exp(-abs(e - 0.026) / wide) * 0.08 * (0.0016 / wide) + exp(-e * 24) * 0.006);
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
    return col + beams;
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
    k = 1; float R = vMir.y, y0 = vMir2.y;
    if (R <= 0) return p;
    if (p.y > y0) { float2 q = float2(p.y - y0, R - p.z); float r = length(q); k = clamp(r / R, 0.08, 1); return float3(p.x, y0 + atan2(q.x, q.y) * R, R - r); }
    if (p.z > R) return float3(p.x, y0 + 3.14159265 * R + y0 - p.y, 2 * R - p.z);
    return p;
}

float City(float3 p, out float2 g, out float2 l, out float h)
{
    float asp = screen.x / screen.y; float2 w = p.xy; float room = 9;
    float2 tile = floor(float2(w.x / asp, w.y) + 0.5);
    if (vMir2.x > 0.001 && vMir2.x < 6.2822)
    {   // whole districts turn like gears
        float2 o = w - tile * float2(asp, 1); float r = length(o), side = fmod(abs(tile.x + tile.y), 2) < 0.5 ? 1 : -1;
        if (r < 0.46) w = Turn(o, vMir2.x * side) + tile * float2(asp, 1);
        room = abs(r - 0.46) + 0.004;
    }
    float2 c = float2(w.x / asp + 0.5, 0.5 - w.y) * float2(16, 9);
    g = floor(c); l = (c - g - 0.5) / 9; h = Tower(g);
    float top = 0.50 * vMir.x;
    if (p.z > top + 0.05) return p.z - top;
    float gap = 0.0555 - 0.0035 * saturate(vMir.x * 3);
    float2 e = abs(l) - gap; float3 b = float3(e, p.z - h);
    float box = length(max(b, 0)) + min(max(b.x, max(b.y, b.z)), 0);
    float next = 0.0556 - max(abs(l.x), abs(l.y)) + 0.004;
    return min(min(box, p.z), min(next, room));
}

float4 PSMirror(VSOut i) : SV_Target
{
    float asp = vScreen.x / vScreen.y; float2 v = (i.uv * 2 - 1) * float2(asp, -1);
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
        [unroll] for (int k = 0; k < 4; k++)
        {   // mirrors slide in from outside the picture and reflect it into itself
            float a = k * 0.7854 + 0.35 + time * 0.05; float2 n = float2(cos(a), sin(a)); float o = -2.4 * (1 - vMir.w) - 0.04, s = dot(v, n) - o;
            if (s < 0) { v -= 2 * s * n; shine += float3(0.6, 0.75, 1) * 0.05 * exp(s * 60); }
        }
    v = Turn(v * vTan, vRot.z);
    float cp = cos(vRot.y), sp = sin(vRot.y);
    float3 d = normalize(float3(0, sp, -cp) + v.x * float3(1, 0, 0) + v.y * float3(0, cp, sp));
    d.xy = Turn(d.xy, vRot.x);
    float3 o = vCam.xyz, haze = lerp(float3(0.045, 0.060, 0.090), float3(0.36, 0.29, 0.23), pow(saturate(1 - abs(d.z)), 7)), c = haze;
    float t = max(0, (o.z - 0.55 * vMir.x) / max(-d.z, 1e-4)); if (vMir.y > 0 || d.z >= 0) t = 0;
    float foot = 2 * vTan / vScreen.y, h = 0, kf, m = 1; float2 g = 0, l = 0; bool hit = false; float3 p = 0;
    const int most = vHq > 0.5 ? 190 : 110;
    [loop] for (int s = 0; s < most && t < 16; s++)
    {
        p = Unfold(o + d * t, kf); m = City(p, g, l, h) * kf;
        if (m < max(foot * t * 0.5, 2e-4)) { hit = true; break; }
        t += m * 0.92;
    }
    if (hit || t < 16)                           // out of steps deep in a street still counts as the street
    {
        float flat1 = 1 - saturate(vMir.x * 8); float2 cen = (g + 0.5) / float2(16, 9), at = cen + float2(l.x * 9 / 16, l.y);
        float up = h - p.z, lit = 1; float2 e = abs(l) - 0.052;
        bool top = up < max(foot * t * 1.5, 0.003) || vMir.x < 0.001;
        if (!top)
        {
            bool side = e.x > e.y; float along = side ? l.y : l.x, high = frac(p.z / 0.111);
            at = cen + float2(side ? l.x * 0.5 : along, side ? along : 0) * float2(9.0 / 16, 1); at.y = cen.y + (0.5 - high) / 9.0;
            lit = (side ? (l.x > 0 ? 0.72 : 0.38) : (l.y > 0 ? 0.58 : 0.30)) * (0.30 + 0.70 * saturate(p.z / 0.12));
        }
        float lod = clamp(log2(max(foot * t * screen.y / max(top ? abs(d.z) : 0.4, 0.25), 1)), 0, 8);
        c = t0.SampleLevel(sMirror, at, lod).rgb;
        if (!top) { float n = 1 - saturate(dot(abs(d), float3(0.6, 0.6, 0))); c = c * lit * 0.9 + haze * (0.05 + 0.22 * n * n); }
        else
        {
            if (p.z < h - 0.004) lit = 0.5;
            float rim = 0.0555 - max(abs(l.x), abs(l.y)); c = c * lerp(lit * 0.95, 1, flat1) + (1 - flat1) * float3(0.8, 0.9, 1) * 0.05 * exp(-max(rim - 0.003, 0) * 420);
        }
        if (h < 0.001) c = t0.SampleLevel(sMirror, at, lod).rgb;
        c = lerp(haze, c, lerp(exp(-t * t * 0.013), 1, flat1));
    }
    return float4(max(c + shine, 0), 1);
}

float4 PSDive(VSOut i) : SV_Target
{
    float seen = 1;
    if (vTess.x > 0.5) return float4(Tesseract(i.uv) * (1 - vDark), 1);
    if (vNest > -2) return float4(Nested(i.uv, vNest), 1);
    float3 c = vDark < 1 ? FallView(i.pos.xy, i.uv, seen) : 0;
    if (vTest > 0.5) return float4(seen.xxx, 1);
    c /= 1 + 0.30 * dot(c, float3(0.3, 0.5, 0.2));                       // the eye adjusts
    return float4(c * (1 - vDark), 1);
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
    float raw = vNest > -2 ? smoothstep(2.4, 3.0, vNest) : vTess.y;             // at the very end it is exactly your screen
    float2 v = i.uv * 2 - 1;
    float3 film = Tonemap((c + glow * 0.035) * 0.95) * (1 - 0.22 * dot(v, v) * 0.5);
    c = lerp(film, c, raw);
    c += vFlash * vFlash * float3(0.78, 0.88, 1.0) * (0.5 + 1.2 * exp(-dot(v, v) * 1.2));
    c = ToSrgb(c) + (Hash(i.pos.xy + frac(time) * 91) - 0.5) * 0.012 * (1 - raw);
    return float4(saturate(c), 1) * vFade;
}
