// Turns the outline of some letters into a piece of cast glass.
#ifndef CAST_H
#define CAST_H
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
/// `mask` is 0 to 255, w by h. `bevel` is how far the rounded edge reaches in, in pixels.
/// `out` gets four half floats a pixel: which way the surface leans (x, y), how thick it is, and how much of the pixel is glass.
void cast_glass(const uint8_t *mask, int w, int h, float bevel, uint16_t *out);
#ifdef __cplusplus
}
#endif
#endif
