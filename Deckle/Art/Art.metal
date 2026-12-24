#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
#include "ArtTypes.h"
#include "../../Core/Marble.h"
using namespace metal;

#define OUT(T) thread T &
#define TEX texture2d<float>
#define TEXEL(t, p) (t).sample(tiles, (p))
#define OPS constant MarbleOp *
#define OPA(o, i) float4((o)[i].x, (o)[i].y, (o)[i].r, (o)[i].kind)
#define OPB(o, i) float4((o)[i].a, (o)[i].b, (o)[i].c, (o)[i].d)
#define INKS constant float3 *
#define INK(o, i) (o)[i]
constexpr sampler tiles(address::repeat, filter::linear, mip_filter::linear);
static float soft2(float a, float b, float x) { return smoothstep(a, b, x); }
#include "InkCore.h"
#include "PaperCore.h"

struct Cover { float4 at [[position]]; };
vertex Cover coverScreen(uint i [[vertex_id]]) {
    return { float4(i == 1 ? 3.0 : -1.0, i == 2 ? 3.0 : -1.0, 0.0, 1.0) };
}

fragment float4 marblePass(Cover in [[stage_in]], constant InkUniforms &u [[buffer(0)]], constant MarbleOp *ops [[buffer(1)]], texture2d<float> paper [[texture(0)]], texture2d<float> noise [[texture(1)]]) {
    float2 px = float2(1.0 / u.size.x, 0.0), p = in.at.xy / u.size.x, pts = in.at.xy / u.scale;
    float leaf;
    float3 c = marble(p, px, px.yx, ops, u.count, u.inks, u.time, leaf).rgb;
    if (u.gold > 0.5 && leaf > 0.01) c = mix(c, gild(c, noise, pts, u.tilt), leaf);
    return float4(onPaper(c, u.inks[0], paper, pts, u.gold > 0.5 && leaf > 0.5 ? 0.5 : 1.0), 1.0);
}

fragment float4 veilPass(Cover in [[stage_in]], constant InkUniforms &u [[buffer(0)]], constant MarbleOp *ops [[buffer(1)]], texture2d<float> paper [[texture(0)]], texture2d<float> noise [[texture(1)]]) {
    float2 p = in.at.xy / u.size.x, pts = in.at.xy / u.scale;
    float aspect = u.size.y / u.size.x;
    switch (u.mode) {
        case 1: return veilBleed(p, aspect, u.fill, u.clear, u.seed, u.inks, noise, paper, pts);
        case 2: return veilBrush(p, aspect, u.fill, u.clear, u.seed, u.inks, noise, paper, pts);
        case 3: return veilFold(p, aspect, u.fill, u.clear, u.seed, u.inks, noise, paper, pts);
        case 4: return veilPress(p, aspect, u.fill, u.clear, u.seed, u.inks, noise, paper, pts);
        default: return veilMarble(p, float2(1.0 / u.size.x, 0.0), aspect, u.clear, ops, u.count, u.inks, u.time, paper, pts);
    }
}

/// SwiftUI layer effects: the view itself is the sheet.
[[ stitchable ]] half4 crumpleSheet(float2 at, SwiftUI::Layer layer, float4 box, float t, float seed) {
    float2 mid = box.xy + box.zw * 0.5;
    float4 r = crumple((at - mid) / box.z, box.zw / box.z * 0.5, t, seed);
    if (r.w <= 0.0) return half4(0.0h);
    half4 c = layer.sample(r.xy * box.z + mid);
    c.rgb *= half(r.z);
    return c * half(r.w);
}

/// The view is a tall scene; the sheet to shred fills its top `sheet` points when nothing has moved yet.
[[ stitchable ]] half4 shredSheet(float2 at, SwiftUI::Layer layer, float4 box, float sheet, float slot, float t) {
    float2 p = (at - box.xy) / box.z;
    float4 r = shred(p, sheet / box.z, slot / box.z, t);
    if (r.w <= 0.0) return half4(0.0h);
    half4 c = layer.sample(box.xy + r.xy * box.z);
    c.rgb *= half(r.z);
    return c * half(r.w);
}
