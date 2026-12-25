// More ways to wait for a page. Included by VeilCore.h.
#ifndef VEIL_MORE_H
#define VEIL_MORE_H

// 5. Panes of honeycomb glass. They light from the middle, then tip away one by one.
static inline float4 veilComb(float2 q, float R, thread const VeilUniforms &u) {
    WorldColors w = u.world; float3 light = mix(w.sun.rgb, u.tint.rgb, 0.22);
    float2 s = float2(1.0, 1.7320508), p = q * 7.2 + 20.0;
    float2 a = p - s * floor(p / s) - s * 0.5, b = (p - s * 0.5) - s * floor((p - s * 0.5) / s) - s * 0.5;
    float2 g = dot(a, a) < dot(b, b) ? a : b, id = p - g, at = (id - 20.0) / 7.2;
    float far_ = length(at), r = hash21(floor(id * 2.0 + 0.5) + 3.0);
    float2 k = abs(g); float hex = 0.5 - max(k.x * 0.5 + k.y * 0.8660254, k.x);          // 0 at the rim
    float on = smoothstep(0.0, 0.22, u.progress * 1.45 - far_ * 1.10 - r * 0.20 + 0.10);
    float go = saturate((u.reveal * 2.3 - far_ * 1.15 - r * 0.25) * 2.2), size = 1.0 - go * go * (3.0 - 2.0 * go);
    float pulse = 0.5 + 0.5 * sin(u.time * 1.6 - far_ * 9.0 + r * 1.5);
    float3 sky = veilSky(at + g * 0.05 * (1.0 - on), u);
    float3 pane = mix(mix(sky, w.shade.rgb, 0.30 - 0.20 * r), mix(sky, light, 0.52 + 0.16 * pulse), on);
    pane += light * on * 0.30 * exp(-far_ * 2.6);
    float slope = dot(normalize(g + 0.0001), normalize(float2(-0.5, 0.85)));
    float bevel = smoothstep(0.085, 0.030, hex);
    pane = mix(pane, slope > 0.0 ? mix(pane, float3(1), 0.70) : pane * 0.66, bevel * abs(slope) * 0.75);
    pane += 0.10 * smoothstep(0.10, 0.0, abs(g.x * 0.7 - g.y * 0.5 + 0.16)) * (0.4 + 0.6 * on);
    float3 seam = mix(w.shade.rgb * 0.8, light, 0.35 * on + 0.25 * pulse * on);
    float face = smoothstep(0.020, 0.032, hex);
    float3 col = mix(seam, pane, face);
    float keep = smoothstep(0.0, 0.03, hex - 0.5 * (1.0 - size)) * step(0.002, size);
    if (go <= 0.0) keep = 1.0;
    col += light * go * 0.5;
    return float4(saturate(col) * keep, keep);
}

// 6. A drop of ink opening in water. It clears to leave the page.
static inline float4 veilInk(float2 q, float R, thread const VeilUniforms &u) {
    WorldColors w = u.world; float3 light = mix(w.sun.rgb, u.tint.rgb, 0.15);
    float t = u.time * 0.10; float2 p = q * 2.1 + u.seed * 7.0;
    float2 m1 = float2(fbm2(p + t, 4), fbm2(p + 5.2 - t, 4)), m2 = float2(fbm2(p + 2.6 * m1 + 1.7 + t * 0.6, 4), fbm2(p + 2.6 * m1 + 9.2, 4));
    float n = fbm2(p + 2.4 * m2, 5);
    float field = R * 1.25 + (n - 0.48) * 1.25;
    float front = u.progress * 1.35 - 0.10;
    float ink = smoothstep(front + 0.10, front - 0.42, field), vein = smoothstep(0.10, 0.0, abs(field - front));
    float3 water = mix(veilSky(q, u), light, 0.42);
    float3 deep = mix(w.top.rgb, w.shade.rgb, 0.55), bloom = mix(w.magic.rgb, u.tint.rgb, 0.40);
    float3 tone = mix(bloom, deep, smoothstep(0.30, 0.85, ink + 0.35 * (m2.x - 0.5)));
    tone = mix(tone, light, 0.34 * smoothstep(0.52, 0.80, m2.y) * (1.0 - 0.4 * ink));
    float3 col = mix(water, tone, saturate(ink * 1.25)); col = mix(col, bloom, vein * 0.35);
    col += light * 0.18 * exp(-R * 6.0) * (1.0 - ink);
    float open = u.reveal * 2.6 - 0.35;
    float a = u.reveal > 0.0 ? smoothstep(open - 0.30, open + 0.10, field + 0.10) : 1.0;
    a = mix(1.0, a, smoothstep(0.0, 0.06, u.reveal));
    col = mix(col, deep, 0.6 * (1.0 - a) * u.reveal);
    return float4(saturate(col) * a, a);
}

