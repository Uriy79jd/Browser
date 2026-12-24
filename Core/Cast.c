#include "Cast.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>

#define FAR 1e12f

/// Squared distance to the nearest low point along one line (Felzenszwalb and Huttenlocher).
static void line(float *f, int n, int step, float *d, int *v, float *z) {
    int k = 0;
    v[0] = 0; z[0] = -FAR; z[1] = FAR;
    for (int q = 1; q < n; q++) {
        float s;
        do { int r = v[k]; s = ((f[q * step] + (float)q * q) - (f[r * step] + (float)r * r)) / (2.f * (q - r)); } while (s <= z[k] && --k >= 0);
        k++; v[k] = q; z[k] = s; z[k + 1] = FAR;
    }
    k = 0;
    for (int q = 0; q < n; q++) { while (z[k + 1] < q) k++; int r = v[k]; d[q] = (float)(q - r) * (q - r) + f[r * step]; }
    for (int q = 0; q < n; q++) f[q * step] = d[q];
}

static void soften(float *a, float *t, int w, int h, int r) {       // one box blur each way
    for (int pass = 0; pass < 2; pass++) {
        int n = pass ? h : w, m = pass ? w : h, s = pass ? w : 1, o = pass ? 1 : w;
        for (int j = 0; j < m; j++) {
            float *p = a + (size_t)j * o, sum = 0;
            for (int i = -r; i <= r; i++) sum += p[(size_t)(i < 0 ? 0 : i >= n ? n - 1 : i) * s];
            for (int i = 0; i < n; i++) { t[i] = sum / (2 * r + 1); int a1 = i + r + 1, b1 = i - r; sum += p[(size_t)(a1 >= n ? n - 1 : a1) * s] - p[(size_t)(b1 < 0 ? 0 : b1) * s]; }
            for (int i = 0; i < n; i++) p[(size_t)i * s] = t[i];
        }
    }
}

static uint16_t half(float v) { _Float16 k = (_Float16)v; uint16_t u; memcpy(&u, &k, 2); return u; }

void cast_glass(const uint8_t *mask, int w, int h, float bevel, uint16_t *out) {
    size_t n = (size_t)w * h; int m = w > h ? w : h;
    float *a = malloc(n * sizeof(float)), *d = malloc(m * sizeof(float)), *z = malloc((m + 1) * sizeof(float)), *t = malloc(m * sizeof(float));
    int *v = malloc(m * sizeof(int));
    if (a && d && z && v && t) {
        // How far each pixel is from the outside, to a fraction of a pixel at the edge.
        for (size_t i = 0; i < n; i++) { float c = mask[i] / 255.f, e = c - 0.5f; a[i] = c >= 1 ? FAR : c <= 0 ? 0 : e > 0 ? e * e : 0; }
        for (int x = 0; x < w; x++) line(a + x, h, w, d, v, z);
        for (int y = 0; y < h; y++) line(a + (size_t)y * w, w, 1, d, v, z);
        // A quarter round at the edge, level in the middle.
        for (size_t i = 0; i < n; i++) { float e = sqrtf(a[i]) / bevel; e = e > 1 ? 1 : e; a[i] = sqrtf(fmaxf(0, 1 - (1 - e) * (1 - e))); }
        int r = (int)fmaxf(1, bevel * 0.13f);
        for (int i = 0; i < 3; i++) soften(a, t, w, h, r);
        for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
            size_t i = (size_t)y * w + x;
            float gx = (a[i + (x < w - 1)] - a[i - (x > 0)]) * 0.5f * bevel, gy = (a[i + (y < h - 1 ? w : 0)] - a[i - (y > 0 ? w : 0)]) * 0.5f * bevel;
            out[i * 4] = half(gx); out[i * 4 + 1] = half(gy); out[i * 4 + 2] = half(a[i]); out[i * 4 + 3] = half(mask[i] / 255.f);
        }
    }
    free(a); free(d); free(z); free(t); free(v);
}
