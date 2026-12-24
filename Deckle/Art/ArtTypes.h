// Shared between Swift and Metal.
#ifndef ART_TYPES_H
#define ART_TYPES_H
#include <simd/simd.h>
typedef struct {
    vector_float3 inks[6];
    vector_float2 size, tilt;
    float time, fill, clear, seed, scale, gold;
    int count, mode;
} InkUniforms;
#endif
