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
    float scene, sceneA, sceneB, sceneC;  // 0 sky, 1 plain, 2 forest, 3 sea, 4 dunes, 5 city, 6 paper
} WorldColors;

typedef struct {
    WorldColors world;
    vector_float2 size;             // pixels
    float time, speed;
    vector_float2 tilt;             // slow parallax
    vector_float2 touch;            // 0...1
    float touchGlow, dim, lift, fade;
} SkyUniforms;

typedef struct {
    WorldColors world;
    vector_float2 size;
    float time, progress;
    float reveal, seed, scale, pad;
    vector_float4 tint;             // the site's own colour
} VeilUniforms;

typedef struct {
    vector_float4 shell, trim, light;   // body, metal, inner light
    vector_float4 skyTop, skyLow, sun;  // what he reflects
    vector_float2 size;
    float time, zoom;
    float yaw, pitch, roll, squash;
    float eyeL, eyeR, smileEyes, wide;  // how open, how arched, how surprised
    vector_float2 gaze;
    float mouth, mouthOpen;
    float blush, power, earL, earR;
    float armL, armR, antX, antY;
    float outfit, shades, dizzy, think;
    float bob, halo, night, pad;
} DroidUniforms;
#endif
