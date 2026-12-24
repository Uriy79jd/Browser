#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
#include "ArtTypes.h"
#include "../../Core/Spill.h"
using namespace metal;

#define OUT(T) thread T &
#define TEX texture2d<float>
#define UNI constant LightUniforms &lamp,
#define UNX lamp,
#define U(n) lamp.n
constexpr sampler tiles(address::repeat, filter::linear, mip_filter::linear);
constexpr sampler panes(address::clamp_to_edge, filter::linear, mip_filter::linear);
#define TEXEL(t, p) (t).sample(tiles, (p))
#define TEXEL0(t, p) (t).sample(panes, (p), level(0))
#include "LightCore.h"
#include "VeilCore.h"
#include "ShardCore.h"

struct Cover { float4 at [[position]]; };
vertex Cover coverScreen(uint i [[vertex_id]]) {
    return { float4(i == 1 ? 3.0 : -1.0, i == 2 ? 3.0 : -1.0, 0.0, 1.0) };
}

// 1. What the glass does, spot by spot.
struct Map { float4 bend [[color(0)]]; float4 tone [[color(1)]]; };
fragment Map mapPass(Cover in [[stage_in]], constant LightUniforms &u [[buffer(0)]], constant float2 &across [[buffer(1)]]) {
    float aspect = u.size.y / u.size.x;
    float2 p = in.at.xy / across * (float2(1.0, aspect) + 2.0 * MARGIN) - MARGIN;
    float3 through; Map o;
    o.bend = float4(glassPass(u, p, aspect, through), 0.0, 1.0);
    o.tone = float4(through, 1.0);
    return o;
}

// 2a. The net of light.
struct Net { float4 at [[position]]; float2 from; float stretched; float3 hue [[flat]]; };
vertex Net netVertex(uint i [[vertex_id]], uint k [[instance_id]], constant LightUniforms &u [[buffer(0)]], constant uint2 &grid [[buffer(1)]], texture2d<float> map [[texture(0)]]) {
    float aspect = u.size.y / u.size.x;
    float2 n = float2(grid), e = 1.0 / n, uv = float2(i % (grid.x + 1), i / (grid.x + 1)) * e, all = float2(1.0, aspect) + 2.0 * MARGIN;
    float2 p = uv * all - MARGIN;
    float2 x = (TEXEL0(map, uv + float2(e.x, 0.0)).xy - TEXEL0(map, uv - float2(e.x, 0.0)).xy) / (2.0 * e.x * all.x);
    float2 y = (TEXEL0(map, uv + float2(0.0, e.y)).xy - TEXEL0(map, uv - float2(0.0, e.y)).xy) / (2.0 * e.y * all.y);
    float4 a = u.hues[k * 2], b = u.hues[k * 2 + 1];
    float w = (a.w + b.w) * 0.5;
    float2 l = lands(p, TEXEL0(map, uv).xy, u.power, u.spread, w);
    Net o;
    o.at = float4(l.x * 2.0 - 1.0, 1.0 - l.y / aspect * 2.0, 0.0, 1.0);
    o.from = uv; o.hue = a.rgb + b.rgb;
    o.stretched = stretch(float4(x, y), u.power, u.spread, w);
    return o;
}
fragment float4 netFragment(Net in [[stage_in]], texture2d<float> tone [[texture(0)]]) {
    return float4(in.hue * TEXEL0(tone, in.from).rgb * brightness(in.stretched), 1.0);
}

