// The third set of places. Same rules as SceneCore.h: q runs -0.5...0.5 across with y growing up, H is half the height.
#ifndef SCENE_NEW_H
#define SCENE_NEW_H

/// 13. Paper lanterns let go over a lake.
static inline float3 lanternSky(float2 q, float H, float t, float2 tilt, thread const WorldColors &w) {
    float h = q.y / H;
    float3 c = mix(w.low.rgb, w.mid.rgb, smoothstep(-0.60, 0.10, h));
    c = mix(c, w.top.rgb, smoothstep(-0.10, 0.95, h));
    float2 g = q * 44.0; float st = hash21(floor(g));
    c += w.lit.rgb * smoothstep(0.980, 1.0, st) * smoothstep(0.30, 0.03, length(fract(g) - 0.5)) * smoothstep(-0.1, 0.8, h) * (0.35 + 0.35 * sin(t * 0.8 + st * 700.0));
    for (int i = 0; i < 3; i++) {
        float k = i, x = q.x + tilt.x * 0.010 * k, y = H * (-0.40 - 0.045 * k) + 0.085 * (1.0 - 0.25 * k) * (fbm2(float2(x * (2.2 + k) + k * 9.0, k), 4) - 0.35);
        c = mix(c, mix(mix(w.low.rgb, w.mid.rgb, 0.6), w.shade.rgb, 0.35 + 0.3 * k), smoothstep(0.002, -0.002, q.y - y));
    }
    for (int l = 0; l < 4; l++) {                                                  // far ones first
        float k = l, sc = 9.0 - 1.9 * k; float2 g2 = (q + tilt * 0.012 * k) * sc + float2(k * 4.7, 0); g2.y -= t * (0.045 + 0.022 * k); g2.y *= 0.72;
        float2 id = floor(g2), r = hash22(id + k * 19.0); if (r.x > 0.20 + 0.05 * k) continue;
        float2 p = fract(g2) - 0.5 - (hash22(id + 5.0) - 0.5) * 0.42; p.y /= 0.72; p.x += 0.035 * sin(t * 0.5 + r.y * 20.0);
        float up = smoothstep(-0.55, -0.20, h);
        float body = max(abs(p.x) - 0.135 * (1.0 + 0.30 * p.y / 0.18) , abs(p.y) - 0.185); body = max(body, length(p * float2(1.0, 0.72)) - 0.178);
        float edge = 0.010 + 0.004 * k, lit = smoothstep(0.20, -0.20, p.y);
        float3 paper = mix(w.magic.rgb, w.sun.rgb, 0.15 + 0.85 * lit); paper *= 0.88 + 0.10 * noise2(p * 22.0);
        float2 rimmed = abs(fract(g2) - 0.5); c += mix(w.magic.rgb, w.sun.rgb, 0.4) * 0.30 * exp(-max(length(p) - 0.10, 0.0) * 8.5) * up * (0.6 + 0.12 * k) * smoothstep(0.50, 0.34, max(rimmed.x, rimmed.y));
        c = mix(c, paper, smoothstep(edge, -edge, body) * up * (0.70 + 0.10 * k));
        c += w.lit.rgb * 0.45 * exp(-length((p + float2(0, 0.15)) * float2(1.0, 1.6)) * 30.0) * up;
    }
    return c;
}
static inline float3 sceneLanterns(float2 q, float H, float t, float2 tilt, thread const WorldColors &w) {
    float lake = -0.46 * H;
    if (q.y >= lake) return lanternSky(q, H, t, tilt, w);
    float d = lake - q.y, wave = noise2(float2(q.x * 7.0 + t * 0.10, d * 44.0 - t * 0.45)) - 0.5;
    float3 c = lanternSky(float2(q.x + wave * 0.055 * (0.3 + d * 2.0), lake + d * 1.35 + wave * 0.05), H, t, tilt, w);
    c = mix(c, w.shade.rgb, 0.34 + 0.40 * smoothstep(0.0, 0.65, d));
    return c + w.sun.rgb * smoothstep(0.16, 0.46, wave) * 0.13 * exp(-abs(q.x) * 2.5) + w.mid.rgb * 0.30 * exp(-d * 170.0);
}

/// 14. A shoreline from above: the water comes up the sand and slides back.
static inline float3 sceneTide(float2 q, float H, float t, thread const WorldColors &w) {
    float2 s = turn(q, 0.22);
    float shore = s.y / H + 0.18;                                                  // above zero is sea
    float bend = 0.10 * (fbm2(float2(s.x * 2.3 + 3.0, 1.0), 4) - 0.45);
    float3 sand = mix(w.low.rgb, w.sun.rgb, 0.35 * noise2(q * 5.0) + 0.10 * noise2(q * 190.0));
    float ripple = sin((s.y * 60.0 + 5.0 * noise2(q * 6.0)) ) * 0.5 + 0.5; sand *= 0.975 + 0.03 * ripple;
    float deep = smoothstep(0.0, 0.95, shore + bend);
    float2 cg = q * 6.0 + float2(noise2(q * 5.0 + t * 0.10), noise2(q * 5.0 + 9.0 - t * 0.09)) * 1.5;
    float net = pow(1.0 - abs(noise2(cg + t * 0.08) * 2.0 - 1.0), 5.0) + 0.5 * pow(1.0 - abs(noise2(cg * 1.9 - t * 0.07) * 2.0 - 1.0), 4.0);
    float3 sea = mix(w.mid.rgb, w.top.rgb, deep); sea += w.lit.rgb * net * 0.17 * (1.0 - 0.45 * deep);
    float3 c = sand;
    float tide = 0.055 * sin(t * 0.32), wet = shore + bend + 0.085 + 0.055 * sin(t * 0.32 - 0.9);
    c = mix(c, c * mix(float3(1.0), w.shade.rgb, 0.55), 0.62 * smoothstep(-0.015, 0.035, wet));
    for (int i = 0; i < 3; i++) {                                                  // sheets of water, each with a lace edge
        float k = i, off = 0.13 * k + tide * (1.0 - 0.45 * k) + 0.020 * sin(t * 0.21 + k * 2.0);
        float lace = 0.050 * (fbm2(float2(s.x * (4.0 + k) + k * 7.0 + t * 0.03, t * 0.05 + k), 4) - 0.5) + 0.012 * sin(s.x * (17.0 + 4.0 * k) + k * 3.0 + 3.0 * noise2(float2(s.x * 5.0, k)));
        float d = shore + bend + lace - off;
        c = mix(c, i == 0 ? mix(sea, sand, 0.42) : i == 1 ? mix(sea, w.lit.rgb, 0.08) : sea, smoothstep(-0.004, 0.030, d) * (i == 0 ? 0.75 : 0.92));
        c *= 1.0 - 0.10 * smoothstep(-0.022, 0.0, d) * (1.0 - smoothstep(0.0, 0.004, d));
        float hole = noise2(q * 26.0 + k * 9.0 + t * 0.05) * 0.6 + noise2(q * 58.0 - k * 5.0) * 0.4;
        float foam = smoothstep(-0.003, 0.004, d) * (smoothstep(0.022, 0.006, d) + smoothstep(0.105, 0.0, d) * smoothstep(0.50, 0.72, hole + 0.16 * smoothstep(0.09, 0.0, d)));
        c = mix(c, w.lit.rgb, saturate(foam) * (0.94 - 0.18 * k));
    }
    return c;
}