// 7. Curtains of northern light, drawn aside at the end.
static inline float4 veilAurora(float2 q, float R, thread const VeilUniforms &u) {
    WorldColors w = u.world; float3 light = mix(w.sun.rgb, u.tint.rgb, 0.2);
    float3 night = mix(w.top.rgb * 0.30, float3(0.02, 0.03, 0.09), 0.5);
    float3 col = mix(mix(night, w.mid.rgb * 0.42, 0.55), night, smoothstep(-0.9, 0.7, q.y));
    float2 g = q * 34.0; float st = hash21(floor(g));
    col += smoothstep(0.93, 1.0, st) * smoothstep(0.24, 0.02, length(fract(g) - 0.5)) * (0.4 + 0.4 * sin(u.time * 2.0 + st * 90.0));
    float part = u.reveal * u.reveal * 1.5;
    for (int i = 0; i < 6; i++) {
        float k = i, side = i % 2 == 0 ? -1.0 : 1.0, x = q.x - side * part * (0.7 + 0.1 * k);
        float mid = (k - 2.5) * 0.19 + 0.11 * sin(q.y * (2.0 + 0.3 * k) + u.time * (0.42 + 0.05 * k) + k * 1.9) + 0.045 * sin(q.y * 5.3 - u.time * 0.8 + k * 3.0);
        float d = x - mid, on = smoothstep(k * 0.13 - 0.12, k * 0.13 + 0.20, u.progress);
        float rays = 0.45 + 0.55 * noise2(float2(d * 60.0 + k * 9.0, q.y * 1.3 + u.time * 0.25)), foot = -0.62 + 0.10 * k + 0.09 * sin(q.x * 6.0 + k);
        float body = exp(-abs(d) * (d * side > 0.0 ? 34.0 : 8.0)) * smoothstep(foot - 0.05, foot + 0.22, q.y) * smoothstep(1.30, 0.10, q.y);
        float3 tone = mix(mix(w.magic.rgb, u.tint.rgb, 0.18), mix(w.mid.rgb, w.lit.rgb, 0.35), saturate(q.y * 0.9 + 0.35 + 0.05 * k));
        col += tone * body * rays * (0.10 + 0.95 * on) * (1.0 - 0.7 * u.reveal);
    }
    col += light * 0.12 * u.progress * exp(-R * 3.0);
    float hem = part * 1.05 - 0.02 + 0.05 * sin(q.y * 4.0 + u.time * 2.0) * smoothstep(0.0, 0.2, u.reveal) + 0.02 * sin(q.y * 11.0 - u.time * 3.0) * smoothstep(0.0, 0.2, u.reveal);
    float a = u.reveal > 0.0 ? smoothstep(hem - 0.03, hem + 0.05, abs(q.x)) : 1.0;
    col += mix(w.magic.rgb, light, 0.4) * exp(-max(abs(q.x) - hem, 0.0) * 20.0) * 0.9 * smoothstep(0.0, 0.1, u.reveal);
    return float4(saturate(col) * a, a);
}

