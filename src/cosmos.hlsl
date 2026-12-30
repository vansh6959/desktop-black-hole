// ---- The whole universe, seen from outside of it: how it looks, what is inside things, how it grows old and how it ends.
// Every part is one scene with its own camera. The desktop is always in it somewhere, as a light.
float Fb(float3 p, int n, float foot)          // cloud-like noise around 0.5; details smaller than a pixel melt away
{
    float s = 0, a = 1, w = 0; [unroll] for (int o = 0; o < n; o++) { s += a * tVol.SampleLevel(sWrap, p, clamp(log2(foot * 128 + 1e-6), 0, 6)).r; w += a; a *= 0.54; p = p.yzx * 2.07 + float3(0.37, 0.71, 0.13); foot *= 2.07; }
    return s / w;
}
float2 Sphere(float3 o, float3 d, float R) { float b = dot(o, d), c = dot(o, o) - R * R, q = b * b - c; if (q < 0) return float2(1, -1); q = sqrt(q); return float2(-b - q, -b + q); }
float3 CosRay(float2 uv, out float foot) { float2 v = (uv * 2 - 1) * float2(vScreen.x / vScreen.y, -1) * vOpen.w; foot = 2 * vOpen.w / vScreen.y; return normalize(vFwd.xyz + v.x * vRgt.xyz + v.y * vUpp.xyz); }
float3 Heaven(float3 d, float foot, float rush)          // black, with a faint band and thousands of pin-sharp stars
{
    float3 c = pow(abs(FarSky(d, foot, rush)), 1.35) * 0.045, a = abs(d); float2 f = a.x > a.y && a.x > a.z ? d.yz / a.x : a.y > a.z ? d.xz / a.y + 3.3 : d.xy / a.z + 7.7; float band = exp(-pow(dot(d, normalize(float3(0.30, 0.86, 0.41))) * 3.2, 2));
    [unroll] for (int k = 0; k < 3; k++) { float n = 38 * exp2(k * 1.3); float2 q = f * n, id = floor(q); q -= id; float h = Hash(id + 31 * k), size = max(0.02, foot * n * 0.62); float2 at = 0.2 + 0.6 * float2(Hash(id + 17.3), Hash(id + 41.7)), e = (q - at) / size; if (h < 0.10 + 0.5 * band * (k > 0)) c += exp(-dot(e, e)) * (0.10 + 2.6 * pow(frac(h * 173), 7)) * lerp(float3(1, 0.76, 0.56), float3(0.68, 0.82, 1), Hash(id + 77.7)) * exp2(-k * 0.7); }
    return c;
}
float Dither(float2 uv) { return frac(52.9829189 * frac(dot(uv * vScreen, float2(0.06711056, 0.00583715))) + vJit.w * 0.61803); }
float3 Sunlight(float3 d, float3 sun, float R) { float a = length(d - sun), core = smoothstep(R * 1.04, R * 0.96, a); return float3(1.0, 0.94, 0.86) * (core * 38 + 0.0011 / (a * a + 0.0006) + 0.025 * exp(-a * 5)); }

// Looking into something solid: shells of matter that glow by their own heat. r0 > r1 are the inner borders.
float3 Within(float3 o, float3 d, float2 hit, float r0, float r1, float t, bool star, float dither, float foot)
{
    float3 col = 0; float open = 1; const int N = 30; float a = max(hit.x, 0), step = (hit.y - a) / N;
    float2 h0 = Sphere(o, d, r0), h1 = Sphere(o, d, r1); float stop = h1.y > 0 ? h1.x : 1e6;
    [loop] for (int i = 0; i < N; i++)
    {
        float s = a + (i + dither) * step; if (s > stop || open < 0.02) break; float3 p = o + d * s; float r = length(p); float3 n = p / max(r, 1e-3);
        if (r > r0)
        {   // hot rock rising in plumes, cooler sheets sinking between them; in a star, boiling gas
            float3 q = n * 0.55 + float3(0, 0, r * 0.35 - t * (star ? 0.03 : 0.010)); float f = Fb(q, 3, foot * 0.4), vein = pow(saturate(1 - abs(f - 0.5) * (star ? 11 : 14)), 3), deep = saturate((1 - r) / (1 - r0));
            float3 hot = star ? float3(1.0, 0.36, 0.09) * (0.25 + 2.6 * vein) * (0.35 + deep) : lerp(float3(0.42, 0.035, 0.008), float3(1.0, 0.30, 0.05), deep) * (0.10 + 2.3 * vein * (0.3 + deep));
            col += open * hot * step * (star ? 1.5 : 1.7); open *= exp(-step * (star ? 0.9 : 1.1 + 1.4 * (1 - vein)));
        }
        else
        {   // the liquid metal, or the zone where light needs a hundred thousand years to get out
            float3 q = float3(Turn(n.xz, t * 0.10 + r * 3), n.y).xzy * float3(0.6, 1.5, 0.6) + r; float f = Fb(q, 3, foot * 0.4), deep = saturate((r0 - r) / (r0 - r1));
            float3 hot = star ? lerp(float3(1.0, 0.52, 0.16), float3(1.0, 0.86, 0.62), deep) * (0.5 + 1.6 * smoothstep(0.42, 0.62, f)) * (0.5 + 2.5 * deep * deep) : lerp(float3(1.0, 0.33, 0.05), float3(1.0, 0.74, 0.30), deep) * (0.25 + 3.4 * pow(smoothstep(0.38, 0.66, f), 2));
            col += open * hot * step * 2.0; open *= exp(-step * (star ? 1.3 : 2.4));
        }
    }
    if (h1.y > 0)
    {
        float3 n = normalize(o + d * h1.x); float mu = saturate(-dot(n, d)), f = Fb(n * 0.9 + t * 0.012, 4, foot);
        col += open * (star ? float3(0.90, 0.95, 1.0) * (4.5 + 5 * smoothstep(0.4, 0.62, f)) * (0.5 + 0.5 * mu) : float3(1.0, 0.86, 0.60) * (1.3 + 1.6 * smoothstep(0.40, 0.62, f)) * (0.35 + 0.65 * mu));
    }
    [unroll] for (int k = 0; k < 2; k++) { float2 h = k ? h1 : h0; if (h.y > 0) { float c = abs(dot(normalize(o + d * h.x), d)); col += (k ? 0.5 : 0.20) * float3(1.0, 0.66, 0.36) * pow(1 - c, 5) * (star ? 2.5 : 1.4); } }
    return col;
}