/// 15. Slow warm blobs, rising and sinking.
static inline float3 sceneLava(float2 q, float H, float t, thread const WorldColors &w) {
    float h = q.y / H;
    float3 c = mix(w.low.rgb, w.top.rgb, smoothstep(-1.0, 1.0, h));
    float f = 0, heat = 0;
    for (int i = 0; i < 9; i++) {
        float k = i, r = hash21(float2(k, 4.0)), r2 = hash21(float2(k, 11.0));
        float2 o = float2((r - 0.5) * 0.86 + 0.10 * sin(t * (0.05 + 0.03 * r2) + k * 2.0), H * 0.98 * sin(t * (0.035 + 0.028 * r) + k * 1.7 + 0.4 * sin(t * 0.03 + k)));
        float R = 0.095 + 0.115 * r2; float2 v = (q - o) * float2(1.0, 0.86 + 0.10 * sin(t * 0.2 + k));
        float a = R * R / (dot(v, v) + 0.0008); f += a; heat += a * (0.5 + 0.5 * o.y / H);
    }
    float2 v0 = float2(q.x * 0.55, q.y + H * 1.10), v1 = float2(q.x * 0.60, q.y - H * 1.12);                  // pools at both ends
    f += 0.050 / (dot(v0, v0) + 0.02) + 0.032 / (dot(v1, v1) + 0.02);
    heat = heat / max(f, 0.001);
    float in_ = smoothstep(0.985, 1.030, f), core = smoothstep(1.1, 7.0, f);
    c += w.magic.rgb * 0.22 * smoothstep(0.35, 1.0, f) * (1.0 - in_);
    float3 body = mix(w.magic.rgb, w.mid.rgb, saturate(0.25 + 0.65 * heat + 0.25 * h)); body = mix(body, w.sun.rgb, core * 0.55);
    body = mix(body, w.lit.rgb, 0.50 * smoothstep(1.22, 1.02, f));
    return mix(c, body, in_);
}

/// 16. A neon grid running out to the horizon.
static inline float3 sceneArcade(float2 q, float H, float t, float2 tilt, thread const WorldColors &w) {
    float line = -0.20 * H, y = q.y - line;
    float3 c;
    if (y > 0.0) {
        float h = y / (H - line);
        c = mix(w.low.rgb, w.mid.rgb, smoothstep(0.0, 0.22, h)); c = mix(c, w.top.rgb, smoothstep(0.12, 0.75, h));
        float2 g = (q - tilt * 0.01) * 38.0; float st = hash21(floor(g));
        c += w.lit.rgb * smoothstep(0.972, 1.0, st) * smoothstep(0.30, 0.03, length(fract(g) - 0.5)) * smoothstep(0.12, 0.6, h) * (0.6 + 0.4 * sin(t + st * 500.0));
        float haze = fbm2(float2(q.x * 1.4 + t * 0.01, y * 6.0), 4); c = mix(c, w.magic.rgb, 0.20 * smoothstep(0.45, 0.8, haze) * smoothstep(0.5, 0.0, h));
        for (int i = 0; i < 2; i++) {                                              // folded hills, drawn in light
            float k = i, x = q.x + tilt.x * 0.012 * k + k * 3.3, n = 7.0 + 4.0 * k, cell = floor(x * n), u = fract(x * n);
            float side = smoothstep(0.02, 0.42, abs(q.x)) ;
            float a = hash21(float2(cell, k)), b = hash21(float2(cell + 1.0, k)), top_ = (0.030 + 0.23 * mix(a, b, u) * side) * (1.0 - 0.38 * k);
            if (y < top_) {
                float v = y / max(top_, 0.001); float ridge = smoothstep(0.007, 0.0, abs(top_ - y)), seam = smoothstep(0.030, 0.0, min(u, 1.0 - u)) , rung = smoothstep(0.06, 0.0, abs(fract(v * 3.0 + (u - 0.5) * (a - b)) - 0.5));
                float3 body = mix(w.shade.rgb, w.mid.rgb, 0.16 + 0.10 * a);
                c = mix(body, mix(w.magic.rgb, w.sun.rgb, k), saturate(ridge * 0.95 + (seam + rung) * 0.30));
            }
        }
        c += mix(w.sun.rgb, w.magic.rgb, 0.3) * (0.60 * exp(-y * 26.0) + 0.16 * exp(-y * 6.0));
    } else {
        float d = -y, z = 0.16 / (d + 0.012), x = (q.x - tilt.x * 0.02) * z * 5.2;
        float2 g = float2(x, z * 3.0 + t * 0.55), e = abs(fract(g) - 0.5); float2 near_ = 0.5 - e, wide = float2(0.007 + 0.024 * z, 0.010 + 0.062 * z);
        float gl = max(smoothstep(wide.x, wide.x * 0.25, near_.x), smoothstep(wide.y, wide.y * 0.25, near_.y)), soft = exp(-near_.x * 9.0) + exp(-near_.y * 8.0);
        float fade = smoothstep(9.0, 1.5, z);
        c = mix(w.shade.rgb, mix(w.shade.rgb, w.mid.rgb, 0.5), exp(-d * 5.0));
        c = mix(c, mix(w.magic.rgb, w.sun.rgb, 0.22), gl * 0.88 * fade); c += w.magic.rgb * soft * 0.13 * fade;
        c += mix(w.sun.rgb, w.magic.rgb, 0.4) * 0.65 * exp(-d * 34.0);
    }
    return c;
}

