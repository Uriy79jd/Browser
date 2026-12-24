#include "Marble.h"
#include <math.h>

static uint32_t next(uint32_t *s) { uint32_t x = *s; x ^= x << 13; x ^= x >> 17; x ^= x << 5; return *s = x; }
static float unit(uint32_t *s) { return (next(s) >> 8) / 16777216.f; }
static float span(uint32_t *s, float a, float b) { return a + (b - a) * unit(s); }

int marble_make(int pattern, uint32_t seed, float h, MarbleOp *out, int max) {
    uint32_t s = seed * 2654435761u + 12345u; if (!s) s = 1;
    for (int i = 0; i < 4; i++) next(&s);
    int n = 0;
    #define PUT(...) do { if (n < max) out[n++] = (MarbleOp){ __VA_ARGS__ }; } while (0)

    if (pattern == MARBLE_RINGS) {
        // Suminagashi: ink and clear water by turns, from a few resting places, then a breath of wind.
        int spots = 3;
        float cx[3], cy[3];
        for (int i = 0; i < spots; i++) { cx[i] = (i % 2 ? 0.80f : 0.22f) + span(&s, -0.10f, 0.10f); cy[i] = h * ((i + 0.5f) / spots + span(&s, -0.09f, 0.09f)); }
        for (int ring = 0; ring < 14; ring++)
            for (int i = 0; i < spots; i++) {
                float r = span(&s, 0.055f, 0.115f);
                PUT(cx[i] + span(&s, -0.012f, 0.012f), cy[i] + span(&s, -0.012f, 0.012f), r, 0, ring % 2 ? 0 : (float)(1 + (ring / 2 + i) % 3), 0, 0, 1);
            }
        PUT(span(&s, 0, 6), 0, 1.3f, 3, 0.10f, 0.03f, 0, 1);
        PUT(span(&s, 0, 6), 0, 0.62f, 3, 0.012f, 0.075f, 0, 1);
        PUT(span(&s, 0, 6), 0, 0.33f, 3, 0.018f, -0.012f, 0, 1);
        PUT(span(&s, 0.2f, 0.8f), h * span(&s, 0.3f, 0.7f), 0.22f, 4, 0.16f, 0, 0.10f, 1);
        return n;
    }

    // Everything else starts as thrown ink: big pools first, then smaller and smaller spots.
    int drops = pattern == MARBLE_STONE ? 48 : pattern == MARBLE_COMB || pattern == MARBLE_PEACOCK ? 45 : 40;
    static const int order[] = { 1, 2, 4, 3, 1, 5, 2, 0, 4, 1, 3, 2 };
    int k = (int)(unit(&s) * 12);
    for (int i = 0; i < drops; i++) {
        float t = i / (float)drops, big = pattern == MARBLE_STONE || pattern == MARBLE_CURL ? 0.23f : pattern == MARBLE_FEATHER ? 0.21f : 0.17f;
        float r = (big - (big - 0.06f) * powf(t, 0.55f)) * span(&s, 0.8f, 1.25f);
        if (i < 9 && big < 0.2f) r = span(&s, 0.24f, 0.30f);       // fine combing needs a full bath of colour
        // Spread the drops evenly without a visible grid.
        float x = fmodf(0.5f + i * 0.7548777f + span(&s, -0.05f, 0.05f), 1), y = fmodf(0.5f + i * 0.5698403f + span(&s, -0.04f, 0.04f), 1);
        PUT(x * 1.1f - 0.05f, (y * 1.08f - 0.04f) * h, r, 0, (float)order[(i + k) % 12], 0, 0, 1);
    }
    if (pattern == MARBLE_STONE) {
        PUT(span(&s, 0, 6), 0, 1.6f, 3, 0.03f, 0.02f, 0, 1);
    } else if (pattern == MARBLE_COMB || pattern == MARBLE_PEACOCK) {
        PUT(0.02f, 0, 0.22f, 2, 0.42f, 0, 0.050f, 1);            // rake across
        PUT(0.13f, 0, 0.22f, 2, -0.42f, 0, 0.050f, 1);
        PUT(0.0f, 0, 0.056f, 2, 0, 0.11f, 0.012f, 1);            // then the fine comb down
        if (pattern == MARBLE_PEACOCK) { PUT(0.05f, 0, 0.30f, 3, 0.034f, 0, 0, 1); PUT(1.6f, 0, 0.30f, 3, 0, 0.03f, 0, 1); }
        else PUT(span(&s, 0, 6), 0, 1.9f, 3, 0.03f, 0.03f, 0, 1);
    } else if (pattern == MARBLE_CURL) {                         // slow eddies
        for (int row = 0; row < 5 && n < max; row++)
            PUT(row % 2 ? 0.76f : 0.24f, h * (row + 0.5f) / 5 + span(&s, -0.03f, 0.03f), 0.15f, 4, row % 2 ? 0.95f : -0.95f, 0, 0.13f, 1);
        PUT(span(&s, 0, 6), 0, 0.9f, 3, 0.05f, 0.04f, 0, 1);
        PUT(span(&s, 0, 6), 0, 0.43f, 3, 0.016f, -0.012f, 0, 1);
    } else {                                                     // feather: rake, then draw a stylus back and forth
        PUT(0.0f, 0, 0.17f, 2, 0.24f, 0, 0.034f, 1);
        PUT(0.085f, 0, 0.17f, 2, -0.24f, 0, 0.034f, 1);
        PUT(0.0f, 0, 0.25f, 2, 0, 0.17f, 0.040f, 1);
        PUT(0.125f, 0, 0.25f, 2, 0, -0.17f, 0.040f, 1);
        PUT(span(&s, 0, 6), 0, 1.7f, 3, 0.03f, 0.02f, 0, 1);
    }
    return n;
}
