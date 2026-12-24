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

/// One small piece of glass landing: a few notes that don't belong together, gone almost at once.
static void tinkle(float *out, int n, double sr, Dice *d, double at, double hz, double amp, double size) {
    static const double part[] = { 1, 1.593, 2.316, 3.41 };
    int from = (int)(at * sr);
    if (from >= n || from < 0) return;
    double wobble = roll(d) * 0.3;
    for (int k = 0; k < 4; k++) ring(out + from, n - from, sr, hz * (part[k] + (k ? wobble : 0)), amp * pow(0.52, k), size * (0.13 / (1 + 0.8 * k)), 0.0005, roll(d) * TAU);
}
/// The first snap: a very short burst with a knock under it.
static void snap(float *out, int n, double sr, Dice *d, double at, double amp) {
    Filter f = { 0 }, g = { 0 };
    int from = (int)(at * sr), len = (int)(0.09 * sr);
    for (int i = 0; i < len && from + i < n; i++) {
        double t = i / sr, x = hiss(d);
        out[from + i] += (float)(amp * (band(&f, x, 3400, 0.8, sr) * 0.75 * exp(-t / 0.007) + band(&g, x, 900, 0.9, sr) * 0.55 * exp(-t / 0.013) + sin(TAU * 170 * t) * 0.40 * exp(-t / 0.020)));
    }
}
/// Pieces falling after a break: thick at first, then one by one.
static void falling(float *out, int n, double sr, Dice *d, double from, double span, int count, double amp) {
    for (int i = 0; i < count; i++) {
        double u = roll(d), t = from + span * pow(u, 1.7), size = pow(roll(d), 2);
        tinkle(out, n, sr, d, t, 1500 * pow(2, (1 - size) * 1.9 + roll(d) * 0.35), amp * (0.16 + 0.84 * size) * (1 - 0.62 * u) * (0.5 + 0.5 * roll(d)), 0.35 + 1.1 * size);
    }
}

