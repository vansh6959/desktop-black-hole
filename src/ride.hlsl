// ---- The yank: one unbroken first-person ride. Every world lies further along the same path, and each opens inside the one before,
// so the camera never cuts: it flies through the opening. rgb = light, a = distance (for motion blur), a < 0 = seen through the opening.
// vCos: clock, seconds in this world, z where the next world opens, radius of that opening. vCos2: z where this world began, seed, is the next world, brightness
static const float RT = vCos.x;
float2 Way(float z) { return float2(1.7 * sin(z * 0.043) + 0.8 * sin(z * 0.107 + 1), 1.3 * sin(z * 0.037 + 2) + 0.6 * sin(z * 0.091)) * vSun.w; }
float2x2 Rot2(float a) { float s, c; sincos(a, s, c); return float2x2(c, -s, s, c); }
float R1(float n) { return frac(sin(n * 91.345) * 47453.5453); }
float SBox(float3 p, float3 b) { p = abs(p) - b; return length(max(p, 0)) + min(max(p.x, max(p.y, p.z)), 0); }
float SMin(float a, float b, float k) { float h = saturate(0.5 + 0.5 * (b - a) / k); return lerp(b, a, h) - k * h * (1 - h); }
float Vol(float3 p, float l) { return tVol.SampleLevel(sWrap, p, l).r; }
float3 Hue(float h) { return 0.5 + 0.5 * cos(6.2832 * (h + float3(0, 0.33, 0.67))); }
// The same pattern on every side of a surface
float Coat(float3 p, float3 n, float s, float l) { n = abs(n); n /= n.x + n.y + n.z; return tNoise.SampleLevel(sWrap, p.yz * s, l).r * n.x + tNoise.SampleLevel(sWrap, p.xz * s, l).r * n.y + tNoise.SampleLevel(sWrap, p.xy * s, l).r * n.z; }

