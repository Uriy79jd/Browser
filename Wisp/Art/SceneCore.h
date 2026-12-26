// The places that aren't skies. Each is one function: a pixel in, a colour out.
// q runs -0.5...0.5 across with y growing up from the middle; H is half the height in the same units.
#ifndef SCENE_CORE_H
#define SCENE_CORE_H

/// 1. Plain: slow pools of colour under fine grain.
static inline float3 scenePlain(float2 q, float H, float t, thread const WorldColors &w) {
    float2 s = q + 0.10 * float2(noise2(q * 1.6 + t * 0.03) - 0.5, noise2(q * 1.6 + 7.0 - t * 0.025) - 0.5);
    float h = s.y / H;
    float3 c = mix(w.low.rgb, w.top.rgb, smoothstep(-0.9, 0.9, h));
    float2 a = float2(-0.38 + 0.10 * sin(t * 0.07), H * 0.42 + 0.10 * cos(t * 0.05)), b = float2(0.40 + 0.08 * cos(t * 0.06), -H * 0.12), d = float2(-0.25 + 0.12 * sin(t * 0.045 + 2.0), -H * 0.62);
    c = mix(c, w.lit.rgb, 0.85 * exp(-dot(s - a, s - a) * 3.4));
    c = mix(c, w.mid.rgb, 0.80 * exp(-dot(s - b, s - b) * 3.0));
    c = mix(c, w.magic.rgb, 0.70 * exp(-dot(s - d, s - d) * 3.6));
    return mix(c, w.sun.rgb, 0.32 * exp(-dot(s - float2(0, H * 0.24), s - float2(0, H * 0.24)) * 9.0));
}

/// 2. A misty wood with light coming through.
static inline float3 sceneWood(float2 q, float H, float t, float2 tilt, thread const WorldColors &w) {
    float h = q.y / H;
    float2 glowAt = float2(0.06, H * 0.26);
    float3 c = mix(w.mid.rgb, w.low.rgb, exp(-length((q - glowAt) * float2(1.0, 0.8)) * 2.4));
    c = mix(c, w.top.rgb, 0.55 * smoothstep(0.25, 1.1, h));
    for (int i = 0; i < 6; i++) {
        float k = i, near_ = k / 5.0, sc = 7.5 - k * 1.05;
        float x = (q.x + tilt.x * 0.012 * k + 3.7 * k) * sc, id = floor(x), f = fract(x) - 0.5;
        float r = hash21(float2(id, k)), lean = (r - 0.5) * 0.18;
        float wide = (0.050 + 0.060 * hash21(float2(id, k + 9.0))) * (1.0 - 0.28 * near_) * (1.0 + 0.55 * smoothstep(-0.2, -1.0, h)) * (0.85 + 0.25 * near_);
        float bark = (noise2(float2(x * 9.0, q.y * 5.0 + k)) - 0.5) * 0.020;
        float trunk = smoothstep(0.012 * sc * 0.5, 0.0, abs(f - (r - 0.5) * 0.45 - lean * q.y) - wide + bark) * step(0.22 + 0.25 * near_, hash21(float2(id + 3.0, k)));
        // Leaves hang from above, ferns rise from below.
        float leaf = fbm2(float2(q.x * (3.6 + k * 0.7) + k * 5.0 + 0.05 * sin(t * 0.4 + k), q.y * (4.0 + k * 0.4) + k * 3.0), 4);
        float canopy = smoothstep(0.0, 0.05, leaf - 0.98 + 0.80 * smoothstep(0.28 + 0.03 * k, 1.12, h));
        float sway = 0.025 * sin(t * 0.5 + q.x * 6.0 + k), fern = -0.62 - 0.075 * k + 0.16 * fbm2(float2(q.x * (4.0 + k) + k * 11.0, k), 3) + 0.05 * abs(sin((q.x + sway) * (26.0 - 2.0 * k) + k * 2.0)) * noise2(float2(q.x * 7.0, k));
        float a = max(max(trunk, canopy), smoothstep(0.008, -0.008, h - fern));
        float3 tone = mix(mix(w.low.rgb, w.mid.rgb, 0.55), w.shade.rgb, pow(near_, 0.75) * 0.96 + 0.04);
        tone += w.sun.rgb * 0.10 * (1.0 - near_) * exp(-length(q - glowAt) * 3.0);
        c = mix(c, tone, a);
        float mist = fbm2(float2(q.x * 1.7 - t * (0.010 + 0.004 * k) + k * 4.0, q.y * 3.2 + k * 2.0), 4);
        c = mix(c, mix(w.low.rgb, w.mid.rgb, 0.35), smoothstep(0.35, 0.85, mist) * (0.34 - 0.05 * k) * smoothstep(0.55, -0.35, h));
    }
    float2 v = q - float2(0.30, H * 1.12); float an = atan2(v.x, -v.y), rr = length(v);
    float ray = smoothstep(0.45, 0.85, noise2(float2(an * 9.0 + 4.0, t * 0.05)) * 0.6 + noise2(float2(an * 21.0, t * 0.07 + 3.0)) * 0.4);
    return c + w.sun.rgb * ray * 0.24 * smoothstep(2.6 * H, 0.2, rr) * smoothstep(-1.0, 0.3, h);
}