/// 17. Polished marble with a little gold in it.
static inline float3 sceneMarble(float2 q, float H, float t, thread const WorldColors &w) {
    float2 s = turn(q, 0.55) * 1.25; float drift = t * 0.006;
    float2 warp = float2(fbm2(s * 1.6 + drift, 5), fbm2(s * 1.6 + 7.3 - drift, 5)) - 0.5;
    float2 p = s + warp * 1.05;
    float cloud = fbm2(p * 1.3 + 2.0, 5);
    float3 c = mix(w.lit.rgb, w.mid.rgb, smoothstep(0.28, 0.85, cloud) * 0.75);
    c = mix(c, w.top.rgb, smoothstep(0.52, 0.95, fbm2(p * 0.9 + 11.0, 4)) * 0.50);
    float v1 = abs(noise2(p * float2(1.4, 2.3) + 4.0) * 2.0 - 1.0), v2 = abs(noise2(p * float2(3.3, 4.6) + 9.0) * 2.0 - 1.0), v3 = abs(fbm2(p * 1.05 + 20.0, 4) - 0.47);
    c = mix(c, w.shade.rgb, 0.52 * exp(-v1 * 15.0) * smoothstep(0.25, 0.7, noise2(p * 2.2)) + 0.24 * exp(-v2 * 13.0) * smoothstep(0.35, 0.8, noise2(p * 3.0 + 5.0)));
    c = mix(c, mix(w.shade.rgb, w.top.rgb, 0.5), 0.16 * exp(-v3 * 22.0));
    float vein = abs(fbm2(p * float2(0.95, 1.5) + 31.0, 5) - 0.48), thick = 0.0050 + 0.013 * smoothstep(0.45, 0.85, noise2(p * 3.1 + 40.0));
    float gold = smoothstep(thick, thick * 0.35, vein) * smoothstep(0.30, 0.46, noise2(p * 1.7 + 50.0));
    float shine = 0.5 + 0.5 * sin((q.x + q.y * 0.6) * 5.0 + noise2(q * 12.0) * 3.0 - t * 0.35);
    c *= 1.0 - 0.16 * smoothstep(thick * 3.2, thick, vein) * smoothstep(0.30, 0.46, noise2(p * 1.7 + 50.0));
    c = mix(c, mix(w.magic.rgb, w.sun.rgb, shine), gold * 0.95);
    float gloss = smoothstep(0.55, 0.95, noise2(float2((q.x + q.y * 0.8) * 1.3 + 2.0, t * 0.02)));
    return c + 0.045 * gloss;
}

/// 18. A map of hills that slowly change.
static inline float mapHeight(float2 p, float t) { return fbm2(p * 1.25 + float2(t * 0.007, 4.0), 4) + 0.16 * sin(p.x * 2.1 + 1.0 + t * 0.02) * sin(p.y * 1.7 - t * 0.016); }
static inline float3 sceneContour(float2 q, float H, float t, thread const WorldColors &w) {
    float e = 0.004, a = mapHeight(q, t); float2 slope = float2(mapHeight(q + float2(e, 0), t) - a, mapHeight(q + float2(0, e), t) - a) / e;
    float n = 19.0, z = a * n, level = floor(z), f = z - level, steep = max(length(slope) * n, 0.001);
    float k = saturate((level / n - 0.10) / 0.78);
    float3 c = k < 0.5 ? mix(w.low.rgb, w.mid.rgb, k * 2.0) : mix(w.mid.rgb, w.top.rgb, k * 2.0 - 1.0);
    c *= 1.0 - 0.11 * exp(-(f / steep) * 90.0);                                    // each step throws a little shade on the one below
    c += 0.035 * dot(normalize(float3(-slope, 1.4)), normalize(float3(-0.6, 0.7, 0.5)));
    float near_ = min(f, 1.0 - f) / steep; bool major = (int(level + (f > 0.5 ? 1.0 : 0.0) + 100.0) % 5) == 0;
    return mix(c, major ? w.sun.rgb : w.lit.rgb, smoothstep(major ? 0.0034 : 0.0021, major ? 0.0014 : 0.0007, near_) * (major ? 0.90 : 0.50));
}

