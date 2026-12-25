// What you see while a page loads. Each style fills with `progress` and opens with `reveal`.
#ifndef VEIL_CORE_H
#define VEIL_CORE_H

static inline float3 veilSky(float2 q, thread const VeilUniforms &u) {     // q.y grows up, 0 at the middle
    WorldColors w = u.world;
    float h = q.y * 0.55 + 0.42;
    float3 c = mix(w.low.rgb, w.mid.rgb, smoothstep(0.15, 0.62, h));
    c = mix(c, w.top.rgb, smoothstep(0.5, 1.15, h));
    return mix(c, w.shade.rgb, 0.45 * smoothstep(0.2, -0.75, h));
}
static inline float segment(float2 p, float2 a, float2 b) { float2 pa = p - a, ba = b - a; return length(pa - ba * saturate(dot(pa, ba) / dot(ba, ba))); }

// 0. Flying through cloud toward a light. The cloud parts when the page is ready.
static inline float4 veilClouds(float2 q, float R, thread const VeilUniforms &u) {
    WorldColors w = u.world;
    float fly = u.time * 0.16 + u.progress * 0.9 + u.reveal * 1.1;
    float glow = 0.35 + 0.65 * u.progress;
    float3 light = mix(w.sun.rgb, u.tint.rgb, 0.22);
    float3 col = mix(veilSky(q, u), light, saturate(glow * exp(-R * (3.4 - 1.6 * u.progress))));
    for (int i = 0; i < 6; i++) {
        float z = fract(i / 6.0 + fly), depth = 1.0 / (0.16 + (1.0 - z) * 1.75);
        float2 s = turn(q, 0.5 * i) / depth * 2.1 + float2(i * 7.3, u.seed * 13.0 + i * 3.1);
        float n = fbm2(s + 0.35 * noise2(s * 0.7 + u.time * 0.05), 4);
        float hole = smoothstep(0.10, 0.95, R / depth * 1.5);                // always a way through
        float d = smoothstep(0.40, 0.74, n + hole * 0.24 - 0.10) * smoothstep(0.0, 0.22, z) * smoothstep(1.0, 0.78, z);
        float lit = saturate((n - fbm2(s - normalize(q + 0.001) * 0.16, 3)) * 2.4 + 0.52);
        float3 c = mix(w.shade.rgb, w.lit.rgb, lit);
        c = mix(c, light, 0.55 * exp(-R * 2.6) * glow);
        col = mix(col, c, d * 0.88);
    }
    col += light * 0.30 * glow * exp(-R * 4.5);
    float open = u.reveal * 2.5, rag = (fbm2(turn(q, u.seed) * 3.2 + u.seed * 9.0, 4) - 0.5) * 0.75;
    float a = smoothstep(open - 0.42, open, R + rag + 0.02) ;
    a = mix(1.0, a, smoothstep(0.0, 0.08, u.reveal));
    col = mix(col, light, 0.55 * smoothstep(0.5, 0.0, abs(R + rag - open)) * smoothstep(0.0, 0.1, u.reveal) * (1.0 - u.reveal));
    return float4(col, 1) * (a * smoothstep(1.0, 0.82, u.reveal));
}

// 1. Rings on bright water, one for each step forward. The last ring carries the page in.
static inline float4 veilRipples(float2 q, float R, thread const VeilUniforms &u) {
    WorldColors w = u.world;
    float2 g = q; float slope = 0;
    for (int i = 0; i < 4; i++) {
        float k = i, age = fract(u.time * 0.26 + k * 0.25), r = age * 1.7;
        float ring = sin((R - r) * 42.0) * exp(-abs(R - r) * 9.0) * (1.0 - age) * smoothstep(0.0, 0.08, age);
        slope += ring;
    }
    g += normalize(q + 0.0001) * slope * 0.05;
    float2 cg = g * 4.0 + float2(noise2(g * 3.0 + u.time * 0.15), noise2(g * 3.0 - u.time * 0.13 + 8.0)) * 1.6;
    float caustic = smoothstep(0.50, 0.95, noise2(cg + u.time * 0.1)) * 0.6;
    float3 deep = mix(w.shade.rgb, w.top.rgb, 0.45);
    float3 light = mix(w.sun.rgb, u.tint.rgb, 0.18);
    float fill = exp(-R * mix(3.6, 0.9, u.progress));
    float3 col = mix(deep, veilSky(g * 0.8 + float2(0, 0.2), u), 0.35 + 0.5 * fill);
    col = mix(col, light, saturate(fill * 0.46));
    col += light * caustic * (0.08 + 0.16 * fill) + w.lit.rgb * slope * 0.38;
    float ring = u.progress * 0.62 + 0.10;                                   // progress, as a ring of light
    col += light * (exp(-abs(R - ring) * 90.0) * 0.75 + exp(-abs(R - ring) * 20.0) * 0.16);
    float open = u.reveal * u.reveal * 2.3 + u.reveal * 0.25;
    float a = u.reveal > 0.0 ? smoothstep(open - 0.015, open + 0.015, R) : 1.0;
    col += light * u.reveal * exp(-abs(R - open) * 18.0) * 1.2;
    float inner = u.reveal > 0.0 ? (1.0 - a) * exp(-(open - R) * 16.0) * 0.65 * (1.0 - u.reveal) : 0.0;
    return float4(col * a + light * inner, a + inner);
}