/// 3. Under the sea, looking up at the light.
static inline float3 sceneSea(float2 q, float H, float t, float2 tilt, thread const WorldColors &w) {
    float h = q.y / H;
    float3 c = mix(w.mid.rgb, w.top.rgb, smoothstep(0.10, 1.05, h + 0.12 * q.x));
    c = mix(c, w.low.rgb, smoothstep(0.25, -0.95, h));
    float2 v = q - float2(-0.16, H * 1.25); float an = atan2(v.x, -v.y), rr = length(v);
    float ray = noise2(float2(an * 7.0 + t * 0.05, t * 0.06)) * 0.55 + noise2(float2(an * 17.0 - t * 0.07, t * 0.05 + 4.0)) * 0.45;
    c += w.sun.rgb * smoothstep(0.42, 0.92, ray) * 0.30 * exp(-rr * 0.85) * smoothstep(-0.9, 0.6, h);
    float2 cg = float2(q.x * 7.0, (q.y - H) * 22.0) + float2(noise2(q * 6.0 + t * 0.3), noise2(q * 6.0 - t * 0.25)) * 1.4;
    c += w.sun.rgb * pow(1.0 - abs(noise2(cg + t * 0.2) * 2.0 - 1.0), 7.0) * 0.42 * smoothstep(0.80, 1.0, h);
    for (int i = 0; i < 9; i++) {                                              // a small shoal passing behind
        float k = i, sp = 0.020 + 0.004 * hash21(float2(k, 1.0));
        float2 o = float2(fract(k * 0.071 + t * sp + hash21(float2(k, 2.0)) * 0.22) * 1.7 - 0.85, H * 0.10 + 0.20 * (hash21(float2(k, 3.0)) - 0.5) + 0.012 * sin(t * 0.8 + k));
        float2 f = (q - o) * 42.0; f.y += 0.18 * sin(f.x * 1.5 - t * 6.0 + k);
        float body = length(f * float2(0.62, 1.7)) - 0.62, tail = max(abs(f.y) - 0.42 * saturate(-f.x - 0.7), abs(f.x + 1.15) - 0.38);
        c = mix(c, mix(w.mid.rgb, w.shade.rgb, 0.55), smoothstep(0.10, -0.06, min(body, tail)) * 0.75);
    }
    for (int i = 0; i < 4; i++) {
        float k = i, near_ = (k + 1.0) / 4.0;
        float3 tone = mix(mix(w.low.rgb, w.mid.rgb, 0.45), w.shade.rgb, near_);
        for (int j = 0; j < 7; j++) {                                          // kelp, taller toward the sides
            float n = j, r = hash21(float2(n, k + 5.0));
            float bx = (n - 3.0) * 0.185 + (r - 0.5) * 0.12 + tilt.x * 0.010 * k;
            float tall = (0.10 + 0.95 * smoothstep(0.10, 0.52, abs(bx)) + 0.18 * r) * H * (0.62 + 0.38 * near_);
            float y = q.y + H; if (y > tall || abs(q.x - bx) > 0.20) continue;
            float u = y / tall, cx = bx + (0.020 + 0.075 * u) * u * sin(t * 0.55 + n * 1.9 + k + u * 3.2);
            float dx = q.x - cx;
            float stalk = abs(dx) - 0.0045 * (1.2 - u);
            float side = floor(y * 17.0 + n) , fy = fract(y * 17.0 + n) - 0.5, sgn = fract(side * 0.5) < 0.25 ? 1.0 : -1.0;
            float2 lf = float2(dx * sgn - 0.030, fy / 17.0 - 0.30 * (dx * sgn)); float leaf = (length(lf * float2(1.0, 3.6)) - 0.030 * (1.15 - 0.6 * u));
            c = mix(c, tone + w.magic.rgb * 0.10 * u * near_, smoothstep(0.004, -0.002, min(stalk, leaf)));
        }
        float floor_ = -0.80 - 0.055 * k + 0.05 * sin(q.x * (5.0 + k) + k * 2.0) + 0.05 * noise2(float2(q.x * 9.0 + k * 7.0, k));
        c = mix(c, tone * (1.0 + 0.25 * smoothstep(-0.05, 0.0, h - floor_)), smoothstep(0.006, -0.006, h - floor_));
    }
    for (int i = 0; i < 12; i++) {                                             // bubbles
        float k = i, r = 0.003 + 0.007 * hash21(float2(k, 8.0)), life = fract(t * (0.03 + 0.02 * hash21(float2(k, 9.0))) + hash21(float2(k, 6.0)));
        float2 o = float2((hash21(float2(k, 7.0)) - 0.5) * 0.95 + 0.018 * sin(t * 1.1 + k * 3.0), (life * 2.1 - 1.05) * H);
        float d = length(q - o); 
        c += w.sun.rgb * (smoothstep(0.0022, 0.0, abs(d - r)) * 0.40 + smoothstep(r * 0.35, 0.0, length(q - o - float2(-r, r) * 0.35)) * 0.50) * sin(life * 3.14159);
    }
    return c;
}