/// 19. Leaves coming down in an autumn wood.
static inline float leafShape(float2 p) {                                          // a beech leaf standing on its stalk, about one unit tall
    float u = p.y + 0.5; if (u < -0.22 || u > 1.05) return 1.0;
    float wide = 0.31 * pow(saturate(sin(saturate(u) * 3.14159)), 0.80) * (1.12 - 0.42 * u) + 0.012 * abs(sin(u * 32.0));
    return min(u < 0.0 ? 1.0 : abs(p.x) - wide, max(abs(p.x + 0.04 * u) - 0.018, u - 0.1));
}
static inline float3 sceneMaple(float2 q, float H, float t, float2 tilt, thread const WorldColors &w) {
    float h = q.y / H;
    float3 c = mix(w.low.rgb, w.mid.rgb, smoothstep(-1.0, 0.15, h)); c = mix(c, w.top.rgb, smoothstep(0.0, 1.05, h));
    for (int l = 0; l < 3; l++) {                                                  // the wood behind, out of focus
        float k = l, sc = 2.4 + 1.5 * k; float2 g = (q - tilt * 0.01 * k) * sc + float2(k * 3.1 + t * 0.006, k * 1.7), id = floor(g);
        for (int a = -1; a <= 1; a++) for (int b = -1; b <= 1; b++) {
            float2 n = id + float2(a, b); float r = hash21(n + k * 23.0); if (r < 0.40) continue;
            float d = length(g - n - 0.5 - 0.4 * (hash22(n + 6.0) * 2.0 - 1.0)) - 0.28 - 0.22 * hash21(n + 9.0);
            c = mix(c, r < 0.60 ? w.sun.rgb : r < 0.82 ? w.magic.rgb : w.lit.rgb, smoothstep(0.10, -0.10, d) * (0.15 + 0.03 * k));
        }
    }
    float ray = noise2(float2((q.x + q.y * 0.55) * 4.5, t * 0.04)) * 0.6 + noise2(float2((q.x + q.y * 0.55) * 11.0, t * 0.06 + 4.0)) * 0.4;
    c += w.sun.rgb * smoothstep(0.50, 0.92, ray) * 0.20 * smoothstep(-0.7, 0.8, h);
    for (int l = 0; l < 5; l++) {
        float k = l, sc = 7.2 - 1.15 * k; float2 g = q * sc + float2(k * 7.7, 0); g.y += t * (0.17 + 0.05 * k); g.x += t * 0.04 + 0.30 * sin(g.y * 0.9 + k * 2.0 + t * 0.15) + tilt.x * 0.1 * k;
        float2 id = floor(g), r = hash22(id + k * 13.0); if (r.x < 0.55) continue;
        float2 p = turn(fract(g) - 0.32 - 0.36 * r, r.y * 6.28 + 0.9 * sin(t * (0.5 + 0.5 * r.y) + r.x * 30.0)); float flip = 0.45 + 0.55 * abs(sin(t * (0.45 + 0.4 * r.y) + r.x * 20.0)); p.x /= flip;
        float size = 0.36 + 0.12 * r.y, blur = l == 4 ? 0.10 : 0.018 + 0.012 * (4.0 - k); float2 v = p / size; float d = leafShape(v);
        float hue = hash21(id + 3.0 + k); float3 tone = hue < 0.35 ? w.sun.rgb : hue < 0.70 ? w.magic.rgb : w.lit.rgb;
        float rib = smoothstep(0.022, 0.0, abs(v.x)) + 0.55 * smoothstep(0.06, 0.0, abs(fract((v.y - abs(v.x) * 0.9) * 6.0) - 0.5) * 0.5) * step(abs(v.x), 0.3);
        tone = mix(tone, w.shade.rgb, 0.16 * (1.0 - flip) + 0.15 * rib) + 0.05 * v.y;
        c = mix(c, tone, smoothstep(blur, -blur, d) * (0.72 + 0.06 * k));
    }
    return c;
}

/// 20. Koi in a still pond, seen from above.
static inline float3 scenePond(float2 q, float H, float t, float2 tilt, thread const WorldColors &w) {
    float2 b = float2(noise2(q * 7.0 + t * 0.16), noise2(q * 7.0 + 5.0 - t * 0.14)) - 0.5, p = q + b * 0.012;
    float3 c = mix(w.mid.rgb, w.top.rgb, smoothstep(0.25, 0.85, fbm2(q * 1.6 + 3.0, 4))); c = mix(c, w.low.rgb, 0.55 * smoothstep(0.3, -1.0, q.y / H));
    c *= 0.90 + 0.16 * noise2(p * 13.0);
    float2 cg = q * 5.0 + b * 2.2; c += w.lit.rgb * 0.055 * pow(1.0 - abs(noise2(cg + t * 0.07) * 2.0 - 1.0), 3.0);
    for (int pass = 0; pass < 2; pass++) for (int i = 0; i < 6; i++) {              // shadows on the bottom, then the fish
        float k = i, r = hash21(float2(k, 2.0)), r2 = hash21(float2(k, 5.0)), T = t * (0.050 + 0.022 * r) + k * 1.047;
        float2 mid_ = float2((r2 - 0.5) * 0.30, H * (-0.72 + 0.29 * k)), R = float2(0.34 + 0.14 * r, 0.20 + 0.10 * r2); float dir = r > 0.5 ? 1.0 : -1.0;
        float2 o = mid_ + R * float2(cos(T * dir), sin(T * dir * 2.0 + k) * 0.6), to = normalize(R * float2(-sin(T * dir), 2.0 * cos(T * dir * 2.0 + k) * 0.6) * dir);
        float2 v = (pass == 0 ? p + float2(0.020, 0.034) : p) - o; if (dot(v, v) > 0.052) continue;
        float L = 0.104 + 0.026 * r2; float2 u = float2(dot(v, to), dot(v, float2(-to.y, to.x))) / L;               // along and across the fish
        float swim = 0.13 * sin(t * 3.0 + k * 2.0 + u.x * 2.4) * smoothstep(0.6, -1.4, u.x); u.y -= swim;
        float s = saturate((u.x + 1.0) / 2.0), girth = 0.30 * pow(s, 0.55) * pow(saturate(1.04 - s), 0.40);
        float body = abs(u.x) < 1.02 ? abs(u.y) - girth : 1.0;
        float2 tl = float2(-u.x - 0.92, u.y); float tail = max(abs(abs(tl.y) - 0.30 * tl.x) - 0.14 * smoothstep(0.0, 0.35, tl.x) * smoothstep(0.72, 0.45, tl.x), max(-tl.x, tl.x - 0.70));
        float2 fn = float2(u.x - 0.30, abs(u.y) - 0.20); fn = turn(fn, 0.7); float fin = length(fn * float2(1.0, 2.6)) - 0.20;
        if (pass == 0) { c *= 1.0 - 0.34 * smoothstep(0.16, -0.10, min(body, min(tail, fin))); continue; }
        float mark = fbm2(float2(u.x * 1.7 + k * 5.0, u.y * 2.0 + k), 3); float3 white = w.lit.rgb, red = r < 0.34 ? w.magic.rgb : r < 0.72 ? w.sun.rgb : mix(w.magic.rgb, w.sun.rgb, 0.5);
        float3 tone = mix(white, red, smoothstep(0.42, 0.48, mark + (r2 > 0.7 ? 0.25 : 0.0))); tone = mix(tone, w.shade.rgb, 0.85 * smoothstep(0.62, 0.66, noise2(u * 4.0 + k * 9.0)) * step(0.5, r2));
        tone *= 0.80 + 0.26 * smoothstep(girth, 0.0, abs(u.y)); tone = mix(tone, w.shade.rgb, smoothstep(0.050, 0.030, length(float2(u.x - 0.78, abs(u.y) - 0.13))));
        c = mix(c, mix(white, red, 0.35), smoothstep(0.03, -0.03, min(tail, fin)) * 0.62); c = mix(c, mix(tone, w.mid.rgb, 0.08), smoothstep(0.025, -0.025, body));
    }
    for (int i = 0; i < 9; i++) {                                                  // lily pads
        float k = i, r = hash21(float2(k, 21.0)), r2 = hash21(float2(k, 25.0)); float side = i % 2 == 0 ? -1.0 : 1.0;
        float2 o = float2(side * (0.36 + 0.15 * r), H * (-0.92 + 0.225 * k)) + 0.006 * float2(sin(t * 0.3 + k), cos(t * 0.26 + k)) + tilt * 0.012; float R = 0.060 + 0.066 * r2;
        float2 v = q - o; float d = length(v); if (d > R * 1.5) continue;
        c *= 1.0 - 0.30 * smoothstep(R * 1.18, R * 0.80, length(v + float2(0.010, 0.018)));
        float an = atan2(v.y, v.x), cut = abs(fract((an / 6.28318) + r) - 0.5), edge = d - R * (0.97 + 0.03 * sin(an * 9.0 + k)); edge = max(edge, (0.045 - cut) * d * 6.0);
        float vein = smoothstep(0.060, 0.0, abs(fract(an * 2.23 + r) - 0.5)) * smoothstep(0.1, 0.5, d / R);
        float3 tone = mix(w.low.rgb, w.shade.rgb, 0.24 + 0.24 * r) * 1.0; tone = mix(tone, w.lit.rgb, 0.13 + 0.10 * vein + 0.10 * smoothstep(-0.4, 0.8, dot(v / R, float2(-0.6, 0.8))));
        c = mix(c, tone, smoothstep(0.0022, -0.0022, edge));
        if (i % 4 == 1) {
            float2 f = v - float2(0.008, 0.004); float fr = length(f) / (R * 0.52), fa = atan2(f.y, f.x); float pet = 0.72 + 0.28 * abs(cos(fa * 4.0));
            c = mix(c, mix(w.lit.rgb, w.magic.rgb, 0.10 + 0.40 * smoothstep(0.2, 1.0, fr)), smoothstep(0.06, -0.06, fr - pet)); c = mix(c, w.sun.rgb, smoothstep(0.24, 0.14, fr));
        }
    }
    return c;
}

