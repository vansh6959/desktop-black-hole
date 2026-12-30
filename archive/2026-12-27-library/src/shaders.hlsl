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
    float4 vHyp[96];              // the tesseract's 16 corners at six moments, before the divide: xyz, distance in 4D
    float4 vHypOn;                // how much of the picture it is, clock, how far you are inside it, its past
    float4 vJit;                  // where in the pixel, lens size, frame
    float4 vMir3;                 // first mirror, moving facades, second mirror, -
    float4 vForce;                // pressure, cracks in the glass, boulder visible, sheet and late light
    float4 vRock, vRock2;         // place in the falling frame, size; stretch, heat, how far it has come apart, turn
    float4 vSlit;                 // your split screen: gap, swing, visible, how far the crack has run
    float4 vFive;                 // the fifth part (time) of right, up, ahead and of the camera's place
    float4 vBall[6];              // a ball round each moment of the tesseract and the next, so pixels far from it can skip its lines
    float4 vOpen;                 // library: gap between the books, light, end, half height of the view
};

float3 Shift(float3 c, float g)   // light gains or loses energy
{
    float up = saturate(log2(max(g, 1e-3)) * 0.5), down = saturate(-log2(max(g, 1e-3)) * 0.6);
    float lum = dot(c, float3(0.21, 0.72, 0.07));
    c = lerp(c, lum * float3(0.62, 0.84, 1.25), 0.65 * up);
    c = lerp(c, lum * float3(1.45, 0.62, 0.22), 0.75 * down);
    return c * min(pow(max(g, 0), 1.25), 3);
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

// ---- The minute before you jumped, one picture every second and a half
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

// ---- Your folders and files: small pictures with names (things.h)
Texture2DArray tThing : register(t10);
float3 Thing(float k, float2 at, float lod) { return tThing.SampleLevel(sClamp, float3(at, k), max(lod, 0)).rgb; }
// ---- The bulk: four directions of space (x y z w) and time laid out as a fifth, as in the film's tesseract.
// One library stands at every crossing of an endless lattice. Along the beams, everything in it is drawn out into threads: its world lines.
// What you see is an exact 3D slice of that 5D lattice, so turning the slice makes whole rooms thin out, split and vanish.
static const float3 GOLD = float3(1.0, 0.72, 0.42), BLUE = float3(0.30, 0.62, 1.25);        // blue always means the 4th direction
static const float4 BP = float4(3.2, 2.3, 4.4, 3.0), BH = float4(0.80, 0.50, 0.80, 0.90); static const float BP5 = 3.0, BH5 = 0.90;
static const float BOOK = 0.032, SHELF = 0.20, DEEP = 0.13, SCREENY = 0.12, SCREENZ = 0.40;

float3 EndOfTime(float4 D)                  // the light straight ahead down every lane
{
    float ahead = saturate(D.z / length(D));
    return float3(0.010, 0.007, 0.005) + float3(1.0, 0.72, 0.44) * (0.06 * pow(ahead, 10) + 0.40 * pow(ahead, 160) + 1.6 * pow(ahead, 5000));
}
float3 Cover(float h)                       // cloth and leather
{
    float3 c = h < 0.20 ? float3(0.150, 0.062, 0.045) : h < 0.42 ? float3(0.062, 0.076, 0.092) : h < 0.64 ? float3(0.135, 0.100, 0.066) : h < 0.76 ? float3(0.066, 0.080, 0.062) : h < 0.90 ? float3(0.250, 0.210, 0.155) : float3(0.045, 0.040, 0.038);
    return c * (0.35 + 1.2 * frac(h * 37));
}
float Tall(float2 k) { float h = Hash(k * 1.37 + 5.1); return h < 0.13 ? 0 : SHELF * (0.60 + 0.30 * frac(h * 53)); }

// Inside one of the rooms. x = place in the room, 0 = its middle. Four walls of books, a desk, and your screen at that moment.
float3 Inside(float3 x, float3 d, float3 id, bool home, float foot, float gone)
{
    const float3 hi = float3(BH.x - DEEP, BH.y, BH.z - DEEP), lamp = float3(-0.36, -0.10, 0.34), top = float3(0, 0.40, -0.10);
    float3 inv = 1 / d, s = sign(d), t2 = (s * hi - x) * inv; float t = min(t2.x, min(t2.y, t2.z)); float3 n = -s * step(t2, t + 1e-5), alb = 0, glow = 0; int what = 0;
    const float2 scr = float2(SCREENY * screen.x / screen.y, SCREENY);
    {   // the desk and what stands on it
        float3 c = float3(0, -0.285, 0.36), h = float3(0.44, 0.013, 0.18), a = (c - s * h - x) * inv, b = (c + s * h - x) * inv; float ta = max(a.x, max(a.y, a.z)), tb = min(b.x, min(b.y, b.z));
        if (ta < tb && ta > 0 && ta < t) { t = ta; n = -s * step(ta - 1e-5, a); what = 1; }
        c = float3(0, -0.02, SCREENZ + 0.012); h = float3(scr + 0.007, 0.011); a = (c - s * h - x) * inv; b = (c + s * h - x) * inv; ta = max(a.x, max(a.y, a.z)); tb = min(b.x, min(b.y, b.z));
        c = float3(0, -0.20, SCREENZ + 0.012); h = float3(0.022, 0.075, 0.008); float3 a2 = (c - s * h - x) * inv, b2 = (c + s * h - x) * inv; float tc = max(a2.x, max(a2.y, a2.z)), td = min(b2.x, min(b2.y, b2.z));
        if (tc < td && tc > 0 && tc < t) { t = tc; n = -s * step(tc - 1e-5, a2); what = 2; }
        if (ta < tb && ta > 0 && ta < t) { t = ta; n = -s * step(ta - 1e-5, a); what = 2; }
    }
    float3 p = x + d * t; float px = foot * (gone + t);
    const float when = vMem.x + 60 - abs(id.z) * 2 - id.x * 3 - id.y * 5 + floor(time * 0.5 + Hash(id.xy + id.z) * 3);
    if (what == 2 && n.z < -0.5 && abs(p.y + 0.02) < scr.y && abs(p.x) < scr.x)
    {   // your screen, at that moment. In the room you are heading for, it is now
        float2 at = float2(p.x, -(p.y + 0.02)) / scr * 0.5 + 0.5; float lod = log2(max(px / (2 * scr.x) * screen.x, 1));
        return home ? t0.SampleLevel(sClamp, at, lod).rgb * lerp(1.25, 1, vOpen.z) : Memory(at, when, max(lod - 0.4, 0)) * 1.25;
    }
    if (what == 2) alb = 0.022;
    else if (what == 1 || abs(n.y) > 0.5)
    {
        float2 q = what == 1 ? p.xz * float2(1, 7) : p.xz * float2(1.2, 9); float grain = tVol.SampleLevel(sWrap, float3(q.x * 1.4, q.y * 2.0 + floor(p.z * 9) * 0.37, 0.3), clamp(log2(px * 300), 0, 5)).r;
        alb = float3(0.165, 0.096, 0.056) * (0.35 + 1.3 * grain) * (n.y < -0.5 ? 0.35 : 1);
        if (what == 0 && n.y > 0.5) { float2 r = abs(p.xz - float2(0, -0.12)) / float2(0.42, 0.30); float m = max(r.x, r.y); if (m < 1) alb = lerp(float3(0.17, 0.045, 0.035), float3(0.23, 0.16, 0.09), step(0.86, m) * step(m, 0.93)) * (0.7 + 0.6 * grain); }
    }
    else
    {   // the fronts of the books
        float u = abs(n.x) > 0.5 ? p.z : p.x, row = floor((p.y + BH.y) / SHELF), yr = p.y + BH.y - row * SHELF, k = floor(u / BOOK), f = frac(u / BOOK) - 0.5; float2 key = float2(k + 91 * n.x + 47 * n.z, row + id.x * 5 + id.y * 9);
        float h = Tall(key), wide = saturate(px / BOOK), book = smoothstep(px, -px, yr - 0.012 - h) * step(0.012, yr);
        float3 spine = Cover(Hash(key + 3.3)) * lerp(sqrt(saturate(1 - 3.4 * f * f)), 0.75, wide); float band = step(abs(yr - 0.045), 0.0035) + step(abs(yr - h * 0.82), 0.003); spine = lerp(spine, float3(0.34, 0.25, 0.12), 0.5 * band * step(0.45, Hash(key + 8.8)) * (1 - wide));
        alb = lerp(float3(0.012, 0.008, 0.006), spine, book); if (yr < 0.012) alb = float3(0.105, 0.062, 0.036);
        alb *= 0.45 + 0.55 * smoothstep(0, 0.05, SHELF - yr);
    }
    float3 c = 0, e = lamp - p; float d2 = dot(e, e); c += float3(1.0, 0.62, 0.30) * 0.30 * saturate(dot(n, e) / sqrt(d2) * 0.8 + 0.2) / (d2 + 0.03);
    e = top - p; d2 = dot(e, e); c += float3(1.0, 0.70, 0.42) * 0.26 * saturate(dot(n, e) / sqrt(d2) * 0.8 + 0.2) / (d2 + 0.04);
    e = float3(0, 0, SCREENZ - 0.02) - p; d2 = dot(e, e); c += float3(0.45, 0.62, 1.0) * 0.045 * saturate(dot(n, e) / sqrt(d2)) * saturate(e.z / sqrt(d2) * 1.5) / (d2 + 0.05);
    float3 w = hi - abs(p); float corner = min(max(w.x, w.y), min(max(w.y, w.z), max(w.x, w.z))); c = alb * (c + 0.030) * (0.35 + 0.65 * smoothstep(0, 0.25, corner));
    [unroll] for (int i = 0; i < 2; i++)
    {   // the bulbs, and light hanging in the air around them
        float3 b = (i ? top : lamp) - x; float m = clamp(dot(b, d), 0, t), miss = length(b - d * m), r = 0.013; c += float3(1.0, 0.74, 0.46) * (5 * smoothstep(r + px, r - px, miss) * step(m, t - 1e-4) + 0.0050 / (miss + 0.022));
    }
    return c;
}

// The back of a bookcase: page edges between covers, boards, and light coming through the gaps. Walks book by book through its depth.
float3 Bookcase(float3 X, float3 d, bool alongX, float3 id, bool home, float foot, float gone)
{
    float2 q = alongX ? X.xy : X.zy; float2 g = alongX ? d.xy : d.zy; const float into = max(abs(alongX ? d.z : d.x), 1e-4), end = DEEP / into, face = sign(alongX ? d.z : d.x) * (alongX ? 1 : 3);
    const float part = home && alongX && d.z > 0 ? vOpen.x : 0; float t = 0; float3 col = 0; int last = 2; g += (step(0, g) * 2 - 1) * 1e-5;
    const float px = foot * gone, wide = saturate(px / BOOK * 1.2);
    [loop] for (int i = 0; i < 18; i++)
    {
        float2 p = q + g * (t + 1e-4); float row = floor((p.y + BH.y) / SHELF), yr = p.y + BH.y - row * SHELF; const bool mine = part > 0.0005 && abs(row - 2) < 0.5;
        float slide = mine ? part * smoothstep(0.62, 0.30, abs(p.x)) * sign(p.x) : 0, u = p.x - slide, k = floor(u / BOOK); float2 key = float2(k + 53 * face, row + id.x * 5 + id.y * 9);
        float h = mine && abs(p.x) < part ? 0 : Tall(key) + 0.012, set = 0.045 * Hash(key + 2.2), dep = t * into;
        if (yr < 0.012 || (yr < h && dep >= set - 1e-4))
        {
            const bool board = yr < 0.012; float f = frac(u / BOOK), edge = min(f, 1 - f); float3 cov = Cover(Hash(key + 3.3)), alb;
            if (board) alb = float3(0.17, 0.095, 0.05) * (0.7 + 0.6 * tVol.SampleLevel(sWrap, float3(p.x * 1.5, yr * 9 + row, 0.2), 1).r);
            else if (last == 1) alb = float3(0.42, 0.34, 0.23) * 0.8;                                     // looking down on the top of a book
            else if (last == 0) alb = cov;
            else alb = lerp(cov, float3(0.34, 0.29, 0.22) * (0.72 + 0.4 * Hash(float2(floor(f * 14), k))), lerp(smoothstep(0.09, 0.15, edge), 0.75, wide));
            float leak = exp(-max(h - yr, 0) * 34) * (board ? 0.3 : 1), deepIn = saturate(dep / DEEP);
            // lit a little by the other rooms, and from inside through the gaps
            float side = last == 2 ? 1 : 0.7; col = alb * (float3(1.0, 0.74, 0.48) * (0.085 * side + 0.75 * leak * (0.25 + deepIn)) + float3(0.10, 0.13, 0.20) * 0.10) * (1 - 0.6 * deepIn * (1 - leak));
            return col;
        }
        // on to whatever comes next: the neighbouring book, a board, the top of this book, or the room
        float tu = ((g.x > 0 ? k + 1 : k) * BOOK + slide - q.x) / g.x, ny = g.y > 0 ? (yr < h ? h : SHELF) : (yr > h ? max(h, 0.012) : 0.012), ty = ((ny + row * SHELF - BH.y) - q.y) / g.y, ts = yr < h && dep < set ? set / into : 1e6;
        float nx = min(max(tu, t + 1e-4), min(max(ty, t + 1e-4), max(ts, t + 1e-4))); last = nx == max(ts, t + 1e-4) ? 2 : nx == max(ty, t + 1e-4) ? 1 : 0;
        if (nx >= end) break; t = nx;
    }
    return Inside(X + d * end, d, id, home, foot, gone);
}

// World lines: what every book, board and page leaves behind when a moment is drawn out along a direction.
float4 Threads(float4 X, int a, int n, float3 id, float px, float t, float facing)
{
    if (n > 2) { float e = 0.5 + 0.5 * sin(X[a] * 24 - time * 1.5); return float4(BLUE * (0.05 + 0.10 * pow(e, 8)), 0.16); }      // cut open along a direction we cannot see
    const int c = 3 - a - n; float across = X[c], pitch = c == 1 ? 0.021 : BOOK * 0.5, k = floor(across / pitch), f = frac(across / pitch) - 0.5, side = sign(X[n]);
    float h = Hash(float2(k * 1.7 + side * 31 + n * 7, id[c] * 3.1 + id[n] * 5.7 + a * 13)), l = abs(X[a]) - BH[a], room = BP[a] * 0.5 - BH[a];
    float from = frac(h * 91) < 0.35 ? 0.15 + 0.7 * frac(h * 17) : 2, there = step(0.46, h) * smoothstep(from + 0.02, from, l / room), w = 0.5 - 0.34 * frac(h * 29), r = abs(f), soft = max(px / pitch / facing, 0.02);
    float al = there * smoothstep(w + soft, w - soft, r); al = lerp(al, there * 2 * w, saturate(soft * 1.4 - 0.4));
    float3 cov = lerp(Cover(frac(h * 7.7)), float3(0.36, 0.31, 0.24) * 0.8, step(0.78, frac(h * 5.3)));
    float3 mine = Memory(float2(frac(k * 0.0371 + 0.5), 0.2 + 0.6 * frac(h * 3)), vMem.x + X[a] * 2 + id[a] * 3 + time * 0.2, 5);
    float round = lerp(sqrt(saturate(1 - r * r / max(w * w, 1e-3))), 0.7, saturate(soft)), lit = exp(-max(l, 0) * 2.0);
    float run = pow(0.5 + 0.5 * sin(X[a] * (3 + 3 * frac(h * 11)) - time * (0.7 + 1.2 * frac(h * 23)) + h * 60), 14);
    float3 col = cov * round * round * (float3(1.0, 0.74, 0.50) * (1.35 * lit + 0.07) + float3(0.10, 0.13, 0.19) * 0.25) + (mine * 0.40 + float3(1.0, 0.80, 0.58) * 0.13) * run * run * (0.35 + 0.65 * round) + mine * 0.012;
    return float4(col, al * smoothstep(0.06, 0.40, t));
}

float3 Library(float2 uv)
{
    float2 v = (uv * 2 - 1) * float2(vScreen.x / vScreen.y, -1) * vOpen.w; float4 D = vFwd + v.x * vRgt + v.y * vUpp, O = vCam; float D5 = vFive.z + v.x * vFive.x + v.y * vFive.y, O5 = vFive.w;
    if (vJit.z > 0)
    {   // a real lens: only one distance is sharp
        float2 l = Turn(float2(vJit.z * sqrt(Hash(uv * vScreen + vJit.w * 3.7 + 11)), 0), 6.2832 * Hash(uv * vScreen + vJit.w * 5.3 + 47)); float z = 3.2;
        O += l.x * vRgt + l.y * vUpp; O5 += l.x * vFive.x + l.y * vFive.y; D -= (l.x * vRgt + l.y * vUpp) / z; D5 -= (l.x * vFive.x + l.y * vFive.y) / z;
    }
    float len = sqrt(dot(D, D) + D5 * D5); D /= len; D5 /= len; D += (step(0, D) * 2 - 1) * 1e-6; D5 += D5 < 0 ? -1e-6 : 1e-6;
    const float foot = 2 * vOpen.w / vScreen.y; const int most = vHq > 0.5 ? 34 : 15; const float4 inv = 1 / D, s = sign(D); const float inv5 = 1 / D5, s5 = sign(D5);
    float4 cell = floor(O / BP + 0.5); float c5 = floor(O5 / BP5 + 0.5), t = 0, open = 1, end = 1e6; float3 col = 0; const float3 distant = EndOfTime(D);
    [loop] for (int i = 0; i < most; i++)
    {
        float4 mid = cell * BP, ex = (mid + s * BP * 0.5 - O) * inv; float m5 = c5 * BP5, e5 = (m5 + s5 * BP5 * 0.5 - O5) * inv5, next = min(min(min(ex.x, ex.y), min(ex.z, ex.w)), e5);
        float4 A = (mid - s * BH - O) * inv, B = (mid + s * BH - O) * inv; float A5 = (m5 - s5 * BH5 - O5) * inv5, B5 = (m5 + s5 * BH5 - O5) * inv5;
        const float aw = max(A.w, A5), bw = min(B.w, B5); const float3 id = cell.xyz + float3(cell.w * 3, c5 * 7, cell.w * 5 + c5 * 11); const bool home = all(abs(cell - float4(0, 0, 2, 0)) < 0.5) && abs(c5) < 0.5;
        float ev[7]; int way[7]; const float ra = max(max(A.x, A.y), max(A.z, aw)), rb = min(min(B.x, B.y), min(B.z, bw)); const bool room = ra < rb && rb > 0;
        [unroll] for (int a = 0; a < 3; a++)
        {   // the beam along direction a is limited by all the other directions
            const int b = (a + 1) % 3, c = (a + 2) % 3; float in1 = max(max(A[b], A[c]), aw), out1 = min(min(B[b], B[c]), bw); const bool ok = in1 < out1;
            ev[2 * a] = ok && in1 > t ? in1 : 1e6; way[2 * a] = in1 == A[b] ? b : in1 == A[c] ? c : 3; ev[2 * a + 1] = ok && out1 > t ? out1 : 1e6; way[2 * a + 1] = out1 == B[b] ? b : out1 == B[c] ? c : 3;
        }
        ev[6] = room ? max(ra, t) : 1e6; way[6] = ra == A.x ? 0 : ra == A.y ? 1 : ra == A.z ? 2 : 3;
        [loop] for (int j = 0; j < 7 && open > 0.02; j++)
        {
            int k = 0; [unroll] for (int q = 1; q < 7; q++) if (ev[q] < ev[k]) k = q;
            const float at = ev[k]; if (at >= next) break; ev[k] = 1e6; const float4 X = O + D * at - mid; const float fog = exp(-at * 0.075);
            if (k == 6)
            {
                float3 c; const float3 nid = id; const int n = way[6];
                if (ra <= 0) c = Inside(X.xyz, D.xyz / length(D.xyz), nid, home, foot, 0);
                else if (n == 0 || n == 2) c = Bookcase(X.xyz, D.xyz / length(D.xyz), n == 2, nid, home, foot, at);
                else if (n == 1)
                {   // above and below: boards with light between them
                    float f = frac(X.x / 0.10) - 0.5, soft = max(foot * at / 0.10, 0.02), slit = smoothstep(0.47 - soft, 0.49, abs(f)); float grain = tVol.SampleLevel(sWrap, float3(X.z * 1.2, X.x * 8, 0.6), 1).r;
                    c = float3(0.16, 0.09, 0.05) * (0.4 + grain) * 0.13 + float3(1.0, 0.62, 0.30) * 0.45 * slit * (0.4 + 0.6 * smoothstep(0.8, 0.2, abs(X.z)));
                }
                else { float4 r = 1 - abs(X) / BH; float rim = min(r.x, min(r.y, r.z)); c = Inside(X.xyz * 0.82, D.xyz / length(D.xyz), nid, home, foot, at) + BLUE * (0.03 + 0.9 * exp(-rim * 40)); }      // sliced open: you look straight in
                col += open * lerp(distant, c, fog); open = 0; end = at; break;
            }
            if (all(abs(X.xyz) < BH.xyz * 1.003)) continue;                                   // inside the room itself
            const int n = way[k]; float facing = max(abs(n < 3 ? D[n] : D.w), 0.08); float4 th = Threads(X, k / 2, n, id, foot * at, at, facing);
            col += open * th.a * lerp(distant, th.rgb, fog); open *= 1 - th.a;
        }
        t = next; if (open < 0.02 || t > 46) break;
        cell += s * step(ex, next + 1e-6); c5 += e5 <= next + 1e-6 ? s5 : 0;
    }
    col += open * distant;
    float3 mist = 0; const float jit = Hash(uv * vScreen + vJit.w * 7.13), far = min(min(t, end), 12), airy = smoothstep(0.5, 4, far) * (1 - vOpen.z);
    [loop] for (int f = 0; f < 5; f++) { float z = far * (f + jit) / 5; float w = tVol.SampleLevel(sWrap, (O.xyz + D.xyz * z) * 0.13 + float3(0, time * 0.006, -time * 0.010), 0).r; mist += w * w * exp(-z * 0.15); }
    [unroll] for (int m = 0; m < 3; m++)
    {   // dust in the light, close by
        float z = 0.5 + 0.55 * m; float2 q = v * z * 2.6 + float2(O.x + O.z * 0.6, O.y) * 2.6 + m * 7.7 + float2(time * 0.02, sin(time * 0.1 + m) * 0.1), g = floor(q); float h = Hash(g + m * 13); q -= g; float2 c = 0.2 + 0.6 * float2(Hash(g + 3.1), Hash(g + 9.2));
        float r = max(0.010, foot * 2.6), e = length(q - c); col += GOLD * step(0.72, h) * exp(-e * e / (r * r)) * (0.010 / r) * 0.22 * (1 - vOpen.z) * (0.5 + 0.5 * sin(time * 0.8 + h * 90));
    }
    return col + mist * airy * (far / 5) * (0.006 + 0.40 * distant) * float3(1, 0.80, 0.58);
}

// ---- The tesseract arriving. Its 16 corners are turned in 4D and projected to 3D, for now and for five moments before now.
// The lines that join one moment to the next are its world lines: a 4D object drawn out through time is the 5D one.
float Seg(float4 A, float4 B, float3 d, out float s, out float m)
{
    float3 P = A.xyz / A.w, E = B.xyz / B.w - P; float ee = dot(E, E), ed = dot(E, d); m = saturate((ed * dot(P, d) - dot(P, E)) / max(ee - ed * ed, 1e-6)); float3 X = P + E * m; s = dot(X, d); return length(X - d * s);
}
float3 Bulk(float2 uv)
{
    float2 v = (uv * 2 - 1) * float2(vScreen.x / vScreen.y, -1) * vTan; float3 d = normalize(float3(v, 1)); const float foot = 2 * vTan / vScreen.y;
    float4 pane[12]; float away[12]; [unroll] for (int y0 = 0; y0 < 12; y0++) { pane[y0] = 0; away[y0] = 1e6; } int n = 0; float3 light = 0; float first = 1e6; const float on = vHypOn.x, inside = vHypOn.z; int face = 0;
    static const int FI[6] = { 0, 0, 0, 1, 1, 2 }, FJ[6] = { 1, 2, 3, 2, 3, 3 };
    if (on > 0.001 && inside < 0.999)
    {
        [loop] for (int z0 = 0; z0 < 96; z0++)
        {
            const int i = FI[z0 >> 4], j = FJ[z0 >> 4], b = z0 & 15; if (b & ((1 << i) | (1 << j))) continue;
            float who = face++; float4 h0 = vHyp[b], h1 = vHyp[(b | (1 << i)) & 15] - h0, h2 = vHyp[(b | (1 << j)) & 15] - h0; float3 q = cross(h1.xyz, h2.xyz); float det = dot(q, d); if (abs(det) < 1e-7) continue;
            float s = dot(cross(d, h2.xyz), h0.xyz) / det, t = dot(cross(h1.xyz, d), h0.xyz) / det, lam = dot(q, h0.xyz) / det, w = h0.w + s * h1.w + t * h2.w; if (s < 0 || t < 0 || s > 1 || t > 1 || w < 0.02 || lam / w < 0.01) continue;
            float T = lam / w, e = min(min(s, 1 - s), min(t, 1 - t)); first = min(first, T); if (n > 11) continue;
            float3 a3 = h0.xyz / h0.w, nrm = normalize(cross((h0 + h1).xyz / (h0 + h1).w - a3, (h0 + h2).xyz / (h0 + h2).w - a3)); float c = abs(dot(nrm, d));
            float fres = 0.04 + 0.96 * pow(1 - c, 5), sweep = pow(saturate(0.5 + 0.5 * sin(dot(nrm, float3(3, 5, 4)) + vHypOn.y * 0.9)), 24);
            float3 k = Memory(float2(s, 1 - t), vMem.x + 40 - who * 1.6 + floor(time * 0.8), 3); float cells = pow(saturate(tVol.SampleLevel(sWrap, float3(s, t, 0.1 * vHypOn.y + who * 0.37), 0).r), 4);
            float3 col = k * 0.05 + float3(1, 0.84, 0.66) * (fres * 0.10 + sweep * 0.07) + (j == 3 ? BLUE : GOLD) * (0.035 * exp(-e * 26) + 0.02 * cells); float4 got = float4(col, 0.03 + 0.20 * fres);
            int z = n++; [loop] for (int y = 11; y > 0; y--) if (y <= z && away[y - 1] > T) { away[y] = away[y - 1]; pane[y] = pane[y - 1]; z = y - 1; }
            away[z] = T; pane[z] = got;
        }
        const int moments = vHq > 0.5 ? 6 : 3; float m, s;
        [loop] for (int z1 = 0; z1 < moments * 16; z1++)
        {
            const int g = z1 & 15, w = z1 >> 4; if (g == 0) { float along = max(dot(vBall[w].xyz, d), 0); if (length(vBall[w].xyz - d * along) > vBall[w].w + (w ? 0.05 : 0.7)) { z1 += 15; continue; } }
            const float old = exp(-0.55 * w) * (w ? vHypOn.w : 1); const float4 A = vHyp[z1]; if (A.w < 0.02 || old < 0.01) continue;
            [loop] for (int a = 0; a < 5; a++)
            {
                if (a < 4 && (g & (1 << a))) continue; if (a == 4 && w >= moments - 1) continue; const float4 B = vHyp[a < 4 ? z1 | (1 << a) : z1 + 16]; if (B.w < 0.02) continue;
                float miss = Seg(A, B, d, s, m); if (s < 0.03 || miss > (w ? (0.0022 + foot * s) * 3.2 : 0.8)) continue; const float thin = a == 4 ? 0.0011 : 0.0022, wide = thin + foot * s, run = pow(0.5 + 0.5 * sin((m + w) * 5 - vHypOn.y * 3 + g * 1.7), 10);
                float3 tone = a == 3 ? BLUE * 1.5 : a == 4 ? float3(1.0, 0.92, 0.84) : GOLD * float3(1, 1.05, 1.15);
                light += old * tone * (exp(-miss * miss / (wide * wide)) * (thin / wide) * (a == 4 ? 0.45 + 2.2 * run : 0.7 + 2.4 * run) + (w ? 0 : 0.0005 / (miss + 0.03) * exp(-miss * 5))) * saturate(s * 3);
            }
        }
    }
    float open = 1; float3 col = 0; [loop] for (int p = 0; p < 12 && p < n; p++) { float near = saturate(away[p] * 2); col += open * pane[p].rgb * near; open *= 1 - pane[p].a * near; }
    const float in1 = max(first < 1e5 ? 1 : 0, inside); float3 back = 0;
    if (in1 > 0) back = Library(uv) * vOpen.y; if (in1 < 1) back = lerp(FarSky(normalize(float3(v * 0.6, 1)), foot, 0) * 0.10 * vSlit.w, back, in1);
    col = (col + light) * on * (1 - inside) + back * lerp(1, open, on * (1 - inside));
    // ---- the last light of your screen, split down the middle. The tesseract comes through the gap
    if (vSlit.z > 0.001)
    {
        float side = v.x < 0 ? -1 : 1, jag = 0; [unroll] for (int o = 0; o < 4; o++) { float f = 3.1 * exp2(o * 1.2), q = v.y / vTan * f + o * 5.3, k = floor(q); jag += (lerp(Hash(float2(k, o)), Hash(float2(k + 1, o)), q - k) - 0.5) * 0.13 / exp2(o * 0.9); }
        // each half swings back like a heavy door while it slides away
        const float a = -side * vSlit.y; float3 nn = float3(sin(a), 0, -cos(a)), hinge = float3(side * (vSlit.x + vTan * vScreen.x / vScreen.y), 0, 1), along = float3(cos(a), 0, sin(a)); float t = dot(hinge, nn) / dot(d, nn); float3 X = d * t - hinge; float2 q = float2(dot(X, along) + side * vTan * vScreen.x / vScreen.y, X.y) / vTan;
        float2 at = float2(q.x / (vScreen.x / vScreen.y), -q.y) * 0.5 + 0.5; float e = (q.x - jag) * side, upto = smoothstep(0, 0.05, vSlit.w * 1.15 - (1 - at.y)), rim = min(min(at.x, 1 - at.x), min(at.y, 1 - at.y)); const float grow = vSlit.w * 1.0;
        if (t > 0 && e > 0 && rim > 0)
        {
            float3 s = t0.SampleLevel(sClamp, at, 1.2).rgb; float lum = dot(s, float3(0.25, 0.6, 0.15)); s = lerp(s, lum * float3(1.25, 0.50, 0.24), 0.80) * 0.22; float gap = saturate(vSlit.x * 30);
            s += float3(1.0, 0.86, 0.68) * (0.7 * exp(-e / 0.0025) + 0.045 * exp(-e * 8) * (0.5 + gap)) * upto * (0.5 + 1.2 * gap);      // light leaking round the broken edge
            float cover = vSlit.z * (first < 1e5 && first < t ? 1 - on : 1); col = lerp(col, s, cover);
        }
    }
    return col;
}
float4 PSBulk(VSOut i) : SV_Target
{
    float2 uv = i.uv + vJit.xy / vScreen; float3 c = Bulk(uv); if (vTess.y > 0) c = lerp(c, t0.SampleLevel(sClamp, i.uv, 0).rgb, vTess.y);   // it ends as exactly your screen
    return float4(clamp(c * (1 - vDark), 0, 60), 1);
}

// ---- The fall. One clock for late light: a crossing of one rs takes 1/FALLCLOCK seconds, as around a hole of about 30 000 suns.
static const float FALLCLOCK = 3.4;

// Your screen as its light left it `late` seconds ago: the last three seconds first, then the slower record of the minute before.
float3 Then(float2 uv, float late, float lod)
{
    float3 live = t0.SampleLevel(sClamp, uv, lod).rgb; if (late < 0.02) return live;
    const float span = max((past.w - 1) / PAST_HZ, 0.1); float2 g = float2(exp2(lod), 0) / screen;
    if (late < span || vMem.x < 2) return Past(live, uv, g.xy, g.yx, late);
    return Memory(uv, vMem.x - 1 - late / 1.5, max(lod - 0.4, 0));
}

// The world outside: your screen hanging in space beyond the hole, and again behind you, seen from its other side.
// It lies on a sheet of evenly spaced lines, so every bend you see in them is a bend in space. Once a second a pulse of light
// crosses the sheet: you see it when its light arrives, so slow, late or doubled pulses are bent time.
float3 World(float3 x, float3 d, float foot, float trip)
{
    float se, ce; sincos(elevation, se, ce);
    float3 ey = float3(0, se, ce), ez = float3(0, -ce, se);
    float vz = dot(d, ez), z = dot(x, ez), t = ((vz < 0 ? -13 : 52) - z) / vz;
    float3 sky = FarSky(float3(d.x, dot(d, ey), vz), foot, 0) * 0.45;
    if (t <= 0) return sky;
    float3 h = x + d * t; float late = max(trip + t - (vz < 0 ? length(h - vAt.xyz) : 28), 0) / FALLCLOCK * vForce.w;
    float2 s = float2(h.x, dot(h, ey)), uv = float2(s.x, -s.y) * vPx / screen + 0.5, e = abs(uv - 0.5) - 0.5;
    float edge = max(e.x * screen.x, e.y * screen.y) / vPx, wide = foot * t / max(abs(vz), 0.15);
    float2 q = abs(frac(s / 3 + 0.5) - 0.5) * 3; float w = 0.022 + wide * 0.8, l = max(exp(-q.x * q.x / (w * w)), exp(-q.y * q.y / (w * w))) * min(1, 0.022 / w * 2.2);
    float far = length(s), wave = frac((time - late) * 0.5 - far / 44), pulse = exp(-pow((wave - 0.5) * 9, 2)) * exp(-far * 0.02), fade = exp(-max(edge, 0) * 0.045) * vForce.w;
    float3 grid = float3(0.42, 0.62, 1.0) * l * (0.10 + 0.95 * pulse) * fade;
    if (edge > 0) return sky + float3(0.30, 0.42, 0.62) * 0.10 * exp(-edge * 2.5) + grid;
    return Then(uv, late, clamp(log2(max(wide * vPx, 1)), 0, 6)) * (1 + 0.45 * pulse * vForce.w) + grid * 0.35;
}

// Hot gas above and below the disk, that you fall through. Dragged around by the orbit, streaked by the shear.
float4 Haze(float3 p, float3 k, float E, float step)
{
    float r = length(p), alt = p.z / r; if (r > 11.5 || r < R_HOLE * 1.06 || abs(alt) > 0.62) return 0;
    float body = exp(-alt * alt * 21) * smoothstep(11.5, 6.5, r) * smoothstep(R_HOLE * 1.0, isco * 1.5, r); if (body < 0.004) return 0;
    const float T = 2.6; float om = Orbit(r) * CLOCK * 0.5, phi = atan2(p.y, p.x) / (2 * PI), n = 0, m = 0;
    [unroll] for (int i = 0; i < 2; i++)
    {
        float ph = frac(time / T + 0.5 * i), w = 1 - abs(ph * 2 - 1), a = phi - om * (ph - 0.5) * T / (2 * PI);
        float big = tVol.SampleLevel(sWrap, float3(a * 2, r * 0.17 + i * 0.4, alt * 0.9), 0).r; n += w * big; m += w * tVol.SampleLevel(sWrap, float3(a * 7 + big * 0.12, r * 0.55, alt * 2.6 + i * 0.3), 0).r;
    }
    float puff = saturate((n * 0.62 + m * 0.38 - 0.42) * 3.6); puff *= puff * (0.5 + 1.6 * m);
    float ut, uphi, ur; Flow(r, ut, uphi, ur); float lambda = (p.x * k.y - p.y * k.x) / E, g = clamp(1 / max(ut - lambda * uphi, 0.25), 0.2, 2.6);
    float dens = body * puff * step, Tg = 5600 * pow(DISK_IN / max(r, 1.4), 0.55) * g * (0.75 + 0.45 * m);
    return float4(Heat(Tg) * 1.15 * pow(DISK_IN / max(r, 1.6), 1.3) * g * g * g, 1 - exp(-dens * 0.75));
}

// ---- A real thing falling beside you: a boulder. The gas hits it from the left and burns its surface away; the hole pulls harder on its near end
// than on its far end, by a difference that grows as 1/r^3, until the rock is weaker than that and comes apart into a stream.
float Boulder(float3 p, out float crack)
{
    const float S = vRock2.x, open = vRock2.z; float best = 1e3; crack = 1; float second = 1e3;
    p.z /= S; p.xy *= sqrt(S); p.xy = Turn(p.xy, vRock2.w); p.yz = Turn(p.yz, vRock2.w * 0.6);
    [unroll] for (int i = 0; i < 7; i++)
    {
        float3 h = float3(Hash(float2(i, 1.3)), Hash(float2(i, 5.7)), Hash(float2(i, 9.1))) * 2 - 1, c = h * 0.46; c *= 1 + open * (1.1 + 0.9 * Hash(float2(i, 3.3)));
        float d = length((p - c) * float3(1, 1 + 0.25 * h.x, 1 + 0.25 * h.y)) - (0.56 + 0.16 * h.z) * (1 - 0.42 * open); if (d < best) { second = best; best = d; } else second = min(second, d);
    }
    crack = second - best; best = lerp(best - 0.10 * exp(-crack * 5) * (1 - open), best, open);
    float n = tVol.SampleLevel(sWrap, p * 0.27 + 0.3, 0).r - 0.5, f = tVol.SampleLevel(sWrap, p * 0.95, 0).r - 0.5, g = tVol.SampleLevel(sWrap, p * 3.1, 0).r - 0.5; crack += (f + g) * 0.2;
    return (best - n * 0.42 - f * 0.17 - g * 0.045) * 0.55 / sqrt(S);
}
float4 Rock(float3 d, float foot, float dither)
{
    const float3 C = vRock.xyz; const float R = vRock.w, S = vRock2.x, heat = vRock2.y, open = vRock2.z; float3 col = 0; float cover = 0;
    float along = dot(C, d), reach = R * (1.5 + 1.6 * open) * S, t = max(along - reach, 0.05), end = along + reach; const float3 side = C - d * along; bool hit = false; float ck = 1;
    if (length(side) < reach)
    {
        [loop] for (int i = 0; i < (vHq > 0.5 ? 64 : 34) && t < end; i++) { float m = Boulder((d * t - C) / R, ck) * R; if (m < foot * t * 0.6 + 0.0015) { hit = true; break; } t += m; }
        if (hit)
        {
            float3 p = (d * t - C) / R; float e = 0.02 + foot * t / R, a, b0 = Boulder(p, ck); float3 n = normalize(float3(Boulder(p + float3(e, 0, 0), a), Boulder(p + float3(0, e, 0), a), Boulder(p + float3(0, 0, e), a)) - b0 + 1e-6);
            float wind = saturate(-n.x * 0.85 + 0.15), under = saturate(n.z * 0.6 - n.y * 0.5 + 0.25), grain = tVol.SampleLevel(sWrap, p * 1.7, 0).r; float3 alb = float3(0.105, 0.088, 0.075) * (0.45 + 1.1 * grain);
            float hot = heat * (wind * 0.95 + 0.10 * under) * (0.45 + 0.9 * grain) + heat * (0.45 + 0.75 * open) * exp(-max(ck, 0) * 13);
            float3 melt = lerp(float3(0.75, 0.035, 0.004), lerp(float3(1.0, 0.30, 0.045), float3(1.0, 0.80, 0.58), smoothstep(0.6, 1.2, hot)), smoothstep(0.2, 0.7, hot)) * pow(max(hot, 0), 3.6) * 2.6;
            col = alb * (float3(1.0, 0.50, 0.25) * (under * 1.1 + wind * 0.9) * (0.45 + heat) + float3(0.05, 0.06, 0.08)) + melt; cover = 1;
        }
    }
    // its burning tail: blown downwind, and falling behind towards the hole
    const float3 W = normalize(float3(0.94, -0.10, 0.34)); float dw = dot(d, W), cw = dot(C, W), den = max(1 - dw * dw, 0.02), s = (along * dw - cw) / den, tt = (along - cw * dw) / den; s = clamp(s, 0, 16); float3 Q = C + W * s; tt = dot(Q, d);
    if (tt > 0.05 && heat > 0.02 && (!hit || tt < t))
    {
        float3 o = d * tt - Q; float rad = R * (0.72 + 0.16 * s) * (1 + 0.6 * open), m = length(o) / rad; if (m < 2.4)
        {
            float3 at = float3(s * 0.085 - time * 0.95, o.y / rad * 0.34, o.z / rad * 0.34 + 0.3); float n = tVol.SampleLevel(sWrap, at * float3(0.5, 1, 1), 0).r, f = tVol.SampleLevel(sWrap, at * float3(1.3, 3.1, 3.1), 0).r;
            float den1 = exp(-m * m * 2.1) * saturate((n * 0.55 + f * 0.75 - 0.52) * 3.4) * exp(-s * 0.27) * smoothstep(0, 0.5, s + 0.3) * heat, T = saturate(1.15 - 0.10 * s - 0.35 * m + 0.4 * (f - 0.5));
            float3 c = lerp(float3(0.26, 0.030, 0.010), lerp(float3(0.85, 0.27, 0.085), float3(1.0, 0.76, 0.56), smoothstep(0.70, 1.15, T)), smoothstep(0.30, 0.80, T)); float al = 1 - exp(-den1 * 1.5); col = col * (1 - al * 0.7) + c * al * 1.35; cover = max(cover, al * 0.55);
        }
    }
    return float4(col, 1 - cover);
}

float3 FallView(float2 pixel, float2 uv, out float seen)
{
    float2 v = Turn((uv * 2 - 1) * float2(vScreen.x / vScreen.y, -1) * vTan, vRot.z);
    float sp, cp, sy, cy; sincos(vPitch, sp, cp); sincos(vRot.x, sy, cy);
    float3 look = float3(v.x * cy + sy, v.y, cy - v.x * sy); look = float3(look.x, look.y * cp + look.z * sp, look.z * cp - look.y * sp);
    const float3 straight = normalize(look); look.z *= 1 + vRot.w; look = normalize(look);          // tides stretch everything along the line to the centre
    float4 k = vU - look.x * vE1 - look.y * vE2 - look.z * vE3;            // the light arriving from there
    float E = -k.w;                                                      // its energy far away, where ours is 1
    float3 x = vAt.xyz, p = k.xyz, col = 0;
    float r = Around(x), trans = 1, foot = 2 * vTan / vScreen.y, dither = Hash(pixel + vJit.w * 5.3), trip = 0;
    if (vForce.z > 0.001 && vTest < 0.5) { float4 b = Rock(straight, foot, dither); col = b.rgb * vForce.z; trans = lerp(1, b.a, vForce.z); if (trans < 0.01) { seen = 0; return col; } }
    const int most = vHq > 0.5 ? 150 : 80; const float fine = vHq > 0.5 ? 0.085 : 0.16; const bool gassy = vForce.x > 0.004 && vTest < 0.5;
    int order = 0; seen = 0; float3 hx = x, hp = p;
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
        float rq = Around(y); trip -= h / 6 * (t1 + 2 * t2 + 2 * t3 + t4);
        if (rq < r && rq < R_HOLE * 1.04) break;
        {   // light always keeps one quantity at exactly zero; a path that no longer does is an error, not light
            float A = rq * rq + spin * spin, f = rq * rq * rq / (rq * rq * rq * rq + spin * spin * y.z * y.z);
            float P = E + dot(float3((rq * y.x + spin * y.y) / A, (rq * y.y - spin * y.x) / A, y.z / rq), q);
            if (abs(dot(q, q) - E * E - f * P * P) > 0.05 * E * E + 1e-5 * dot(q, q)) break;
        }
        if (!(i & 1)) { hx = x; hp = p; }
        [branch] if (gassy && (i & 1) && E > 0.01 && trans > 0.02) { float4 gas = Haze(dither < 0.5 ? lerp(hx, x, dither * 2) : lerp(x, y, dither * 2 - 1), dither < 0.5 ? lerp(hp, p, dither * 2) : lerp(p, q, dither * 2 - 1), E, length(y - x) + length(x - hx)); gas.a *= saturate(vForce.x * 1.6); col += trans * gas.a * Shift(gas.rgb, 1 / E) * vGlow * 2; trans *= 1 - gas.a; }
        if (x.z * y.z < 0 && E > 0.01 && order < 3 && trans > 0.02 && vTest < 0.5)
        {
            float f = x.z / (x.z - y.z);                                 // where the curved path, not its chord, meets the disk; and when
                [unroll] for (int j = 0; j < 3; j++) { float g = 1 - f, zf = g * g * (1 + 2 * f) * x.z + f * f * (3 - 2 * f) * y.z + f * g * h * (g * a1.z - f * a4.z), dz = 6 * f * g * (y.z - x.z) + h * (g * (1 - 3 * f) * a1.z + f * (3 * f - 2) * a4.z); if (abs(dz) > 1e-6) f = saturate(f - zf / dz); }
                float e = 1 - f; float3 c = e * e * (1 + 2 * f) * x + f * f * (3 - 2 * f) * y + f * e * h * (e * a1 - f * a4), d = -lerp(a1, a4, f), m = lerp(p, q, f);
                float when = trip + (1 - f) * h * (t1 * (1 - f) + t4 * (1 + f)) * 0.5;
            float rc = sqrt(max(dot(c.xy, c.xy) - spin * spin, 0.01));
            if (rc > R_HOLE * 1.03 && rc < DISK_OUT + 1)
            {
                float turn = -atan2(spin, rc), se = sin(elevation), lambda = (c.x * m.y - c.y * m.x) / E;
                float2 slant = Swing(d.xy, turn) / max(abs(d.z), 1e-3); slant *= min(1, 5 / max(length(slant), 1e-3));
                float b = sqrt(rc * rc * m.z * m.z / (E * E) + lambda * lambda + spin * spin * se * se);
                float4 gas = Disk(float4(rc * normalize(Swing(c.xy, turn)), slant), lambda, when, b, order, dither);
                col += trans * Shift(gas.rgb, 1 / E) * vGlow; trans *= gas.a;
            }
            order++;
        }
        x = y; p = q; r = rq;
        if (r > 16 && dot(x, -a4) > 0)
        {
            if (E > 0) { seen = 1; col += trans * Shift(World(x, normalize(-a4), foot, trip), 1 / E); }
            break;
        }
    }
    return col;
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

float4 PSDive(VSOut i) : SV_Target
{
    float seen = 1; float2 uv = i.uv + vJit.xy / vScreen;
    if (vNest > -2) return float4(clamp(Nested(uv, vNest), 0, 60), 1);
    float3 c = vDark < 1 ? FallView(i.pos.xy, vTest > 0.5 ? i.uv : uv, seen) : 0;
    if (vTest > 0.5) return float4(seen.xxx, 1);
    c *= vRot.y > 0 ? vRot.y : 1; c /= 1 + (0.62 + 0.42 * vForce.x) * dot(c, float3(0.3, 0.5, 0.2));                       // the eye adjusts
    return float4(clamp(c, 0, 60) * (1 - vDark), 1);
}
// Cracks in the glass of your screen while the pressure lasts. xy = how far this splinter bends the picture, z = the crack itself
float3 Splinter(float2 uv, float asp)
{
    float2 q = (uv - 0.5) * float2(asp, 1); q += (float2(tVol.SampleLevel(sWrap, float3(q * 2.3, 0.2), 0).r, tVol.SampleLevel(sWrap, float3(q * 2.3, 0.7), 0).r) - 0.5) * 0.16 + (float2(tVol.SampleLevel(sWrap, float3(q * 9, 0.4), 0).r, tVol.SampleLevel(sWrap, float3(q * 9, 0.9), 0).r) - 0.5) * 0.022; q *= float2(4.1, 5.3); float2 id = floor(q), who2 = 0; float best = 9, next = 9; float2 who = 0, to = 0, to2 = 0;
    [unroll] for (int k = 0; k < 9; k++) { float2 g = id + float2(k % 3 - 1, k / 3 - 1), c = g + 0.12 + 0.76 * float2(Hash(g + 2.7), Hash(g + 8.1)) - q; float d = dot(c, c); if (d < best) { next = best; to2 = to; who2 = who; best = d; to = c; who = g; } else if (d < next) { next = d; to2 = c; who2 = g; } }
    float2 rim = min(uv, 1 - uv) * float2(asp, 1); float far = min(rim.x, rim.y) + 0.10 * Hash(who + 4.4), on = smoothstep(far - 0.02, far + 0.06, vForce.y * 0.30), edge = step(0.42, Hash(who + who2 + 0.7)) * (0.35 + 0.65 * Hash(who * who2 + 1.9));
    float e = dot(0.5 * (to + to2), normalize(to2 - to)); return float3((float2(Hash(who + 1.1), Hash(who + 6.6)) - 0.5) * 0.0035 * on, on * edge * exp(-abs(e) / 0.0045));
}
float4 PSDiveShow(VSOut i) : SV_Target      // t0 = traced view with mips
{
    if (vTest > 0.5) return t0.Load(int3(i.pos.xy, 0));
    float2 at = i.uv; float crack = 0; const float press = vForce.x;
    if (press > 0.002)
    {   // the push of the gas and its light: the glass bows in and shivers, hot air bends the view, and cracks creep in from the edges
        float asp = vScreen.x / vScreen.y; float2 o = at - 0.5; float beat = 0.6 + 0.4 * sin(time * 7.3) * sin(time * 2.9);
        at += o * (dot(o, o) - 0.42) * 0.085 * press * beat;
        float2 n = float2(tVol.SampleLevel(sWrap, float3(at * float2(asp, 1) * 1.5 + float2(-time * 0.55, 0), time * 0.23), 0).r, tVol.SampleLevel(sWrap, float3(at * float2(asp, 1) * 1.5 + float2(-time * 0.55, 0.5), time * 0.23 + 0.5), 0).r) - 0.5; at += n * 0.013 * press;
        if (vForce.y > 0.01) { float3 s = Splinter(i.uv, asp); at += s.xy; crack = s.z; }
    }
    float3 c = t0.SampleLevel(sClamp, at, 0).rgb;
    if (press > 0.002) { float2 o = (at - 0.5) * 0.006 * press; c.r = t0.SampleLevel(sClamp, at + o, 0).r; c.b = t0.SampleLevel(sClamp, at - o, 0).b; }
    float3 glow = 0; [unroll] for (int m = 2; m < 7; m++)
    {
        float2 e = exp2(m) / vScreen;                                    // a soft tent at every size, so the glow has no blocks
        [unroll] for (int k = 0; k < 9; k++) { float2 o = float2(k % 3 - 1, k / 3 - 1); glow += t0.SampleLevel(sClamp, i.uv + o * e * 0.9, m).rgb * (2 - abs(o.x)) * (2 - abs(o.y)) / 16; }
    }
    [unroll] for (int q = -10; q <= 10; q++) glow += max(t0.SampleLevel(sClamp, i.uv + float2(q * 0.0135, 0), 5).rgb - 0.7, 0) * float3(1.0, 0.85, 0.75) * (0.56 * (1 - abs(q) / 11.0));     // streaks of a wide film lens
    float raw = vNest > -2 ? smoothstep(2.4, 3.0, vNest) : vTess.y;             // at the very end it is exactly your screen
    float2 v = i.uv * 2 - 1;
    float3 film = Tonemap((c + glow * 0.035) * 0.95) * (1 - 0.22 * dot(v, v) * 0.5);
    c = lerp(film, c, raw);
    if (press > 0.002)
    {   // the rim of the screen gets hot, and the cracks light up with what is behind them
        float2 rim = min(i.uv, 1 - i.uv) * float2(vScreen.x / vScreen.y, 1); float hot = exp(-min(rim.x, rim.y) * 9) * vForce.y * (0.75 + 0.25 * sin(time * 5.1)); float3 near = t0.SampleLevel(sClamp, i.uv, 5).rgb;
        c += float3(0.95, 0.17, 0.03) * hot * hot * 0.22; c = lerp(c, saturate(near * 1.1 + float3(0.34, 0.20, 0.13) * vForce.y), saturate(crack) * 0.75);
    }
    c += vFlash * vFlash * float3(0.78, 0.88, 1.0) * (0.5 + 1.2 * exp(-dot(v, v) * 1.2));
    c = ToSrgb(c) + (Hash(i.pos.xy + frac(time) * 91) - 0.5) * 0.012 * (1 - raw);
    float bar = vTess.w * 0.5 * (1 - vScreen.x / vScreen.y / 2.39); c *= smoothstep(-0.0008, 0.0008, min(i.uv.y, 1 - i.uv.y) - bar + (bar < 1e-4 ? 1 : 0));
    return float4(saturate(c), 1) * vFade;
}