// 8. The sun comes up over the hills as the page comes in.
static inline float4 veilSunrise(float2 q, float R, thread const VeilUniforms &u) {
    WorldColors w = u.world; float3 light = mix(w.sun.rgb, u.tint.rgb, 0.18);
    float rise = u.progress * u.progress * (3.0 - 2.0 * u.progress), up = -0.44 + 0.30 * rise + 0.55 * u.reveal;
    float h = q.y * 0.60 + 0.42;
    float3 dusk = mix(mix(w.shade.rgb, w.mid.rgb, smoothstep(0.75, 0.1, h)), w.shade.rgb * 0.6, smoothstep(0.4, 1.2, h));
    float3 day = mix(mix(w.low.rgb, w.mid.rgb, smoothstep(0.25, 0.75, h)), w.top.rgb, smoothstep(0.6, 1.2, h));
    float3 col = mix(dusk, day, rise);
    float2 v = q - float2(0, up); float d = length(v), an = atan2(v.y, v.x);
    float beam = 0.5 + 0.5 * sin(an * 16.0 + u.time * 0.25), soft = 0.5 + 0.5 * sin(an * 7.0 - u.time * 0.18 + 1.0);
    col = mix(col, light, saturate((0.55 * exp(-d * 2.6) + 0.20 * exp(-d * 1.2) * (0.35 * beam + 0.65 * soft)) * (0.35 + 0.75 * rise)));
    col = mix(col, mix(light, float3(1), 0.25), smoothstep(0.182, 0.178, d));
    col += light * 0.30 * exp(-max(d - 0.18, 0.0) * 16.0);
    for (int i = 0; i < 3; i++) {                                                  // thin cloud across it
        float k = i, y = 0.02 + 0.17 * k; float n = fbm2(float2(q.x * 1.6 + u.time * (0.03 + 0.01 * k) + k * 5.0, (q.y - y) * 13.0), 4);
        col = mix(col, mix(w.lit.rgb, light, 0.4), smoothstep(0.42, 0.75, n) * smoothstep(0.11, 0.0, abs(q.y - y)) * 0.55);
    }
    float drop = u.reveal * u.reveal * 1.4;
    for (int i = 0; i < 5; i++) {
        float k = i, near_ = k / 4.0;
        float line = -0.30 - 0.140 * k - drop * (0.6 + 0.35 * k) + (0.085 - 0.006 * k) * sin(q.x * (3.2 + 0.7 * k) + k * 2.4 + u.seed * 6.0) + 0.028 * sin(q.x * (7.0 + k) + k);
        float e = line - q.y;
        float3 tone = mix(mix(w.mid.rgb, w.low.rgb, 0.45 * rise), w.shade.rgb * (0.95 - 0.35 * near_), 0.30 + 0.62 * near_);
        tone = mix(tone, light, 0.42 * exp(-max(e, 0.0) * 26.0) * rise * (1.0 - 0.5 * near_) + 0.10 * rise * exp(-d * 2.0));
        float mist = fbm2(float2(q.x * 2.0 - u.time * 0.05 + k * 3.0, q.y * 6.0 + k), 3);
        tone = mix(tone, mix(w.low.rgb, light, 0.3), 0.34 * smoothstep(0.35, 0.8, mist) * (1.0 - near_));
        col = mix(col, tone, smoothstep(-0.002, 0.002, e));
    }
    float open = u.reveal * u.reveal * 2.3;
    float a = u.reveal > 0.0 ? smoothstep(open - 0.10, open + 0.03, d + 0.04 * beam * u.reveal) : 1.0;
    col += light * u.reveal * 1.1 * exp(-abs(d - open) * 9.0);
    return float4(saturate(col) * a, a);
}

// 9. Petals circling, and then a gust.
static inline float4 veilPetals(float2 q, float R, thread const VeilUniforms &u) {
    WorldColors w = u.world; float3 light = mix(w.sun.rgb, u.tint.rgb, 0.25);
    float gust = u.reveal * u.reveal;
    float3 col = mix(veilSky(q, u), light, 0.45 * exp(-R * 2.4) * (0.4 + 0.6 * u.progress));
    float along = q.x * 0.82 + q.y * 0.42;
    float stir = fbm2(float2(along * 1.2 - u.time * 0.25, (q.y * 0.82 - q.x * 0.42) * 7.0), 4);
    col = mix(col, w.lit.rgb, 0.28 * smoothstep(0.45, 0.85, stir));
    float edge = -1.25 + u.reveal * 2.7 + 0.10 * sin(q.y * 5.0 - u.time * 2.0) + 0.16 * (stir - 0.5);
    float a = u.reveal > 0.0 ? smoothstep(edge - 0.16, edge + 0.02, along) : 1.0;
    float cover = a; col *= a;
    for (int i = 0; i < 34; i++) {
        float k = i, r = hash21(float2(k, u.seed * 9.0)), r2 = hash21(float2(k, 7.0)), r3 = hash21(float2(k, 13.0));
        float on = smoothstep(r * 0.85, r * 0.85 + 0.14, u.progress + 0.10); if (on <= 0.0) continue;
        float turnBy = u.time * (0.55 + 0.35 * r2) + k * 2.4 + u.progress * 1.5, out_ = 0.20 + 0.34 * r2 + (1.0 - on) * 0.5;
        float2 o = float2(cos(turnBy) * out_, sin(turnBy) * out_ * (1.0 + 0.55 * r3) + 0.04 * sin(u.time * 1.3 + k));
        o += float2(1.9, 0.75 + 0.5 * (r - 0.5)) * gust * (0.8 + 0.7 * r3) ;
        float2 p = q - o; float size = 0.042 + 0.046 * r3 * r3 + 0.010 * r2; if (dot(p, p) > size * size * 1.7) continue;
        p = turn(p, turnBy * 1.3 + r * 6.0) / size; float tip = cos(u.time * (1.1 + r2) + k * 1.7), flat_ = 0.42 + 0.58 * abs(tip); p.y = p.y / flat_ + 0.16 * p.x * p.x * (r - 0.5) * 2.0;
        float y = p.x * 0.5 + 0.5, wide = 0.74 * pow(saturate(y), 0.62) * sqrt(saturate(1.0 - pow(saturate(y), 5.0))), d = abs(p.y) - wide;
        d = max(d, 0.10 - length((p - float2(1.04, 0)) * float2(1.0, 0.8)));
        float hit = smoothstep(0.045, -0.045, d) * step(0.0, y) * step(y, 1.0) * on;
        float3 blush = mix(float3(1.0, 0.66, 0.72), mix(w.magic.rgb, u.tint.rgb, 0.3), 0.22);
        float3 tone = mix(blush, mix(w.lit.rgb, float3(1.0, 0.95, 0.96), 0.6), smoothstep(0.05, 0.95, y) * 0.80);
        tone *= 0.93 + 0.07 * tip; tone *= 1.0 - 0.07 * exp(-abs(p.y) * 14.0) * (1.0 - y); tone += 0.06 * smoothstep(-0.10, 0.0, d);
        col = mix(col, tone, hit); cover = mix(cover, 1.0, hit);
    }
    col += light * 0.5 * exp(-abs(along - edge) * 16.0) * a * smoothstep(0.0, 0.1, u.reveal);
    return float4(saturate(col), cover);
}