// 2. A constellation that joins up as the page arrives, then you fall through it.
static inline float2 starSpot(int i, float seed) {
    float a = i * 0.785398 + 0.5 * (hash21(float2(i, seed)) - 0.5), r = 0.27 + 0.20 * hash21(float2(i + 3.0, seed * 2.0));
    return float2(cos(a) * r, sin(a) * r * 1.15 + 0.06);
}
static inline float4 veilStars(float2 q, float R, thread const VeilUniforms &u) {
    WorldColors w = u.world;
    float3 deep = mix(w.top.rgb * 0.34, float3(0.03, 0.04, 0.11), 0.45);
    float3 col = mix(mix(deep, w.shade.rgb * 0.55, 0.4 + 0.4 * q.y * -1.0), w.mid.rgb, 0.10);
    float dust = fbm2(turn(q, 0.7) * float2(1.2, 3.4) + u.seed * 5.0, 4);
    col += mix(w.mid.rgb, w.magic.rgb, dust) * smoothstep(0.42, 0.85, dust) * 0.26;
    float3 light = mix(w.sun.rgb, u.tint.rgb, 0.15);
    float rush = u.reveal * u.reveal;
    float ang = atan2(q.y, q.x);
    for (int l = 0; l < 4; l++) {                                            // stars streaming past
        float z = fract(l * 0.25 + u.time * 0.035 + u.progress * 0.08 + rush * 0.9), sc = mix(16.0, 2.6, z);
        float2 s = q * sc + l * 11.0, c = floor(s), h = hash22(c + l * 3.0);
        float2 f = fract(s) - 0.25 - 0.5 * h;
        float2 dir = normalize(q + 0.0001);
        float along = dot(f, dir), across = dot(f, float2(-dir.y, dir.x));
        float d = length(float2(along / (1.0 + rush * 9.0), across));
        col += (0.6 + 0.4 * light) * step(0.55, h.x) * smoothstep(0.055, 0.0, d) * smoothstep(0.0, 0.3, z) * smoothstep(1.0, 0.7, z);
    }
    float grow = 1.0 + rush * 5.0, drawn = u.progress * 8.0;
    float2 spot[9];
    for (int i = 0; i < 8; i++) spot[i] = starSpot(i, u.seed);
    spot[8] = spot[0];
    float2 p = q / grow;
    float line = 9.0, head = 9.0;
    for (int i = 0; i < 8; i++) {
        float part = saturate(drawn - i);
        float2 a = spot[i], b = spot[i + 1];
        if (part > 0.0) { line = min(line, segment(p, a, mix(a, b, part))); if (part < 1.0) head = length(p - mix(a, b, part)); }
        float on = smoothstep(i - 0.4, i + 0.1, drawn), d = length(p - a);
        float tw = 0.8 + 0.2 * sin(u.time * 3.0 + i * 2.0);
        col += light * tw * (exp(-d * 90.0) * (0.35 + 1.4 * on) + exp(-d * 24.0) * 0.30 * on);
    }
    col += light * (smoothstep(0.0045, 0.0, line) * 0.75 + exp(-line * 55.0) * 0.20) * (1.0 - u.reveal);
    col += light * (exp(-head * 60.0) + exp(-head * 18.0) * 0.4);
    float open = u.reveal * 1.9 - 0.25;
    float a = u.reveal > 0.0 ? smoothstep(open - 0.25, open + 0.12, R + 0.05 * (noise2(float2(ang * 2.0 + 9.0, u.seed * 9.0)) - 0.5)) : 1.0;
    return float4(saturate(col), 1) * a;
}

// 3. Ribbons of silk. They gather as it loads, then sweep up and away.
static inline float4 veilSilk(float2 q, float R, thread const VeilUniforms &u) {
    WorldColors w = u.world;
    float t = u.time * 0.35;
    float3 light = mix(w.sun.rgb, u.tint.rgb, 0.22), col = veilSky(q, u);
    float lift = u.reveal * u.reveal * 2.9;
    float a = 1;
    for (int i = 0; i < 6; i++) {
        float k = i, x = q.x * (0.9 + 0.12 * k);
        float mid = (0.95 - k * 0.36) - (1.0 - u.progress) * 0.16 * sin(k * 2.0 + u.seed * 6.0)
            + 0.17 * sin(x * (2.0 + 0.45 * k) + t * (0.8 + 0.13 * k) + k * 1.7 + u.seed * 6.0) + 0.06 * sin(x * 5.3 - t * 1.4 + k);
        float d = mid - q.y;                                                  // below this ribbon's upper edge
        float fold = 0.5 + 0.5 * sin(d * 11.0 + x * 3.0 + sin(x * 4.0 + t) * 0.9 + k * 2.0);
        float3 c = mix(mix(w.shade.rgb, w.mid.rgb, 0.25 + 0.12 * k), w.lit.rgb, fold * 0.72);
        c = mix(c, light, 0.42 * pow(fold, 5.0) * (0.4 + 0.6 * u.progress));
        float cover = smoothstep(-0.003, 0.003, d);
        col *= 1.0 - 0.20 * exp(-max(-d, 0.0) * 13.0) * (1.0 - cover);        // shadow on the one behind
        col = mix(col, c, cover);
        col += light * exp(-abs(d) * 95.0) * (0.25 + 0.75 * smoothstep(k / 6.0 - 0.1, k / 6.0 + 0.1, u.progress));
    }
    if (u.reveal > 0.0) {
        float hem = -1.35 + lift + 0.16 * sin(q.x * 3.2 + u.time * 1.5) + 0.05 * sin(q.x * 7.0 - u.time * 2.0);
        a = smoothstep(hem - 0.004, hem + 0.004, q.y);
        col += light * exp(-max(q.y - hem, 0.0) * 14.0) * 0.55;
        float under = (1.0 - a) * exp(-(hem - q.y) * 9.0) * 0.30;             // shadow falling on the page
        return float4(col * a, a + under);
    }
    return float4(col, 1);
}

