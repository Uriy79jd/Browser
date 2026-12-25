#ifndef NOISE_H
#define NOISE_H
static inline float hash21(float2 p) { float3 q = fract(float3(p.x, p.y, p.x) * 0.1031); q += dot(q, float3(q.y, q.z, q.x) + 33.33); return fract((q.x + q.y) * q.z); }
static inline float hash31(float3 p) { p = fract(p * 0.1031); p += dot(p, float3(p.z, p.y, p.x) + 31.32); return fract((p.x + p.y) * p.z); }
static inline float2 hash22(float2 p) { float n = hash21(p); return float2(n, hash21(p + n + 7.1)); }
static inline float noise2(float2 p) {
    float2 i = floor(p), f = fract(p);
    f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    return mix(mix(hash21(i), hash21(i + float2(1, 0)), f.x), mix(hash21(i + float2(0, 1)), hash21(i + float2(1, 1)), f.x), f.y);
}
static inline float noise3(float3 p) {
    float3 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = mix(mix(hash31(i), hash31(i + float3(1, 0, 0)), f.x), mix(hash31(i + float3(0, 1, 0)), hash31(i + float3(1, 1, 0)), f.x), f.y);
    float b = mix(mix(hash31(i + float3(0, 0, 1)), hash31(i + float3(1, 0, 1)), f.x), mix(hash31(i + float3(0, 1, 1)), hash31(i + float3(1, 1, 1)), f.x), f.y);
    return mix(a, b, f.z);
}
static inline float fbm2(float2 p, int n) {
    float v = 0, a = 0.5;
    for (int i = 0; i < n; i++) { v += a * noise2(p); p = float2(1.6 * p.x + 1.2 * p.y, -1.2 * p.x + 1.6 * p.y) + 3.7; a *= 0.5; }
    return v;
}
static inline float2 turn(float2 p, float a) { float c = cos(a), s = sin(a); return float2(c * p.x - s * p.y, s * p.x + c * p.y); }
#endif