// 2b. The beams, each drawn once for every colour.
struct Ray { float4 at [[position]]; float2 v; float4 shape [[flat]]; float3 hue [[flat]]; float kind [[flat]]; };
vertex Ray beamVertex(uint i [[vertex_id]], uint k [[instance_id]], constant LightUniforms &u [[buffer(0)]], constant Beam *beams [[buffer(1)]]) {
    constant Beam &b = beams[k / HUES];
    float4 h = u.hues[k % HUES];
    bool letters = b.kind > 0.5 && b.kind < 1.5;
    float2 size = float2(b.w, b.h), v = (float2(i % 2, i / 2) * 2.0 - 1.0) * (size + (letters ? 0.0 : b.soft * 1.05));
    float2 p = float2(b.x, b.y) + float2(b.dx, b.dy) * (h.w * 0.5 + 0.5) + float2(v.x * b.c - v.y * b.s, v.x * b.s + v.y * b.c);
    Ray o;
    o.at = float4(p.x * 2.0 - 1.0, 1.0 - p.y / (u.size.y / u.size.x) * 2.0, 0.0, 1.0);
    o.v = v; o.shape = float4(size, b.corner, b.soft); o.hue = h.rgb * float3(b.r, b.g, b.b) * b.gain; o.kind = b.kind;
    return o;
}
fragment float4 beamFragment(Ray in [[stage_in]], texture2d<float> words [[texture(0)]]) {
    float a = in.kind > 0.5 && in.kind < 1.5 ? words.sample(panes, in.v / in.shape.xy * 0.5 + 0.5, level(in.shape.w)).w
                                             : beamShape(in.v, in.shape.xy, in.shape.z, in.shape.w, in.kind);
    return float4(in.hue * a, 0.0);
}

// 3. The wall. A touch of noise keeps the soft slopes from banding.
fragment float4 wallScreen(Cover in [[stage_in]], constant LightUniforms &u [[buffer(0)]], texture2d<float> light [[texture(0)]], texture2d<float> words [[texture(1)]], texture2d<float> noise [[texture(2)]]) {
    float3 c = wallPass(u, in.at.xy / u.size.x, u.size.y / u.size.x, light, words);
    return float4(c + (noise.sample(tiles, in.at.xy / 256.0, level(0)).rgb - 0.5) / 160.0, 1.0);
}

fragment float4 veilPass(Cover in [[stage_in]], constant LightUniforms &u [[buffer(0)]], texture2d<float> noise [[texture(2)]]) {
    float2 p = in.at.xy / u.size.x;
    float aspect = u.size.y / u.size.x;
    switch (u.mode) {
        case 1: return veilBreath(u, p, aspect, noise);
        case 2: return veilReeded(u, p, aspect);
        case 3: return veilCut(u, p, aspect, noise);
        case 4: return veilMolten(u, p, aspect, noise);
        default: return veilFan(u, p, aspect);
    }
}

/// SwiftUI layer effects: the view itself is the pane.
[[ stitchable ]] half4 shatterPane(float2 at, SwiftUI::Layer layer, float4 box, float2 hit, float pieces, float t, float seed) {
    float2 mid = box.xy + box.zw * 0.5, half_ = box.zw / box.z * 0.5;
    Shard s = shatter((at - mid) / box.z, half_, hit * half_ * 2.0, pieces, t, seed);
    if (s.solid <= 0.0) return half4(0.0h);
    half4 c = layer.sample(s.from * box.z + mid);
    float3 k = mix(min(float3(c.rgb) * s.light, float3(1.0)), mix(rainbow(s.hue), float3(1.0), 0.45) * float(c.a), s.edge * 0.85);
    return half4(half3(k), c.a) * half(s.solid);
}

/// Out of focus, the way a lens does it: soft, with the colours pulled apart towards the edges.
[[ stitchable ]] half4 focusPane(float2 at, SwiftUI::Layer layer, float4 box, float t) {
    float2 mid = box.xy + box.zw * 0.5, out_ = (at - mid) / box.z;
    float r = 26.0 * t; float3 sum = float3(0.0), all = float3(0.0); float a = 0.0;
    for (int i = 0; i < 20; i++) {
        float k = (float(i) + 0.5) / 20.0, turn = float(i) * 2.39996;
        float3 hue = rainbow(k) + 0.05;
        float2 q = at + float2(cos(turn), sin(turn)) * sqrt(k) * r + out_ * (k - 0.5) * 90.0 * t;
        half4 c = layer.sample(clamp(q, box.xy + 1.0, box.xy + box.zw - 1.0));
        sum += float3(c.rgb) * hue; all += hue; a += float(c.a) / 20.0;
    }
    return half4(half3(sum / all), half(a));
}