/// 21. Folded facets catching the light in turn.
static inline float3 sceneFacets(float2 q, float H, float t, thread const WorldColors &w) {
    float2 s = q * 4.2; s += 0.10 * float2(sin(q.y * 2.0), sin(q.x * 3.0)); float2 g = float2(s.x - s.y * 0.57735, s.y * 1.1547), id = floor(g), f = fract(g); bool up = f.x + f.y > 1.0;
    float2 mid_ = id + (up ? float2(0.667) : float2(0.333)), at = float2(mid_.x + mid_.y * 0.5, mid_.y * 0.866) / 4.2;
    float r = hash21(id * 2.0 + (up ? 1.0 : 0.0)), h = at.y / H;
    float k = saturate(0.5 + 0.42 * h + 0.55 * (fbm2(at * 1.7 + float2(t * 0.012, 2.0), 3) - 0.45) + 0.09 * (r - 0.5));
    float3 c = k < 0.34 ? mix(w.low.rgb, w.magic.rgb, k / 0.34) : k < 0.67 ? mix(w.magic.rgb, w.mid.rgb, (k - 0.34) / 0.33) : mix(w.mid.rgb, w.top.rgb, (k - 0.67) / 0.33);
    float tip = dot(hash22(id + (up ? 9.0 : 4.0)) * 2.0 - 1.0, float2(cos(t * 0.16 + r * 2.0), sin(t * 0.16 + r * 2.0)));
    c = mix(c, w.lit.rgb, 0.24 * smoothstep(0.1, 1.0, tip)); c = mix(c, w.shade.rgb, 0.22 * smoothstep(-0.1, -1.1, tip));
    c = mix(c, w.lit.rgb, 0.07 * (up ? 1.0 - f.x * f.y : f.x));
    float edge = min(min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)), abs(f.x + f.y - 1.0) * 0.7);
    return mix(c, w.lit.rgb, 0.20 * smoothstep(0.020, 0.004, edge));
}

/// 22. Wave upon wave, in the old pattern.
static inline float3 sceneCrest(float2 q, float H, float t, thread const WorldColors &w) {
    float R = 0.128, row0 = floor(q.y / (R * 0.5)); float3 c = w.top.rgb; float swell = 0.0;
    for (int i = -2; i <= 0; i++) {                                                // the lowest row lies on top
        float n = row0 + i + 0.0, shift = fract(n * 0.5) < 0.25 ? 0.0 : R; float cy = n * R * 0.5;
        cy += 0.006 * sin(t * 0.5 + n * 0.9); float x = q.x + shift, cell = floor(x / (2.0 * R) + 0.5); float2 o = float2(cell * 2.0 * R - shift, cy);
        float d = length(q - o) / R; if (d > 1.0 || q.y < cy - 0.02) continue;
        swell = 0.5 + 0.5 * sin(t * 0.55 - o.y * 3.4 + o.x * 2.6); float h = o.y / H, r = hash21(float2(cell, n));
        float3 deep = mix(w.low.rgb, w.top.rgb, smoothstep(-1.0, 1.0, h)); deep = mix(deep, w.mid.rgb, 0.18 + 0.44 * swell);
        float ring = abs(fract(d * 4.0 + 0.02) - 0.5) * 2.0, n4 = floor(d * 4.0);
        float3 line = mix(w.lit.rgb, w.sun.rgb, step(0.86, r)); float ink = smoothstep(0.52, 0.66, ring) * (0.16 + 0.34 * swell);
        c = mix(deep * (0.92 + 0.035 * n4), line, ink * 0.88); c *= 1.0 - 0.20 * smoothstep(0.93, 1.0, d);
        break;
    }
    return c + w.lit.rgb * 0.03 * swell;
}

