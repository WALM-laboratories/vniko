// PSP playback for the pre-decoded WALM intro (see prepare_walm.py).
// The stream is a binary blob linked into the PRX, so the intro needs no
// extra files next to EBOOT.PBP and no runtime WebP decoder.

#include <pspaudio.h>
#include <pspkernel.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "SDL2/SDL.h"
#include "psp_perf.h"

extern const unsigned char psp_walm_data[];
extern const unsigned char psp_walm_data_end[];
extern const unsigned char psp_walm_audio[];
extern const unsigned char psp_walm_audio_end[];

enum { AUDIO_FRAMES = 1024, AUDIO_RATE = 48000, AUDIO_CHANNELS = 2,
       AUDIO_BYTES = AUDIO_FRAMES * AUDIO_CHANNELS * sizeof(int16_t) };

static atomic_int stop_audio;

static int play_audio(SceSize args, void *argp)
{
    (void)args;
    (void)argp;
    int result = sceAudioSRCChReserve(AUDIO_FRAMES, AUDIO_RATE, AUDIO_CHANNELS);
    if (result < 0) {
        return result;
    }

    unsigned char tail[AUDIO_BYTES] __attribute__((aligned(64)));
    size_t remaining = (uintptr_t)psp_walm_audio_end - (uintptr_t)psp_walm_audio;
    const unsigned char *samples = psp_walm_audio;
    while (remaining && !atomic_load_explicit(&stop_audio, memory_order_relaxed)) {
        size_t count = remaining < AUDIO_BYTES ? remaining : AUDIO_BYTES;
        const unsigned char *block = samples;
        if (count < AUDIO_BYTES) {
            memcpy(tail, samples, count);
            memset(tail + count, 0, AUDIO_BYTES - count);
            sceKernelDcacheWritebackRange(tail, sizeof(tail));
            block = tail;
        }
        result = sceAudioSRCOutputBlocking(PSP_AUDIO_VOLUME_MAX, (void *)block);
        if (result < 0) {
            break;
        }
        samples += count;
        remaining -= count;
    }

    // Blocking output can leave the last submitted block queued.
    for (int i = 0; i < 50 && sceAudioOutput2GetRestSample() > 0; ++i) {
        sceKernelDelayThread(1000);
    }
    int released = sceAudioSRCChRelease();
    return result < 0 ? result : released;
}

static uint32_t walm_u32(const unsigned char *p)
{
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) |
           ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

static uint16_t walm_u16(const unsigned char *p)
{
    return (uint16_t)((uint16_t)p[0] | ((uint16_t)p[1] << 8));
}