// ---- A world like ours. The camera is given from the spot where your screen stands, so it stays exact from a few steps away to far out in space.
float Ground(float3 n, float2 near, float foot) { float3 w = float3(Fb(n * 0.31 + 0.2, 2, foot), Fb(n * 0.31 + 0.7, 2, foot), 0.5) - 0.5; return Fb(n * 0.36 + w * 0.55 + 0.33, 7, foot * 0.36) - 0.498 + 0.034 * exp(-dot(near, near) * 9); }
float Clouds(float3 n, float t, float foot) { float3 w = float3(Fb(n * 0.5 + 0.1, 3, foot), Fb(n * 0.5 + 0.6, 3, foot), Fb(n * 0.5 + 0.9, 3, foot)) - 0.5; float f = Fb(n * float3(0.75, 1.15, 0.75) + w * 1.0 + float3(t * 0.0012, 0, 0), 6, foot * 0.8); return smoothstep(0.525, 0.64, f + 0.05 * (Fb(n * 0.23, 2, foot) - 0.5)); }
float3 Towns(float2 q, float pop, float foot)      // street lamps from orbit: towns made of blocks, and the roads between them
{
    float3 c = 0; float f = 90;
    [unroll] for (int k = 0; k < 5; k++, f *= 3.1)
    {
        float2 part = floor(q * f * 0.045 + k * 3.1); float2 g = Turn(q, Hash(part) * 1.57) * f + k * 7.31, id = floor(g); g -= id; float h = Hash(id + 3.7 * k), size = max(0.045, foot * f * 0.75), busy = tVol.SampleLevel(sWrap, float3(q * f * 0.05, 0.13 * k), 0).r;
        float lit = step(1 - saturate(pop * smoothstep(0.36, 0.62, busy) * 1.5), h); float2 at = float2(Hash(id + 11.3), Hash(id + 23.9)) * 0.8 + 0.1; if (frac(h * 7) < 0.8) { if (frac(h * 29) < 0.5) at.x = 0.12; else at.y = 0.12; } float d = length(g - at) / size;       // most lamps stand along a street
        c += lit * exp(-d * d) * min(1, 0.0032 / (size * size)) * (0.35 + 3.0 * pow(frac(h * 71), 3)) * lerp(float3(1.0, 0.52, 0.19), float3(1.0, 0.88, 0.70), step(0.82, frac(h * 37))) * smoothstep(0.9, 0.3, foot * f) * 2.2;
        float2 s = min(g, 1 - g); float w = max(0.02, foot * f * 0.7); c += float3(1.0, 0.50, 0.18) * (exp(-s.x * s.x / (w * w)) + exp(-s.y * s.y / (w * w))) * 0.02 / w * 0.055 * saturate(pop * 1.6 - 0.35) * smoothstep(0.40, 0.60, busy) * smoothstep(0.9, 0.3, foot * f);
    }
    float road = 0; [unroll] for (int j = 0; j < 3; j++) { float s = j == 0 ? 1.3 : j == 1 ? 5.5 : 19, w = tVol.SampleLevel(sWrap, float3(q * s, 0.3 + j * 0.4), max(log2(foot * s * 128), 0)).r; road += pow(saturate(1 - abs(w - 0.5) * 55 / (1 + foot * s * 160)), 3) * (0.62 - 0.12 * j); }
    return c + road * pop * float3(1.0, 0.55, 0.22) * 0.40;
}
float4 PSCosWorld(VSOut i) : SV_Target
{
    float foot; float3 d = CosRay(i.uv + vJit.xy / vScreen, foot), P = float3(0, 0, 1), o = vCam.xyz, sun = vSun.xyz, col = 0; const float t = vCos.x, glass = vCos.z, dither = Dither(i.uv);
    float b = dot(P + o, d), c = 2 * o.z + dot(o, o), q = b * b - c; bool hit = q > 0 && b < 0; float T = hit ? c / (-b + sqrt(q)) : 1e6;
    if (!hit) { col = Heaven(d, foot, 0) * (0.55 + 0.45 * saturate(o.z * 4)) + Sunlight(d, sun, 0.010); }
    else
    {
        float3 x = o + d * T, n = normalize(P + x); float mu = dot(n, sun), size = foot * T / max(-dot(n, d), 0.12), view = saturate(-dot(n, d));
        float h = Ground(n, x.xy, size), e = max(size * 1.2, 0.0028); float3 a = normalize(cross(n, float3(0, 1, 0.13))), g = cross(n, a);
        float r0 = Fb(n * 3.1, 5, size * 3), hx = Fb(normalize(n + a * e) * 3.1, 5, size * 3) - r0, hy = Fb(normalize(n + g * e) * 3.1, 5, size * 3) - r0;
        float land = smoothstep(-0.002, 0.002 + size * 0.2, h), high = saturate(h * 6.5); float3 m = normalize(n - (a * hx + g * hy) / e * 0.026 * land * (0.35 + 1.6 * high)); float mum = dot(m, sun);
        float lat = abs(n.y), wet = Fb(n * 0.62 + 0.4, 4, size), snow = smoothstep(0.86, 0.95, lat + 0.25 * high + 0.3 * (wet - 0.5)) + smoothstep(0.62, 0.85, high + 0.25 * lat);
        float3 soil = lerp(float3(0.21, 0.135, 0.070), float3(0.030, 0.055, 0.016), smoothstep(0.47, 0.54, wet + 0.09 * (0.3 - abs(lat - 0.32)))); soil = lerp(soil, float3(0.20, 0.17, 0.14), smoothstep(0.35, 0.7, high)); soil *= 0.75 + 0.9 * (Fb(n * 6, 4, size * 6) - 0.25);
        float3 sea = lerp(float3(0.006, 0.020, 0.045), float3(0.02, 0.10, 0.11), exp(h * 90)); float3 base = lerp(lerp(sea, soil, land), 0.78, saturate(snow) * lerp(0.8, 1, land));
        float3 through = exp(-float3(0.07, 0.19, 0.46) / (max(mu, 0) + 0.055)); float day = smoothstep(-0.02, 0.10, mu);
        float cl = Clouds(n, t, size), cs = Clouds(normalize(n + (sun - n * mu) * 0.006), t, size);
        float3 light = through * 1.75 * day; col = base * light * saturate(lerp(mu, mum, land)) * (1 - 0.75 * cs) + base * float3(0.05, 0.08, 0.14) * day * 0.25;
        float3 hv = normalize(sun - d); float rough = lerp(90, 260, saturate(size * 200)); col += light * (1 - land) * (1 - cl) * pow(saturate(dot(n, hv)), 180) * (0.25 + 0.75 * pow(1 - view, 3)) * 2.4;      // the sun in the sea
        float thick = 0.65 + 0.35 * Fb(n * 9 + 0.3, 3, size * 9); col = lerp(col, light * (0.10 + 0.85 * saturate(mu + 0.10)) * thick + float3(0.004, 0.006, 0.010), cl * 0.93);
        float night = smoothstep(0.06, -0.10, mu);
        if (night > 0)
        {   // where people live: by the coast, in the lowlands
            float pop = saturate((Fb(n * 1.7 + 0.2, 4, size) - 0.47) * 8) * land * smoothstep(0.6, 0.15, high) * (1 - saturate(snow)); pop = max(pop, saturate(1.15 - length(x.xy) * 16) * land); float2 flat = x.xy / (1 + max(n.z, 0) - 0.5 * saturate(-n.z));
            col += Towns(flat, pop, size) * night * (1 - 0.86 * cl) * 0.75 + float3(1.0, 0.55, 0.22) * pop * cl * night * 0.018;
        }
        // your screen
        float s = vCos2.x; float2 at = float2(x.x / (s * vScreen.x / vScreen.y), -x.y / s) * 0.5 + 0.5; float2 rim = min(at, 1 - at); float px = foot * T / s;
        float cover = smoothstep(-px * 0.5, px * 0.5, min(rim.x, rim.y)); col = lerp(col, t0.SampleLevel(sClamp, saturate(at), max(log2(px * vScreen.y * 0.5), 0)).rgb * 1.05, cover * step(0, n.z));
        col += Tonemap(t0.SampleLevel(sClamp, 0.5, 8).rgb + 0.015) * exp(-length(max(-rim, 0)) * 3.4) * 0.22 * (1 - cover) * step(length(x.xy), s * 40);       // its light on the roofs around it
        if (glass > 0.001)
        {
            float2 in2 = float2(T, T + 2 * abs(dot(P + x, d))); float3 inner = Within(P + o, d, in2, 0.55, 0.20, t, false, dither, foot * T); float fres = pow(1 - view, 4); float keep = lerp(1, saturate(0.10 + 0.9 * fres), glass);
            // the hole in the ground opens as a wave from the middle of the view
            col = col * keep + inner * (1 - keep) + float3(0.55, 0.75, 1.0) * fres * glass * 0.20 * (0.4 + day);
        }
    }
    // the air: light scattered once on the way to you, bent red where it has come a long way
    { float2 sh = Sphere(P + o, d, 1.032); float from = max(sh.x, 0), to = hit ? T : sh.y;
      if (to > from)
      {
          const int N = 14; const float H = 0.0062; const float3 beta = float3(0.075, 0.175, 0.42); float step = (to - from) / N; float3 od = 0, sum = 0; float mus = dot(d, sun), ray = 0.75 * (1 + mus * mus), mie = 0.10 * (1 - 0.60) / pow(1.62 - 1.6 * mus * 0.985, 1.5);
          float mid = clamp(-b, from, to);           // most of the air is where the ray is lowest, so sample there most densely
          [loop] for (int k = 0; k < N; k++)
          {
              float u = (k + dither) / N, s, w; if (!hit) { float z = u * 2 - 1, L = z < 0 ? mid - from : to - mid; s = mid + z * abs(z) * L; w = 2 * abs(z) * L * 2 / N; } else { s = to - (to - from) * (1 - u) * (1 - u); w = 2 * (1 - u) * (to - from) / N; }
              float3 p = P + o + d * s; float r = length(p), hh = max(2 * o.z + dot(o, o) + 2 * s * b + s * s, 0) / (r + 1), den = exp(-hh / H) / H * w, m1 = dot(p, sun) / r, dip = -sqrt(saturate(1 - 1 / (r * r)));
              float lit = smoothstep(dip - 0.035, dip + 0.06, m1); od += beta * den; float3 trans = exp(-od - beta * exp(-hh / H) / (max(m1 - dip, 0) + 0.045)); sum += trans * lit * den * (beta * ray + 0.05 * mie * 3);
          }
          col = col * exp(-od * (1 - 0.7 * glass)) + sum * 0.72 * (1 - 0.5 * glass) + float3(0.02, 0.05, 0.02) * saturate(dot(od, 0.33)) * 0.06;
      } }
    // from far away it is only a point of light, but it never goes out
    float3 to1 = normalize(-o); float ang = length(d - to1), far1 = saturate(length(o) * 3 - 0.10); if (dot(to1, P) < 0) col += float3(0.80, 0.90, 1.0) * far1 * (exp(-ang * ang / (foot * foot * 5)) * 3.5 + 0.000020 / (ang * ang + 0.00004) + exp(-abs(d.y - to1.y) * 900) * exp(-abs(dot(d - to1, vRgt.xyz)) * 26) * 0.35) * vCos2.y;
    return float4(max(col * vCos.w, 0), 1);
}

