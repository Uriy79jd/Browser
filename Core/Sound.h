// Every sound in the app is worked out from scratch when it starts. Nothing is recorded.
#ifndef SOUND_H
#define SOUND_H
#ifdef __cplusplus
extern "C" {
#endif
enum {
    SOUND_TINE = 0,     // a music box tooth
    SOUND_FELT = 1,     // the same note through felt, lower and rounder
    SOUND_DROP = 2,     // ink falling into water, tuned
    SOUND_PAD = 3,      // a slow breath of harmonium
    SOUND_TURN = 4,     // a page turning over
    SOUND_RUSTLE = 5,   // paper handled
    SOUND_SCRATCH = 6,  // one short pen stroke
    SOUND_STAMP = 7,    // a rubber stamp
    SOUND_TEAR = 8,
    SOUND_CRUMPLE = 9,
    SOUND_SHRED = 10,
    SOUND_BRUSH = 11    // a wide wet brush
};
/// Fills `out` with one mono sound. Only the first four use `frequency`; `take` varies the others.
void sound_render(float *out, int count, double sampleRate, double frequency, int voice, int take);
#ifdef __cplusplus
}
#endif
#endif