/// 4. Dunes at the end of the day.
static inline float duneLine(float x, float k) {
    float s = x * (1.05 + 0.10 * k) + k * 1.93;
    return 0.105 * sin(s * 2.3) + 0.055 * sin(s * 4.7 + 1.3) + 0.050 * (1.0 - abs(sin(s * 1.55 + k)) * 1.4);
}
static inline float3 sceneDunes(float2 q, float H, float t, float2 tilt, thread const WorldColors &w) {
    float h = q.y / H;
    float3 c = mix(w.low.rgb, w.mid.rgb, smoothstep(0.05, 0.55, h));
    c = mix(c, w.top.rgb, smoothstep(0.42, 1.15, h));
    c += w.sun.rgb * 0.15 * exp(-length((q - float2(-0.18, H * 0.10)) * float2(1.0, 1.7)) * 2.8);
    for (int i = 0; i < 6; i++) {
        float k = i, near_ = k / 5.0;
        float x = q.x + tilt.x * 0.016 * k, base = H * (0.10 - 0.225 * k + 0.012 * k * k);
        float amp = 0.55 + 0.28 * k, y = base + amp * duneLine(x, k), e = 0.004;
        float slope = amp * (duneLine(x + e, k) - duneLine(x - e, k)) / (2.0 * e), d = y - q.y;
        if (d < -0.02) continue;
        // One side catches the light, the other falls into shade along a soft crest that wanders down the slope.
        float lx = x + d * (0.55 + 0.25 * sin(k * 2.0)) + 0.030 * sin(d * 9.0 + k), ls = amp * (duneLine(lx + e, k) - duneLine(lx - e, k)) / (2.0 * e);
        float lit = smoothstep(-0.16, 0.20, ls + 0.02);
        float ripple = sin((d * (150.0 - 14.0 * k) + 9.0 * noise2(float2(x * 5.0, d * 9.0 + k)) + x * 14.0)) * 0.5 + 0.5;
        float3 tone = mix(w.shade.rgb, w.lit.rgb, lit * (0.92 - 0.10 * d));
        tone *= 1.0 - 0.055 * ripple * smoothstep(0.02, 0.2, d) * near_;
        tone = mix(tone, mix(w.low.rgb, w.mid.rgb, 0.2), (1.0 - near_) * 0.62 * exp(-d * 1.4));
        tone += w.sun.rgb * 0.20 * smoothstep(0.012, 0.0, d) * lit;
        c = mix(c, tone, smoothstep(-0.0015, 0.0015, d));
        float blow = fbm2(float2(x * 7.0 - t * 0.55, q.y * 26.0 + k * 7.0), 3);
        c += w.lit.rgb * smoothstep(0.48, 0.9, blow) * 0.32 * exp(-abs(d + 0.012) * 42.0) * smoothstep(0.0, 0.25, slope + 0.10);
    }
    return c;
}

