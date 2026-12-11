#include "game_audio_psp.h"
#include "music_me_psp.h"

#include <pspaudio.h>
#include <pspkernel.h>
#include <psputils.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <vorbis/vorbisfile.h>

/*
 * The mixer runs in its own thread and must never wait on UMD/CSO reads from
 * inside a playback slice.  A voice therefore decodes almost a tenth of a
 * second of PCM in one go and the output queue holds two 2048-frame buffers.
 * Files are opened by the caller (outside the audio lock) so starting a sound
 * never stalls the thread that is currently mixing.
 */
enum {
    SONG, AMBIENT, JINGLE, EFFECT, VOICES = 7,
    FRAMES = 2048,          /* output buffer: ~46 ms at 44.1 kHz */
    VOICE_FRAMES = 8192,    /* decoded lookahead: ~186 ms at 44.1 kHz */
    RATE = 44100
};

typedef struct {
    FILE *wav;
    const uint8_t *cached_pcm;
    PspMusicStream *music;
    OggVorbis_File ogg;
    int vorbis, looping, paused, channels, floating;
    unsigned rate, step, phase;
    int gain;
    long data_start, data_size, bytes_left;
    int16_t samples[VOICE_FRAMES * 2] __attribute__((aligned(4)));
    int position, count;
} Voice;

static Voice voices[VOICES];
static struct {
    uint8_t *pcm;
    int bytes, channels, rate;
} menu_cursor;
static SceUID lock = -1, thread = -1;
static int channel = -1;
static atomic_int running;
static volatile uint32_t audio_outputs;
static volatile uint32_t audio_errors;
static volatile uint32_t audio_overruns;
static volatile uint32_t audio_max_mix_us;
static volatile uint32_t audio_max_wait_us;
static volatile uint32_t audio_me_frames;
static volatile uint32_t audio_me_errors;
static int16_t output[2][FRAMES * 2] __attribute__((aligned(64)));
/* Only the mixer thread uses these two work buffers. */
static int mixed[FRAMES * 2] __attribute__((aligned(16)));
static unsigned char wav_raw[VOICE_FRAMES * 4 * 2] __attribute__((aligned(64)));

static uint64_t audio_now_us(void)
{
    return (uint64_t)sceKernelGetSystemTimeWide();
}

static unsigned read_le(const unsigned char *p, int bytes)
{
    unsigned result = 0;
    for (int i = 0; i < bytes; ++i) result |= (unsigned)p[i] << (8 * i);
    return result;
}

static int active(const Voice *v) { return v->wav || v->cached_pcm || v->vorbis || v->music; }

static void reset(Voice *v)
{
    if (v->vorbis) ov_clear(&v->ogg);
    if (v->wav) fclose(v->wav);
    psp_music_close(v->music);
    memset(v, 0, sizeof(*v));
}

static int open_wav(Voice *v, FILE *file)
{
    unsigned char header[16];
    if (fread(header, 1, 12, file) != 12 || memcmp(header, "RIFF", 4) ||
        memcmp(header + 8, "WAVE", 4)) return -1;
    while (fread(header, 1, 8, file) == 8) {
        unsigned size = read_le(header + 4, 4);
        if (size > 0x7ffffff0u) return -1;
        if (!memcmp(header, "fmt ", 4)) {
            if (size < 16 || fread(header, 1, 16, file) != 16) return -1;
            int format = read_le(header, 2);
            int bits = read_le(header + 14, 2);
            v->channels = read_le(header + 2, 2);
            v->rate = read_le(header + 4, 4);
            v->floating = format == 3 && bits == 32;
            if ((!v->floating && (format != 1 || bits != 16)) ||
                v->channels < 1 || v->channels > 2 || !v->rate || v->rate > 192000) return -1;
            size -= 16;
        } else if (!memcmp(header, "data", 4)) {
            if (!v->rate || size < (unsigned)(v->channels * (v->floating ? 4 : 2))) return -1;
            v->data_start = ftell(file);
            if (v->data_start < 0) return -1;
            v->data_size = v->bytes_left = size;
            v->wav = file;
            return 0;
        }
        if (fseek(file, (long)(size + (size & 1)), SEEK_CUR)) return -1;
    }
    return -1;
}

