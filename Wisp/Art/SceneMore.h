// More places. Same rules as SceneCore.h: q runs -0.5...0.5 across with y growing up, H is half the height.
#ifndef SCENE_MORE_H
#define SCENE_MORE_H

static inline float ridged(float2 p, int n) {
    float v = 0, a = 0.5;
    for (int i = 0; i < n; i++) { float k = 1.0 - abs(noise2(p) * 2.0 - 1.0); v += a * k * k; p = p * 2.07 + float2(3.1, 5.7); a *= 0.48; }
    return v;
}

/// 7. Snowy mountains over a still lake.
static inline float peakLine(float x, float k) {
    float s = x * (1.30 + 0.30 * k) + k * 5.3 + 0.7;
    return 0.62 * ridged(float2(s, k * 3.0), 5) - 0.20 - 0.035 * k;
}
static inline float3 peaksAbove(float2 q, float H, float t, float2 tilt, float lake, thread const WorldColors &w) {
    float h = q.y / H;
    float3 c = mix(w.low.rgb, w.mid.rgb, smoothstep(-0.45, 0.25, h));
    c = mix(c, w.top.rgb, smoothstep(0.10, 1.05, h));
    float2 g = q * float2(46.0, 46.0); float star = hash21(floor(g));
    c += w.sun.rgb * smoothstep(0.985, 1.0, star) * smoothstep(0.32, 0.02, length(fract(g) - 0.5)) * smoothstep(0.35, 1.0, h) * (0.5 + 0.5 * sin(t * 0.9 + star * 900.0)) * w.stars;
    float disc = length(q - float2(0.0, H * 0.30));
    c = mix(c, w.sun.rgb, smoothstep(0.236, 0.232, disc) * 0.92); c += w.sun.rgb * 0.17 * exp(-max(disc - 0.23, 0.0) * 5.5);
    float veil = fbm2(float2(q.x * 1.6 - t * 0.008, q.y * 5.0), 4);
    c = mix(c, w.lit.rgb, 0.26 * smoothstep(0.45, 0.85, veil) * smoothstep(1.0, 0.2, h));
    for (int i = 0; i < 4; i++) {
        float k = i, near_ = k / 3.0, x = q.x + tilt.x * 0.014 * k;
        float amp = 0.74 - 0.13 * k, y = lake + H * (0.30 - 0.155 * k) + amp * peakLine(x, k), d = y - q.y;
        if (d < -0.02) continue;
        float2 p = float2(x * (4.6 + k) + d * 1.4 + k * 9.0, q.y * (5.2 + k));
        float a = ridged(p, 5), b = ridged(p + float2(0.11, 0.07), 5);
        float lit = saturate(0.50 + (a - b) * 5.0);
        float snow = smoothstep(0.02, -0.10, d - 0.26 + 0.05 * k - (a - 0.45) * 0.42);          // bare rock lower down
        float3 rock = mix(w.shade.rgb, w.mid.rgb, 0.22 * lit), white = mix(mix(w.shade.rgb, w.mid.rgb, 0.62), w.lit.rgb, lit);
        float3 tone = mix(rock, white, snow);
        tone += w.sun.rgb * 0.18 * lit * snow * exp(-disc * 2.2);
        float haze = (1.0 - near_) * 0.58 + 0.42 * smoothstep(0.24, 0.0, q.y - lake) * (1.0 - 0.45 * near_);
        tone = mix(tone, mix(w.low.rgb, w.mid.rgb, 0.35), saturate(haze));
        c = mix(c, tone, smoothstep(-0.0016, 0.0016, d));
    }
    float mist = fbm2(float2(q.x * 2.1 + t * 0.012, q.y * 9.0), 4);
    return mix(c, mix(w.low.rgb, w.lit.rgb, 0.35), smoothstep(0.30, 0.80, mist) * 0.60 * smoothstep(0.20, 0.0, q.y - lake));
}
static inline float3 scenePeaks(float2 q, float H, float t, float2 tilt, thread const WorldColors &w) {
    float lake = -0.46 * H;
    if (q.y >= lake) return peaksAbove(q, H, t, tilt, lake, w);
    float d = lake - q.y;
    float wave = (noise2(float2(q.x * 5.0 + t * 0.10, d * (70.0 - 60.0 * saturate(d * 1.6)) - t * 0.35)) - 0.5) + 0.5 * (noise2(float2(q.x * 13.0 - t * 0.16, d * 44.0 + t * 0.3)) - 0.5);
    float3 c = peaksAbove(float2(q.x + wave * 0.018 * (0.4 + d * 3.0), lake + d * 1.04 + wave * 0.030 * (0.3 + d * 3.5)), H, t, tilt, lake, w);
    c = mix(c, w.shade.rgb, 0.24 + 0.52 * smoothstep(0.0, 0.62, d));
    c += w.sun.rgb * smoothstep(0.20, 0.55, wave) * 0.34 * exp(-abs(q.x) * 5.0) * smoothstep(0.0, 0.06, d);
    return c + w.lit.rgb * 0.22 * exp(-d * 190.0);
}