/// 5. A city at night through a wet window.
static inline float3 cityLights(float2 q, float H, float t, thread const WorldColors &w) {
    float h = q.y / H;
    float3 c = mix(w.low.rgb, w.top.rgb, smoothstep(-0.7, 0.75, h));
    for (int l = 0; l < 3; l++) {
        float k = l, sc = 3.4 + 2.3 * k; float2 g = q * sc + float2(k * 5.3 + t * 0.006 * (k - 1.0), k * 2.7), id = floor(g);
        for (int a = -1; a <= 1; a++) for (int b = -1; b <= 1; b++) {
            float2 n = id + float2(a, b); float r = hash21(n + k * 17.0);
            float y = (n.y + 0.5 - k * 2.7) / sc / H;
            if (r < 0.40 + 0.55 * smoothstep(-0.05, 0.62, y)) continue;
            float2 o = n + 0.5 + 0.38 * (hash22(n + k * 3.0) * 2.0 - 1.0);
            float R = 0.26 + 0.24 * hash21(n + 4.0), d = length(g - o) - R;
            float hue = hash21(n + 8.0);
            float3 tint = hue < 0.46 ? w.sun.rgb : hue < 0.68 ? w.magic.rgb : hue < 0.86 ? w.lit.rgb : w.mid.rgb;
            float on = 0.75 + 0.25 * sin(t * (0.3 + hue) + r * 30.0);
            c += tint * on * (smoothstep(0.045 + 0.04 * k, -0.03, d) * (0.30 + 0.24 * smoothstep(-0.10, 0.0, d)) + exp(-max(d, 0.0) * 5.0) * 0.055) * (0.95 - 0.18 * k);
        }
    }
    return c;
}
static inline float3 sceneCity(float2 q, float H, float t, thread const WorldColors &w) {
    float2 bend = 0; float shine = 0, wet = 0;
    for (int l = 0; l < 3; l++) {
        float k = l; bool runs = l == 0;
        float2 sc = runs ? float2(8.0, 3.0) : float2(17.0 + 13.0 * (k - 1.0), 17.0 + 13.0 * (k - 1.0));
        float2 g = q * sc + k * 9.7; float col = floor(g.x);
        if (runs) g.y += t * 0.16 * (0.6 + 0.8 * hash21(float2(col, 3.0))) + hash21(float2(col, 5.0)) * 9.0;
        float2 id = floor(g), f = fract(g) - 0.5; float r = hash21(id + k * 31.0);
        if (r < (runs ? 0.45 : 0.62)) continue;
        float2 o = (hash22(id + 2.0) - 0.5) * (runs ? float2(0.5, 0.2) : float2(0.55, 0.55));
        float2 e = (f - o) / sc; if (runs) e.x += 0.004 * sin(q.y * 60.0 + r * 9.0);
        float R = (runs ? 0.0165 : 0.0105 / (1.0 + 0.5 * k)) * (0.65 + 0.6 * hash21(id + 6.0)) * (runs ? 1.0 : 0.6 + 0.4 * sin(t * 0.05 + r * 40.0));
        e.y *= e.y < 0.0 ? 1.0 : 0.78;
        float d = length(e) / max(R, 0.0001);
        if (d < 1.0) { bend = -e / R * (0.10 + 0.16 * d * d); shine = smoothstep(0.35, 0.0, length(e / R - float2(-0.35, 0.40))) * 0.75 - 0.30 * smoothstep(0.6, 1.0, d); wet = smoothstep(1.0, 0.86, d); }
        if (runs && e.y > 0.0 && d >= 1.0) { float tr = smoothstep(0.55 * R, 0.0, abs(e.x)) * smoothstep(0.30, 0.0, e.y); bend += float2(-e.x * 5.0, 0) * tr; shine += 0.05 * tr; }
    }
    float3 c = cityLights(q, H, t, w);
    if (wet > 0.0 || length(bend) > 0.0001) { float3 r = cityLights(float2(q.x + bend.x, q.y + bend.y * 1.4), H, t, w) * 1.25; c = mix(c, r, max(wet, saturate(length(bend) * 60.0))); }
    float fog = fbm2(q * 3.0 + 4.0, 3);
    c = mix(c, w.mid.rgb * 0.55 + w.low.rgb * 0.45, 0.16 * smoothstep(0.35, 0.8, fog) * (1.0 - wet));
    return c + w.sun.rgb * max(shine, 0.0) + min(shine, 0.0) * 0.4;
}

