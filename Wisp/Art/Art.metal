#include <metal_stdlib>
using namespace metal;
#include "ArtTypes.h"
#include "Noise.h"
#include "SkyCore.h"
#include "SceneCore.h"
#include "DroidCore.h"
#include "VeilCore.h"

struct Screen { float4 position [[position]]; };

vertex Screen coverScreen(uint i [[vertex_id]]) {
    Screen o;
    o.position = float4(float2((i << 1) & 2, i & 2) * 2.0 - 1.0, 0, 1);
    return o;
}

fragment float4 cloudPass(Screen in [[stage_in]], constant SkyUniforms &u [[buffer(0)]], constant float &jitter [[buffer(1)]]) {
    SkyUniforms s = u;
    return cloudLayer(in.position.xy, jitter, s);
}

fragment float4 skyPass(Screen in [[stage_in]], constant SkyUniforms &u [[buffer(0)]], texture2d<float> clouds [[texture(0)]]) {
    constexpr sampler smooth(filter::linear, address::clamp_to_edge);
    SkyUniforms s = u;
    return float4(skyCompose(in.position.xy, clouds.sample(smooth, in.position.xy / s.size), s), s.fade);
}

fragment float4 scenePass(Screen in [[stage_in]], constant SkyUniforms &u [[buffer(0)]]) {
    SkyUniforms s = u;
    return float4(sceneRender(in.position.xy, s), s.fade);
}

fragment float4 droidPass(Screen in [[stage_in]], constant DroidUniforms &u [[buffer(0)]]) {
    DroidUniforms d = u;
    return droidRender(in.position.xy, d);
}

fragment float4 veilPass(Screen in [[stage_in]], constant VeilUniforms &u [[buffer(0)]], constant int &style [[buffer(1)]]) {
    VeilUniforms v = u;
    return veilRender(in.position.xy, style, v);
}
