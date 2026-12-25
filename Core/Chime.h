// Chime: small synthesised instruments. Nothing is sampled; every note is computed when the app starts.
#ifndef CHIME_H
#define CHIME_H
#ifdef __cplusplus
extern "C" {
#endif
enum { CHIME_HARP = 0, CHIME_GLASS = 1, CHIME_BLOOM = 2, CHIME_AIR = 3 };
/// Fills `out` with one mono note. `frequency` is ignored for CHIME_AIR.
void chime_render(float *out, int count, double sampleRate, double frequency, int voice);
/// A soft wooden note: the only sound Marvin makes.
void wood_render(float *out, int count, double sampleRate, double frequency);
#ifdef __cplusplus
}
#endif
#endif