/// 8. Above a planet, with a ringed one far off.
static inline float3 sceneOrbit(float2 q, float H, float t, float2 tilt, thread const WorldColors &w) {
    float2 s = q - tilt * 0.010;
    float neb = fbm2(s * 1.9 + float2(2.0, 1.0) + 0.6 * fbm2(s * 2.4, 3), 5), neb2 = fbm2(s * 2.6 + 9.0, 5);
    float3 c = mix(w.top.rgb, w.mid.rgb, smoothstep(0.42, 0.95, neb) * 0.85);
    c = mix(c, w.magic.rgb, smoothstep(0.50, 0.95, neb2) * 0.42 * smoothstep(0.30, 0.75, neb));
    for (int l = 0; l < 3; l++) {
        float k = l, sc = 16.0 + 15.0 * k; float2 g = s * sc + k * 7.0, id = floor(g), r = hash22(id + k * 3.0);
        float on = step(0.80 - 0.05 * k, r.x), size = (0.05 + 0.10 * r.y * r.y);
        float d = length(fract(g) - 0.25 - 0.5 * r);
        c += mix(w.sun.rgb, w.lit.rgb, r.y) * on * (smoothstep(size, size * 0.2, d) + 0.22 * exp(-d * 13.0) * r.y) * (0.65 + 0.35 * sin(t * (0.6 + r.x) + r.y * 40.0));
    }
    // The ringed one.
    float2 a = float2(0.30, H * 0.70) - tilt * 0.016, p = turn(q - a, 0.42); float R = 0.072, r = length(p);
    float2 e = float2(p.x, p.y / 0.26); float er = length(e) / R;
    float band = smoothstep(1.38, 1.44, er) * smoothstep(2.28, 2.20, er) * (0.55 + 0.45 * sin(er * 24.0)) * (1.0 - 0.8 * smoothstep(0.03, 0.0, abs(er - 1.86)));
    float3 ringed = mix(w.lit.rgb, w.sun.rgb, 0.4);
    if (p.y > 0.0) c = mix(c, ringed, band * 0.62);
    if (r < R * 1.06) {
        float3 n = float3(p.x / R, p.y / R, sqrt(max(1.0 - r * r / (R * R), 0.0)));
        float light = saturate(dot(n, normalize(float3(-0.62, 0.45, 0.62))));
        float3 body = mix(w.magic.rgb, w.sun.rgb, 0.40 + 0.35 * sin(n.y * 11.0 + noise2(float2(n.x * 3.0, n.y * 9.0)) * 1.6)) * (0.12 + 1.0 * light);
        c = mix(c, body, smoothstep(R * 1.012, R * 0.988, r));
    }
    if (p.y <= 0.0) c = mix(c, ringed, band * 0.80);
    // The near one fills the bottom of the view.
    float2 o = float2(0.10, -H * 1.0 - 0.64) + tilt * 0.010; float P = 1.02; float2 v = q - o; float d = length(v);
    float edge = d - P; float2 dir = v / d; float sunside = saturate(0.52 + 0.75 * dot(dir, normalize(float2(-0.55, 0.85))));
    c += w.low.rgb * (exp(-max(edge, 0.0) * 16.0) * 0.55 + exp(-max(edge, 0.0) * 70.0) * 0.70) * sunside;
    if (edge < 0.004) {
        float z = sqrt(max(P * P - d * d, 0.0)); float3 n = float3(v.x, v.y, z) / P;
        float2 m = float2(atan2(n.x, n.z) * 2.4 + t * 0.010, n.y * 5.0);
        float land = fbm2(m * 2.2 + 3.0, 6), cloud = fbm2(m * 3.4 + float2(t * 0.012, 0) + 1.6 * fbm2(m * 1.7 + 5.0, 3), 6);
        float3 ground = mix(mix(w.shade.rgb, w.mid.rgb, 0.65), mix(w.mid.rgb, w.magic.rgb, 0.55), smoothstep(0.50, 0.58, land));
        float light = saturate(0.10 + 1.15 * dot(n, normalize(float3(-0.42, 0.72, 0.40))));
        float3 body = mix(ground, w.lit.rgb, smoothstep(0.46, 0.78, cloud) * 0.88) * (0.10 + light);
        body += w.low.rgb * pow(1.0 - n.z, 3.2) * 0.95 * sunside;
        c = mix(c, body, smoothstep(0.0016, -0.0016, edge));
    }
    return c;
}