/// 23. Foil that changes colour as it moves.
static inline float3 sceneFoil(float2 q, float H, float t, float2 tilt, thread const WorldColors &w) {
    float2 s = q * 1.3 + tilt * 0.10; float2 warp = float2(fbm2(s * 1.5 + t * 0.018, 4), fbm2(s * 1.5 + 5.0 - t * 0.015, 4)) - 0.5;
    float2 p = s + warp * 1.7; float a = fbm2(p * 1.1 + 2.0, 4), fold = noise2(p * float2(1.4, 4.0) + 8.0);
    float ph = fract(a * 2.3 + q.y * 0.30 + fold * 0.35 + t * 0.012) * 5.0; int n = int(ph); float f = ph - n; f = f * f * (3.0 - 2.0 * f);
    float3 k0 = w.top.rgb, k1 = w.mid.rgb, k2 = w.low.rgb, k3 = w.magic.rgb, k4 = w.lit.rgb;
    float3 c = n == 0 ? mix(k0, k1, f) : n == 1 ? mix(k1, k2, f) : n == 2 ? mix(k2, k3, f) : n == 3 ? mix(k3, k4, f) : mix(k4, k0, f);
    float e = 0.02, slope = (noise2((p + float2(e, 0)) * float2(1.4, 4.0) + 8.0) - fold) / e + (noise2((p + float2(0, e)) * float2(1.4, 4.0) + 8.0) - fold) / e * 0.5;
    c += w.sun.rgb * 0.16 * smoothstep(0.35, 1.6, slope); c = mix(c, w.shade.rgb, 0.16 * smoothstep(-0.35, -1.6, slope));
    float2 g = q * 95.0; float sp = hash21(floor(g)); c += w.sun.rgb * smoothstep(0.985, 1.0, sp) * pow(0.5 + 0.5 * sin(t * 1.3 + sp * 900.0 + q.x * 9.0), 6.0) * smoothstep(0.5, 0.1, length(fract(g) - 0.5)) * 0.65;
    return c;
}

/// 24. Balloons over the hills, first thing in the morning.
static inline float3 sceneBalloons(float2 q, float H, float t, float2 tilt, thread const WorldColors &w) {
    float h = q.y / H;
    float3 c = mix(w.low.rgb, w.mid.rgb, smoothstep(-0.50, 0.15, h)); c = mix(c, w.top.rgb, smoothstep(0.0, 1.0, h));
    float cl = fbm2(float2(q.x * 1.7 + t * 0.005, q.y * 6.0 + 2.0), 5); c = mix(c, w.lit.rgb, 0.42 * smoothstep(0.50, 0.85, cl));
    c += w.sun.rgb * 0.18 * exp(-length((q - float2(-0.30, -0.30 * H)) * float2(1.0, 1.6)) * 2.6);
    for (int i = 0; i < 8; i++) {
        float k = i, r = hash21(float2(k, 31.0)), r2 = hash21(float2(k, 37.0)); float near_ = k / 7.0, R = 0.018 + 0.088 * near_ * near_ + 0.012 * r;
        float side = i % 2 == 0 ? 1.0 : -1.0; float2 o = float2(side * (0.17 + 0.26 * r2) + 0.018 * sin(t * 0.06 + k * 2.0), H * (0.62 - 0.92 * fract(k * 0.382 + 0.10)) + 0.014 * sin(t * 0.13 + k * 1.3)) + tilt * 0.016 * near_;
        float2 v = (q - o) / R; if (abs(v.x) > 1.3 || v.y < -2.4 || v.y > 1.3) continue;
        float u = v.y; float wide = u > -0.1 ? sqrt(saturate(1.0 - u * u)) : mix(0.995, 0.24, smoothstep(-0.1, -1.38, u)); float d = u > 1.0 || u < -1.38 ? 1.0 : abs(v.x) - wide;
        float haze = 0.52 * (1.0 - near_), px = 0.0016 / R;
        float a = asin(clamp(v.x / max(wide, 0.05), -0.999, 0.999)) / 3.14159 + 0.5; float gore = floor(a * 7.0), pick_ = fract((gore + k) * 0.5);
        float3 A = r < 0.34 ? w.sun.rgb : r < 0.67 ? w.magic.rgb : w.lit.rgb, B = r < 0.34 ? w.magic.rgb : r < 0.67 ? w.lit.rgb : w.magic.rgb;
        float3 tone = pick_ < 0.25 ? A : B; if (r2 > 0.55 && abs(u - 0.05) < 0.20) tone = mix(w.shade.rgb, A, 0.25);
        tone *= 0.72 + 0.42 * smoothstep(0.9, -0.9, v.x - 0.35 * u); tone += w.sun.rgb * 0.12 * smoothstep(0.7, 0.0, length(v - float2(-0.4, 0.4)));
        tone = mix(tone, mix(w.low.rgb, w.mid.rgb, 0.5), haze); c = mix(c, tone, smoothstep(px, -px, d));
        float rope = max(abs(abs(v.x) - 0.17 - 0.03 * (-1.4 - u)) - 0.012 - px * 0.3, max(u + 1.36, -1.86 - u)); float basket = max(abs(v.x) - 0.17, abs(u + 2.0) - 0.16);
        c = mix(c, mix(w.shade.rgb, w.mid.rgb, haze), smoothstep(px, -px, min(rope, basket)));
    }
    for (int i = 0; i < 5; i++) {
        float k = i, near_ = k / 4.0, x = q.x + tilt.x * 0.014 * k, y = H * (-0.34 - 0.135 * k) + 0.12 * (fbm2(float2(x * (1.5 + 0.35 * k) + k * 5.0, k * 2.0), 4) - 0.42), d = y - q.y;
        float3 tone = mix(mix(w.low.rgb, w.mid.rgb, 0.35), w.shade.rgb, 0.18 + 0.80 * near_); tone = mix(tone, w.sun.rgb, 0.16 * exp(-max(d, 0.0) * 34.0));
        c = mix(c, tone, smoothstep(-0.0016, 0.0016, d));
        float mist = fbm2(float2(q.x * 2.0 - t * 0.012 + k * 3.0, q.y * 8.0), 4); c = mix(c, mix(w.low.rgb, w.lit.rgb, 0.5), 0.50 * smoothstep(0.35, 0.8, mist) * smoothstep(0.02, 0.20, d) * smoothstep(0.42, 0.14, d) * (1.0 - 0.6 * near_));
    }
    return c;
}

