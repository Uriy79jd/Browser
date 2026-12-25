// A sea of cloud, lit from behind. One renderer; each world only changes its colours and weather.
#ifndef SKY_CORE_H
#define SKY_CORE_H

static inline float cloudShape(float3 p, float t, float cover, int octaves) {
    float3 q = p + float3(0.04 * t, 0, 0.10 * t);
    float2 g = float2(q.x, q.z);
    float side = smoothstep(0.6, 5.0, abs(p.x) * 1.7 - 0.05 * p.z);              // tall at the edges, open in the middle
    float land = noise2(g * 0.33 + 4.0) * 0.65 + noise2(g * 0.71 + 11.0) * 0.35;
    float top = -0.35 + cover * (smoothstep(0.28, 0.90, land) * (1.2 + 2.5 * side) + 0.95 * side);
    float f = 0, a = 0.56;
    float3 s = q * 0.95;
    for (int i = 0; i < octaves; i++) {
        float n = noise3(s);
        f += a * (i == 0 ? 1.15 * n + 0.12 : 1.5 * abs(n * 2.0 - 1.0));            // round, cauliflower edges
        s = s * 2.13 + float3(1.7, 9.2 - 0.03 * t, 3.1); a *= 0.46;
    }
    return (top - p.y) * 0.62 + (f - 0.64) * 1.9;
}

static inline float3 skyColor(float3 rd, float3 sunDir, float2 uv, float2 p, thread const SkyUniforms &u) {
    WorldColors w = u.world;
    float h = saturate(rd.y * 1.25 + 0.06);
    float3 col = mix(w.low.rgb, w.mid.rgb, smoothstep(0.0, 0.34, h));
    col = mix(col, w.top.rgb, smoothstep(0.24, 0.95, h));
    float sd = saturate(dot(rd, sunDir));
    col = mix(col, w.sun.rgb, saturate(0.55 * pow(sd, 7.0) + 0.42 * pow(sd, 34.0)) * w.glow);
    if (w.sunSize > 0.0) {                            // a great soft sun, or the moon on a starry night
        float2 v = (p - float2(u.tilt.x * 0.012, w.discHeight)) / w.sunSize;
        float r = length(v), moon = smoothstep(0.7, 1.0, w.stars);
        float3 disc = mix(w.sun.rgb, float3(1.0, 0.99, 0.96), 0.30 + 0.25 * v.y);
        if (moon > 0.0) disc = mix(disc, disc * (0.74 + 0.36 * fbm2(v * 1.7 + 3.0, 4)) * float3(0.86, 0.92, 1.0), moon);
        float a = smoothstep(1.012, 0.985, r) * mix(0.18, 0.92, smoothstep(-1.0, 0.55, v.y));
        col = mix(col, disc, a);
        col += w.sun.rgb * (exp(-max(r - 1.0, 0.0) * 3.2) * 0.17 + exp(-max(r - 1.0, 0.0) * 14.0) * 0.10) * (1.0 - a) * w.glow;
    }
    if (w.stars > 0.0) {
        float2 g = uv * 34.0; float2 c = floor(g), r = hash22(c);
        float s = smoothstep(0.17 * r.y + 0.05, 0.0, length(fract(g) - 0.25 - r * 0.5)) * step(0.74, hash21(c + 9.0));
        col += w.stars * s * (w.sunSize > 0.0 ? smoothstep(w.sunSize, w.sunSize * 1.1, length(p - float2(0, w.discHeight))) : 1.0) * (0.45 + 0.4 * sin(u.time * (0.5 + r.x * 1.4) + r.y * 40.0)) * smoothstep(0.02, 0.4, rd.y);
    }
    if (w.aurora > 0.0) {
        for (int i = 0; i < 2; i++) {
            float k = i, x = uv.x * (1.0 + k * 0.35);
            float edge = 0.92 - k * 0.27 + 0.30 * (fbm2(float2(x * 1.4 + u.time * 0.02 + k * 9.0, u.time * 0.016 + k), 3) - 0.5) * 2.0;
            float up = edge - uv.y;
            float ray = 0.5 + 0.7 * noise2(float2(x * 13.0 + 5.0 * noise2(float2(x * 3.0, u.time * 0.03)) + u.time * 0.09, k * 3.0 + u.time * 0.05));
            float body = up > 0.0 ? exp(-up * (2.6 + k)) * smoothstep(0.0, 0.07, up) : 0.0;
            col += mix(w.magic.rgb, w.mid.rgb * 1.4, saturate(up * 1.8)) * body * ray * (0.3 + 0.9 * noise2(float2(x * 1.9 - u.time * 0.03, k * 5.0))) * w.aurora;
        }
    }
    return col;
}