/// 9. Long grass at dusk, with fireflies.
static inline float3 sceneMeadow(float2 q, float H, float t, float2 tilt, thread const WorldColors &w) {
    float h = q.y / H;
    float3 c = mix(w.low.rgb, w.mid.rgb, smoothstep(-0.35, 0.30, h));
    c = mix(c, w.top.rgb, smoothstep(0.10, 1.0, h));
    float cl = fbm2(float2(q.x * 1.5 + t * 0.006, q.y * 5.5 + 3.0), 5);
    c = mix(c, w.lit.rgb, smoothstep(0.48, 0.86, cl) * 0.50 * smoothstep(1.0, 0.0, abs(h - 0.10)));
    float2 g = q * 40.0; float st = hash21(floor(g));
    c += w.sun.rgb * smoothstep(0.985, 1.0, st) * smoothstep(0.30, 0.04, length(fract(g) - 0.5)) * smoothstep(0.35, 0.95, h) * 0.8;
    float disc = length(q - float2(0.0, H * 0.28));
    c = mix(c, w.sun.rgb, smoothstep(0.235, 0.231, disc) * 0.88); c += w.sun.rgb * 0.15 * exp(-max(disc - 0.23, 0.0) * 6.0);
    for (int i = 0; i < 6; i++) {
        float k = i, near_ = k / 5.0, x = q.x + tilt.x * 0.014 * k;
        float base = H * (-0.24 - 0.125 * k) + (0.075 - 0.006 * k) * sin(x * (3.0 + 0.5 * k) + k * 2.3) + 0.03 * sin(x * 7.0 + k);
        float3 tone = mix(mix(w.low.rgb, w.shade.rgb, 0.42 + 0.10 * k), w.shade.rgb * (1.0 - 0.45 * near_), near_);
        float dens = 74.0 - 8.5 * k, a = smoothstep(0.004, -0.004, q.y - base), tip = 0;
        for (int j = 0; j < 2; j++) {                                              // blades, two rows deep
            float cell = floor(x * dens + j * 0.5);
            for (int m = -1; m <= 1; m++) {
                float id = cell + m, r = hash21(float2(id, k * 5.0 + j)), r2 = hash21(float2(id, k * 5.0 + j + 40.0));
                float tall = (0.045 + 0.018 * k) * (0.45 + 0.95 * r) * (r2 > 0.93 ? 1.65 : 1.0), u = (q.y - base + 0.012) / tall;
                if (u < 0.0 || u > 1.0) continue;
                float wind = 0.55 * sin(t * 0.9 + x * 4.0 + k * 0.7) + 0.45 * sin(t * 1.7 + id * 0.35);
                float bx = (id + 0.5 - j * 0.5 + (r2 - 0.5) * 0.8) / dens + ((r - 0.5) * 0.030 + 0.012 * wind * (0.5 + 0.12 * k)) * u * u * (1.0 + 0.2 * k);
                float wide = (0.36 / dens) * (1.0 - u * 0.92) + (r2 > 0.93 ? 0.0042 * smoothstep(0.62, 0.75, u) * smoothstep(1.0, 0.9, u) : 0.0);
                float hit = smoothstep(0.0011, -0.0011, abs(x - bx) - wide);
                a = max(a, hit); tip = max(tip, hit * u);
            }
        }
        tone = mix(tone, mix(w.low.rgb, w.sun.rgb, 0.4), tip * (0.40 - 0.05 * k));
        c = mix(c, tone, a);
        c = mix(c, mix(w.low.rgb, w.mid.rgb, 0.4), 0.10 * (1.0 - near_) * a);
    }
    for (int i = 0; i < 26; i++) {
        float k = i, r = hash21(float2(k, 3.0)), r2 = hash21(float2(k, 9.0)), z = 0.5 + r2;
        float2 o = float2((hash21(float2(k, 1.0)) - 0.5) * 1.05 + 0.045 * sin(t * (0.23 + 0.2 * r) + k), H * (-0.82 + 0.86 * r) + 0.035 * sin(t * (0.31 + 0.2 * r2) + k * 2.0));
        float d = length(q - o) / z, on = pow(0.5 + 0.5 * sin(t * (0.7 + 0.6 * r) + k * 5.0), 2.0);
        c += w.magic.rgb * on * (smoothstep(0.0042, 0.0015, d) + 0.36 * exp(-d * 95.0) + 0.10 * exp(-d * 26.0));
    }
    return c;
}