// 1: living tissue. 2: crystal. 3: a city on the inside of a cylinder. 4: a sea under giant arches. 5: endless golden halls. 7: the dark place
float RideMap(const int w, float3 p, out float4 m)
{
    m = 0; float2 c = p.xy - Way(p.z); const float free = length(c);
    if (w == 1)
    {
        float3 q = p * 0.62; q.xy = mul(Rot2(p.z * 0.045), q.xy); float a = dot(sin(q), cos(q.yzx)), b = dot(sin(q * 2.7 + 1.3), cos(q.yzx * 2.7)), beat = 0.10 * sin(p.z * 0.5 - RT * 7); float d = (abs(a + b * 0.22) - 0.20 - beat) * 0.62; m.x = a; m.y = b;
        return max(d, 1.25 + 0.25 * sin(p.z * 0.9) - free);
    }
    if (w == 2)
    {
        float cell = 13; float k = floor(p.z / cell + 0.5); float3 q = float3(c, p.z - k * cell); q.xy = mul(Rot2(k * 0.7 + RT * 0.25), q.xy); float s = 1; float orb = 9;
        [unroll] for (int i = 0; i < 6; i++) { q = abs(q) - float3(2.3, 1.7, 2.9) / s; if (q.x < q.y) q.xy = q.yx; if (q.x < q.z) q.xz = q.zx; q.xy = mul(Rot2(0.52 + 0.10 * sin(RT * 0.7)), q.xy); q.yz = mul(Rot2(0.38), q.yz); s *= 1.42; orb = min(orb, length(q) * s * 0.4); }
        m.x = orb; float d = SBox(q, float3(1.5, 0.23, 0.42) / s * 2.2) * 0.80; return max(d, 1.35 - free);
    }
    if (w == 3)
    {   // a whole city on the inside of a drum a hundred units across; you fly low over one side and the rest closes over your head
        float3 q = p - float3(0, 40, 0); const float R = 50; float r = length(q.xy), a = atan2(q.x, -q.y) / 6.2832, up = R - r; float best = up; m = 0;
        [unroll] for (int i = 0; i < 2; i++)
        {
            float n = i ? 72 : 26, g = 6.2832 * R / n; float2 e = float2(a * n, p.z / g), id = floor(e); float h = H2(id + i * 37), k = frac(h * 57.3); float2 f = (e - id - 0.5) * float2(6.2832 * r / n, g); float hh = i ? 1.0 + 3.6 * k * k : 4 + 9 * k + 17 * step(0.80, k) * k; if (abs(id.x + 0.5) < (i ? 2 : 1)) hh = min(hh, i ? 2.2 : 3 + 2 * k); float w1 = g * (i ? 0.36 : 0.27 + 0.07 * h) * min(1, r / R + 0.2);
            float2 b = abs(f); float lv = up / hh, in1 = w1 * (1 - 0.20 * step(0.45, lv) - 0.22 * step(0.72, lv) - 0.22 * step(0.90, lv)); float d = max(max(b.x, b.y) - in1, up - hh); d = max(d, -(max(abs(b.x - in1 * 0.5) - in1 * 0.10, in1 * 0.93 - b.y))); d = min(d, max(max(b.x, b.y) - 0.10, up - hh * 1.28));
            float gap = min(0.5 * 6.2832 * r / n - b.x, 0.5 * g - b.y) + 0.12; d = min(d, gap); if (d < best) { best = d; m = float4(1 + i, h, lv, hh); }
        }
        return max(best * 0.70, 1.2 - free);
    }
    if (w == 4)
    {
        float wave = 0; float2 q = p.xz * 0.35; float a = 0.34; [unroll] for (int i = 0; i < 4; i++) { q = mul(Rot2(0.9), q) * 1.75 + RT * 0.35; wave += a * (1 - abs(sin(q.x + sin(q.y)))); a *= 0.46; } float sea = p.y + 2.6 - wave;
        float cell = 26, k = floor(p.z / cell + 0.5); float3 g = float3(p.x - 0.0, p.y + 5, p.z - k * cell); g.xz = mul(Rot2((R1(k) - 0.5) * 0.7), g.xz); float R = 13 + 7 * R1(k + 3); float2 t = float2(length(g.xy) - R, g.z); float ang = atan2(g.y, g.x), notch = 0.35 * step(0.5, frac(ang * 7)) ; float arch = max(abs(t.x) - 1.5 - notch, abs(t.y) - 1.1 - notch * 0.6); arch -= 0.25 * (Vol(p * 0.06, 0) - 0.5);
        float3 o = float3(abs(p.x) - 15, p.y, frac(p.z / 9 + 0.5) * 9 - 4.5); float tall = 5 + 14 * R1(floor(p.z / 9 + 0.5) + step(0, p.x) * 7); float spire = SBox(o, float3(0.8, tall, 0.8) * float3(1 - 0.5 * saturate(p.y / tall), 1, 1 - 0.5 * saturate(p.y / tall))); arch = min(arch, spire * 0.8);
        m.x = sea < arch ? 1 : 2; m.y = wave; return min(sea * 0.62, arch * 0.85);
    }
    if (w == 5)
    {
        float3 q = float3(c, p.z); float d = 4.2 - max(abs(q.x), abs(q.y)); float s = 0.24; [unroll] for (int i = 0; i < 4; i++) { float3 a = (frac(q * s * 0.5) * 2 - 1); s *= 3; float3 r = abs(1 - 3 * abs(a)); float x = (min(max(r.x, r.y), min(max(r.y, r.z), max(r.z, r.x))) - 1) / s; if (x > d) { d = x; m.x = i + 1; } }
        return max(d, 1.2 - max(abs(c.x), abs(c.y))) * 0.9;
    }
    if (w == 7)
    {
        const float cell = 7.5; float3 q = p + float3(0, 0, 0), id = floor(q / cell), f = q - (id + 0.5) * cell; float h = H2(id.xy + id.z * 3.7); float3 at = (float3(H2(id.yz + 1.3), H2(id.zx + 5.1), h) - 0.5) * 2.6; float d = length(f - at) - (0.9 + 1.5 * h);
        d = SMin(d, length(f.xy) - 0.13 - 0.10 * sin(p.z * 2.2 + RT * 2), 1.5); d = SMin(d, length(f.yz) - 0.11, 1.5); d = SMin(d, length(f.xz) - 0.11, 1.5); d -= 0.10 * sin(p.x * 3.1) * sin(p.y * 3.3 + RT) * sin(p.z * 2.9); m.x = h; return max(d * 0.72, 1.3 - free);
    }
    return 1e3;
}
float3 RideNormal(const int w, float3 p, float e) { float4 m; float2 k = float2(1, -1); return normalize(k.xyy * RideMap(w, p + k.xyy * e, m) + k.yyx * RideMap(w, p + k.yyx * e, m) + k.yxy * RideMap(w, p + k.yxy * e, m) + k.xxx * RideMap(w, p + k.xxx * e, m)); }
float3 RideSky(const int w, float3 d)
{
    float s = saturate(dot(d, normalize(float3(0.35, 0.22, 1)))); if (w == 1) return float3(0.75, 0.13, 0.05) * (0.02 + 0.55 * pow(s, 9)); if (w == 2) return lerp(float3(0.006, 0.012, 0.045), float3(0.85, 0.95, 1.25), pow(s, 22)) + float3(0.02, 0.05, 0.16) * pow(s, 3);
    if (w == 3) { float k = saturate(dot(d, normalize(float3(0.02, 0.17, 1)))); return float3(1.0, 0.58, 0.30) * (0.035 + 0.30 * pow(k, 6) + 1.1 * pow(k, 60) + 6 * smoothstep(0.9975, 0.9985, k)); } if (w == 5) return float3(1.0, 0.55, 0.20) * (0.015 + 0.55 * pow(s, 14)); if (w == 7) return float3(0.006, 0.004, 0.016) + float3(0.10, 0.06, 0.34) * pow(s, 7) * 0.55; return 0;
}
float3 SeaSky(float3 d)
{
    float up = saturate(d.y); const float3 sun = normalize(float3(0.28, 0.10, 1)); float s = saturate(dot(d, sun)); float3 c = lerp(float3(1.05, 0.42, 0.24), float3(0.04, 0.09, 0.26), pow(up, 0.45)) + float3(1.0, 0.55, 0.25) * (0.5 * pow(s, 10) + 5 * smoothstep(0.9988, 0.9992, s));
    float2 q = d.xz / (up + 0.10); float n = Vol(float3(q * 0.16 + RT * 0.01, 0.4), 0) * 0.6 + Vol(float3(q * 0.44, 0.1), 0) * 0.4; c = lerp(c, float3(1.25, 0.50, 0.34) * (0.35 + 0.9 * s), smoothstep(0.48, 0.66, n) * 0.7 * smoothstep(0.0, 0.16, up));
    const float3 P = normalize(float3(-0.62, 0.52, 1)); float along = dot(d, P), miss = sqrt(max(1 - along * along, 0)); const float R = 0.30; if (along > 0) { if (miss < R) { float3 n = normalize(d - P * (along - sqrt(R * R - miss * miss))); float l = saturate(dot(n, normalize(float3(1, 0.1, 0.35)))); float b = Vol(float3(n.x * 0.3, n.y * 2.3 + 0.05 * sin(n.x * 9), 0.3), 0); c = c * 0.55 + lerp(float3(0.75, 0.42, 0.28), float3(0.95, 0.80, 0.66), smoothstep(0.42, 0.58, b)) * l * 0.95 * smoothstep(R, R * 0.985, miss); } const float3 N = normalize(float3(0.25, 0.92, -0.30)); float t = dot(P, N) / dot(d, N); float r = length(d * t - P); if (t > 0 && r > 0.38 && r < 0.72 && !(miss < R && t > along)) c += float3(0.95, 0.78, 0.62) * 0.42 * (0.35 + 0.65 * tNoise.SampleLevel(sWrap, float2(r * 3.1, 0.3), 0).r) * smoothstep(0.38, 0.40, r) * smoothstep(0.72, 0.70, r); }
    return c;
}
float4 Ride(const int w, float2 uv, float2 px)
{
    float2 v = ((uv + vJit.xy / vScreen) * 2 - 1) * float2(vScreen.x / vScreen.y, -1) * vOpen.w; const float3 d = normalize(vFwd.xyz + v.x * vRgt.xyz + v.y * vUpp.xyz), o = vCam.xyz; const float dither = Dither(uv), foot = 2 * vOpen.w / vScreen.y;
    // where this ray leaves for the next world
    float out1 = 1e5; bool gate = false; float rim = 9; if (d.z > 1e-4) { float t = (vCos.z - o.z) / d.z; if (t > 0) { out1 = t; float2 g = (o + d * t).xy - Way(vCos.z); float a = atan2(g.y, g.x), wob = 0.10 * vCos.w * (Vol(float3(cos(a), sin(a), RT * 0.35) * 0.4, 0) - 0.5) * 4; rim = length(g) - vCos.w - wob; gate = rim < 0; } }
    float from = 0; if (vCos2.z > 0.5) from = d.z > 1e-4 ? max((vCos2.x - o.z) / d.z, 0) : 0;
    float3 col = 0; float dist = 400; const float far = min(out1, w == 3 ? 330 : w == 4 ? 240 : 80);
    if (w == 0)
    {   // the throat: light dragged into threads along the walls of bent space
        float2 q = v; float3 p = o; dist = 60; [loop] for (int k = 0; k < 5; k++)
        {
            float R = 1.7 * pow(1.75, k); float2 c = o.xy - Way(o.z); float A = dot(d.xy, d.xy) + 1e-6, B = dot(c, d.xy), C = dot(c, c) - R * R, t = (-B + sqrt(max(B * B - A * C, 0))) / A; float3 h = o + d * t; float2 g = h.xy - Way(o.z + (h.z - o.z) * 0.35); float a = atan2(g.y, g.x) / 6.2832 + h.z * 0.004 * (k & 1 ? 1 : -1); float lod = clamp(log2(t * foot * 40 / R), 0, 6);
            float n = tNoise.SampleLevel(sWrap, float2(a * (3 + k), h.z * 0.0042 + k * 0.3), lod).r, m2 = tNoise.SampleLevel(sWrap, float2(a * (11 + 4 * k), h.z * 0.0021 + 0.5), lod).r; float n3 = tNoise.SampleLevel(sWrap, float2(a * (37 + 9 * k), h.z * 0.0011 + 0.2), lod).r; float e = pow(saturate(n * 1.5 - 0.42), 3) * pow(saturate(m2 * 1.7 - 0.5), 2) * 9 * (0.15 + 2.4 * pow(n3, 4)); if (k == 0) dist = t; col += e * lerp(float3(1.0, 0.45, 0.16), float3(0.35, 0.62, 1.3), saturate(k * 0.27 + 0.25 * sin(a * 12.566 + RT))) * exp(-t * 0.018) * (1.3 - 0.15 * k); }
        col += float3(1.1, 0.95, 0.85) * exp(-length(v - 0) * 5) * 0.8; if (gate) dist = -1;
    }
    else if (w == 8)
    {   // galaxies by the thousand; at the end of time each goes dark in its turn
        col = min(DeepField(float3(o.xy, o.z - vCos2.x) * 0.16 + 3.1, d, foot).rgb * 6, 6) + Heaven(d, foot, 0) * 0.25 * (1 - vCos.y); dist = 26; if (gate) dist = -1;
    }
    else if (w == 9)
    {   // worlds and suns flung past, close enough to touch
        col = Heaven(d, foot, 0) * 1.6; dist = 400; const float3 L = normalize(float3(0.55, 0.30, -0.45)); const float cell = 21; float k0 = floor((o.z - 16) / cell); float best = min(out1, 1e4); float3 halo = 0;
        [loop] for (int k = 7; k >= 0; k--)
        {
            float id = k0 + k, h = R1(id + 0.7), h1 = R1(id + 9.1), h2 = R1(id + 5.5), a = h1 * 6.2832 + id * 2.4; float R = 2.6 + 9.5 * h * h; float z = (id + 0.5) * cell; float3 C = float3(Way(z) + float2(cos(a), sin(a) * 0.75) * (R * 1.22 + 2.2), z); float3 oc = o - C; float b = dot(oc, d), q = dot(oc, oc) - R * R, D = b * b - q; float miss = sqrt(max(dot(oc, oc) - b * b, 0)) / R; bool sun = h2 > 0.78; if (max(-b - R * 2.3, 0) > best) continue; const bool behind = b > 0 && q > 0; if (behind) D = -1;
            float t = -b - sqrt(max(D, 0)); float3 N0 = normalize(float3(h - 0.5, 1.6, h2 - 0.5)); float3 tint = lerp(float3(1.0, 0.62, 0.36), float3(0.40, 0.66, 1.0), h1);
            if (D > 0 && t > 0)
            {
                float3 n = normalize(oc + d * t), sp = n; sp.xz = mul(Rot2(RT * 0.06 + h * 6), sp.xz); float l = clamp(log2(foot * t / R * 128), 0, 6); float edge = smoothstep(0, foot * t * 2.5 / R, 1 - miss), mu = saturate(-dot(n, d)); float3 c;
                if (sun) { float3 q2 = sp * 0.9 + Vol(sp * 0.7 + RT * 0.02, l) * 0.35; float g = Vol(q2 * 1.4, l) * 0.5 + Vol(q2 * 4.7 + RT * 0.03, l + 2) * 0.3 + Vol(q2 * 13, l + 3.5) * 0.2; c = float3(1.0, 0.42, 0.12) * lerp(0.35, 4.2, pow(smoothstep(0.38, 0.62, g), 1.5)) * (0.35 + 0.65 * mu); }
                else
                {
                    float day = saturate(dot(n, L) * 1.15 + 0.04); float3 q2 = sp * 0.55 + h * 3; float w0 = Vol(q2, l) - 0.5; 
                    if (h2 < 0.42) { float y = dot(sp, N0) * 3.0 + w0 * 0.5; float bands = Vol(float3(y * 0.42, h, 0.2) + (Vol(sp * 2.3 + float3(RT * 0.01, 0, 0), l + 1) - 0.5) * 0.10, l * 0.5); float fine1 = Vol(float3(y * 1.9, h1, 0.6) + (Vol(sp * 5, l + 2) - 0.5) * 0.09, l); c = lerp(tint * 0.45, lerp(tint, 1, 0.55), smoothstep(0.36, 0.64, bands * 0.65 + fine1 * 0.35)) * 0.95; }
                    else { float e = Vol(q2 * 1.1, l) * 0.55 + Vol(q2 * 3.1, l + 1.3) * 0.28 + Vol(q2 * 8.3, l + 2.8) * 0.17, e2 = Vol(q2 * 8.3 + L * 0.02, l + 2.8) - Vol(q2 * 8.3, l + 2.8); float land = smoothstep(0.495, 0.510, e); float cl = smoothstep(0.50, 0.62, Vol(sp * 1.3 + 0.4 + (Vol(sp * 3, l + 1) - 0.5) * 0.3, l) * 0.6 + Vol(sp * 5.3, l + 2) * 0.4); float3 ground = lerp(float3(0.20, 0.13, 0.07), float3(0.42, 0.30, 0.20), saturate((e - 0.5) * 9)) * (1 + e2 * 9); c = lerp(float3(0.012, 0.05, 0.12) + 0.9 * pow(saturate(dot(reflect(d, n), L)), 50), ground, land); c = lerp(c, 0.85, cl * 0.85); float3 lights = float3(1.0, 0.62, 0.25) * step(0.86, H2(floor(sp.xy * 90) + floor(sp.z * 90))) * land * (1 - cl) * smoothstep(0.52, 0.60, Vol(sp * 4, 1)); c = c * day * 1.7 + lights * saturate(-dot(n, L) * 6) * 1.2 * saturate(1 - l * 0.3); day = 1; tint = float3(0.3, 0.58, 1.1); }
                    c *= day * (h2 < 0.42 ? 1.9 : 1); c += tint * pow(1 - mu, 3.0) * saturate(dot(n, L) + 0.35) * 1.1;
                }
                col = lerp(col, c, edge); if (edge > 0.5) { dist = t; best = min(best, t); }
            }
            else if (D <= 0 && !behind) { float e = miss - 1; float3 near2 = normalize(oc - d * b); if (sun) col += float3(1.0, 0.40, 0.12) * (0.75 * exp(-e * 5.5) * (0.5 + Vol(float3(near2 * 0.8 + RT * 0.03), 1)) + 0.10 / (e * 8 + 0.4)); else col += tint * exp(-e * 38) * saturate(dot(near2, L) + 0.35) * 0.75; }
            if (h2 < 0.24) { float dn = dot(d, N0); float t2 = -dot(oc, N0) / (abs(dn) < 1e-4 ? 1e-4 : dn); float r = length(oc + d * t2) / R; if (t2 > 0 && t2 < out1 && r > 1.28 && r < 2.25 && !(D > 0 && t > 0 && t2 > t)) { float g = tNoise.SampleLevel(sWrap, float2(r * 1.7, h), 1).r * 0.6 + tNoise.SampleLevel(sWrap, float2(r * 7.3, h1), clamp(log2(foot * t2 / R * 900), 0, 7)).r * 0.4; float al = smoothstep(0.34, 0.62, g) * smoothstep(1.28, 1.34, r) * smoothstep(2.25, 2.1, r); float3 p = oc + d * t2; float sh = dot(p, L); float shade = sh < 0 && length(p - L * sh) < R ? 0.03 : 1; col = lerp(col, lerp(tint, 1, 0.5) * shade * (0.25 + 1.0 * g), al * 0.88); if (al > 0.5) dist = min(dist, t2); } }
        }
        if (gate && best >= out1 * 0.999) dist = -1;
    }
    else if (w == 6)
    {   // straight through a cloud where stars are being born
        float t = from + 0.2 * dither, thick = 0; float3 back = Heaven(d, foot, 0) * 1.4; float3 sum = 0; float seen = 1; dist = 60; const int N = 44; float lim = min(out1, 70); [loop] for (int k = 0; k < N; k++)
        {
            float st = 0.35 + t * 0.045; t += st; if (t > lim || seen < 0.02) break; float3 p = o + d * t; float2 c = p.xy - Way(p.z); float3 q = p * 0.021; float l = log2(max(t * foot * 3, 1)); float n = Vol(q, 0) * 0.55 + Vol(q * 2.7 + 0.3, l) * 0.27 + Vol(q * 7.1 + 0.6, l + 1) * 0.13 + Vol(q * 17 + 0.1, l + 2) * 0.05; float den = saturate((n - 0.505) * 9) * smoothstep(0.8, 5.5, length(c)); if (den <= 0) continue;
            float n2 = Vol(q + normalize(float3(0.4, 0.5, -0.6)) * 0.035, 0) * 0.62 + Vol(q * 2.7 + 0.39, l) * 0.38; float lit = exp(-saturate((n2 - 0.47) * 8) * 2.2); float hue = Vol(q * 0.6 + 0.8, 0); float3 tone = lerp(float3(0.10, 0.34, 0.52), float3(1.0, 0.20, 0.16), smoothstep(0.44, 0.56, hue)); tone = lerp(tone, float3(1.5, 0.80, 0.42), pow(lit, 3) * 0.75); float a = 1 - exp(-den * st * 0.55); sum += tone * (0.012 + 1.7 * lit * lit) * a * seen; seen *= 1 - a; if (dist > 59 && seen < 0.6) dist = t;
        }
        col = sum + back * seen; if (gate && t >= out1 * 0.98) return float4(sum, -1 - (1 - seen));
    }
    else
    {
        float t = from + 0.02, h = 1; float4 m; float glow = 0; [loop] for (int k = 0; k < 110; k++) { h = RideMap(w, o + d * t, m); glow += exp(-abs(h) * 5) * 0.02; if (h < foot * t * 0.7 + 0.0006 || t > far) break; t += h; }
        float3 sky = w == 4 ? SeaSky(d) : RideSky(w, d);
        if (t < far)
        {
            float3 p = o + d * t; float e = max(foot * t * 0.8, 0.002); float3 n = RideNormal(w, p, e); RideMap(w, p, m); float ao = 1; { float4 z; ao = saturate(0.25 + 0.75 * RideMap(w, p + n * 0.35, z) / 0.30) * saturate(0.35 + 0.65 * RideMap(w, p + n * 1.4, z) / 1.1); } if (w == 1 || w == 7 || w == 4 && m.x > 1.5) { float bs = w == 4 ? 0.5 : 0.8, e2 = 0.05 + foot * t, c0 = Coat(p, n, bs, 0) + 0.5 * Coat(p, n, bs * 3.1, 0); float3 gb = float3(Coat(p + float3(e2, 0, 0), n, bs, 0) + 0.5 * Coat(p + float3(e2, 0, 0), n, bs * 3.1, 0), Coat(p + float3(0, e2, 0), n, bs, 0) + 0.5 * Coat(p + float3(0, e2, 0), n, bs * 3.1, 0), Coat(p + float3(0, 0, e2), n, bs, 0) + 0.5 * Coat(p + float3(0, 0, e2), n, bs * 3.1, 0)) - c0; n = normalize(n - (gb - n * dot(gb, n)) / e2 * 0.10 * saturate(1.5 - t * 0.06)); } float fres = pow(1 - saturate(-dot(n, d)), 4); float3 r = reflect(d, n), L = normalize(float3(0.35, 0.5, 0.75)); dist = t; float near1 = exp(-t * 0.12), l0 = clamp(log2(max(foot * t * 30, 1)), 0, 7);
            if (w == 1) { float vein = Coat(p, n, 0.35, l0 * 0.5), fine1 = Coat(p, n, 1.7, l0); float thin = saturate(0.5 + 0.5 * m.y); float pulse = pow(saturate(sin(p.z * 0.35 - RT * 6)), 6); float back1 = saturate(dot(n, normalize(float3(0.2, 0.3, 1))) * 0.7 + 0.3); float net = pow(1 - abs(Coat(p, n, 0.16, 0) * 2 - 1), 9); col = lerp(float3(0.10, 0.008, 0.012), float3(0.42, 0.10, 0.075), vein * vein) * (0.10 + 1.5 * back1) * (0.45 + 1.1 * fine1) * (1 - 0.7 * net) + float3(0.02, 0.05, 0.16) * net * back1 + float3(1.3, 0.28, 0.06) * pow(thin, 3) * (0.25 + 1.6 * pulse) + fres * float3(1.0, 0.45, 0.30) * 0.55 * fine1 + pow(saturate(dot(r, normalize(float3(0.15, 0.35, 1)))), 60) * (0.3 + fine1) * 1.4; col *= ao * ao; }
            else if (w == 2) { float3 ir = Hue(m.x * 0.35 + dot(n, d) * 0.6 + p.z * 0.02); float3 env = RideSky(2, r) + 1.6 * pow(saturate(dot(r, normalize(float3(-0.4, 0.8, 0.45)))), 30); float edge = saturate(1 - m.x * 1.6); float3 key = float3(1.0, 0.72, 0.45) * pow(saturate(dot(n, normalize(float3(-0.5, 0.7, -0.35)))), 2) * 0.35 + float3(0.12, 0.30, 0.75) * saturate(dot(n, normalize(float3(0.6, -0.4, -0.5)))) * 0.30; float etch = Coat(p, n, 0.9, l0); col = env * (0.10 + 0.90 * fres) * lerp(1, ir * 1.7, 0.45) * 1.6 + key * (0.35 + etch) + ir * float3(0.7, 0.9, 1.3) * pow(edge, 5) * 1.1; col *= ao; }
            else if (w == 3)
            {
                float3 q = p - float3(0, 40, 0); float a = atan2(q.x, -q.y) / 6.2832, rr = length(q.xy), up = 50 - rr; float3 inw = float3(-q.xy / rr, 0), side = float3(-inw.y, inw.x, 0); float roof = saturate(dot(n, inw)); float u = abs(n.z) > 0.6 ? a * 314 : p.z; float fl = 0.42; float2 g = float2(u / 0.55, up / fl), id = floor(g), f = abs(frac(g) - 0.5); float far1 = saturate(foot * t * 2.2 - 0.3);
                float room = H2(id + m.y * 71), floorOn = H2(float2(id.y, m.y * 91)); float on = step(floorOn > 0.86 ? 0.25 : 0.80, room); float3 lamp = m.y > 0.35 ? float3(1.0, 0.60, 0.27) : float3(0.62, 0.86, 1.1); float pane = step(f.x, 0.36) * step(f.y, 0.30) * step(roof, 0.5); float win = lerp(pane * on, 0.10 * step(roof, 0.5), far1);
                float grit = Coat(p, n, 0.23, l0 * 0.5) * 0.6 + Coat(p, n, 1.3, l0) * 0.4; const float3 key = normalize(float3(0.25, 0.32, 1)), sun = float3(1.0, 0.58, 0.28); float3 wall = lerp(float3(0.10, 0.105, 0.12), float3(0.21, 0.15, 0.11), m.y) * (0.4 + 1.2 * grit) * (1 - 0.65 * pane * (1 - far1));
                col = wall * (3.4 * sun * saturate(dot(n, key)) + float3(0.10, 0.13, 0.22) * (0.35 + 0.65 * roof) + 0.35 * float3(1.0, 0.55, 0.25) * exp(-up * 0.55)) * ao + pane * (1 - on) * (1 - far1) * RideSky(3, r) * (0.1 + fres) + win * lamp * (0.25 + 1.0 * H2(id + 3.1));
                if (m.x < 0.5) { float2 s2 = float2(a * 26, p.z / 12.083); float2 e2 = abs(frac(s2) - 0.5); float2 c2 = float2(a * 314, p.z); bool along = e2.x > e2.y; float road = step(0.42, max(e2.x, e2.y)), lane = along ? (frac(s2.x) > 0.5 ? 1 : -1) : (frac(s2.y) > 0.5 ? 1 : -1), run = (along ? c2.y : c2.x) * 0.55 + RT * 5 * lane; float car = step(0.62, H1(floor(run) + lane * 7)) * smoothstep(0.42, 0.08, abs(frac(run) - 0.5)); float wet = saturate(Coat(p, inw, 0.3, l0) * 1.6 - 0.5); col = float3(0.025, 0.027, 0.032) * (0.5 + grit) + RideSky(3, r) * wet * 0.35 + road * car * (lane > 0 ? float3(1.0, 0.82, 0.55) : float3(1.0, 0.07, 0.03)) * 2.2 + float3(1.0, 0.55, 0.22) * 0.05 * road; }
            }
            else if (w == 4) { const float3 sun = normalize(float3(0.28, 0.10, 1)); if (m.x < 1.5) { n = normalize(lerp(n, float3(0, 1, 0), saturate(t * 0.012))); r = reflect(d, n); r.y = abs(r.y); fres = 0.03 + 0.97 * pow(1 - saturate(-dot(n, d)), 5); col = lerp(float3(0.006, 0.035, 0.05) + float3(0.03, 0.16, 0.15) * saturate(m.y * 1.1 - 0.15), SeaSky(r), fres) + float3(1.3, 0.75, 0.4) * pow(saturate(dot(r, sun)), 160) * 2 + 0.75 * smoothstep(0.42, 0.60, m.y) * smoothstep(0.45, 0.62, Coat(p, float3(0, 1, 0), 0.6, l0)) * float3(1.0, 0.75, 0.65) * near1; }
                else { float g = Coat(p, n, 0.12, l0 * 0.5), g2 = Coat(p, n, 0.9, l0); float3 st = float3(0.20, 0.15, 0.13) * (0.45 + 0.8 * g) * (0.6 + 0.8 * g2); float glyph = step(0.80, H2(floor(p.xy * 1.4) + floor(p.z * 1.4))) * step(abs(frac(p.y * 1.4) - 0.5), 0.33); col = st * (float3(1.5, 0.70, 0.36) * saturate(dot(n, sun)) * 1.6 + float3(0.16, 0.20, 0.36) * (0.5 + 0.5 * n.y)) * ao + glyph * float3(0.25, 0.85, 1.1) * 0.55 * step(abs(n.y), 0.5) * saturate(1 - t * 0.012); } }
            else if (w == 5) { float g = Coat(p, n, 0.35, l0 * 0.5), g2 = Coat(p, n, 1.9, l0); float3 gold = lerp(float3(0.50, 0.33, 0.18), float3(0.13, 0.10, 0.09), smoothstep(0.35, 0.65, g)); float3 env = RideSky(5, r) + float3(1.2, 0.7, 0.3) * pow(saturate(dot(r, normalize(float3(0.2, 0.7, 0.6)))), 18); float2 lc = frac(p.z / 8.33 + 0.5) - 0.5; float lamp = exp(-abs(lc.x) * 8.33 * 1.1); col = gold * (env * (0.35 + 0.65 * fres) * (0.35 + 0.9 * g2) + 0.015 + 3.2 * lamp * lamp * float3(1.0, 0.66, 0.36)) * ao * ao; if (m.x > 2.5) col += float3(1.0, 0.50, 0.15) * 0.8 * step(0.93, H2(floor(p.zx * 2.2) + floor(p.y * 2.2))); }
            else { float g = Coat(p, n, 0.4, l0 * 0.6), rimd = pow(1 - saturate(-dot(n, d)), 2.2); col = float3(0.012, 0.006, 0.022) * (0.5 + g) + lerp(float3(0.62, 0.10, 0.62), float3(0.10, 0.42, 0.85), saturate(m.x + 0.4 * sin(p.z * 0.2 + RT))) * rimd * (0.35 + 1.2 * smoothstep(0.42, 0.62, g)) * 1.1; col += float3(1.2, 0.30, 0.05) * pow(1 - abs(Coat(p, n, 0.13, 1) * 2 - 1), 40) * smoothstep(0.50, 0.64, Coat(p, n, 0.05, 2)) * 3; col *= ao; }
            float fog = 1 - exp(-pow(t * (w == 3 ? 0.0065 : w == 4 ? 0.011 : 0.040), 1.3)); col = lerp(col, sky, fog); if (w == 1 || w == 7) col += sky * glow * 0.5;
        }
        else { col = sky; dist = w == 4 ? 240 : w == 3 ? 330 : 80; if (gate && t >= out1 * 0.999) dist = -1; }
    }
    // the edge of the opening burns where one space is torn into another
    if (d.z > 0 && out1 < 300 && dist != -1) { bool there = out1 <= dist + 0.5; float e = exp(-abs(rim) * 9 / max(vCos.w, 0.3)); if (there) col += e * float3(1.3, 0.75, 0.40) * 2.0 * saturate(vCos.w); }
    if (dist < 0) { float e = exp(rim * 7 / max(vCos.w, 0.3)); return float4(e * float3(1.3, 0.75, 0.4) * 1.6 * saturate(vCos.w), -1); }
    if (vCos.w <= 0 && gate) dist = 80;
    static const float EV[10] = { 0.62, 0.85, 1.05, 1.0, 0.60, 0.72, 0.70, 1.0, 0.50, 0.50 }; col = min(col, 30) * EV[w]; col = col * (col + 0.02) / (col + 0.14); col = max(lerp(dot(col, float3(0.3, 0.55, 0.15)), col, 0.92), 0);
    return float4(col * vCos2.w, dist);
}
// The second pass fills in what is seen through the opening
float4 RidePass(const int w, VSOut i) { float4 b = 0; if (vCos2.z > 0.5) { b = t1.Load(int3(i.pos.xy, 0)); if (b.a >= 0) return b; } float4 c = Ride(w, i.uv, i.pos.xy); if (vCos2.z > 0.5) { c.rgb = b.rgb + c.rgb * saturate(2 + b.a); c.a = abs(c.a); } return c; }
float4 PSRide0(VSOut i) : SV_Target { return RidePass(0, i); }
float4 PSRide1(VSOut i) : SV_Target { return RidePass(1, i); }
float4 PSRide2(VSOut i) : SV_Target { return RidePass(2, i); }
float4 PSRide3(VSOut i) : SV_Target { return RidePass(3, i); }
float4 PSRide4(VSOut i) : SV_Target { return RidePass(4, i); }
float4 PSRide5(VSOut i) : SV_Target { return RidePass(5, i); }
float4 PSRide6(VSOut i) : SV_Target { return RidePass(6, i); }
float4 PSRide7(VSOut i) : SV_Target { return RidePass(7, i); }
float4 PSRide8(VSOut i) : SV_Target { return RidePass(8, i); }
float4 PSRide9(VSOut i) : SV_Target { return RidePass(9, i); }

