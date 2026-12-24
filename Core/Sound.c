#include "Sound.h"
#include <math.h>
#include <stdint.h>
#include <string.h>
#define TAU 6.283185307179586

typedef struct { uint32_t s; } Dice;
static double roll(Dice *d) { d->s = d->s * 1664525u + 1013904223u; return (d->s >> 8) / 16777216.0; }
static double hiss(Dice *d) { return roll(d) * 2 - 1; }
static double ease(double x) { x = x < 0 ? 0 : x > 1 ? 1 : x; return x * x * (3 - 2 * x); }

typedef struct { double low, band; } Filter;
static double band(Filter *f, double x, double hz, double width, double sr) {
    double g = 2 * sin(TAU / 2 * fmin(hz, sr * 0.22) / sr), high = x - f->low - width * f->band;
    f->band += g * high; f->low += g * f->band;
    return f->band;
}

static void ring(float *out, int n, double sr, double f, double amp, double decay, double attack, double phase) {
    if (f > sr * 0.44) return;
    double w = TAU * f / sr, c = cos(w), s = sin(w), x = cos(phase), y = sin(phase), k = exp(-1 / (decay * sr)), e = amp;
    int a = (int)(attack * sr);
    for (int i = 0; i < n; i++) {
        out[i] += (float)(y * e * (i < a ? ease(i / (double)a) : 1));
        double nx = x * c - y * s; y = x * s + y * c; x = nx; e *= k;
    }
}

/// One fibre letting go: a tiny, very short knock.
static void crack(float *out, int n, int at, double sr, double hz, double amp, double decay, double phase) {
    int len = (int)(decay * 7 * sr);
    double k = exp(-1 / (decay * sr)), e = amp;
    for (int i = 0; i < len && at + i < n; i++) { if (at + i >= 0) out[at + i] += (float)(sin(phase + TAU * hz * i / sr) * e); e *= k; }
}
/// Many of them. `rate` and `amp` follow the shape; big cracks are rare, small ones common.
static void crackle(float *out, int n, double sr, Dice *d, double rate, double lowHz, double highHz, double (*shape)(double, double), double seed, double amp) {
    for (double t = 0; t < n;) {
        double x = t / n, r = shape(x, seed) * rate;
        t += -log(1 - roll(d) * 0.999) / fmax(r, 6) * sr;
        if (roll(d) > shape(x, seed) + 0.05) continue;
        double u = roll(d), size = pow(u, 5) * 0.95 + 0.05;
        crack(out, n, (int)t, sr, lowHz * pow(highHz / lowHz, roll(d) * (1.15 - 0.5 * size)), size * amp * (0.3 + 0.7 * shape(x, seed)), 0.0006 + 0.0022 * size, roll(d) * TAU);
    }
}
static double flat(double x, double s) { return ease(x * 14) * ease((1 - x) * 5); }
static double handling(double x, double s) { double w = 0.5 + 0.5 * sin(x * (17 + s * 5) + s * 9) * sin(x * 7.3 + s * 3); return pow(w, 1.5) * ease(x * 10) * ease((1 - x) * 3.2); }
static double gather(double x, double s) { return pow(ease(x * 1.25), 1.3) * ease((1 - x) * 9); }
static double squeeze(double x, double s) { double p = exp(-pow((x - 0.16) / 0.10, 2)) + 0.85 * exp(-pow((x - 0.42) / 0.11, 2)) + 0.55 * exp(-pow((x - 0.70) / 0.10, 2)); return fmin(1, p) * ease(x * 30); }

