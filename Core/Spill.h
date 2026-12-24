// Where the light falls: soft shapes of light, each drawn once for every colour so its edges come apart into a rainbow.
#ifndef SPILL_H
#define SPILL_H
/// Lengths are in screen widths; y runs down from the top.
typedef struct {
    float x, y, w, h;           // middle and half size
    float dx, dy;               // from where red lands to where violet lands
    float soft, corner;
    float r, g, b, gain;        // a gain below zero takes light away
    float c, s;                 // turned by this much
    float kind, pad;            // 0 a rounded box, 1 the cast letters, 2 a long band that fades towards its ends
} Beam;
typedef struct { float x, y, w, h, corner, strength; } Piece;
#define BEAMS 60

#ifndef __METAL_VERSION__
#ifdef __cplusplus
extern "C" {
#endif
/// Sets out the light for one kind of glass, then what every piece of glass on screen does to it. Returns how many beams.
int spill_make(int glass, float aspect, float time, float sunX, float sunY, float leanX, float leanY, const float tint[3],
               const Piece *pieces, int count, const float letters[4], float lettersOn, Beam *out, int max);
#ifdef __cplusplus
}
#endif
#endif
#endif