/// 25. A slice of agate, band after band.
static inline float3 sceneAgate(float2 q, float H, float t, thread const WorldColors &w) {
    float2 o = float2(0.30, -H * 0.62), v = (q - o) * float2(1.0, 0.80);
    float rough = 0.22 * (fbm2(q * 1.5 + 2.0, 4) - 0.5) + 0.06 * (fbm2(q * 5.0 + 9.0, 4) - 0.5) + 0.012 * sin(t * 0.10 + q.x * 3.0);
    float d = length(v) + rough, z = d * 13.0, id = floor(z), f = z - id, r = hash21(float2(id, 3.0));
    float3 A = w.top.rgb, B = w.mid.rgb, C = w.low.rgb, D = w.magic.rgb; float pick_ = r * 4.0;
    float3 c = pick_ < 1.0 ? A : pick_ < 2.0 ? B : pick_ < 3.0 ? C : D; float r1 = hash21(float2(id + 1.0, 3.0)) * 4.0; float3 nxt = r1 < 1.0 ? A : r1 < 2.0 ? B : r1 < 3.0 ? C : D;
    c = mix(c, nxt, smoothstep(0.35, 1.0, f) * 0.75);
    float thin = d * 78.0 + 2.0 * noise2(q * 4.0); c = mix(c, w.lit.rgb, 0.20 * smoothstep(0.35, 0.05, abs(fract(thin) - 0.5)) * smoothstep(0.2, 0.9, hash21(float2(floor(thin), 8.0))));
    c = mix(c, w.lit.rgb, 0.80 * smoothstep(0.050, 0.012, abs(f - 0.5) * (0.5 + r)) * step(0.55, hash21(float2(id, 6.0))));
    c = mix(c, w.sun.rgb, 0.85 * smoothstep(0.045, 0.012, f) * step(0.72, hash21(float2(id, 12.0))));
    c *= 0.90 + 0.18 * fbm2(q * 9.0, 3);
    if (d < 0.150) {                                                               // crystals in the hollow
        float2 g = q * 34.0, cell = floor(g), fr = fract(g); float d1 = 9.0; float2 best = 0;
        for (int a = -1; a <= 1; a++) for (int b = -1; b <= 1; b++) { float2 k = float2(a, b), j = hash22(cell + k); float dd = length(k + j - fr); if (dd < d1) { d1 = dd; best = cell + k; } }
        float tw = hash21(best + 1.0); float3 cry = mix(w.shade.rgb, w.magic.rgb, 0.25 + 0.55 * tw); cry = mix(cry, w.lit.rgb, 0.75 * pow(0.5 + 0.5 * sin(t * 0.7 + tw * 60.0), 5.0));
        c = mix(cry * (0.60 + 0.55 * smoothstep(0.0, 0.15, d)), c, smoothstep(0.132, 0.150, d));
    }
    return c + 0.05 * smoothstep(0.55, 0.95, noise2(float2((q.x - q.y * 0.7) * 1.4, t * 0.025)));
}

/// 26. Rows of lavender at the end of the day.
static inline float3 sceneLavender(float2 q, float H, float t, float2 tilt, thread const WorldColors &w) {
    float line = -0.10 * H, y = q.y - line, h = y / (H - line);
    float3 c;
    c = mix(w.low.rgb, w.mid.rgb, smoothstep(0.0, 0.42, h)); c = mix(c, w.top.rgb, smoothstep(0.25, 1.0, h));
    float cl = fbm2(float2(q.x * 1.3 + t * 0.006, q.y * 5.0 + 6.0), 5); c = mix(c, w.lit.rgb, 0.50 * smoothstep(0.48, 0.86, cl) * smoothstep(-0.05, 0.12, h));
    c += w.sun.rgb * 0.24 * exp(-length((q - float2(0.22, line)) * float2(1.0, 2.0)) * 3.2);
    for (int i = 0; i < 3; i++) {
        float k = i, x = q.x + tilt.x * 0.008 * k, top_ = line + 0.095 - 0.036 * k + 0.085 * (fbm2(float2(x * (1.6 + 0.8 * k) + k * 7.0 + 1.0, k), 4) - 0.45);
        c = mix(c, mix(mix(w.low.rgb, w.mid.rgb, 0.7), w.shade.rgb, 0.12 + 0.20 * k), smoothstep(0.0016, -0.0016, q.y - top_));
    }
    if (y < 0.012) {
        float d = max(-y, 0.0) + 0.012, z = 0.30 / d, X = (q.x - 0.10 + tilt.x * 0.01) * z; float Z = z;
        float row = X * 2.1, id = floor(row), f = abs(fract(row) - 0.5) * 2.0;                       // 0 along the top of a row, 1 in the furrow
        float sway = 0.10 * sin(t * 0.9 + X * 1.3 + Z * 0.8); float2 at = float2(row * 7.0 + sway, Z * 16.0 + id * 9.0);
        float bush = noise2(at * 0.55) * 0.42 + noise2(at * float2(2.6, 1.7)) * 0.33 + noise2(at * float2(6.5, 3.6)) * 0.25;
        float edge = smoothstep(0.92, 0.60, f + 0.30 * (bush - 0.5)); float lit = saturate(0.62 - 0.45 * (fract(row) - 0.5) * 2.0 + 0.55 * (bush - 0.5));
        float3 flower_ = mix(w.shade.rgb, w.magic.rgb, lit); flower_ = mix(flower_, w.lit.rgb, 0.45 * smoothstep(0.62, 0.95, bush) * lit); flower_ = mix(flower_, w.sun.rgb, 0.22 * smoothstep(0.6, 0.0, f) * smoothstep(0.55, 0.9, bush));
        float3 earth = mix(w.shade.rgb, w.low.rgb, 0.20 + 0.10 * bush); float3 g = mix(earth, flower_, edge);
        g = mix(g, mix(w.magic.rgb, w.low.rgb, 0.55), smoothstep(6.0, 26.0, z) * 0.85); g *= 1.0 - 0.28 * smoothstep(0.25, 0.95, d);
        c = mix(c, g, smoothstep(0.012, 0.004, y));
    }
    for (int i = 0; i < 9; i++) { float k = i, r = hash21(float2(k, 41.0)); float2 o = float2((hash21(float2(k, 43.0)) - 0.5) * 1.0 + 0.06 * sin(t * (0.3 + 0.2 * r) + k), line - 0.10 - 0.62 * r + 0.04 * sin(t * (0.5 + 0.3 * r) + k * 3.0)); c += w.sun.rgb * 0.55 * smoothstep(0.0045, 0.0012, length(q - o)); }
    return c;
}