void sound_render(float *out, int n, double sr, double f, int voice, int take) {
    memset(out, 0, sizeof(float) * n);
    Dice d = { 9137u + 7919u * (uint32_t)take + (uint32_t)(f * 3) + 31u * (uint32_t)voice };
    for (int i = 0; i < 5; i++) roll(&d);
    double len = n / sr, s = take * 0.37 + 0.2, low = pow(440 / fmax(f, 60), 0.5), level = 0.8;
    Filter a = { 0 }, b = { 0 };
    switch (voice) {
    case SOUND_BELL: {                                                      // the ways a wine glass rings, each a pair that beats slowly
        static const double part[] = { 1, 2.32, 4.25, 6.63, 9.38 }, amp[] = { 0.80, 0.20, 0.11, 0.05, 0.025 }, hold[] = { 1.0, 0.42, 0.17, 0.08, 0.05 };
        for (int k = 0; k < 5; k++) { ring(out, n, sr, f * part[k], amp[k], low * hold[k] * 0.62, 0.0016, 0); ring(out, n, sr, f * part[k] * 1.0014, amp[k] * 0.45, low * hold[k] * 0.80, 0.003, 1.1); }
        for (int i = 0; i < n && i < sr * 0.02; i++) out[i] += (float)(band(&a, hiss(&d), 4200, 0.7, sr) * 0.07 * exp(-i / (sr * 0.0022)));
        break; }
    case SOUND_RIM: {
        double p1 = 0, p2 = 0;
        for (int i = 0; i < n; i++) {
            double t = i / sr, e = ease(t / 0.16) * pow(ease((len - t) / (len * 0.72)), 1.3), v = 1 + 0.0022 * sin(TAU * 4.6 * t) * ease(t / 0.5);
            p1 += TAU * f * v / sr; p2 += TAU * f * 2.003 * v / sr;
            out[i] = (float)(e * (sin(p1) * 0.86 * (1 + 0.08 * sin(TAU * 5.3 * t)) + sin(p2) * 0.09 + sin(p1 * 3) * 0.03 + band(&a, hiss(&d), f * 2, 0.35, sr) * 0.035));
        }
        break; }
    case SOUND_BEAD: {
        ring(out, n, sr, f, 0.85, 0.15 * low + 0.03, 0.0008, 0);
        ring(out, n, sr, f * 2.71, 0.26, 0.050, 0.0005, 0.5);
        ring(out, n, sr, f * 5.15, 0.10, 0.018, 0.0004, 0);
        int again = (int)(0.085 * sr);                                      // and a smaller bounce
        ring(out + again, n - again, sr, f * 1.003, 0.26, 0.09, 0.0008, 0);
        ring(out + again, n - again, sr, f * 2.71, 0.09, 0.03, 0.0005, 0);
        break; }
    case SOUND_PAD: {
        static const double chord[] = { 0.5, 1, 1.5, 2, 3, 4 }, amp[] = { 0.40, 0.9, 0.46, 0.34, 0.14, 0.05 };
        for (int j = 0; j < 6; j++) for (int k = -1; k <= 1; k++) ring(out, n, sr, f * chord[j] * (1 + k * 0.0016), amp[j] * 0.4, len * 0.30, 0.45 + 0.12 * j, j * 1.9 + k * 2.3);
        for (int i = 0; i < n; i++) { double x = i / (double)n; out[i] += (float)(band(&a, hiss(&d), 2200, 1.0, sr) * 0.018 * ease(x * 5) * exp(-x * 4)); }
        break; }
    case SOUND_SLIDE:
        for (int i = 0; i < n; i++) {
            double x = i / (double)n, e = pow(ease(x / 0.42), 1.5) * pow(ease((1 - x) / 0.52), 1.5);
            out[i] = (float)((band(&a, hiss(&d), 1900 + 3000 * x, 0.55, sr) * 0.42 + band(&b, hiss(&d), 620 + 500 * x, 0.8, sr) * 0.26) * e);
        }
        tinkle(out, n, sr, &d, 0.62 * len, 2300 + 420 * take, 0.12, 0.6);
        level = 0.6; break;
    case SOUND_CHIME:
        for (int i = 0; i < 7; i++) tinkle(out, n, sr, &d, 0.015 + (len * 0.62) * pow(i / 7.0, 1.15) + roll(&d) * 0.02, 1650 * pow(2, floor(roll(&d) * 8) / 5.0), 0.30 + 0.30 * roll(&d), 1.0);
        level = 0.55; break;
    case SOUND_TICK:
        ring(out, n, sr, 2350 + 260 * s * 3, 0.55, 0.0065, 0.0004, 0);
        ring(out, n, sr, 3900 + 310 * s * 3, 0.30, 0.0040, 0.0003, 0.7);
        ring(out, n, sr, 720, 0.24, 0.0070, 0.0010, 0);
        level = 0.55; break;
    case SOUND_SET: {
        double phase = 0;
        for (int i = 0; i < n; i++) { double t = i / sr; phase += TAU * (96 + 60 * exp(-t / 0.014)) / sr; out[i] = (float)(sin(phase) * 0.80 * exp(-t / 0.050) * ease(t / 0.0015) + band(&a, hiss(&d), 700, 1.0, sr) * 0.30 * exp(-t / 0.012)); }
        ring(out, n, sr, 1480, 0.30, 0.085, 0.0008, 0); ring(out, n, sr, 1480 * 2.32, 0.13, 0.040, 0.0006, 0.4); ring(out, n, sr, 1480 * 4.25, 0.05, 0.015, 0.0005, 0);
        break; }
    case SOUND_CHIP:
        snap(out, n, sr, &d, 0.004, 0.55); falling(out, n, sr, &d, 0.03, len * 0.55, 7, 0.42);
        level = 0.62; break;
    case SOUND_BREAK:
        snap(out, n, sr, &d, 0.004, 0.40); snap(out, n, sr, &d, 0.115, 0.95);   // it cracks, then it goes
        falling(out, n, sr, &d, 0.12, len * 0.70, 46, 0.40);
        level = 0.72; break;
    case SOUND_SHOWER:
        snap(out, n, sr, &d, 0.004, 0.55); snap(out, n, sr, &d, 0.05, 0.35); snap(out, n, sr, &d, 0.30, 1.0); snap(out, n, sr, &d, 0.36, 0.6);
        for (int i = (int)(0.30 * sr); i < n; i++) { double t = i / sr - 0.30; out[i] += (float)(sin(TAU * (62 * t + 0.9 * (1 - exp(-t / 0.05)))) * 0.42 * exp(-t / 0.14) + band(&a, hiss(&d), 2600, 0.8, sr) * 0.10 * exp(-t / 0.35)); }
        falling(out, n, sr, &d, 0.31, len * 0.66, 130, 0.34);
        level = 0.78; break;
    default:
        for (int i = 0; i < n; i++) { double x = i / (double)n, t = i / sr, e = pow(sin(TAU / 2 * pow(x, 0.7)), 2); out[i] = (float)(e * (band(&a, hiss(&d), 1300 + 700 * sin(TAU / 2 * x), 0.5, sr) * 0.5 + sin(TAU * (1174.66 + 130 * take) * t + 0.6 * sin(TAU * 5 * t)) * 0.05)); }
        level = 0.5; break;
    }
    // Real glass is kinder than arithmetic: take the edge off the top.
    static const double warm[] = { 0, 0, 0, 0, 5200, 7600, 6800, 6400, 6800, 6600, 6400, 4200 };
    if (warm[voice] > 0) {
        double k = 1 - exp(-TAU * warm[voice] / sr), y1 = 0, y2 = 0;
        for (int i = 0; i < n; i++) { y1 += k * (out[i] - y1); y2 += k * (y1 - y2); out[i] = (float)y2; }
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