void sound_render(float *out, int n, double sr, double f, int voice, int take) {
    memset(out, 0, sizeof(float) * n);
    Dice d = { 9137u + 7919u * (uint32_t)take + (uint32_t)(f * 3) + 31u * (uint32_t)voice };
    for (int i = 0; i < 5; i++) roll(&d);
    double len = n / sr, s = take * 0.37 + 0.2, low = pow(440 / fmax(f, 60), 0.5), level = 0.8;
    Filter a = { 0 }, b = { 0 };
    switch (voice) {
    case SOUND_TINE:
        ring(out, n, sr, f, 0.80, low * 0.95, 0.0012, 0);
        ring(out, n, sr, f * 1.0011, 0.30, low * 1.25, 0.004, 1.3);
        ring(out, n, sr, f * 2.003, 0.10, low * 0.5, 0.001, 0);
        ring(out, n, sr, f * 5.42, 0.13, low * 0.10, 0.0006, 0.4);
        ring(out, n, sr, f * 9.1, 0.05, low * 0.035, 0.0005, 0);
        ring(out, n, sr, 410, 0.10, 0.018, 0.001, 0);                       // the wooden box
        crack(out, n, 0, sr, 3100, 0.06, 0.0012, 0);
        break;
    case SOUND_FELT:
        for (int k = 1; k <= 6; k++) {
            double fk = f * k * sqrt(1 + 0.0004 * k * k);
            ring(out, n, sr, fk, pow(0.36, k - 1), low * 1.0 / (0.6 + 0.4 * k), 0.007, 0.2 * k);
            ring(out, n, sr, fk * 1.0008, 0.5 * pow(0.34, k - 1), low * 1.3 / (0.6 + 0.4 * k), 0.012, 1 + k);
        }
        for (int i = 0; i < n && i < sr * 0.05; i++) out[i] += (float)(band(&a, hiss(&d), 260, 1.2, sr) * 0.22 * exp(-i / (sr * 0.010)));
        break;
    case SOUND_DROP: {
        double phase = 0;
        for (int i = 0; i < n; i++) {                                       // a bubble closing: the pitch runs up as it shrinks
            double t = i / sr, hz = f * (0.62 + 0.38 * ease(t / 0.055) + 0.10 * fmin(1, t / 0.2));
            phase += TAU * hz / sr;
            out[i] += (float)(sin(phase) * ease(t / 0.004) * (0.9 * exp(-t / 0.060) + 0.10 * exp(-t / 0.30)));
            if (t < 0.02) out[i] += (float)(band(&a, hiss(&d), 2400, 0.9, sr) * 0.10 * exp(-t / 0.004));
        }
        ring(out, n, sr, f * 2.0, 0.05, 0.22, 0.02, 0);
        break; }
    case SOUND_PAD: {
        static const double chord[] = { 0.5, 1, 1.5, 2, 3, 4 }, amp[] = { 0.55, 0.9, 0.42, 0.36, 0.12, 0.06 };
        for (int j = 0; j < 6; j++) for (int k = -1; k <= 1; k++) ring(out, n, sr, f * chord[j] * (1 + k * 0.0019), amp[j] * 0.4, len * 0.30, 0.5 + 0.1 * j, j * 1.9 + k * 2.3);
        for (int i = 0; i < n; i++) { double x = i / (double)n; out[i] += (float)(band(&a, hiss(&d), 700, 1.4, sr) * 0.03 * ease(x * 5) * exp(-x * 4)); }
        break; }
    case SOUND_TURN:
        for (int i = 0; i < n; i++) {
            double x = i / (double)n, sweep = 750 + 2600 * pow(sin(TAU / 2 * fmin(1, x * 1.15)), 2), e = pow(ease(x / 0.48), 1.6) * pow(ease((1 - x) / 0.42), 1.4);
            out[i] = (float)(band(&a, hiss(&d), sweep, 1.0, sr) * e * (0.8 + 0.2 * sin(x * 60 + s * 9)) * 0.55);
        }
        crackle(out, n, sr, &d, 420, 1500, 6200, handling, s, 0.40);
        for (int i = (int)(0.70 * n); i < n; i++) { double t = (i - 0.70 * n) / sr; out[i] += (float)(sin(TAU * (150 - 260 * fmin(t, 0.1)) * t) * 0.42 * exp(-t / 0.022) + band(&b, hiss(&d), 900, 1.2, sr) * 0.34 * exp(-t / 0.012)); }
        level = 0.75; break;
    case SOUND_RUSTLE:
        for (int i = 0; i < n; i++) { double x = i / (double)n; out[i] = (float)(band(&a, hiss(&d), 2600 + 900 * sin(x * 9 + s * 7), 1.1, sr) * handling(x, s) * 0.16); }
        crackle(out, n, sr, &d, 800, 1700, 7000, handling, s, 0.55);
        level = 0.7; break;
    case SOUND_SCRATCH:
        for (int i = 0; i < n; i++) {
            double x = i / (double)n, t = i / sr, grain = 0.55 + 0.45 * sin(TAU * (74 + 30 * s) * t + 2 * sin(TAU * 13 * t));
            out[i] = (float)(band(&a, hiss(&d), 2500 + 1500 * sin(x * 3 + s * 5), 0.65, sr) * grain * ease(x * 7) * pow(1 - x, 1.1));
        }
        level = 0.6; break;
    case SOUND_STAMP: {
        double phase = 0;
        for (int i = 0; i < n; i++) {
            double t = i / sr; phase += TAU * (58 + 74 * exp(-t / 0.018)) / sr;
            out[i] = (float)(sin(phase) * 0.95 * exp(-t / 0.060) * ease(t / 0.0015) + band(&a, hiss(&d), 1250, 1.1, sr) * 0.42 * exp(-t / 0.011) + band(&b, hiss(&d), 300, 0.9, sr) * 0.22 * exp(-t / 0.045));
        }
        ring(out, n, sr, 236, 0.18, 0.045, 0.001, 0);
        crack(out, n, (int)(0.118 * sr), sr, 1900, 0.10, 0.004, 0);         // lifting off, slightly sticky
        break; }
    case SOUND_TEAR:
        for (int i = 0; i < n; i++) { double x = i / (double)n; out[i] = (float)(band(&a, hiss(&d), 1700 + 2300 * x, 0.95, sr) * gather(x, s) * 0.30); }
        crackle(out, n, sr, &d, 1900, 1100, 6500, gather, s, 0.55);
        level = 0.72; break;
    case SOUND_CRUMPLE:
        for (int i = 0; i < n; i++) { double x = i / (double)n; out[i] = (float)(band(&a, hiss(&d), 1500 + 700 * sin(x * 13), 1.0, sr) * squeeze(x, s) * 0.20); }
        crackle(out, n, sr, &d, 1500, 800, 5200, squeeze, s, 0.75);
        level = 0.78; break;
    case SOUND_SHRED: {
        double phase = 0;
        for (int i = 0; i < n; i++) {
            double x = i / (double)n, t = i / sr, run = ease(x * 9) * ease((1 - x) * 4), hz = 52 + 44 * run; phase += hz / sr;
            double saw = 2 * (phase - floor(phase)) - 1, teeth = 0.62 + 0.38 * sin(TAU * phase * 0.5);
            out[i] = (float)(band(&b, saw, 340, 1.3, sr) * 0.20 * run + band(&a, hiss(&d), 2100 + 500 * sin(t * 5), 1.0, sr) * teeth * 0.24 * run * ease((0.80 - x) * 9));
        }
        crackle(out, n, sr, &d, 900, 1200, 6000, flat, s, 0.30);
        level = 0.7; break; }
    default:
        for (int i = 0; i < n; i++) { double x = i / (double)n; out[i] = (float)(band(&a, hiss(&d), 520 + 900 * sin(TAU / 2 * x), 0.9, sr) * pow(sin(TAU / 2 * pow(x, 0.7)), 2) * (0.8 + 0.2 * sin(x * 41 + s))); }
        level = 0.6; break;
    }
    // Paper is soft: take the hiss off the top.
    static const double warm[] = { 0, 0, 0, 0, 2600, 4200, 3400, 0, 4000, 3400, 3000, 1300 };
    if (warm[voice] > 0) {
        double k = 1 - exp(-TAU * warm[voice] / sr), y1 = 0, y2 = 0, y3 = 0;
        for (int i = 0; i < n; i++) { y1 += k * (out[i] - y1); y2 += k * (y1 - y2); y3 += k * (y2 - y3); out[i] = (float)y3; }
    }
    int tail = (int)(fmin(0.2, len * 0.3) * sr);
    float peak = 1e-6f; double dc = 0;
    for (int i = 0; i < n; i++) dc += out[i];
    dc /= n;
    for (int i = 0; i < n; i++) {
        out[i] -= (float)dc * (float)ease(i / 200.0);
        if (i >= n - tail) out[i] *= (float)ease((n - 1 - i) / (double)tail);
        if (fabsf(out[i]) > peak) peak = fabsf(out[i]);
    }
    for (int i = 0; i < n; i++) out[i] *= (float)level / peak;
}