/// 6. Cut paper, sheet behind sheet, with a lit hollow in the middle.
static inline float3 scenePaper(float2 q, float H, float t, float2 tilt, thread const WorldColors &w) {
    float2 m = float2(0.0, H * 0.24);
    float2 v = (q - m) * float2(1.0, 0.80);
    float3 c = mix(w.sun.rgb, w.low.rgb, smoothstep(0.0, 0.55, length(v)));
    float fibre = noise2(q * 210.0) * 0.5 + noise2(float2(q.x * 60.0, q.y * 330.0)) * 0.5;
    for (int i = 0; i < 7; i++) {                                              // the furthest sheet first
        float k = i, near_ = k / 6.0;
        float2 s = v - tilt * 0.010 * k;
        float2 lo = s - float2(-0.012, 0.022) * (0.8 + 0.25 * k);              // light from the upper left
        float edge = 0, cast = 0;
        for (int j = 0; j < 2; j++) {
            float2 p = j == 0 ? s : lo; float a = atan2(p.y, p.x), r = length(p);
            float2 way = p / max(r, 0.0001);
            float wave = 0.085 * (noise2(way * 1.9 + k * 6.1 + t * 0.012) - 0.5) * (1.0 + k) * 0.62 + 0.020 * sin(a * 7.0 + k * 1.7) * (0.6 + 0.2 * k);
            float e = r - (0.520 + 0.098 * k + wave);
            if (j == 0) edge = e; else cast = e;
        }
        c *= 1.0 - 0.34 * smoothstep(-0.050, 0.010, cast) * (1.0 - smoothstep(0.0, 0.004, edge));
        float3 tone = mix(mix(w.lit.rgb, w.mid.rgb, saturate(near_ * 2.0)), w.shade.rgb, saturate(near_ * 2.0 - 1.0));
        if (i % 3 == 1) tone = mix(tone, w.magic.rgb, 0.45);
        tone *= 0.965 + 0.07 * fibre;
        tone += 0.10 * smoothstep(0.006, 0.0, edge) * step(0.0, edge);         // the pale cut edge
        c = mix(c, tone, smoothstep(-0.0012, 0.0012, edge));
    }
    return c;
}

#include "SceneMore.h"
#include "SceneNew.h"

static inline float3 sceneRender(float2 pos, thread const SkyUniforms &u) {
    WorldColors w = u.world;
    float H = 0.5 * u.size.y / u.size.x, wide = u.size.x > u.size.y ? 1.7 : 1.0;
    float2 q = float2(pos.x / u.size.x - 0.5, 0.5 * u.size.y / u.size.x - pos.y / u.size.x);
    H *= wide; q = q * wide;
    float2 f = float2((u.touch.x - 0.5) * wide, (0.5 - u.touch.y) * 2.0 * H);
    if (u.touchGlow > 0.001) { float2 v = q - f; q -= v * 0.16 * u.touchGlow * exp(-dot(v, v) * 14.0); }
    float t = u.time * u.speed; int n = int(w.scene + 0.5);
    float3 c;
    if (n == 1) c = scenePlain(q, H, t, w);
    else if (n == 2) c = sceneWood(q, H, t, u.tilt, w);
    else if (n == 3) c = sceneSea(q, H, t, u.tilt, w);
    else if (n == 4) c = sceneDunes(q, H, t, u.tilt, w);
    else if (n == 5) c = sceneCity(q, H, t, w);
    else if (n == 6) c = scenePaper(q, H, t, u.tilt, w);
    else if (n == 7) c = scenePeaks(q, H, t, u.tilt, w);
    else if (n == 8) c = sceneOrbit(q, H, t, u.tilt, w);
    else if (n == 9) c = sceneMeadow(q, H, t, u.tilt, w);
    else if (n == 10) c = sceneSnow(q, H, t, u.tilt, w);
    else if (n == 11) c = sceneBlossom(q, H, t, u.tilt, w);
    else if (n == 12) c = sceneGlass(q, H, t, w);
    else if (n == 13) c = sceneLanterns(q, H, t, u.tilt, w);
    else if (n == 14) c = sceneTide(q, H, t, w);
    else if (n == 15) c = sceneLava(q, H, t, w);
    else if (n == 16) c = sceneArcade(q, H, t, u.tilt, w);
    else if (n == 17) c = sceneMarble(q, H, t, w);
    else if (n == 18) c = sceneContour(q, H, t, w);
    else if (n == 19) c = sceneMaple(q, H, t, u.tilt, w);
    else if (n == 20) c = scenePond(q, H, t, u.tilt, w);
    else if (n == 21) c = sceneFacets(q, H, t, w);
    else if (n == 22) c = sceneCrest(q, H, t, w);
    else if (n == 23) c = sceneFoil(q, H, t, u.tilt, w);
    else if (n == 24) c = sceneBalloons(q, H, t, u.tilt, w);
    else if (n == 25) c = sceneAgate(q, H, t, w);
    else if (n == 26) c = sceneLavender(q, H, t, u.tilt, w);
    else c = sceneBamboo(q, H, t, u.tilt, w);
    if (u.touchGlow > 0.001) c += w.sun.rgb * 0.16 * u.touchGlow * exp(-length(q - f) * 6.0);
    c = mix(c, w.top.rgb * 0.8, u.dim * 0.5);
    float g = n == 1 ? 0.050 : 0.018;
    return saturate(c + (hash21(pos + fract(u.time) * (n == 1 ? 0.0 : 61.0)) - 0.5) * g);
}
#endif