// ---- A giant with rings, passed on the way out.
float RingAt(float r, float foot) { float n = Fb(float3(r * 1.7, 0.21, 0.4), 3, foot * 1.7) * 0.5 + tVol.SampleLevel(sWrap, float3(r * 9.1, 0.6, 0.1), max(log2(foot * 1160), 0)).r * 0.32 + tVol.SampleLevel(sWrap, float3(r * 31, 0.1, 0.8), max(log2(foot * 3960), 0)).r * 0.18; return smoothstep(1.24, 1.30, r) * smoothstep(2.32, 2.27, r) * (0.10 + 0.90 * smoothstep(0.40, 0.58, n)) * (1 - 0.94 * smoothstep(0.035, 0.015, abs(r - 1.985))) * lerp(0.25, 1, smoothstep(1.45, 1.56, r)); }
float4 PSCosGiant(VSOut i) : SV_Target
{
    float foot; float3 d = CosRay(i.uv + vJit.xy / vScreen, foot), o = vCam.xyz, sun = vSun.xyz, col; float t = vCos.x; float2 h = Sphere(o, d, 1); bool hit = h.y > 0 && h.x > 0; col = hit ? 0 : Heaven(d, foot, 0) + Sunlight(d, sun, 0.0045);
    float T = hit ? h.x : 1e6;
    [unroll] for (int k = 0; k < 2; k++)          // two moons
    {
        float3 at = k ? float3(-3.1, 0.18, 2.4) : float3(2.55, -0.10, -1.5); float R = k ? 0.050 : 0.085; float2 m = Sphere(o - at, d, R); if (m.y < 0 || m.x < 0 || m.x > T) continue; T = m.x; hit = false;
        float3 n = normalize(o + d * T - at); float sz = foot * T / R, f = Fb(n * 0.8 + k, 6, sz), e = 0.02; float3 g = float3(Fb((n + float3(e, 0, 0)) * 0.8 + k, 6, sz), Fb((n + float3(0, e, 0)) * 0.8 + k, 6, sz), Fb((n + float3(0, 0, e)) * 0.8 + k, 6, sz)) - f;
        col = (k ? float3(0.62, 0.55, 0.46) : float3(0.42, 0.42, 0.43)) * (0.35 + 1.3 * smoothstep(0.35, 0.65, f)) * saturate(dot(normalize(n - g / e * 0.35), sun)) * 2.6;
    }
    if (hit)
    {
        float3 n = normalize(o + d * T); float mu = dot(n, sun), size = foot * T / max(-dot(n, d), 0.1), lat = n.y; float3 p = n; p.xz = Turn(p.xz, t * 0.020 + 0.05 * sin(lat * 23));
        float3 w = float3(Fb(p * float3(1, 3.4, 1) + 0.1, 5, size * 2), Fb(p * float3(1, 3.4, 1) + 0.6, 5, size * 2), 0.5) - 0.5; float turb = Fb(p * float3(1.5, 6, 1.5) + w * 1.3, 6, size * 3);
        float y = lat + w.x * 0.085 * (0.4 + abs(sin(lat * 19))), bands = Fb(float3(0.3, y * 1.15, 0.7), 4, size), fine = Fb(float3(0.8, y * 6.0 + w.y * 0.3, 0.2), 3, size * 6);
        float3 c = lerp(float3(0.52, 0.30, 0.17), float3(0.90, 0.80, 0.64), smoothstep(0.40, 0.60, bands)); c = lerp(c, float3(0.74, 0.47, 0.27), smoothstep(0.50, 0.66, fine) * 0.55); c *= 0.62 + 0.85 * smoothstep(0.30, 0.70, turb);
        float2 st = float2(atan2(p.z, p.x) + 1.1, lat + 0.36) * float2(1.0, 2.2); float sr = length(st); if (sr < 0.36) { float2 sp = Turn(st, 5 * exp(-sr * 9) + t * 0.05); float f = Fb(float3(sp * 2.0, 0.2), 5, size * 3); c = lerp(c, lerp(float3(0.66, 0.24, 0.12), float3(0.94, 0.74, 0.55), smoothstep(0.38, 0.62, f)), smoothstep(0.36, 0.20, sr)); }
        c = lerp(c, float3(0.42, 0.50, 0.56), smoothstep(0.72, 0.98, abs(lat)));
        float s = sun.y != 0 ? -n.y / sun.y : -1; float3 rp = n + sun * s; float shade = s > 0 ? exp(-2.6 * RingAt(length(rp.xz), size)) : 1; float edge = saturate(-dot(n, d));
        col = pow(c, 1.35) * (smoothstep(-0.05, 0.25, mu) * saturate(mu + 0.06)) * shade * 2.7 * lerp(0.55, 1, edge) + float3(1.0, 0.72, 0.45) * pow(1 - edge, 4) * smoothstep(-0.15, 0.35, mu) * 0.6;
        col += c * float3(0.9, 0.75, 0.55) * 0.05 * saturate(-n.y * sign(sun.y) + 0.3) * saturate(0.6 - mu);                 // light from the rings on its night side
    }
    float s1 = -o.y / d.y; if (s1 > 0 && s1 < T)
    {
        float3 x = o + d * s1; float r = length(x.xz), size = foot * s1 / max(abs(d.y), 0.05), a = RingAt(r, size * 0.6); float along = dot(x, sun), off = length(x - sun * along), dark = along < 0 ? smoothstep(0.985, 1.02, off) : 1;
        float grit = 0.85 + 0.3 * Hash(floor(float2(r * 900, atan2(x.z, x.x) * 700))) * saturate(1 - size * 900); float back = pow(saturate(dot(d, sun)), 8), same = sun.y * -d.y > 0 ? 1 : 0.45;
        float3 c = lerp(float3(0.74, 0.60, 0.45), float3(0.93, 0.87, 0.78), saturate(Fb(float3(r * 2.3, 0.7, 0.2), 3, size) * 2 - 0.5)) * grit * dark * (0.75 * same + 2.6 * back); a = saturate(a * (0.45 + 0.4 / max(abs(d.y), 0.12) * 0.35)); col = lerp(col, c, a);
    }
    return float4(col * vCos.w, 1);
}