/// 27. Tall bamboo in the mist.
static inline float3 sceneBamboo(float2 q, float H, float t, float2 tilt, thread const WorldColors &w) {
    float h = q.y / H;
    float3 c = mix(w.mid.rgb, w.low.rgb, exp(-length((q - float2(-0.04, H * 0.22)) * float2(1.2, 0.7)) * 1.9)); c = mix(c, w.top.rgb, 0.60 * smoothstep(0.35, 1.1, h));
    for (int l = 0; l < 5; l++) {
        float k = l, near_ = k / 4.0, sc = 12.5 - 2.1 * k; float x = (q.x + tilt.x * 0.014 * k + 0.010 * near_ * sin(t * 0.35 + k + q.y * 1.1) * (h + 1.0) + 2.3 * k) * sc;
        float id = floor(x), r = hash21(float2(id, k + 3.0)); if (r > 0.44 + 0.05 * k && !(l < 2 && r < 0.72)) { }
        else {
            float lean = (hash21(float2(id, k + 11.0)) - 0.5) * 0.16, f = fract(x) - 0.5 - (hash21(float2(id, k + 7.0)) - 0.5) * 0.40 - lean * q.y, wide = 0.115 + 0.040 * r;
            float seg = q.y * (4.6 - 0.35 * k) + hash21(float2(id, k)) * 7.0, node = abs(fract(seg) - 0.5) * 2.0, joint = smoothstep(0.965, 1.0, node);
            float d = abs(f) - wide * (1.0 + 0.10 * joint), u = f / wide;
            float3 far_ = mix(w.low.rgb, w.mid.rgb, 0.45), tone = mix(w.shade.rgb, w.lit.rgb, saturate(0.62 - 0.50 * u - 0.35 * u * u)); tone = mix(tone, w.magic.rgb, 0.22 * noise2(float2(u * 2.0 + id, q.y * 3.0)));
            tone *= 1.0 - 0.32 * smoothstep(0.90, 0.985, node) + 0.0; tone = mix(tone, w.sun.rgb, 0.35 * joint);
            tone = mix(tone, far_, 0.82 * (1.0 - near_)); c = mix(c, tone, smoothstep(0.012 * sc * 0.12, -0.012 * sc * 0.12, d));
        }
        for (int j = 0; j < 2; j++) {                                              // leaves, thick above and sparse below
            float2 g = (q + tilt * 0.012 * k) * (6.0 - 0.75 * k) + float2(k * 3.7 + j * 0.5, j * 0.5 + k); g.x += 0.05 * sin(t * 0.8 + g.y * 2.0 + k); float2 n = floor(g), rr = hash22(n + k * 29.0 + j * 7.0);
            if (rr.x > 0.12 + 0.72 * smoothstep(0.32, 1.0, h)) continue;
            float2 p = turn(fract(g) - 0.5, 0.5 + 1.1 * (rr.y - 0.5) + (rr.x * 50.0 - floor(rr.x * 50.0) > 0.5 ? 0.0 : 2.1) + 0.08 * sin(t * 1.1 + rr.y * 20.0)); float u2 = saturate(p.x + 0.5), leaf = abs(p.y) - 0.070 * sin(u2 * 3.14159) * (1.1 - 0.5 * u2);
            float3 tone = mix(mix(w.shade.rgb, w.magic.rgb, 0.35 + 0.4 * rr.y), mix(w.low.rgb, w.mid.rgb, 0.45), 0.78 * (1.0 - near_)); c = mix(c, tone, smoothstep(0.012, -0.012, leaf) * step(abs(p.x), 0.5));
        }
        float mist = fbm2(float2(q.x * 1.5 - t * 0.010 + k * 3.0, q.y * 2.6 + k), 4); c = mix(c, mix(w.low.rgb, w.mid.rgb, 0.25), smoothstep(0.35, 0.85, mist) * 0.36 * (1.0 - 0.6 * near_) + 0.42 * smoothstep(-0.35, -1.05, h) * (1.0 - 0.55 * near_));
    }
    float2 v = q - float2(-0.34, H * 1.15); float an = atan2(v.x, -v.y), ray = noise2(float2(an * 8.0 + 2.0, t * 0.05)) * 0.6 + noise2(float2(an * 19.0, t * 0.07 + 3.0)) * 0.4;
    return c + w.sun.rgb * smoothstep(0.46, 0.88, ray) * 0.20 * smoothstep(-0.9, 0.4, h);
}
#endif
