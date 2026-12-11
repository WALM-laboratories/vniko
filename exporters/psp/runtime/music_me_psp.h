#ifndef ONESHOT_PSP_MUSIC_ME_H
#define ONESHOT_PSP_MUSIC_ME_H

#include <stdint.h>

typedef struct PspMusicStream PspMusicStream;

PspMusicStream *psp_music_open(const char *path);
int psp_music_read(PspMusicStream *stream, int16_t *samples, int looping);
void psp_music_close(PspMusicStream *stream);
void psp_music_shutdown(void);

#endif