static int refill(Voice *v)
{
    if (v->cached_pcm) {
        int frame_bytes = 2 * v->channels;
        int frames = v->bytes_left / frame_bytes;
        if (frames > VOICE_FRAMES) frames = VOICE_FRAMES;
        int bytes = frames * frame_bytes;
        memcpy(v->samples, v->cached_pcm + v->data_size - v->bytes_left, bytes);
        v->bytes_left -= bytes;
        return frames;
    }
    if (v->music) {
        int frames = psp_music_read(v->music, v->samples, v->looping);
        if (frames < 0) {
            audio_me_errors++;
            return 0;
        }
        audio_me_frames += frames;
        return frames;
    }
    for (int attempt = 0; attempt < 2; ++attempt) {
        if (v->vorbis) {
            int stream;
            long bytes = ov_read(&v->ogg, (char *)v->samples, sizeof(v->samples), 0, 2, 1, &stream);
            if (bytes > 0) return bytes / (2 * v->channels);
            if (bytes < 0 || !v->looping || ov_pcm_seek(&v->ogg, 0)) return 0;
        } else {
            int sample_bytes = v->floating ? 4 : 2;
            int frame_bytes = sample_bytes * v->channels;
            int frames = v->bytes_left / frame_bytes;
            if (frames > VOICE_FRAMES) frames = VOICE_FRAMES;
            if (frames > 0) {
                int chunk_frames = (int)(sizeof(wav_raw) / frame_bytes);
                int got = 0;
                while (got < frames) {
                    int want = frames - got;
                    if (want > chunk_frames) want = chunk_frames;
                    int n = fread(wav_raw, frame_bytes, want, v->wav);
                    if (!n) break;
                    int samples = n * v->channels;
                    for (int i = 0; i < samples; ++i) {
                        if (v->floating) {
                            float sample;
                            uint32_t bits = read_le(wav_raw + i * 4, 4);
                            memcpy(&sample, &bits, sizeof(sample));
                            v->samples[got * v->channels + i] = sample > 1 ? 32767 :
                                sample < -1 ? -32768 :
                                sample == sample ? (int16_t)(sample * 32767) : 0;
                        } else {
                            v->samples[got * v->channels + i] = (int16_t)read_le(wav_raw + i * 2, 2);
                        }
                    }
                    got += n;
                    v->bytes_left -= n * frame_bytes;
                }
                if (got) return got;
            }
            if (!v->looping || fseek(v->wav, v->data_start, SEEK_SET)) return 0;
            v->bytes_left = v->data_size;
        }
    }
    return 0;
}

static void mix(Voice *v, int *buffer)
{
    if (!active(v) || v->paused) return;
    for (int i = 0; i < FRAMES; ++i) {
        while (v->position >= v->count) {
            v->position -= v->count;
            v->count = refill(v);
            if (!v->count) {
                reset(v);
                return;
            }
        }
        const int16_t *sample = v->samples + v->position * v->channels;
        buffer[2*i] += sample[0] * v->gain / 256;
        buffer[2*i+1] += sample[v->channels - 1] * v->gain / 256;
        v->phase += v->step;
        v->position += v->phase >> 16;
        v->phase &= 0xffff;
    }
}

/* Process two stereo frames at a time. Truncate each scaled sample before
 * adding it, matching C's signed division even for negative samples.
 * The sum of at most VOICES int16 samples fits exactly in a VFPU float. */
static void mix_stereo_vfpu(const int16_t *src, int *dst, int frames, int gain)
{
    const float scale = gain / 256.0f;
    __asm__ volatile("mtv %0, S010" :: "r"(scale));
    for (int i = 0; i < frames * 2; i += 4) {
        __asm__ volatile(
            "lv.s S000, 0(%0)\n"
            "lv.s S001, 4(%0)\n"
            "lv.q C020, 0(%1)\n"
            "vs2i.p C000, C000\n"
            "vi2f.q C000, C000, 16\n"
            "vscl.q C000, C000, S010\n"
            "vf2iz.q C000, C000, 0\n"
            "vi2f.q C000, C000, 0\n"
            "vi2f.q C020, C020, 0\n"
            "vadd.q C020, C020, C000\n"
            "vf2iz.q C020, C020, 0\n"
            "sv.q C020, 0(%1)\n"
            :: "r"(src + i), "r"(dst + i) : "memory");
    }
}