// True motion blur: each pixel smears along the way it really moved since the last frame. vHyp[0..3]: the camera one shutter earlier
float4 PSRideBlur(VSOut i) : SV_Target
{
    float asp = vScreen.x / vScreen.y; float2 uv = i.uv, e = uv - 0.5; float r2 = dot(e, e); uv = 0.5 + e * (1 + vForce.w * (r2 - 0.16)); float2 v = (uv * 2 - 1) * float2(asp, -1) * vOpen.w; float dist = abs(t1.SampleLevel(sClamp, uv, 0).a);
    float3 p = vCam.xyz + normalize(vFwd.xyz + v.x * vRgt.xyz + v.y * vUpp.xyz) * dist - vHyp[0].xyz; float z = max(dot(p, vHyp[3].xyz), 0.05); float2 was = float2(dot(p, vHyp[1].xyz) / asp, -dot(p, vHyp[2].xyz)) / z / vHyp[0].w * 0.5 + 0.5; float2 mv = was - uv; float l = length(mv * float2(asp, 1)); mv *= min(1, 0.16 / max(l, 1e-5));
    float3 c = 0; float j = Dither(i.uv) - 0.5; const int N = 18; [loop] for (int k = 0; k < N; k++) { float s = (k + 0.5 + j) / N; float2 q = uv + mv * s; float ca = vForce.z * r2; c.r += t1.SampleLevel(sMirror, q + e * ca, 0).r; c.g += t1.SampleLevel(sMirror, q, 0).g; c.b += t1.SampleLevel(sMirror, q - e * ca, 0).b; }
    return float4(c / N, 1);
}