// ---- A star: boiling skin, spots, loops of gas, corona; and, when you look through it, the fire in the middle.
float4 PSCosStar(VSOut i) : SV_Target
{
    float foot; float3 d = CosRay(i.uv + vJit.xy / vScreen, foot), o = vCam.xyz, col = 0; const float t = vCos.x, glass = vCos.z, temp = vCos2.x, lum = vCos2.y, dither = Dither(i.uv); float2 h = Sphere(o, d, 1); bool hit = h.y > 0 && h.x > 0; const float cool = saturate((4200 - temp) / 1800);
    float3 hot = Glow(temp); float near = -dot(o, d); float miss = length(o + d * near), e = max(miss - 1, 0);
    if (hit)
    {
        float3 n = normalize(o + d * h.x); float mu = saturate(-dot(n, d)), size = foot * h.x / max(mu, 0.15); float3 p = n; p.xz = Turn(p.xz, t * 0.03);
        float3 w = float3(Fb(p * 1.1 + t * 0.004, 3, size), Fb(p * 1.1 + 0.4 - t * 0.004, 3, size), Fb(p * 1.1 + 0.8, 3, size)) - 0.5;
        float grain = Fb(p * 8.5 + w * 1.2 + t * 0.016, 4, size * 8.5), cells = smoothstep(0.36, 0.62, grain), lane = pow(saturate(1 - abs(grain - 0.47) * 13), 2), broad = Fb(p * 0.7 + w * 0.5 + 0.2, 4, size);
        float belt = exp(-pow((abs(p.y) - 0.30) * 5, 2)), spot = smoothstep(0.575, 0.625, Fb(p * 1.35 + 0.55 + w * 0.12, 3, size) + 0.045 * belt), umbra = smoothstep(0.62, 0.66, Fb(p * 1.35 + 0.55 + w * 0.12, 3, size) + 0.045 * belt), thread = Fb(p * float3(9, 9, 9) + w * 4, 3, size * 9);
        float active = pow(smoothstep(0.50, 0.74, Fb(p * 1.35 + 0.55 + w * 0.5, 5, size) + 0.03 * belt), 2) * (1 - spot);
        float limb = lerp(0.24, 1, pow(mu, 0.62)); float power = (0.35 + 1.15 * cells) * (1 - 0.45 * lane) * (0.90 + 0.2 * broad); power *= lerp(1, 0.40 + 0.5 * smoothstep(0.35, 0.65, thread), spot); power *= lerp(1, 0.22, umbra); power += active * (0.15 + 0.9 * smoothstep(0.45, 0.6, thread));
        col = Glow(temp * (0.80 + 0.25 * cells - 0.20 * spot - 0.12 * umbra) * lerp(0.80, 1, mu)) * power * limb * 0.80 * lum;
        if (glass > 0.001) { float3 inner = Within(o, d, h, 0.70, 0.25, t, true, dither, foot * h.x); float fres = pow(1 - mu, 3), keep = lerp(1, saturate(0.05 + 0.8 * fres), glass); col = col * keep + inner * (1 - keep) * 0.24; }
        col = lerp(col, col * 0.0 + Glow(1500) * (0.05 + 0.6 * lane + 0.5 * smoothstep(0.52, 0.68, broad)) * limb * lum * 3, cool * smoothstep(0.35, 0.0, lum));      // a crust forms on a dead one
    }
    else col = Heaven(d, foot, 0) * vCos2.z;
    // loops of gas along the magnetic field, and the thin corona streaming away
    float2 s2 = Sphere(o, d, 1.75); if (s2.y > 0 && lum > 0.01)
    {
        const int N = 22; float a = max(s2.x, 0), b = hit ? h.x : s2.y, step = (b - a) / N; float3 sum = 0;
        [loop] for (int k = 0; k < N; k++)
        {
            float3 p = o + d * (a + (k + dither) * step); float r = length(p), z = r - 1; float3 n = p / r; n.xz = Turn(n.xz, t * 0.03); if (z < 0) continue;
            float f = tVol.SampleLevel(sWrap, n * 1.35 + float3(0, 0, z * 0.25), 0).r, g = tVol.SampleLevel(sWrap, n * 0.55 + z * 0.6 + 0.3 + t * 0.002, 0).r; float arch = pow(saturate(1 - abs(g - 0.5) * 16), 3) * smoothstep(0.50, 0.62, tVol.SampleLevel(sWrap, n * 0.45 + 0.15, 0).r + 0.02);
            float ray = pow(saturate(tVol.SampleLevel(sWrap, n * 0.95 + float3(0.2, z * 0.10 - t * 0.006, 0), 0).r * 2.0 - 0.55), 2);
            sum += step * (Glow(min(temp, 4200)) * float3(1.2, 0.75, 0.6) * arch * (0.4 + 1.6 * f) * exp(-z * 7.5) * 11 + hot * (0.12 + 0.9 * ray) * exp(-z * 4.2) * 0.9) * smoothstep(0.75, 0.35, z);
        }
        col += sum * lum * (1 - 0.85 * glass);
    }
    if (!hit) col += hot * lum * (1 - 0.85 * glass) * smoothstep(1.75, 1.2, miss) * (0.42 * exp(-e * 9) + 0.10 * exp(-e * 1.6)); col += hot * lum * 0.05 * exp(-abs(dot(d - normalize(-o), vUpp.xyz)) * 150) * exp(-abs(dot(d - normalize(-o), vRgt.xyz)) * 2.2);
    return float4(col * vCos.w, 1);
}

