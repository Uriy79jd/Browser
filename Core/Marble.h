// The recipe for a sheet of marbled paper: a list of things done to ink floating on water.
#ifndef MARBLE_H
#define MARBLE_H
#ifndef __METAL_VERSION__
#include <stdint.h>
#endif
#ifdef __cplusplus
extern "C" {
#endif

/// One gesture. Lengths are in sheet widths; y runs down from the top.
/// kind 0 drop:  (x, y) centre, r radius, a ink 0...5
/// kind 1 stir:  (x, y) where, r reach, (a, b) push
/// kind 2 comb:  x phase, r tooth spacing, (a, b) pull, c sharpness
/// kind 3 wave:  x phase, r wavelength, (a, b) sway
/// kind 4 swirl: (x, y) centre, r ring radius, a turn, c thickness
typedef struct { float x, y, r, kind, a, b, c, d; } MarbleOp;

enum { MARBLE_STONE = 0, MARBLE_COMB = 1, MARBLE_RINGS = 2, MARBLE_PEACOCK = 3, MARBLE_CURL = 4, MARBLE_FEATHER = 5 };
#define MARBLE_MAX 96
#define MARBLE_BASE 52

#ifndef __METAL_VERSION__
/// Writes a base pattern and returns how many gestures it took. The same seed always makes the same sheet.
int marble_make(int pattern, uint32_t seed, float height, MarbleOp *out, int max);
#endif

#ifdef __cplusplus
}
#endif
#endif
