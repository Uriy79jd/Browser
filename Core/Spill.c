#include "Spill.h"
#include <math.h>

typedef struct { Beam *out; int n, max; float gate; } Pen;

static void put(Pen *p, float x, float y, float w, float h, float turn, float dx, float dy, float soft, float corner, const float c[3], float gain) {
    if (p->n >= p->max || fabsf(gain) < 0.002f) return;
    p->out[p->n++] = (Beam){ x, y, w, h, dx, dy, soft, corner, c ? c[0] : 1, c ? c[1] : 1, c ? c[2] : 1, gain, cosf(turn), sinf(turn), 0, 0 };
}
/// A band of sunlight through a long edge: it takes white light out of the wall and puts a rainbow back.
static void shaft(Pen *p, float x, float y, float w, float len, float turn, float fan, float soft, const float c[3], float gain, float dim) {
    float nx = cosf(turn), ny = sinf(turn);
    put(p, x, y, w + fabsf(fan) * 0.35f, len, turn, 0, 0, soft * 2.2f, 0.01f, 0, -dim);
    put(p, x, y, w, len, turn, nx * fan, ny * fan, soft, 0.01f, c, gain);
    if (p->n > 1) p->out[p->n - 1].kind = p->out[p->n - 2].kind = 2;             // and it fades towards its ends
}

int spill_make(int glass, float A, float t, float sx, float sy, float lx, float ly, const float tint[3],
               const Piece *pieces, int count, const float letters[4], float on, Beam *out, int max) {
    Pen p = { out, 0, max, 1 };
    float a = 0.018f * sinf(t * 0.11f) + lx * 0.10f, slide = 0.05f * sinf(t * 0.07f) + lx * 0.22f, drop = 0.03f * sinf(t * 0.09f + 1) + ly * 0.16f;
    float pale[3] = { 0.5f + 0.5f * tint[0], 0.5f + 0.5f * tint[1], 0.5f + 0.5f * tint[2] };
    switch (glass) {
    case 0:                                                                     // a prism on the sill: three clean bands
        shaft(&p, 0.62f + slide, A * 0.54f + drop, 0.050f, 1.15f, 0.62f + a, 0.27f, 0.040f, 0, 1.75f, 0.26f);
        shaft(&p, 0.10f + slide, A * 0.50f + drop, 0.020f, 0.95f, 0.62f + a, 0.13f, 0.022f, 0, 1.10f, 0.10f);
        shaft(&p, 1.16f + slide, A * 0.62f + drop, 0.120f, 1.9f, 0.62f + a, 0.13f, 0.030f, 0, 0.60f, 0.10f);
        shaft(&p, 0.40f - slide, A * 0.80f - drop, 0.014f, 1.5f, -0.95f - a, 0.07f, 0.014f, 0, 0.55f, 0.06f);
        break;
    case 1:                                                                     // through shallow water
        shaft(&p, 0.30f + slide, A * 0.40f, 0.20f, 1.9f, 0.50f + a, 0.10f, 0.05f, pale, 0.55f, 0.06f);
        shaft(&p, 0.95f + slide, A * 0.62f, 0.10f, 1.9f, 0.50f + a, 0.08f, 0.04f, pale, 0.45f, 0.05f);
        break;
    case 2: break;                                                              // the panes do all the work
    case 3: {                                                                   // late sun through a window frame
        float turn = 0.30f + a, c = cosf(turn), s = sinf(turn);
        for (int j = 0; j < 3; j++) for (int i = 0; i < 2; i++) {
            float u = (i - 0.5f) * 0.40f, v = (j - 1.0f) * 0.54f;
            put(&p, 0.56f + slide + u * c - v * s * 1.25f, A * 0.50f + drop + u * s * 1.4f + v * c, 0.185f, 0.255f, turn, 0.014f, 0.036f, 0.012f, 0.012f, 0, 0.62f);
        }
        break; }
    case 4:
        shaft(&p, 0.30f + slide, A * 0.45f, 0.035f, 1.9f, 0.70f + a, 0.16f, 0.022f, tint, 0.55f, 0);
        shaft(&p, 0.85f + slide, A * 0.55f, 0.018f, 1.9f, 0.70f + a, 0.09f, 0.014f, tint, 0.45f, 0);
        break;
    case 5:                                                                     // soft moons of colour, drifting
        for (int i = 0; i < 5; i++) {
            float k = i * 2.399f, r = 0.20f + 0.07f * (i % 3), x = 0.5f + 0.42f * cosf(k + t * 0.021f), y = A * (0.12f + 0.19f * i) + 0.06f * sinf(t * 0.06f + k);
            put(&p, x + slide, y + drop, r, r, 0, 0.17f * cosf(k), 0.17f * sinf(k), 0.075f, r, 0, 0.62f);
            put(&p, x + slide, y + drop, r, r, 0, 0, 0, 0.13f, r, 0, -0.13f);
        }
        break;
    case 6:
        shaft(&p, 0.55f + slide, A * 0.42f, 0.16f, 1.9f, 0.42f + a, 0.12f, 0.07f, tint, 0.22f, 0);
        break;
    default:                                                                    // one thin blade across the dark
        shaft(&p, 0.62f + slide, A * 0.47f + drop, 0.026f, 2.2f, 0.98f + a, 0.20f, 0.016f, 0, 2.6f, 0);
        shaft(&p, 0.20f + slide, A * 0.60f + drop, 0.008f, 2.2f, 0.98f + a, 0.08f, 0.010f, 0, 1.3f, 0);
        break;
    }
    // Glass lying on the wall: a little shade beneath it, and its own small rainbow further along.
    int night = glass == 4 || glass >= 6;
    float bright = night ? 2.1f : 0.85f, shade = night ? 0.10f : 0.12f;
    for (int i = 0; i < count; i++) {
        Piece q = pieces[i];
        float m = fminf(q.w, q.h), reach = 0.050f + m * 0.80f, fan = 0.07f + m * 1.35f, g = q.strength * bright;
        put(&p, q.x + sx * 0.012f, q.y + sy * 0.016f, q.w, q.h, 0, 0, 0, 0.020f, q.corner, 0, -shade * q.strength);
        put(&p, q.x + sx * reach, q.y + sy * reach, q.w * 0.80f, q.h * 0.66f, 0, sx * fan, sy * fan, 0.012f + m * 0.10f, q.corner * 0.66f, pale, 0.80f * g);
    }
    if (on > 0 && p.n + 1 < max) {
        Beam b = { letters[0] + letters[2] * 0.5f + sx * 0.014f, letters[1] + letters[3] * 0.5f + sy * 0.018f, letters[2] * 0.5f, letters[3] * 0.5f, 0, 0, 3.4f, 0, 1, 1, 1, -1.4f * shade * on, 1, 0, 1, 0 };
        out[p.n++] = b;
        b.x += sx * 0.060f; b.y += sy * 0.060f; b.dx = sx * 0.26f; b.dy = sy * 0.26f; b.soft = 3.6f; b.r = pale[0]; b.g = pale[1]; b.b = pale[2]; b.gain = 1.0f * bright * on;
        out[p.n++] = b;
    }
    return p.n;
}