/// 10. Snow falling on pines.
static inline float pine(float2 p, float seed) {                                    // p.y 0 at the foot, 1 at the top. Below zero is inside.
    if (p.y < 0.0 || p.y > 1.02) return 1.0;
    float tier = p.y * 7.0 + 0.3 * seed, f = fract(tier), step_ = floor(tier);
    float wide = 0.255 * (1.0 - p.y) * (0.62 + 0.55 * (1.0 - f)) + 0.006;
    wide += 0.018 * (noise2(float2(p.x * 34.0 + seed * 9.0, tier * 5.0)) - 0.5) + 0.012 * (hash21(float2(step_, seed + (p.x > 0.0 ? 3.0 : 0.0))) - 0.5);
    return abs(p.x) - wide;
}
static inline float3 sceneSnow(float2 q, float H, float t, float2 tilt, thread const WorldColors &w) {
    float h = q.y / H;
    float3 c = mix(w.low.rgb, w.mid.rgb, smoothstep(-0.40, 0.35, h));
    c = mix(c, w.top.rgb, smoothstep(0.20, 1.05, h));
    float glow = length((q - float2(0.0, H * 0.24)) * float2(1.0, 0.85));
    c += w.sun.rgb * 0.30 * exp(-glow * 4.2);
    float disc = length(q - float2(0.0, H * 0.30));
    c = mix(c, w.sun.rgb, smoothstep(0.222, 0.214, disc) * 0.72);
    for (int i = 0; i < 5; i++) {
        float k = i, near_ = k / 4.0, x = q.x + tilt.x * 0.016 * k;
        float ground = H * (-0.16 - 0.165 * k) + 0.040 * sin(x * (3.4 - 0.2 * k) + k * 1.9) + 0.016 * sin(x * 8.0 + k * 3.0);
        float dens = 7.6 - 1.10 * k, tall = 0.30 + 0.105 * k;
        float3 far_ = mix(w.low.rgb, w.mid.rgb, 0.45);
        for (int j = 0; j < 2; j++) {
            float cell = floor(x * dens + j * 0.5);
            for (int m = -1; m <= 1; m++) {
                float id = cell + m, r = hash21(float2(id, k * 7.0 + j)), bx = (id + 0.5 - j * 0.5 + (r - 0.5) * 0.7) / dens;
                if (near_ > 0.3 && abs(bx) < 0.12 + 0.09 * k) continue;                // a clearing in the middle
                if (r < 0.16) continue;
                float gy = H * (-0.16 - 0.165 * k) + 0.040 * sin(bx * (3.4 - 0.2 * k) + k * 1.9) + 0.016 * sin(bx * 8.0 + k * 3.0);
                float size = tall * (0.62 + 0.62 * hash21(float2(id, k + 20.0 + j)));
                float2 p = float2(x - bx, q.y - gy + 0.014) / size; p.x += 0.004 * sin(t * 0.7 + id) * p.y;
                float d = pine(p, r), hit = smoothstep(0.008, -0.008, d);
                if (hit <= 0.0) continue;
                float tier = fract(p.y * 7.0 + 0.3 * r), snow = smoothstep(0.42, 0.10, tier + 0.35 * noise2(p * 26.0) - 0.10) * smoothstep(0.35, -0.25, p.x * 3.0 - 0.1);
                float3 tone = mix(w.shade.rgb, w.lit.rgb, 0.05 + 0.78 * snow);
                c = mix(c, mix(tone, far_, 0.80 * (1.0 - near_) + 0.05), hit);
            }
        }
        float d = ground - q.y;
        float3 drift = mix(mix(w.lit.rgb, w.mid.rgb, 0.32), w.lit.rgb, smoothstep(-0.03, 0.05, 0.040 * cos(x * (3.4 - 0.2 * k) + k * 1.9)));
        drift = mix(drift, w.mid.rgb, 0.34 + 0.50 * smoothstep(0.0, 0.34, d));                     // it is night, so the snow is blue away from the moon
        drift = mix(drift, w.shade.rgb, 0.30 * smoothstep(-0.45, -1.0, h));
        c = mix(c, mix(drift, far_, 0.52 * (1.0 - near_)), smoothstep(-0.0016, 0.0016, d));
    }
    for (int l = 0; l < 5; l++) {                                                  // flakes, near ones larger and softer
        float k = l, sc = 13.0 - 2.1 * k; float2 g = q * sc; g.y += t * (0.55 + 0.16 * k); g.x += 0.30 * sin(t * 0.35 + k + floor(g.y) * 1.7) + tilt.x * 0.1 * k;
        float2 id = floor(g), r = hash22(id + k * 13.0); if (r.x < 0.34) continue;
        float d = length(fract(g) - 0.22 - 0.56 * r), R = 0.05 + 0.055 * r.y + 0.010 * k;
        c = mix(c, w.lit.rgb * 1.06, smoothstep(R, R * (0.35 - 0.05 * k), d) * (0.85 - 0.12 * k));
    }
    return c;
}