// 10. Bubbles rising and gathering, until the last one swallows the screen.
static inline float4 veilBubbles(float2 q, float R, thread const VeilUniforms &u) {
    WorldColors w = u.world; float3 light = mix(w.sun.rgb, u.tint.rgb, 0.2);
    float3 col = mix(veilSky(q, u), light, 0.30 * exp(-R * 2.0) * (0.4 + 0.6 * u.progress));
    float an = atan2(q.x, 1.2 - q.y); float ray = noise2(float2(an * 9.0, u.time * 0.12)) * 0.6 + noise2(float2(an * 21.0, u.time * 0.16 + 4.0)) * 0.4;
    col += light * 0.18 * smoothstep(0.45, 0.85, ray) * smoothstep(-0.9, 0.9, q.y);
    for (int i = 0; i < 26; i++) {
        float k = i, r = hash21(float2(k, u.seed * 7.0 + 1.0)), r2 = hash21(float2(k, 5.0)), r3 = hash21(float2(k, 11.0));
        float on = smoothstep(r * 0.80, r * 0.80 + 0.12, u.progress + 0.16); if (on <= 0.0) continue;
        float life = fract(u.time * (0.050 + 0.045 * r2) + r3 + u.reveal * 0.25), rad = (0.022 + 0.082 * r2 * r2) * on * smoothstep(0.0, 0.10, life);
        float2 o = float2((hash21(float2(k, 3.0)) - 0.5) * 1.06 + 0.030 * sin(u.time * (0.9 + r) + k * 2.0), -1.25 + 2.5 * life);
        float2 v = q - o; float wob = 1.0 + 0.05 * sin(u.time * 3.0 + k); v = float2(v.x * wob, v.y / wob); float d = length(v) / max(rad, 0.0001); if (d > 1.05) continue;
        float2 n = v / max(rad, 0.0001); float rim = pow(saturate(d), 5.0);
        float3 through = mix(veilSky(q - n * 0.22 * rad / 0.08, u), light, 0.16);
        float3 film = 0.5 + 0.5 * cos(6.28318 * (float3(0.0, 0.33, 0.67) + d * 1.1 + n.y * 0.4 + r));
        float3 tone = through + light * 0.08 + (0.55 * w.lit.rgb + 0.45 * film) * rim * 0.62;
        tone += smoothstep(0.24, 0.10, length(n - float2(-0.40, 0.46))) * 0.85 + smoothstep(0.12, 0.04, length(n - float2(0.42, -0.50))) * 0.45;
        col = mix(col, tone, smoothstep(1.02, 0.97, d) * 0.92);
    }
    float open = u.reveal * u.reveal * 2.2 + u.reveal * 0.12, a = 1;
    if (u.reveal > 0.0) {
        float wob = open * (1.0 + 0.025 * sin(atan2(q.y, q.x) * 3.0 + u.time * 5.0) * (1.0 - u.reveal)); a = smoothstep(wob - 0.004, wob + 0.004, R);
        float in_ = saturate(1.0 - (wob - R) / max(wob, 0.001)); float3 film = 0.5 + 0.5 * cos(6.28318 * (float3(0.0, 0.33, 0.67) + in_ * 1.4 + q.y));
        float skin = (1.0 - a) * pow(in_, 7.0) * 0.75 * (1.0 - u.reveal);
        float3 rim = mix(w.lit.rgb, film, 0.45);
        return float4(saturate(col) * a + rim * skin, a + skin);
    }
    return float4(saturate(col), 1);
}
#endif