// ---- A galaxy: a hundred billion stars, too many to draw one by one, so their light is gathered along each line of sight.
struct Matter { float3 glow; float dust; };
Matter Spiral(float3 p, float foot, float seed, float arms, float gasLeft, float old, float near)
{
    Matter m; m.glow = 0; m.dust = 0; float r = length(p.xz), R = length(p * float3(1, 1.7, 1)); 
    m.glow = float3(1.0, 0.74, 0.46) * (5.2 * exp(-R * 17) + 0.75 * exp(-R * 7.5)); if (r > 1.15) return m; const float fall = exp(-r * 3.3) * smoothstep(1.12, 0.75, r), wide = exp(-abs(p.y) / 0.045); if (abs(p.y) > 0.075) { m.glow += lerp(float3(1.0, 0.78, 0.56), float3(1.0, 0.62, 0.38), old) * fall * wide * 0.65; return m; }      // no gas up here
   
    float a = atan2(p.z, p.x), wind = 3.9 * log(max(r, 0.03)), ph = a * 2 - wind * 2.05 + seed; float3 q = float3(Turn(p.xz, -1.5 * log(max(r, 0.05))), p.y * 2.2).xzy;
    float n = Fb(q * 1.6 + seed, 3, foot * 1.6), n2 = Fb(p * float3(5.5, 4, 5.5) + seed * 1.7 + n, 3, foot * 5.5), wob = (n - 0.5) * 5.0;
    float arm = pow(0.5 + 0.5 * cos(ph + wob * 0.55), 2.2) * smoothstep(0.07, 0.20, r), lane = pow(0.5 + 0.5 * cos(ph + 0.75 + wob * 0.65), 5) * smoothstep(0.08, 0.2, r); arm = lerp(0.35, arm, arms);
    float thin = exp(-abs(p.y) / 0.020); float clump = smoothstep(0.42, 0.66, n2);
    m.glow += lerp(float3(1.0, 0.78, 0.56), float3(1.0, 0.62, 0.38), old) * fall * wide * 0.85 * (0.55 + 0.45 * arm);
    m.glow += float3(0.42, 0.62, 1.0) * fall * thin * arm * (0.12 + 2.6 * clump * clump) * 11.0 * gasLeft * (1 - old);
    float nest = smoothstep(0.585, 0.66, n2) * smoothstep(0.50, 0.58, n) * arm; m.glow += float3(1.0, 0.22, 0.30) * nest * thin * 60 * fall * gasLeft * (1 - old);         // where stars are being born
    float veil = pow(saturate(1 - abs(n2 - 0.50) * 6.5), 2) * 0.8 + 0.5 * smoothstep(0.48, 0.62, n); m.dust = exp(-abs(p.y) / 0.010) * fall * (lane * 1.5 + 0.30) * veil * 230 * gasLeft;
    return m;
}
float4 PSCosGalaxy(VSOut i) : SV_Target
{
    float foot; float2 uv = i.uv + vJit.xy / vScreen; float3 d = CosRay(uv, foot), o = vCam.xyz, col = 0; const float glass = vCos.z, age = vCos.y, t = vCos.x; const bool two = vCos2.x > 0.5; float dither = Dither(i.uv);
    float3 open = 1; const int N = two ? 20 : 30;
    [loop] for (int g = 0; g < (two ? 2 : 1); g++)
    {   // each galaxy lies flat in its own frame
        float3 O = o, D = d; float tear = 0; if (two) { float3 c = float3(vHoles[g].xy, vHoles[g].z); O -= c; float w = vHoles[g].w; O.yz = Turn(O.yz, w); D.yz = Turn(D.yz, w); O.xy = Turn(O.xy, w * 0.6); D.xy = Turn(D.xy, w * 0.6); tear = vCos2.y; }
        float2 s = Sphere(O, D, 1.25); if (s.y < 0) continue; float a = max(s.x, 0), b = s.y, flat = 0.17 + 0.3 * tear; if (abs(D.y) > 1e-4) { float x0 = (-flat - O.y) / D.y, x1 = (flat - O.y) / D.y; a = max(a, min(x0, x1)); b = min(b, max(x0, x1)); } if (b <= a) continue;
        float mid = abs(D.y) > 1e-3 ? clamp(-O.y / D.y, a, b) : 0.5 * (a + b);
        [loop] for (int k = 0; k < N; k++)
        {   // most steps where the ray crosses the thin disk
            float u = (k + dither) / N * 2 - 1, L = u < 0 ? mid - a : b - mid, x = mid + u * abs(u) * L, w = 4 * abs(u) * L / N + 1e-5; float3 p = O + D * x; if (abs(p.y) > 0.17 + 0.3 * tear) continue; float soft = smoothstep(0.17 + 0.3 * tear, 0.07 + 0.2 * tear, abs(p.y)) * smoothstep(1.24, 0.92, length(p));
            if (two) { float r = length(p.xz); p.y -= tear * 0.22 * r * sin(atan2(p.z, p.x) + g * 2 + r * 2); p.xz *= 1 - tear * 0.42 * saturate(r - 0.18) * (0.5 + 0.5 * cos(atan2(p.z, p.x) + g * 2.4 - 1.2)); }
            Matter m = Spiral(p, foot * x, g * 2.6 + vCos2.z, (1 - 0.8 * age) * (1 - 0.5 * tear), saturate(1 - age * 1.15) * (1 + 0.5 * tear), age, 0); float3 tau = m.dust * (1 - 0.93 * glass) * float3(0.60, 0.92, 1.30) * w; float3 glow = m.glow;
            if (glass > 0) glow = lerp(glow, glow * float3(0.35, 0.55, 0.9) * 0.16, glass); if (age > 0) glow *= lerp(1, float3(0.62, 0.20, 0.07), age);
            col += open * glow * w * 1.55 * soft; open *= exp(-tau);
        }
        // single stars, close enough to be told apart
        [unroll] for (int l = 0; l < 3; l++)
        {
            float x = ((l - 1) * 0.011 - O.y) / D.y; if (x < 0) continue; float3 p = O + D * x; float r = length(p.xz); if (r > 1.05) continue; float f = l == 1 ? 70 : 110; [unroll] for (int z = 0; z < 2; z++, f *= 3.1)
            { float2 q = p.xz * f + l * 9.1, id = floor(q); q -= id; float h = Hash(id + l * 5 + z * 13), size = max(0.03, foot * x / max(abs(D.y), 0.2) * f * 0.8), e = length(q - 0.2 - 0.6 * float2(Hash(id + 3.3), Hash(id + 8.8))) / size;
              if (h < 0.75 * exp(-r * 1.6)) col += open * exp(-e * e) * min(1, 0.0030 / (size * size)) * (0.4 + 5 * pow(frac(h * 91), 5)) * lerp(float3(0.60, 0.76, 1.0), float3(1.0, 0.66, 0.38), saturate(step(0.5, frac(h * 17)) + age)) * (0.55 + 2.4 * glass) * (1 - 0.7 * age); }
        }
        if (glass > 0.01 || two) { float3 c = normalize(-O); float e = length(D - c) * length(O); col *= lerp(1, smoothstep(0.010, 0.013, e), glass); col += float3(1.0, 0.62, 0.30) * glass * (0.9 * exp(-pow((e - 0.0155) * 420, 2)) + 0.0006 / (e * e + 0.0004)) * float(e > 0.011); }      // what sits in the middle of every one of them
    }
    col += open * Heaven(d, foot, 0) * lerp(0.35, 0.05, age) * vCos2.w;
    return float4(col * vCos.w, 1);
}