/// 11. Blossom on the branch, petals coming down.
static inline float3 flower(float2 p, float seed, float3 base, thread const WorldColors &w, thread float &a) {
    float r = length(p), an = atan2(p.y, p.x) + seed * 6.0, petal = 0.5 + 0.5 * cos(an * 5.0);
    float R = 0.62 + 0.34 * pow(petal, 0.55) - 0.10 * smoothstep(0.93, 1.0, petal);
    a = smoothstep(0.05, -0.05, r - R);
    float3 c = mix(w.magic.rgb, w.lit.rgb, smoothstep(0.02, 0.62, r)); c = mix(c, base, 0.12);
    c *= 1.0 - 0.13 * smoothstep(0.45, 0.0, petal) * smoothstep(0.1, 0.5, r);
    float dots = smoothstep(0.075, 0.03, length(float2(r - 0.30, (fract(an * 1.114) - 0.5) * 0.30)));
    c = mix(c, w.sun.rgb, max(dots, smoothstep(0.13, 0.06, r)) * 0.9);
    return c;
}
static inline float3 sceneBlossom(float2 q, float H, float t, float2 tilt, thread const WorldColors &w) {
    float h = q.y / H;
    float3 c = mix(w.low.rgb, w.top.rgb, smoothstep(-0.8, 0.9, h));
    for (int l = 0; l < 2; l++) {                                                  // the rest of the orchard, out of focus
        float k = l, sc = 3.2 + 2.2 * k; float2 g = q * sc + float2(k * 3.0 + t * 0.008, k * 5.0) - tilt * 0.05, id = floor(g);
        for (int a = -1; a <= 1; a++) for (int b = -1; b <= 1; b++) {
            float2 n = id + float2(a, b), r = hash22(n + k * 9.0); if (r.x < 0.42) continue;
            float d = length(g - n - 0.5 - (hash22(n + 4.0) - 0.5) * 0.8) - 0.22 - 0.22 * r.y;
            c = mix(c, r.y > 0.5 ? w.lit.rgb : w.mid.rgb, smoothstep(0.10, -0.06, d) * 0.40);
        }
    }
    c += w.sun.rgb * 0.16 * exp(-length(q - float2(0, H * 0.26)) * 3.2);
    for (int b = 0; b < 3; b++) {                                                  // branches from the corners
        float side = b == 1 ? -1.0 : 1.0, len = b == 0 ? 0.86 : b == 1 ? 0.62 : 0.44;
        float2 root = b == 0 ? float2(-0.56, H * 0.985) : b == 1 ? float2(0.56, H * 0.74) : float2(-0.56, -H * 0.80);
        float2 p = q - root - tilt * 0.012; p.x *= side; p = turn(p, b == 0 ? 0.17 : b == 1 ? 0.30 : -0.24);
        p.y += 0.006 * sin(t * 0.6 + b * 2.0) * p.x;
        float u = p.x / len, bend = -0.09 * u * u + 0.028 * sin(u * 9.0 + b) + 0.010 * sin(u * 23.0 + b * 3.0);
        if (u > -0.1 && u < 1.05) {
            float thick = 0.0125 * (1.0 - 0.85 * u), d = abs(p.y - bend) - thick * (0.9 + 0.3 * noise2(float2(u * 40.0, b)));
            float3 bark = mix(w.shade.rgb, w.mid.rgb, 0.30 * smoothstep(-thick, thick, p.y - bend));
            c = mix(c, bark, smoothstep(0.0014, -0.0014, d));
        }
        for (int i = 0; i < 26; i++) {
            float k = i, s = (k + 0.6) / 26.0, r = hash21(float2(k, b + 2.0)), r2 = hash21(float2(k, b + 12.0));
            float2 o = float2(s * len, -0.09 * s * s + 0.028 * sin(s * 9.0 + b) + 0.010 * sin(s * 23.0 + b * 3.0) + (r - 0.5) * (0.13 + 0.03 * r2));
            float R = 0.021 + 0.016 * r2; float2 v = p - o;
            if (r2 > 0.24 && length(v) < R * 2.0) {
                c *= 1.0 - 0.16 * smoothstep(1.35, 0.5, length(v + float2(0.10, 0.22) * R) / R);
                float a; float3 f = flower(turn(v, r * 6.0) / R, r, w.low.rgb, w, a); c = mix(c, f, a);
            } else if (length(v) < 0.02) { c = mix(c, w.magic.rgb, smoothstep(0.0100, 0.0075, length(v * float2(1.0, 0.75)))); }
        }
    }
    for (int l = 0; l < 3; l++) {                                                  // petals coming down
        float k = l, sc = 4.6 - 0.9 * k; float2 g = q * sc; g.y += t * (0.11 + 0.035 * k); g.x += t * 0.035 + 0.22 * sin(g.y * 1.3 + k * 2.0 + t * 0.2);
        float2 id = floor(g), r = hash22(id + k * 17.0); if (r.x < 0.62) continue;
        float2 p = turn(fract(g) - 0.3 - 0.4 * r, t * (0.35 + r.y) + r.x * 30.0); p.y *= 1.35 + 0.75 * sin(t * (0.8 + r.y) + r.x * 20.0);
        float d = length(p * float2(1.0, 1.7)) - 0.060 - 0.012 * k; d = max(d, -(length(p - float2(0.066, 0)) - 0.016));
        c = mix(c, mix(w.magic.rgb, w.lit.rgb, 0.45 + 0.4 * r.y), smoothstep(0.012 + 0.008 * k, -0.008, d) * 0.92);
    }
    return c;
}