// 4. A flower of light that opens petal by petal.
static inline float4 veilBloom(float2 q, float R, thread const VeilUniforms &u) {
    WorldColors w = u.world;
    float3 light = mix(w.sun.rgb, u.tint.rgb, 0.25);
    float3 col = mix(veilSky(q, u), light, 0.35 * exp(-R * 2.2) * (0.4 + u.progress));
    float ang = atan2(q.x, q.y);
    float grow = 0.75 + 0.25 * sin(u.time * 0.9) * 0.08 + u.reveal * u.reveal * 6.0;
    for (int ring = 3; ring >= 0; ring--) {
        float k = ring, on = smoothstep(k * 0.23, k * 0.23 + 0.30, u.progress + 0.10);
        float n = 6.0 + 2.0 * k, a = ang + k * 0.4 + u.time * (0.06 + 0.02 * k) * (ring % 2 == 0 ? 1.0 : -1.0) + (1.0 - on) * 0.6;
        float w0 = 6.28318 / n, cell = (fract(a / w0) - 0.5) * w0;
        float len = (0.17 + 0.105 * k) * grow * (0.35 + 0.65 * on);
        float2 p = float2(sin(cell), cos(cell)) * R;
        float y = p.y / len;
        float half_ = len * 0.36 * sqrt(saturate(y * (1.06 - y) * 3.6)) * (1.0 - 0.04 * k);
        float d = abs(p.x) - half_;
        float inside = smoothstep(0.004, -0.004, d) * step(y, 1.06) * on;
        float vein = exp(-abs(p.x) * 70.0) * 0.25;
        float3 c = mix(mix(w.lit.rgb, light, 0.35), mix(w.mid.rgb, w.shade.rgb, 0.18 * k), smoothstep(0.1, 1.05, y));
        c += light * (vein + 0.35 * exp(-abs(d) * 85.0));
        col = mix(col, c, inside * 0.82);
        col += light * on * 0.10 * exp(-max(d, 0.0) * 22.0) * smoothstep(1.4, 0.9, y);
    }
    col += light * (exp(-R * 15.0) * (0.5 + 0.8 * u.progress) + exp(-R * 45.0));
    float open = u.reveal * u.reveal * 2.6, n = 12.0;
    float scallop = 0.10 * abs(sin(ang * n * 0.5 + u.time * 0.1)) * (0.3 + u.reveal);
    float a = u.reveal > 0.0 ? smoothstep(open - 0.02, open + 0.02, R + scallop) : 1.0;
    col += light * u.reveal * exp(-abs(R + scallop - open) * 16.0);
    return float4(saturate(col) * a, a);
}

#include "VeilMore.h"

static inline float4 veilRender(float2 pos, int style, thread const VeilUniforms &u) {
    float2 q = float2(pos.x - 0.5 * u.size.x, 0.5 * u.size.y - pos.y) / u.size.x;   // -0.5...0.5 across
    q.y -= 0.04;
    float R = length(q);
    float4 c;
    if (style == 0) c = veilClouds(q, R, u);
    else if (style == 1) c = veilRipples(q, R, u);
    else if (style == 2) c = veilStars(q, R, u);
    else if (style == 3) c = veilSilk(q, R, u);
    else if (style == 4) c = veilBloom(q, R, u);
    else if (style == 5) c = veilComb(q, R, u);
    else if (style == 6) c = veilInk(q, R, u);
    else if (style == 7) c = veilAurora(q, R, u);
    else if (style == 8) c = veilSunrise(q, R, u);
    else if (style == 9) c = veilPetals(q, R, u);
    else c = veilBubbles(q, R, u);
    float g = (hash21(pos + fract(u.time) * 61.0) - 0.5) * 0.016 * c.a;
    return float4(clamp(c.r + g, 0.0, 1.0), clamp(c.g + g, 0.0, 1.0), clamp(c.b + g, 0.0, 1.0), saturate(c.a));
}
#endif