// ---- Between the galaxies. Every cell of space may hold one; they gather along the threads of the web.
float4 DeepField(float3 o, float3 d, float foot)
{
    float3 col = 0; const float age = vCos.y; d.xz = Turn(d.xz, 0.63); o.xz = Turn(o.xz, 0.63); d.yz = Turn(d.yz, 0.52); o.yz = Turn(o.yz, 0.52); float3 id = floor(o), inv = 1 / (abs(d) + 1e-5), side = (d > 0 ? 1 - frac(o) : frac(o)) * inv; float t = 0;
    [loop] for (int k = 0; k < 46; k++)
    {
        float h = Hash(id.xy + id.z * 17.31), web = tVol.SampleLevel(sWrap, id * 0.043 + 0.11, 0).r;
        if (h < saturate((web - 0.435) * 2.6) && t < 34)
        {
            float3 a = float3(Hash(id.yz + id.x * 5.7), Hash(id.zx + id.y * 9.1), Hash(id.xy + id.z * 3.3)); float3 c = id + 0.25 + 0.5 * a; float R = 0.12 + 0.24 * pow(frac(h * 31), 2), kind = frac(h * 57); float3 n = normalize(float3(a.y - 0.5, a.z - 0.5, a.x - 0.5) + 0.01), oc = o - c; float along = -dot(oc, d), miss = length(oc + d * along), soft = foot * max(along, 0.1); float dim = exp(-along * 0.060) * saturate(along * 3);
            float3 red = lerp(1, float3(1.0, 0.62, 0.42), saturate(along * 0.030)); float life = smoothstep(0, 0.12, frac(h * 13) * 1.05 + 0.02 - age);            // each has its own time to go dark
            if (miss < R * 2.4 && along > 0 && life > 0)
            {
                float core = exp(-miss / (R * 0.10 + soft)) * R * 0.10 / (R * 0.10 + soft) * 1.6; float3 warm = float3(1.0, 0.76, 0.52), c1 = warm * core;
                if (kind < 0.26) { float e = length(oc + d * along - n * dot(oc + d * along, n) * 0.35); c1 += warm * exp(-e / (R * 0.30)) * 0.55; }
                else
                {
                    float q = dot(d, n), s = -dot(oc, n) / (abs(q) < 0.06 ? (q < 0 ? -0.06 : 0.06) : q); float3 p = oc + d * s, u = normalize(cross(n, float3(0.31, 0.9, 0.2))), v = cross(n, u); float2 z = float2(dot(p, u), dot(p, v)) / R; float r = length(z);
                    if (r < 1.25) { float ph = atan2(z.y, z.x) * (kind > 0.85 ? 3 : 2) - (2.6 + 3 * a.x) * log(max(r, 0.04)) * 1.5 + a.y * 6, lod = max(log2(soft / R * 128), 0); float2 zz = Turn(z, -1.4 * log(max(r, 0.05))); float f = tVol.SampleLevel(sWrap, float3(zz * 0.8, a.x), lod).r * 0.6 + tVol.SampleLevel(sWrap, float3(z * 2.3, a.y), lod + 1.2).r * 0.4;
                        float arm = pow(0.5 + 0.5 * cos(ph + (f - 0.5) * 5), 2), fall = exp(-r * 3.0) * smoothstep(1.25, 0.7, r), dust = smoothstep(0.50, 0.62, f) * pow(0.5 + 0.5 * cos(ph + 0.9), 3); c1 += (lerp(float3(0.46, 0.64, 1.0), warm, saturate(1 - r * 1.8 + age * 2)) * fall * (0.18 + 1.5 * arm * smoothstep(0.30, 0.62, f)) * 1.7 + float3(1.0, 0.25, 0.33) * smoothstep(0.60, 0.70, f) * arm * fall * 1.8) * (1 - 0.65 * dust) * min(1 / max(abs(q), 0.18), 3) * 0.6; }
                }
                col += c1 * dim * red * life * lerp(1, float3(0.9, 0.34, 0.14), age);
            }
        }
        float3 pick = side.x < side.y && side.x < side.z ? float3(1, 0, 0) : side.y < side.z ? float3(0, 1, 0) : float3(0, 0, 1); float nt = dot(side, pick); 
        { float3 p = o + d * (0.5 * (t + nt)); float f = tVol.SampleLevel(sWrap, p * 0.043 + 0.11, 0).r, g = tVol.SampleLevel(sWrap, p * 0.071 + 0.52, 0).r; float line1 = exp(-(pow((f - 0.52) * 15, 2) + pow((g - 0.5) * 13, 2))); col += float3(0.24, 0.32, 0.60) * line1 * (nt - t) * 0.022 * exp(-t * 0.045) * (1 - age); }
        t = nt; id += pick * sign(d); side += pick * inv;
    }
    float2 e = d.xy / max(abs(d.z), 0.2) * 210; float2 q = floor(e); float h = Hash(q); e = e - q - 0.5; col += step(h, 0.05) * exp(-dot(e, e) * 14 / max(1, foot * 210)) * float3(1.0, 0.66, 0.46) * 0.10 * frac(h * 991) * (1 - age);
    return float4(col, 1);
}