struct SkyRay { float2 uv, p; float3 ro, rd, sunDir; };
static inline SkyRay skyRay(float2 pos, thread const SkyUniforms &u) {
    SkyRay k;
    k.uv = pos / u.size.x;                           // x 0...1, y grows down
    float aspect = u.size.y / u.size.x;
    k.p = float2(k.uv.x - 0.5, 0.56 * aspect - k.uv.y) + u.tilt * 0.03;
    if (aspect < 1.0) k.p = k.p * 1.5;               // landscape: a wider view
    if (u.touchGlow > 0.001) {                       // the sky gives way under a finger
        float2 v = k.uv - float2(u.touch.x, u.touch.y * aspect);
        k.p -= float2(v.x, -v.y) * 0.18 * u.touchGlow * exp(-dot(v, v) * 14.0);
    }
    k.ro = float3(0, 2.25 + u.lift * 1.2, 0);
    k.rd = normalize(float3(k.p.x, k.p.y - 0.03 - u.lift * 0.10, 0.92));
    k.sunDir = normalize(float3(u.tilt.x * 0.02, u.world.sunHeight, 1.0));
    return k;
}

/// The clouds alone, premultiplied. Drawn small and blended over several frames.
static inline float4 cloudLayer(float2 pos, float jitter, thread const SkyUniforms &u) {
    WorldColors w = u.world;
    SkyRay k = skyRay(pos, u);
    float3 ro = k.ro, rd = k.rd, sunDir = k.sunDir;
    float t = u.time * u.speed;
    float3 sum = 0; float alpha = 0;
    float near = 0.8, far = 24.0, ceiling = 5.0;
    if (rd.y > 0.0) far = min(far, (ceiling - ro.y) / max(rd.y, 0.0001));
    float z = near + 0.22 * hash21(pos + jitter * 97.0);
    float ahead = saturate(dot(rd, sunDir));
    float3 toLight = normalize(sunDir * 0.75 + float3(0.22, 0.85, 0));
    for (int i = 0; i < 46 && z < far && alpha < 0.985; i++) {
        float3 q = ro + rd * z;
        float d = cloudShape(q, t, w.cover, z < 6.0 ? 4 : 3);
        if (d > 0.0) {
            float toward = cloudShape(q + toLight * 0.55, t, w.cover, 3);
            float light = saturate(0.50 + (min(d, 0.8) - toward) * 0.80) * (0.42 + 0.58 * smoothstep(-0.5, 1.7, q.y));
            float3 c = mix(w.shade.rgb, w.lit.rgb, smoothstep(0.10, 0.80, light));
            c = mix(c, w.mid.rgb, 0.22 * (1.0 - light));                          // sky light in the shadows
            c += w.sun.rgb * pow(ahead, 10.0) * exp(-d * 3.5) * 0.7 * w.glow;     // silver lining
            float fog = 1.0 - exp(-max(z - 2.5, 0.0) * 0.072);
            c = mix(c, mix(w.low.rgb, w.sun.rgb, 0.45 * pow(ahead, 8.0) * w.glow), fog);
            float a = saturate(d * (1.1 + z * 0.10)) * 0.72 * (1.0 - alpha);
            sum += c * a; alpha += a;
        }
        z += d > -0.25 ? max(0.11, 0.030 * z + 0.05) : max(0.22, min(-d * 0.75, 1.4));
    }
    return float4(sum, alpha);
}

/// Everything else, at full sharpness, with the clouds laid in.
static inline float3 skyCompose(float2 pos, float4 cloud, thread const SkyUniforms &u) {
    WorldColors w = u.world;
    SkyRay k = skyRay(pos, u);
    float2 uv = k.uv, p = k.p; float3 sunDir = k.sunDir;
    float aspect = u.size.y / u.size.x, t = u.time * u.speed;
    float3 col = skyColor(k.rd, sunDir, uv, p, u) * (1.0 - cloud.a) + cloud.rgb;

    // Long, slow shafts of light.
    float2 v = p - float2(sunDir.x, w.sunHeight * 0.92);
    float r = length(v); float2 way = v / max(r, 0.001);
    float shaft = noise3(float3(way.x * 2.4 + 5.0, way.y * 2.4 + 5.0, t * 0.04)) * 0.6 + noise3(float3(way.x * 5.5 + 9.0, way.y * 5.5 + 9.0, t * 0.06)) * 0.4;
    col += w.sun.rgb * smoothstep(0.35, 1.0, shaft) * exp(-r * 2.1) * smoothstep(0.02, 0.3, r) * 0.13 * w.glow;

    if (w.rain > 0.0) for (int l = 0; l < 3; l++) {
        float n = l, sc = 26.0 + n * 15.0;
        float2 g = float2((uv.x + uv.y * 0.05) * sc, uv.y * (2.4 + n * 0.7) - u.time * (2.6 + n * 0.5));
        g.y += hash21(float2(floor(g.x), n)) * 9.0;
        float2 c = floor(g); float2 f = fract(g);
        float on = step(0.72, hash21(c + n * 31.0));
        col += w.magic.rgb * w.rain * on * smoothstep(0.10, 0.0, abs(f.x - 0.5)) * smoothstep(0.0, 0.8, f.y) * smoothstep(1.0, 0.85, f.y) * (0.20 - n * 0.045);
    }
    if (u.touchGlow > 0.001) col += w.sun.rgb * 0.25 * u.touchGlow * exp(-length(uv - float2(u.touch.x, u.touch.y * aspect)) * 6.0);
    col = mix(col, w.top.rgb * 0.8, u.dim * 0.5);
    col += (hash21(pos + fract(u.time) * 61.0) - 0.5) * 0.018;
    return saturate(col);
}
#endif