static void mix_voice(Voice *v, int *buffer)
{
    if (!active(v) || v->paused) return;
    if (v->channels != 2 || v->step != 65536) {
        mix(v, buffer);
        return;
    }
    // At unit step every output consumes one input frame and phase is unchanged.
    for (int i = 0; i < FRAMES;) {
        while (v->position >= v->count) {
            v->position -= v->count;
            v->count = refill(v);
            if (!v->count) {
                reset(v);
                return;
            }
        }
        int frames = v->count - v->position;
        if (frames > FRAMES - i) frames = FRAMES - i;
        if (!(i & 1) && frames >= 2) {
            frames &= ~1;
            mix_stereo_vfpu(v->samples + 2 * v->position, buffer + 2 * i, frames, v->gain);
        } else {
            const int16_t *sample = v->samples + 2 * v->position;
            buffer[2*i] += sample[0] * v->gain / 256;
            buffer[2*i+1] += sample[1] * v->gain / 256;
            frames = 1;
        }
        i += frames;
        v->position += frames;
    }
}

static int audio_thread(SceSize args, void *arg)
{
    (void)args;
    (void)arg;
    int buffer = 0;
    while (atomic_load(&running)) {
        memset(mixed, 0, sizeof(mixed));
        uint64_t wait_started = audio_now_us();
        sceKernelWaitSema(lock, 1, NULL);
        uint32_t wait_us = (uint32_t)(audio_now_us() - wait_started);
        uint64_t mix_started = audio_now_us();
        for (int i = 0; i < VOICES; ++i) mix_voice(&voices[i], mixed);
        sceKernelSignalSema(lock, 1);
        for (int i = 0; i < FRAMES * 2; ++i) {
            int sample = mixed[i];
            output[buffer][i] = sample > 32767 ? 32767 : sample < -32768 ? -32768 : sample;
        }
        sceKernelDcacheWritebackRange(output[buffer], sizeof(output[buffer]));
        // The output budget covers the completed PCM buffer, including packing.
        uint32_t mix_us = (uint32_t)(audio_now_us() - mix_started);
        audio_outputs++;
        if (wait_us > audio_max_wait_us) audio_max_wait_us = wait_us;
        if (mix_us > audio_max_mix_us) audio_max_mix_us = mix_us;
        if (mix_us > 46000u) audio_overruns++;
        if (sceAudioOutputBlocking(channel, PSP_AUDIO_VOLUME_MAX, output[buffer]) < 0) {
            audio_errors++;
            sceKernelDelayThread(10000);
        }
        buffer ^= 1;
    }
    return 0;
}

int psp_game_audio_open(void)
{
    if (thread >= 0) return 0;
    lock = sceKernelCreateSema("OneShot audio", 0, 1, 1, NULL);
    if (lock >= 0) channel = sceAudioChReserve(PSP_AUDIO_NEXT_CHANNEL, FRAMES, PSP_AUDIO_FORMAT_STEREO);
    if (channel >= 0)
        /* Above the game/render thread so heavy scenes cannot starve playback. */
        thread = sceKernelCreateThread("OneShot mixer", audio_thread, 0x10, 80 * 1024,
            PSP_THREAD_ATTR_USER | PSP_THREAD_ATTR_VFPU, NULL);
    if (thread >= 0) {
        atomic_store(&running, 1);
        if (sceKernelStartThread(thread, 0, NULL) >= 0) return 0;
        sceKernelDeleteThread(thread);
    }
    if (channel >= 0) sceAudioChRelease(channel);
    if (lock >= 0) sceKernelDeleteSema(lock);
    thread = channel = lock = -1;
    return -1;
}

static unsigned voice_step(const Voice *v, float pitch)
{
    if (pitch <= 0) pitch = 1;
    if (pitch > 4) pitch = 4;
    unsigned step = (unsigned)(v->rate * pitch * (65536.0f / RATE));
    return step ? step : 1;
}

static int fixed_gain(float gain)
{
    if (gain < 0) return 0;
    if (gain > 1) return 256;
    return (int)(256 * gain);
}

/* Opens a stream without touching the mixer state; the caller swaps it in. */
static int open_voice(Voice *v, const char *path, int wav, int *duration)
{
    memset(v, 0, sizeof(*v));
    FILE *file = fopen(path, "rb");
    if (!file) return -1;
    if (wav) {
        if (open_wav(v, file) < 0) {
            fclose(file);
            return -1;
        }
        if (duration) *duration = (int)((int64_t)v->data_size * 1000 /
            (v->channels * (v->floating ? 4 : 2) * v->rate));
        return 0;
    }
    if (ov_open(file, &v->ogg, NULL, 0) < 0) {
        fclose(file);
        return -1;
    }
    v->vorbis = 1;
    vorbis_info *info = ov_info(&v->ogg, -1);
    if (!info || info->channels < 1 || info->channels > 2 || info->rate <= 0 || info->rate > 192000) {
        reset(v);
        return -1;
    }
    v->channels = info->channels;
    v->rate = info->rate;
    return 0;
}

