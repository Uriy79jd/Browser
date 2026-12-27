#include "Chime.h"
#include <math.h>
#include <stdint.h>
#include <string.h>
#define TAU 6.283185307179586

static double rise(double t, double len) { double x = t / len; return x >= 1 ? 1 : 0.5 - 0.5 * cos(x * TAU / 2); }
static float grit(uint32_t *s) { *s = *s * 1664525u + 1013904223u; return (int32_t)*s / 2147483648.f; }

// Adds one decaying sine with a rotating phasor, which is far cheaper than calling sin.
static void partial(float *out, int n, double sr, double f, double amp, double decay, double attack, double phase) {
    if (f > sr * 0.45) return;
    double w = TAU * f / sr, c = cos(w), s = sin(w), x = cos(phase), y = sin(phase), k = exp(-1.0 / (decay * sr));
    double e = amp;
    int a = (int)(attack * sr);
    for (int i = 0; i < n; i++) {
        out[i] += (float)(y * e * (i < a ? rise(i / sr, attack) : 1));
        double nx = x * c - y * s; y = x * s + y * c; x = nx;
        e *= k;
    }
}

void chime_render(float *out, int n, double sr, double f, int voice) {
    memset(out, 0, sizeof(float) * n);
    double len = n / sr, low = pow(293.66 / (f > 1 ? f : 293.66), 0.45);
    uint32_t seed = 77 + (uint32_t)f;
    if (voice == CHIME_HARP) { // a string under felt: it swells rather than snaps, and has almost nothing on top
        for (int k = 1; k <= 5; k++) {
            double pluck = fabs(sin(k * TAU / 2 * 0.29)); // where the finger meets the string
            double amp = pluck / pow(k, 2.7);
            double fk = f * k * sqrt(1 + 0.00008 * k * k);
            partial(out, n, sr, fk, amp, low * 0.85 / (1 + 0.6 * (k - 1)), 0.020, 0);
            if (k < 3) partial(out, n, sr, fk * 1.0009, amp * 0.4, low * 1.05 / k, 0.045, 1.1);
        }
    } else if (voice == CHIME_GLASS) { // a finger on the rim of a glass
        partial(out, n, sr, f, 0.66, low * 0.95, 0.034, 0);
        partial(out, n, sr, f * 1.0016, 0.34, low * 1.15, 0.060, 0.8);
        partial(out, n, sr, f * 2.001, 0.055, low * 0.40, 0.030, 0);
        partial(out, n, sr, f * 3.0, 0.012, low * 0.20, 0.025, 0);
    } else if (voice == CHIME_BLOOM) {
        static const double chord[] = { 0.5, 1, 1.5, 2, 2.25, 3 }, level[] = { 0.55, 0.8, 0.5, 0.32, 0.15, 0.08 };
        for (int j = 0; j < 6; j++)
            for (int d = -1; d <= 1; d++) partial(out, n, sr, f * chord[j] * (1 + d * 0.0021), level[j] * 0.45, len * 0.30, 0.95 + 0.16 * j, j * 1.7 + d * 2.1);
    } else {
        double b = 0, l = 0, w = 0;
        for (int i = 0; i < n; i++) { // a breath: noise through a low band that opens and closes
            double t = i / (double)n, shape = pow(sin(t * TAU / 2), 3);
            double g = 2 * sin(TAU / 2 * (200 + 380 * shape) / sr);
            double h = grit(&seed) - l - 0.9 * b;
            b += g * h; l += g * b; w += 0.10 * (b - w);
            out[i] = (float)(w * shape);
        }
    }
    float peak = 1e-6f;
    int tail = (int)(0.25 * sr); if (tail > n / 2) tail = n / 2;
    for (int i = 0; i < n; i++) {
        if (i >= n - tail) out[i] *= (float)rise((n - 1 - i) / sr, tail / sr);
        if (fabsf(out[i]) > peak) peak = fabsf(out[i]);
    }
    // Ears, and a phone's little speaker, make high notes louder than low ones. This evens them out.
    float even = voice == CHIME_HARP || voice == CHIME_GLASS ? (float)fmin(1, pow(300 / f, 0.55)) : 1;
    for (int i = 0; i < n; i++) out[i] *= 0.8f * even / peak;
}

// A soft wooden bar, like a low marimba struck with felt. Warm, short, and never sharp.
void wood_render(float *out, int n, double sr, double f) {
    double a = 0, b = 0, c = 0, low = 0;
    for (int i = 0; i < n; i++) {
        double t = i / sr;
        a += TAU * f / sr; b += TAU * f * 3.93 / sr; c += TAU * f * 2.0 / sr;
        double v = sin(a) * exp(-t * 5.2) + 0.03 * sin(b) * exp(-t * 26) + 0.07 * sin(c) * exp(-t * 9);
        v *= rise(t, 0.016) * rise(n / sr - t, 0.08);
        low += 0.22 * (v - low);
        out[i] = (float)low;
    }
    float peak = 1e-6f;
    for (int i = 0; i < n; i++) if (fabsf(out[i]) > peak) peak = fabsf(out[i]);
    for (int i = 0; i < n; i++) out[i] *= 0.7f / peak;
}
