#include <metal_stdlib>
using namespace metal;
#include "ArtTypes.h"
#include "Noise.h"
#include "VeilCore.h"

struct Screen { float4 position [[position]]; };

vertex Screen coverScreen(uint i [[vertex_id]]) {
    Screen o;
    o.position = float4(float2((i << 1) & 2, i & 2) * 2.0 - 1.0, 0, 1);
    return o;
}

fragment float4 veilPass(Screen in [[stage_in]], constant VeilUniforms &u [[buffer(0)]], constant int &style [[buffer(1)]]) {
    VeilUniforms v = u;
    return veilRender(in.position.xy, style, v);
}

// MARK: The themes. Each is a picture made ahead of time, with a second one saying what in it is water, sky or leaves, and how near it is.

constexpr sampler smooth(filter::linear, mip_filter::linear, address::clamp_to_edge);

/// The second picture is two side by side: water, leaves and nearness on the left, sky on the right.
static float4 whatIs(texture2d<float> a, float2 p) {
    float2 q = clamp(p, 0.004, 0.996); q.x *= 0.5; return float4(a.sample(smooth, q, level(0)).rgb, a.sample(smooth, q + float2(0.5, 0.0), level(0)).r);
}

/// Small things in the air. q runs 0...1 across, with y growing down. Returns colour and cover.
static float4 inTheAir(int kind, float amount, float2 q, float t, float3 tint) {
    float a = 0; float3 c = tint;
    if (kind == 1 || kind == 6) {                       // snow, or dust in the light
        float up = kind == 6 ? -0.10 : 1.0;
        for (int i = 0; i < 4; i++) {
            float s = 3.6 + 2.7 * i, v = (0.62 - 0.07 * i) * up;
            float2 g = q * s; g.y -= t * v; g.x += 0.45 * sin(t * 0.32 + i * 1.7 + g.y * 0.5) + i * 3.1;
            float2 id = floor(g), f = fract(g) - 0.5; float h = hash21(id + i * 17.0); if (h > amount) continue;
            float2 o = (float2(hash21(id + 3.1 + i), hash21(id + 7.7 + i)) - 0.5) * 0.62; float r = (kind == 6 ? 0.022 : 0.052) * (0.45 + hash21(id + 1.3));
            a = max(a, smoothstep(r, r * 0.25, length(f - o)) * (0.95 - 0.16 * i) * (kind == 6 ? 0.45 + 0.35 * sin(t * 1.3 + h * 40.0) : 1.0));
        }
    } else if (kind == 2) {                             // rain
        for (int i = 0; i < 3; i++) {
            float s = 26.0 + 16.0 * i; float2 g = float2((q.x + q.y * 0.045) * s, q.y * (1.5 + 0.55 * i)); float col = floor(g.x); g.y -= t * (2.7 - 0.35 * i) + hash21(float2(col, i * 9.0)) * 7.0;
            float h = hash21(float2(col, floor(g.y)) + i * 31.0); if (h > amount) continue;
            float x = abs(fract(g.x) - 0.5), y = fract(g.y); a = max(a, smoothstep(0.085, 0.0, x) * smoothstep(0.0, 0.05, y) * smoothstep(0.30, 0.06, y) * (0.42 - 0.10 * i));
        }
    } else if (kind == 3 || kind == 4) {                // petals and leaves, turning over as they come down
        for (int i = 0; i < 3; i++) {
            float s = 2.1 + 1.5 * i; float2 g = q * s; g.y -= t * (0.21 - 0.03 * i); g.x += t * 0.05 + 0.5 * sin(t * 0.45 + g.y * 1.4 + i * 2.0) + i * 5.3;
            float2 id = floor(g), f = fract(g) - 0.5; float h = hash21(id + i * 13.0); if (h > amount) continue;
            float2 o = (float2(hash21(id + 2.2 + i), hash21(id + 5.9 + i)) - 0.5) * 0.5; float an = t * (0.5 + h) + h * 20.0, flip = 0.35 + 0.65 * abs(sin(t * (0.7 + h * 2.0) + h * 30.0)); f -= o; f = float2(cos(an) * f.x + sin(an) * f.y, -sin(an) * f.x + cos(an) * f.y);
            float w = kind == 3 ? 0.062 : 0.075, l = kind == 3 ? 0.075 : 0.115, y = f.y / l; float d = abs(f.x) / (w * flip * sqrt(max(0.0, 1.0 - y * y)) + 1e-4); float m = smoothstep(1.0, 0.80 - 0.18 * i, d) * step(abs(y), 1.0);
            if (m > a) { a = m * (0.96 - 0.10 * i); float sh = 0.72 + 0.34 * flip + 0.12 * y; c = tint * sh; if (kind == 4) { c = mix(c, c * float3(1.15, 0.72, 0.5), hash21(id + 9.0)); c *= 1.0 - 0.28 * smoothstep(0.012, 0.0, abs(f.x)); } }
        }
    } else if (kind == 5) {                             // fireflies, and lights that hang about
        for (int i = 0; i < 2; i++) {
            float s = 3.0 + 1.8 * i; float2 g = q * s + i * 4.4; float2 id = floor(g), f = fract(g) - 0.5; float h = hash21(id + i * 7.0); if (h > amount || q.y < 0.85) continue;
            float2 o = 0.30 * float2(sin(t * (0.3 + h) + h * 9.0), cos(t * (0.24 + h * 0.6) + h * 21.0)); float d = length(f - o), on = smoothstep(0.1, 0.9, sin(t * (0.8 + h * 1.6) + h * 50.0) * 0.5 + 0.5);
            a += (exp(-d * 34.0) * 1.1 + exp(-d * 11.0) * 0.20) * on;
        }
    } else if (kind == 8) {                             // bubbles
        for (int i = 0; i < 2; i++) {
            float s = 5.0 + 3.0 * i; float2 g = q * s; g.y += t * (0.55 + 0.2 * i); g.x += 0.16 * sin(t * 1.7 + g.y * 2.0); float2 id = floor(g), f = fract(g) - 0.5; float h = hash21(id + i * 19.0); if (h > amount) continue;
            float r = 0.05 + 0.07 * hash21(id + 4.0), d = length(f - (float2(hash21(id + 6.0), hash21(id + 8.0)) - 0.5) * 0.5) / r; a = max(a, (smoothstep(1.0, 0.86, d) * smoothstep(0.55, 0.95, d) * 0.55 + smoothstep(0.30, 0.10, length(f - (float2(hash21(id + 6.0), hash21(id + 8.0)) - 0.5) * 0.5 + r * 0.38) / r) * 0.7));
        }
    }
    return float4(c, saturate(a));
}

