// Shared by Swift and Metal: everything the shaders need to know each frame.
#ifndef ART_TYPES_H
#define ART_TYPES_H
#ifndef ART_PREVIEW
#include <simd/simd.h>
#endif

/// The colours of a world, straight sRGB.
typedef struct {
    vector_float4 top, mid, low;    // sky, from overhead to the horizon
    vector_float4 sun;              // light source
    vector_float4 lit, shade;       // clouds, facing the light and away from it
    vector_float4 magic;            // aurora, rain light, loading highlights
    float sunHeight, sunSize, stars, aurora;
    float cover, rain, glow, discHeight;   // the disc sits behind Marvin; sunHeight is where the light comes from
    float scene, sceneA, sceneB, sceneC;  // which shelf it belongs on
} WorldColors;

typedef struct {
    vector_float2 size;             // pixels
    vector_float2 tilt;             // slow parallax
    vector_float2 touch;            // 0...1
    float time, fade;
    float touchGlow, dim, lift;
    float drift, water, sway;       // how much the sky slides, the water moves and the leaves sway
    float shine, sheen;             // twinkling lights; light passing over silk or stone
    float kind, amount;             // what is in the air: 1 snow, 2 rain, 3 petals, 4 leaves, 5 fireflies, 6 dust, 8 bubbles
    vector_float4 tint;             // its colour, and how solid it is
} PlateUniforms;

typedef struct {
    WorldColors world;
    vector_float2 size;
    float time, progress;
    float reveal, seed, scale, pad;
    vector_float4 tint;             // the site's own colour
} VeilUniforms;

#endif