/// 12. Coloured glass with the sun behind it.
static inline float3 sceneGlass(float2 q, float H, float t, thread const WorldColors &w) {
    float2 m = float2(0, H * 0.26); float2 v = q - m; float R = length(v), an = atan2(v.y, v.x);
    float ring = 0.262; float2 g, id = 0; float lead = 9.0; float pane = 0;
    if (R < ring) { g = v * 7.0; } else { float s = log(R / ring); float n = 14.0; g = float2(an / 6.28318 * n, s * 4.4); }
    float2 cell = floor(g), f = fract(g); float d1 = 9.0, d2 = 9.0; float2 best = 0;
    for (int a = -1; a <= 1; a++) for (int b = -1; b <= 1; b++) {
        float2 o = float2(a, b), n = cell + o; if (R >= ring) n.x = n.x - 14.0 * floor(n.x / 14.0);
        float2 r = 0.5 + 0.36 * (hash22(n + (R < ring ? 31.0 : 0.0)) * 2.0 - 1.0); float d = length(o + r - f);
        if (d < d1) { d2 = d1; d1 = d; best = n; } else if (d < d2) d2 = d;
    }
    lead = (d2 - d1) * (R < ring ? 1.0 / 7.0 : R * 0.42); pane = hash21(best + 3.0); id = best;
    lead = min(lead, abs(R - ring) * 1.2);
    float drift = 0.5 + 0.5 * sin(t * 0.18 + pane * 6.28318);
    float3 warm = mix(w.sun.rgb, w.lit.rgb, smoothstep(0.0, 1.0, pane)), cool = pane < 0.30 ? w.top.rgb : pane < 0.55 ? w.mid.rgb : pane < 0.80 ? w.low.rgb : w.magic.rgb;
    float3 c = R < ring ? mix(warm, w.sun.rgb, 0.45 + 0.35 * drift) : mix(cool, w.lit.rgb, 0.22 * drift);
    float grain = fbm2(q * float2(9.0, 26.0) + pane * 40.0, 4), swirl = noise2(q * 70.0 + pane * 9.0);
    c *= 0.80 + 0.34 * grain + 0.06 * swirl;
    float beam = noise2(float2(an * 5.0 + 3.0, t * 0.05)) * 0.6 + noise2(float2(an * 11.0, t * 0.07 + 5.0)) * 0.4;
    c *= 0.62 + 0.72 * exp(-R * 1.45) + 0.30 * smoothstep(0.4, 0.8, beam);
    c += w.sun.rgb * 0.20 * exp(-R * 3.0);
    c *= 0.72 + 0.28 * smoothstep(0.0, 0.030, lead);                               // thicker, darker glass by the lead
    float bar = smoothstep(0.0062, 0.0042, lead);
    float3 metal = w.shade.rgb * (0.75 + 0.9 * smoothstep(0.0045, 0.0010, abs(lead - 0.0018)));
    return mix(c, metal, bar);
}
#endif