// Draws the whole intro. Returns 0 when it finished, 1 when the user asked to
// leave, and -1 for a malformed stream or allocation failure.
int psp_walm_play(SDL_Renderer *renderer, int logical_width, int logical_height)
{
    const unsigned char *data = psp_walm_data;
    size_t size = (size_t)(psp_walm_data_end - psp_walm_data);
    if (size < 24 || memcmp(data, "PWML", 4) != 0) {
        return -1;
    }
    int width = (int)walm_u32(data + 4);
    int height = (int)walm_u32(data + 8);
    uint32_t frame_count = walm_u32(data + 12);
    uint32_t unique_count = walm_u32(data + 16);
    uint32_t stride = walm_u32(data + 20);
    if (width <= 0 || height <= 0 || width > 512 || height > 512 ||
        frame_count == 0 || unique_count == 0 || stride == 0) {
        return -1;
    }
    size_t timeline_off = 24;
    size_t duration_off = timeline_off + (size_t)frame_count * 2;
    size_t alpha_off = duration_off + (size_t)frame_count * 2;
    size_t offsets_off = (alpha_off + frame_count + 3) & ~(size_t)3;
    if (offsets_off + (size_t)unique_count * 4 > size ||
        (size_t)stride * unique_count > size) {
        return -1;
    }

    uint32_t *rgba = malloc((size_t)width * (size_t)height * 4);
    if (!rgba) {
        return -1;
    }
    SDL_Texture *texture = SDL_CreateTexture(renderer, SDL_PIXELFORMAT_RGBA32,
                                              SDL_TEXTUREACCESS_STREAMING,
                                              width, height);
    if (!texture) {
        free(rgba);
        return -1;
    }
    SDL_SetTextureBlendMode(texture, SDL_BLENDMODE_BLEND);

    SDL_Rect dst = {0, 0, logical_width, logical_height};
    SDL_SetRenderDrawColor(renderer, 0, 0, 0, 255);
    int current = -1;
    int result = 0;
    int row_bytes = (width + 7) / 8;
    psp_perf_region(PSP_PERF_REGION_WALM);
    atomic_store_explicit(&stop_audio, 0, memory_order_relaxed);
    SceUID audio_thread = sceKernelCreateThread("WALM audio", play_audio, 0x18,
                                               16 * 1024, PSP_THREAD_ATTR_USER, NULL);
    int audio_result = audio_thread < 0 ? audio_thread : 0;
    uint64_t start = 0;
    uint64_t deadline = 0;

    for (uint32_t i = 0; i < frame_count; ++i) {
        psp_perf_begin_frame();
        int unique = (int)walm_u16(data + timeline_off + (size_t)i * 2);
        if (unique != current) {
            if (unique < 0 || (uint32_t)unique >= unique_count) {
                result = -1;
                break;
            }
            uint32_t offset = walm_u32(data + offsets_off + (size_t)unique * 4);
            if ((size_t)offset + (size_t)stride > size) {
                result = -1;
                break;
            }
            const unsigned char *mask = data + offset;
            memset(rgba, 0, (size_t)width * (size_t)height * 4);
            for (int y = 0; y < height; ++y) {
                const unsigned char *row = mask + (size_t)y * row_bytes;
                uint32_t *dst_row = rgba + (size_t)y * width;
                for (int byte = 0; byte < row_bytes; ++byte) {
                    unsigned bits = row[byte];
                    if (!bits) {
                        continue;
                    }
                    for (int bit = 0; bit < 8; ++bit) {
                        int x = byte * 8 + bit;
                        if (x < width && (bits & (0x80u >> bit))) {
                            dst_row[x] = 0xffffffffu;
                        }
                    }
                }
            }
            if (SDL_UpdateTexture(texture, NULL, rgba, width * 4) != 0) {
                result = -1;
                break;
            }
            current = unique;
        }

        SDL_SetTextureAlphaMod(texture, data[alpha_off + i]);
        psp_perf_after_update();
        SDL_RenderClear(renderer);
        SDL_RenderCopy(renderer, texture, NULL, &dst);
        if (i == 0) {
            start = (uint64_t)sceKernelGetSystemTimeWide();
            if (audio_thread >= 0) {
                audio_result = sceKernelStartThread(audio_thread, 0, NULL);
            }
        }
        psp_perf_after_draw();
        SDL_RenderPresent(renderer);
        psp_perf_after_present(0, 0);

        deadline += (uint64_t)walm_u16(data + duration_off + (size_t)i * 2) * 1000;
        for (;;) {
            int64_t remaining = (int64_t)deadline -
                (int64_t)((uint64_t)sceKernelGetSystemTimeWide() - start);
            if (remaining <= 0) {
                break;
            }
            sceKernelDelayThread(remaining > 2000 ? 2000u : (unsigned int)remaining);
        }
        if (psp_sdl_quit_requested()) {
            result = 1;
            break;
        }
    }

    if (audio_thread >= 0) {
        if (start && audio_result == 0) {
            if (result != 0) {
                atomic_store_explicit(&stop_audio, 1, memory_order_relaxed);
            }
            audio_result = sceKernelWaitThreadEnd(audio_thread, NULL);
            if (audio_result == 0) {
                audio_result = sceKernelGetThreadExitStatus(audio_thread);
            }
        }
        sceKernelDeleteThread(audio_thread);
    }
    if (audio_result < 0) {
        printf("walm: PSP audio error 0x%08lx\n", (unsigned long)(uint32_t)audio_result);
    } else if (result == 0) {
        printf("walm: PSP audio finished\n");
    }

    SDL_DestroyTexture(texture);
    free(rgba);
    printf("walm: played %lu frames result=%d\n", (unsigned long)frame_count, result);
    fflush(stdout);
    psp_perf_region(PSP_PERF_REGION_BOOT);
    return result;
}
