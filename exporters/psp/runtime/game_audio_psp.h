#ifndef ONESHOT_PSP_GAME_AUDIO_H
#define ONESHOT_PSP_GAME_AUDIO_H

#include <stdint.h>

typedef struct PspAudioStats {
    uint32_t outputs;
    uint32_t errors;
    uint32_t overruns;
    uint32_t max_mix_us;
    uint32_t max_wait_us;
    uint32_t me_frames;
    uint32_t me_errors;
} PspAudioStats;

int psp_game_audio_open(void);
void psp_game_audio_close(void);
void psp_game_audio_preload_menu_cursor(const char *path);
int psp_game_audio_play(int slot, const char *path, const char *music_me, float gain, float pitch,
                        int looping, int wav, int *duration);
int psp_game_audio_control(int slot, int command, float value);
void psp_game_audio_stats(PspAudioStats *out);

#endif