void psp_game_audio_preload_menu_cursor(const char *path)
{
    if (menu_cursor.pcm) return;
    Voice source;
    if (open_voice(&source, path, 1, NULL) < 0) return;
    if (!source.floating && source.data_size <= 512 * 1024) {
        uint8_t *pcm = malloc(source.data_size);
        if (pcm && fread(pcm, source.data_size, 1, source.wav) == 1) {
            menu_cursor.pcm = pcm;
            menu_cursor.bytes = source.data_size;
            menu_cursor.channels = source.channels;
            menu_cursor.rate = source.rate;
        } else {
            free(pcm);
        }
    }
    reset(&source);
}

int psp_game_audio_play(int slot, const char *path, const char *music_me,
                        float gain, float pitch, int looping, int wav, int *duration)
{
    if (slot < SONG || slot > EFFECT || psp_game_audio_open() < 0) return -1;
    if (slot == EFFECT) {
        /* Pick a free effect byte now; the audio thread may finish one meanwhile. */
        int chosen = -1;
        sceKernelWaitSema(lock, 1, NULL);
        for (int i = EFFECT; i < VOICES; ++i) {
            if (!active(&voices[i])) {
                chosen = i;
                break;
            }
        }
        sceKernelSignalSema(lock, 1);
        if (chosen < 0) return 0;
        slot = chosen;
    }

    Voice opened = {0};
    if (slot == SONG && !wav) {
        sceKernelWaitSema(lock, 1, NULL);
        opened.music = psp_music_open(music_me);
        sceKernelSignalSema(lock, 1);
    }
    if (opened.music) {
        opened.channels = 2;
        opened.rate = RATE;
        printf("audio: Media Engine %s\n", music_me);
    } else if (slot >= EFFECT && wav && !looping && menu_cursor.pcm &&
               strcmp(strrchr(path, '/') ? strrchr(path, '/') + 1 : path, "menu_cursor.wav") == 0) {
        opened.cached_pcm = menu_cursor.pcm;
        opened.channels = menu_cursor.channels;
        opened.rate = menu_cursor.rate;
        opened.data_size = opened.bytes_left = menu_cursor.bytes;
    } else if (open_voice(&opened, path, wav, duration) < 0) {
        return -1;
    }
    int result = wav ? opened.data_size : 1;
    opened.gain = fixed_gain(gain);
    opened.step = voice_step(&opened, pitch);
    opened.looping = looping;

    sceKernelWaitSema(lock, 1, NULL);
    reset(&voices[slot]);
    voices[slot] = opened;
    sceKernelSignalSema(lock, 1);
    return result;
}

int psp_game_audio_control(int slot, int command, float value)
{
    if (lock < 0 || slot < SONG || slot > EFFECT) return 0;
    sceKernelWaitSema(lock, 1, NULL);
    Voice *v = &voices[slot];
    int state = active(v) ? (v->paused ? 2 : 1) : 0;
    switch (command) {
    case 1:
        for (int i = slot; i < (slot == EFFECT ? VOICES : slot + 1); ++i) reset(&voices[i]);
        break;
    case 2: v->gain = fixed_gain(value); break;
    case 3: v->step = voice_step(v, value); break;
    case 4: v->paused = value != 0; break;
    }
    sceKernelSignalSema(lock, 1);
    return state;
}

void psp_game_audio_close(void)
{
    if (thread >= 0) {
        atomic_store(&running, 0);
        sceKernelWaitThreadEnd(thread, NULL);
        for (int i = 0; i < VOICES; ++i) reset(&voices[i]);
        psp_music_shutdown();
        sceKernelDeleteThread(thread);
        sceAudioChRelease(channel);
        sceKernelDeleteSema(lock);
        thread = channel = lock = -1;
    }
    free(menu_cursor.pcm);
    menu_cursor.pcm = NULL;
}

void psp_game_audio_stats(PspAudioStats *out)
{
    if (!out) {
        return;
    }
    out->outputs = audio_outputs;
    out->errors = audio_errors;
    out->overruns = audio_overruns;
    out->max_mix_us = audio_max_mix_us;
    out->max_wait_us = audio_max_wait_us;
    out->me_frames = audio_me_frames;
    out->me_errors = audio_me_errors;
}
