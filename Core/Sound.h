// Every sound in the app is worked out from scratch when it starts. Nothing is recorded.
#ifndef SOUND_H
#define SOUND_H
#ifdef __cplusplus
extern "C" {
#endif
enum {
    SOUND_BELL = 0,     // the rim of a thin glass, struck once
    SOUND_RIM = 1,      // the same glass, sung with a wet finger
    SOUND_BEAD = 2,     // a bead let fall on glass, tuned
    SOUND_PAD = 3,      // a slow chord on glass bowls
    SOUND_SLIDE = 4,    // one pane sliding over another
    SOUND_CHIME = 5,    // small pieces hung in the wind
    SOUND_TICK = 6,     // a fingernail on glass
    SOUND_SET = 7,      // a heavy glass set down on wood
    SOUND_CHIP = 8,     // a corner snapped off
    SOUND_BREAK = 9,    // a pane breaking
    SOUND_SHOWER = 10,  // a big window coming down
    SOUND_RUB = 11      // a finger drawn slowly across
};
/// Fills `out` with one mono sound. Only the first four use `frequency`; `take` varies the others.
void sound_render(float *out, int count, double sampleRate, double frequency, int voice, int take);
#ifdef __cplusplus
}
#endif
#endif