fragment float4 platePass(Screen in [[stage_in]], constant PlateUniforms &u [[buffer(0)]], texture2d<float> plate [[texture(0)]], texture2d<float> about [[texture(1)]]) {
    float2 uv = in.position.xy / u.size, p = uv - 0.5; float t = u.time;
    float screen = u.size.x / u.size.y, pic = float(plate.get_width()) / float(plate.get_height());
    if (screen > pic) p.y *= pic / screen; else p.x *= screen / pic;                    // fills the screen, whatever its shape
    p = p / (1.045 + 0.05 * u.lift) + 0.5;
    float near = whatIs(about, p).b; p += u.tilt * (near - 0.30) * 0.020;       // nearer things shift more
    float2 v = uv - u.touch; v.y /= screen; if (u.touchGlow > 0.001) p -= v * 0.14 * u.touchGlow * exp(-dot(v, v) * 15.0);
    float4 m = whatIs(about, p); near = m.b; float2 off = 0;
    if (u.sway > 0.0) { float2 g = p * float2(4.0, 7.0); off += m.g * u.sway * (0.25 + near) * 0.0085 * float2(noise2(g + float2(t * 0.42, 0)) - 0.5 + 0.35 * sin(t * 0.7 + p.y * 5.0), (noise2(g + float2(9.0, t * 0.36)) - 0.5) * 0.4); }
    if (u.water > 0.0) { float f = mix(62.0, 11.0, saturate(near * 1.3)); float2 g = float2(p.x * f * 0.75, p.y * f * 2.6); off += m.r * u.water * (0.25 + near) * float2(0.0052, 0.0075) * float2(noise2(g + float2(t * 0.22, t * 0.85)) + noise2(g * 2.1 - float2(t * 0.30, t * 0.62)) - 1.0, noise2(g + float2(5.0 - t * 0.2, 3.0 + t * 0.7)) - 0.5); }
    float blur = u.lift * 3.0; float3 c;
    if (u.drift > 0.0 && m.a > 0.004) {                                                // the sky slides, and quietly starts over
        float k = fract(t * 0.022), k2 = fract(k + 0.5), w = abs(k * 2.0 - 1.0); float2 d = float2(1.0, -0.10) * u.drift * 0.060 * m.a;
        c = mix(plate.sample(smooth, p + off - d * (k - 0.5), level(blur)).rgb, plate.sample(smooth, p + off - d * (k2 - 0.5), level(blur)).rgb, w);
    } else c = plate.sample(smooth, p + off, level(blur)).rgb;
    if (u.shine > 0.0) {                                                                // stars, lamps and wet light breathe a little
        float3 calm = plate.sample(smooth, p, level(4.5)).rgb; float l = dot(max(c - calm, 0.0), float3(0.35)); c += c * l * u.shine * (noise2(p * float2(70.0, 140.0) + t * 1.3) - 0.42) * 2.4;
        c *= 1.0 + u.shine * 0.05 * (noise2(p * 3.0 + t * 0.55) - 0.5);
    }
    if (u.sheen > 0.0) { float s = p.x * 0.8 + p.y - 0.5 - 1.9 * sin(t * 0.11 + u.tilt.x); c += c * u.sheen * 0.22 * exp(-s * s * 9.0); }       // light passing over silk and stone
    int kind = int(u.kind + 0.5);
    if (kind > 0) { float2 q = float2(uv.x, uv.y / screen) + u.tilt * 0.012; float4 a = inTheAir(kind, u.amount, q, t, u.tint.rgb); a.a *= u.tint.a * (1.0 - 0.6 * u.lift); c = kind == 5 || kind == 6 ? c + a.rgb * a.a : mix(c, a.rgb, a.a); }
    if (u.touchGlow > 0.001) c += (0.05 + c * 0.16) * u.touchGlow * exp(-length(v) * 6.0);
    c *= 1.0 - 0.22 * u.dim;
    return float4(saturate(c + (hash21(in.position.xy + fract(t) * 61.0) - 0.5) / 255.0), u.fade);
}