Texture3D<float4> tWeb : register(t11);        // threads, knots and walls between giant empty bubbles (made in cosmos.h)
// ---- All of it at once: threads of galaxies, held by gravity, in a sphere as far as light has ever come.
float4 PSCosWeb(VSOut i) : SV_Target
{
    float foot; float3 d = CosRay(i.uv + vJit.xy / vScreen, foot), o = vCam.xyz, col = 0; const float age = vCos.y, t = vCos.x; float2 s = Sphere(o, d, 1); 
    if (s.y > 0)
    {
        const int N = 72; float a = max(s.x, 0), step = (s.y - a) / N, dither = Dither(i.uv); float open = 1;
        [loop] for (int k = 0; k < N; k++)
        {
            float x = a + (k + dither) * step; float3 p = o + d * x; p.xz = Turn(p.xz, t * 0.02); float r = length(p), lod = max(log2(foot * x * 128 * 1.3), 0); float3 w = float3(tVol.SampleLevel(sWrap, p * 1.3 + 0.2, 1).r, tVol.SampleLevel(sWrap, p * 1.3 + 0.5, 1).r, tVol.SampleLevel(sWrap, p * 1.3 + 0.8, 1).r) - 0.5; float3 q = p * 0.66 + w * 0.075; float3 b = tWeb.SampleLevel(sWrap, q, lod).rgb;
            float grain = tVol.SampleLevel(sWrap, q * 7.3, lod + 3).r, dots = smoothstep(0.50, 0.72, grain), thread = b.x * (0.25 + 1.9 * dots), knot = b.y * b.y;
            float edge = smoothstep(1.0, 0.90, r); float die = smoothstep(0, 0.25, Vol(p * 1.7 + 0.4) * 1.6 - 0.30 + 0.25 - age * 1.25);
            float3 tone = lerp(float3(0.32, 0.46, 1.0), float3(1.0, 0.66, 0.40), saturate(b.x * 0.7 + knot * 1.5)); tone = lerp(tone, float3(0.95, 0.20, 0.05), saturate(age * 1.5));
            col += (tone * (thread * 1.05 + b.z * 0.010 * (0.4 + 1.2 * grain)) + lerp(float3(1.0, 0.82, 0.62), float3(1.0, 0.22, 0.05), saturate(age * 1.3)) * knot * 4.0) * saturate(x * 2.5) * 0.8 * edge * die * step * 3.0;
        }
        float rim = 1 - abs(dot(normalize(o + d * s.x), d)); if (s.x > 0) col += float3(0.45, 0.40, 0.55) * pow(rim, 7) * 0.05 * (1 - age);          // the oldest light there is, on its surface
    }
    float along = -dot(o, d), miss = length(o + d * along); if (s.y < 0 && along > 0) col += float3(0.20, 0.24, 0.45) * exp(-(miss - 1) * 9) * 0.02 * (1 - age);
    float3 y = normalize(-o + vCos2.xyz), e = d - y; float ang = length(e); col += float3(0.80, 0.90, 1.0) * vCos2.w * (exp(-ang * ang / (foot * foot * 5)) * 3 + 0.00002 / (ang * ang + 0.00005));      // you are here
    return float4(col * vCos.w, 1);
}

