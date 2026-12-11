#include "music_me_psp.h"

#include <malloc.h>
#include <pspiofilemgr.h>
#include <pspmp3.h>
#include <psputility.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum {
    HEADER_BYTES = 8,
    MP3_DELAY = 1105, /* Raw LAME stream: 576 encoder + 529 decoder samples. */
    PCM_FRAME_BYTES = 4,
    PCM_BYTES = 9216
};

struct PspMusicStream {
    FILE *file;
    int handle;
    long payload_bytes;
    uint32_t length, remaining;
    int skip;
    unsigned char compressed[16384] __attribute__((aligned(64)));
    unsigned char pcm[PCM_BYTES] __attribute__((aligned(64)));
};

static int resources_ready;

static int init_resources(void)
{
    if (resources_ready)
        return 0;
    if (sceUtilityLoadModule(PSP_MODULE_AV_AVCODEC) < 0)
        return -1;
    if (sceUtilityLoadModule(PSP_MODULE_AV_MP3) < 0) {
        sceUtilityUnloadModule(PSP_MODULE_AV_AVCODEC);
        return -1;
    }
    if (sceMp3InitResource() < 0) {
        sceUtilityUnloadModule(PSP_MODULE_AV_MP3);
        sceUtilityUnloadModule(PSP_MODULE_AV_AVCODEC);
        return -1;
    }
    resources_ready = 1;
    return 0;
}

void psp_music_shutdown(void)
{
    if (resources_ready) {
        sceMp3TermResource();
        sceUtilityUnloadModule(PSP_MODULE_AV_MP3);
        sceUtilityUnloadModule(PSP_MODULE_AV_AVCODEC);
        resources_ready = 0;
    }
}

static int fill(PspMusicStream *stream)
{
    unsigned char *dst;
    SceInt32 bytes, position;
    if (sceMp3GetInfoToAddStreamData(stream->handle, &dst, &bytes, &position) < 0 ||
        bytes < 0 || position < 0 || position > stream->payload_bytes)
        return -1;
    long remaining = stream->payload_bytes - position;
    if (bytes > remaining)
        bytes = remaining;
    if (bytes == 0)
        return 0;
    if (fseek(stream->file, HEADER_BYTES + position, SEEK_SET) != 0 ||
        fread(dst, 1, bytes, stream->file) != (size_t)bytes)
        return -1;
    return sceMp3NotifyAddStreamData(stream->handle, bytes);
}

void psp_music_close(PspMusicStream *stream)
{
    if (!stream)
        return;
    if (stream->handle >= 0)
        sceMp3ReleaseMp3Handle(stream->handle);
    fclose(stream->file);
    free(stream);
}

PspMusicStream *psp_music_open(const char *path)
{
    if (!path || !*path)
        return NULL;
    FILE *file = fopen(path, "rb");
    if (!file)
        return NULL;
    unsigned char header[HEADER_BYTES];
    if (fread(header, 1, sizeof(header), file) != sizeof(header) ||
        memcmp(header, "PSM1", 4) != 0 || fseek(file, 0, SEEK_END) != 0) {
        fclose(file);
        return NULL;
    }
    uint32_t frames = (uint32_t)header[4] | (uint32_t)header[5] << 8 |
        (uint32_t)header[6] << 16 | (uint32_t)header[7] << 24;
    long size = ftell(file);
    if (!frames || size <= HEADER_BYTES || init_resources() < 0) {
        fclose(file);
        return NULL;
    }
    PspMusicStream *stream = memalign(64, sizeof(*stream));
    if (!stream) {
        fclose(file);
        return NULL;
    }
    stream->file = file;
    stream->length = stream->remaining = frames;
    stream->skip = MP3_DELAY;
    stream->payload_bytes = size - HEADER_BYTES;
    SceMp3InitArg args = {
        .mp3StreamStart = 0,
        .mp3StreamEnd = stream->payload_bytes,
        .mp3Buf = stream->compressed,
        .mp3BufSize = sizeof(stream->compressed),
        .pcmBuf = stream->pcm,
        .pcmBufSize = sizeof(stream->pcm)
    };
    stream->handle = sceMp3ReserveMp3Handle(&args);
    if (stream->handle < 0 || fill(stream) < 0 || sceMp3Init(stream->handle) < 0 ||
        sceMp3GetSamplingRate(stream->handle) != 44100 ||
        sceMp3GetMp3ChannelNum(stream->handle) != 2 ||
        sceMp3SetLoopNum(stream->handle, 0) < 0) {
        psp_music_close(stream);
        return NULL;
    }
    return stream;
}

int psp_music_read(PspMusicStream *stream, int16_t *samples, int looping)
{
    if (!stream->remaining) {
        if (!looping)
            return 0;
        if (sceMp3ResetPlayPosition(stream->handle) < 0)
            return -1;
        stream->remaining = stream->length;
        stream->skip = MP3_DELAY;
    }
    while (1) {
        int needed = sceMp3CheckStreamDataNeeded(stream->handle);
        if (needed < 0 || (needed > 0 && fill(stream) < 0))
            return -1;
        short *pcm = NULL;
        int bytes = sceMp3Decode(stream->handle, &pcm);
        if (!pcm || bytes <= 0 || bytes > PCM_BYTES || bytes % PCM_FRAME_BYTES)
            return -1;
        int frames = bytes / PCM_FRAME_BYTES;
        int skip = stream->skip < frames ? stream->skip : frames;
        stream->skip -= skip;
        frames -= skip;
        if (!frames)
            continue;
        if ((uint32_t)frames > stream->remaining)
            frames = stream->remaining;
        memcpy(samples, pcm + skip * 2, frames * PCM_FRAME_BYTES);
        stream->remaining -= frames;
        return frames;
    }
}
