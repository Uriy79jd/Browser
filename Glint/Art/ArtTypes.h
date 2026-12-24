// Shared between Swift and Metal.
#ifndef ART_TYPES_H
#define ART_TYPES_H
#include <simd/simd.h>
#define HUES 18                     // kinds of light a beam is drawn in; the net uses half as many
#define MARGIN 0.40                 // how far past the screen's edge the glass goes on, in widths
typedef struct {
    vector_float4 hues[HUES];       // what each colour of light adds, and how much further than the middle one it bends
    vector_float4 rings[6];         // taps: where, how long ago, how hard
    vector_float3 ground, tint, warm, cool, extra, glow3, ink;
    vector_float4 words;            // where the cast letters are: x, y, width, height
    vector_float2 size, sun;
    float time, scale, power, spread, shade, vivid, dark, letters;
    float fill, clear, seed, day;
    int kind, taps, mode;
} LightUniforms;
#endif