// ---- The last things there are. Nothing shines any more; black holes only show by how they bend what little light is left.
// Light around a hole that does not spin, traced step by step; in units of its shadow's horizon.
float3 AroundHole(float2 e, float R, float lean, float tip, float clock, float px, float fire, out float3 away, out float gone)
{
    const float far1 = 40; float2 q = Turn(e, lean) / R * 2.598; float s, c; sincos(tip, s, c);
    float3 x = float3(q.x, q.y, -far1), v = float3(0, 0, 1); x.yz = float2(x.y * c - x.z * s, x.y * s + x.z * c); v.yz = float2(v.y * c - v.z * s, v.y * s + v.z * c);
    float3 h = cross(x, v), col = 0; const float h2 = dot(h, h); float open = 1; gone = 0; x += v * (far1 - 11);
    [loop] for (int k = 0; k < 90; k++)
    {
        float r = length(x); if (r < 1.02) { gone = 1; break; } if (r > 11.5 && dot(x, v) > 0) break; float dt = clamp(0.16 * (r - 0.75), 0.03, 1.1); float3 a = x; v -= x * (1.5 * h2 / pow(r, 5)) * dt; x += v * dt;
        if (a.y * x.y < 0)
        {   // through the disk: what is left of it, thin and torn, still sliding round
            float3 p = lerp(a, x, a.y / (a.y - x.y)); float rr = length(p.xz); if (rr < 2.6 || rr > 10.5) continue; float w = 2.2 * pow(rr, -1.5), ang = atan2(p.z, p.x) - clock * w; float2 u = float2(cos(ang), sin(ang)); const float foot = px / R * 2.6;
            float silk = tVol.SampleLevel(sWrap, float3(rr * 0.83, u * 0.05), max(log2(foot * 106), 0)).r * 0.55 + tVol.SampleLevel(sWrap, float3(rr * 3.1, u * 0.10 + 0.4), max(log2(foot * 400), 0)).r * 0.45, torn = Fb(float3(rr * 0.16, u * 0.32), 4, foot * 0.2);
            float den = smoothstep(2.6, 3.3, rr) * smoothstep(10.5, 5.0, rr) * smoothstep(0.36, 0.60, silk) * lerp(1, smoothstep(0.42, 0.60, torn), 0.8), shift = 1 / (1 + 0.42 * pow(rr, -0.5) * dot(normalize(float3(-p.z, 0, p.x)), -normalize(v)) * -1.6); float T = 5200 * pow(3 / rr, 0.75) * shift * (0.45 + 0.55 * fire);
            col += open * Glow(T) * den * 3.4 * pow(3 / rr, 1.6) * pow(shift, 3) * fire; open *= 1 - 0.75 * den;
        }
    }
    v = normalize(v); v.yz = float2(v.y * c + v.z * s, -v.y * s + v.z * c); v.xy = Turn(v.xy, -lean); away = v; gone = 1 - (1 - gone) * open; return col;
}
float4 PSCosEnd(VSOut i) : SV_Target
{
    float2 v = ((i.uv + vJit.xy / vScreen) * 2 - 1) * float2(vScreen.x / vScreen.y, -1); float2 u = v; float shut = 1, px = 2 / vScreen.y; float3 add = 0, d; int nearest = -1; float best = 11.0 / 2.598;
    [unroll] for (int k = 0; k < 6; k++)
    {
        float R = vHoles[k].z; float2 e = v - vHoles[k].xy; float r = length(e); if (R > 1e-4 && r / R < best) { best = r / R; nearest = k; }
        float fl = abs(vHoles[k].w); if (fl > 0.001) add += float3(0.72, 0.84, 1.0) * fl * (0.0045 / (r * r + 0.0006) + 0.8 * exp(-r * 9) + exp(-abs(e.y) * 260) * exp(-abs(e.x) * 2.4) * 1.4);
    }
    [unroll] for (int m = 0; m < 6; m++) { float R = vHoles[m].z; float2 e = v - vHoles[m].xy; if (m != nearest) u -= e * (R * R * 0.77) / max(dot(e, e), R * R); }          // the others bend it a little too
    d = normalize(float3(u * vOpen.w, 1));
    if (nearest >= 0)
    {
        float3 h; [unroll] for (int m = 0; m < 6; m++) if (m == nearest) h = vHoles[m].xyz; float3 away; float gone; const bool last = nearest == 5; float edge = smoothstep(11.0 / 2.598, 8.0 / 2.598, best);
        add += AroundHole(v - h.xy, h.z, last ? 0.16 : nearest * 1.3 - 1.9, last ? 0.13 : 0.10 + 0.11 * nearest, vCos.x * 0.8 + nearest * 9, px, vCos2.x, away, gone) * edge; shut = 1 - gone * lerp(edge, 1, step(best, 1.1));
        d = normalize(lerp(d, normalize(float3(u * vOpen.w, 1) + float3(away.xy / max(abs(away.z), 0.2) * sign(away.z + 1e-4), 0)), edge)); if (away.z < 0) d.z = -d.z;
    }
    float3 sky = Heaven(d, 2 * vOpen.w / vScreen.y, 0) * 1.6; sky = dot(sky, float3(0.3, 0.5, 0.2)) * float3(1.0, 0.26, 0.08) * vCos2.y;
    return float4((sky * shut + add) * vCos.w, 1);
}

// ---- After everything: one light, which is now. It was always there.
float4 PSCosDeep(VSOut i) : SV_Target { float foot; float3 d = CosRay(i.uv + vJit.xy / vScreen, foot); return DeepField(vCam.xyz, d, foot) * float4(vCos.www, 1); }
float4 PSCosNow(VSOut i) : SV_Target
{
    float2 v = (i.uv * 2 - 1) / max(vCos2.x, 1e-5), px = 2 / vScreen / max(vCos2.x, 1e-5), at = float2(v.x, v.y) * 0.5 + 0.5, a = smoothstep(-px * 0.5, px * 0.5, 1 - abs(v)); float lod = clamp(log2(1 / max(vCos2.x, 1e-5)), 0, 9);
    float3 mean = t0.SampleLevel(sClamp, 0.5, 9).rgb, c = t0.SampleLevel(sClamp, saturate(at), lod).rgb * a.x * a.y * vCos.w; float2 e = (i.uv * 2 - 1) * float2(vScreen.x / vScreen.y, 1); float2 out1 = max(abs(e) - vCos2.x * float2(vScreen.x / vScreen.y, 1), 0); float r = length(out1);
    c += (Tonemap(mean * 2 + 0.05)) * (1 - a.x * a.y) * vCos2.y * (0.00006 / (r * r + 0.0001) + 0.10 * exp(-r * 5) * vCos2.x);
    return float4(lerp(c, t0.SampleLevel(sClamp, i.uv, 0).rgb, vTess.y), 1);
}
