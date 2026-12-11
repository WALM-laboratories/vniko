#include "psp_perf.h"

#include <gc.h>
#include <pspctrl.h>
#include <pspdisplay.h>
#include <pspkernel.h>
#include <psppower.h>
#include <pspsysmem.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "game_audio_psp.h"
#include "psp_render.h"
#include "psp_trace.h"

#ifndef PSP_BUILD_ID
#define PSP_BUILD_ID "unknown"
#endif
#ifndef PSP_ARK_EXTRA_RAM
#define PSP_ARK_EXTRA_RAM "unknown"
#endif
#ifndef PSP_REQUESTED_CPU_MHZ
#define PSP_REQUESTED_CPU_MHZ 333
#endif
#ifndef PSP_REQUESTED_BUS_MHZ
#define PSP_REQUESTED_BUS_MHZ 166
#endif

#if PSP_PERF

enum {
    PERF_RING = 8192,
    PERF_HIST_BINS = 1001,
    PERF_HIST_BUCKET_US = 50,
    PERF_OVERLAY_SEGMENTS = 120
};

typedef struct {
    uint32_t interval_us;
    uint32_t update_us;
    uint32_t draw_us;
    uint32_t sync_us;
    uint32_t vblank_us;
    uint32_t readback_us;
    uint32_t trim_us;
    uint32_t limiter_us;
} PerfSample;

static PerfSample ring[PERF_RING];
static uint16_t histogram[PERF_HIST_BINS];
static int initialized;
static int capture_active;
static int overlay_enabled;
static int current_region;
static int current_map_id;
static int current_windowed;
static int have_last_present;
static int overlay_frame;
static uint32_t sample_count;
static uint32_t capture_frames;
static uint32_t capture_serial;
static uint32_t trace_serial;
static uint32_t desktop_cache_rebuilds;
static uint32_t title_frame_reuses;
static uint32_t consumed_buttons;
static uint32_t previous_buttons;
static uint32_t vblank_period_us = 16683;
static char save_dir[128] = "ms0:/PSP/SAVEDATA/OSHT00001";

static uint64_t update_started_us;
static uint64_t update_finished_us;
static uint64_t draw_finished_us;
static uint64_t limiter_us;
static uint64_t trim_us;
static uint64_t last_present_us;
static uint64_t last_present_end_us;
static uint64_t capture_started_us;
static uint32_t mem_min_total_free;
static uint32_t mem_min_max_free;
static uint64_t gc_total_at_start_ms;
static uint64_t gc_max_frame_us;
static uint64_t gc_last_total_ms;
static size_t alloc_at_frame_start;
static size_t alloc_after_update;
static size_t alloc_after_draw;
static size_t alloc_update_peak;
static size_t alloc_draw_peak;
static size_t alloc_post_draw_peak;
static size_t gc_occupied_peak;

static PspRenderStats stats_at_start;
static PspAudioStats audio_at_start;
static uint32_t gc_at_start;

static const char *const scene_labels[] = {
    "auto", "twm", "map2", "map3", "map63", "map91", "map188", "map200"
};
static int scene_label_index;

static uint64_t perf_now_us(void)
{
    return (uint64_t)sceKernelGetSystemTimeWide();
}

static const char *region_name(void)
{
    switch (current_region) {
    case PSP_PERF_REGION_TWM: return "twm";
    case PSP_PERF_REGION_BOOT: return "boot";
    case PSP_PERF_REGION_WALM: return "walm";
    case PSP_PERF_REGION_RESTART: return "restart";
    default: return "";
    }
}

static const char *scene_name(void)
{
    if (scene_label_index > 0) {
        return scene_labels[scene_label_index];
    }
    return NULL;
}

static const char *mode_name(void)
{
    if (current_region != PSP_PERF_REGION_GAME) {
        return region_name();
    }
    if (current_windowed) {
        return "windowed";
    }
    return "fullscreen";
}

static void sanitized_scene(char *out, size_t size)
{
    const char *label = scene_name();
    char generated[32];
    if (!label) {
        if (current_region != PSP_PERF_REGION_GAME) {
            label = region_name();
        } else if (current_map_id > 0) {
            snprintf(generated, sizeof(generated), "map%d", current_map_id);
            label = generated;
        } else {
            label = "title";
        }
    }
    size_t j = 0;
    for (size_t i = 0; label[i] && j + 1 < size; ++i) {
        char c = label[i];
        if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
            (c >= '0' && c <= '9') || c == '-' || c == '_') {
            out[j++] = c;
        }
    }
    out[j] = 0;
}

static void record_histogram(uint32_t us)
{
    uint32_t bin = us / PERF_HIST_BUCKET_US;
    if (bin >= PERF_HIST_BINS - 1) {
        bin = PERF_HIST_BINS - 1;
    }
    if (histogram[bin] < 0xffff) {
        histogram[bin]++;
    }
}

static void measure_vblank(void)
{
    if (!initialized) {
        return;
    }
    uint64_t started = perf_now_us();
    for (int i = 0; i < 60; ++i) {
        sceDisplayWaitVblankStart();
    }
    uint64_t elapsed = perf_now_us() - started;
    if (elapsed > 0) {
        vblank_period_us = (uint32_t)(elapsed / 60);
    }
    printf("perf: vblank period estimate=%u us\n", (unsigned)vblank_period_us);
    fflush(stdout);
}

static void start_capture(void)
{
    capture_active = 1;
    sample_count = 0;
    capture_frames = 0;
    desktop_cache_rebuilds = 0;
    title_frame_reuses = 0;
    memset(histogram, 0, sizeof(histogram));
    capture_started_us = perf_now_us();
    last_present_us = 0;
    last_present_end_us = 0;
    have_last_present = 0;
    gc_max_frame_us = 0;
    gc_at_start = (uint32_t)GC_get_gc_no();
    mem_min_total_free = (uint32_t)sceKernelTotalFreeMemSize();
    mem_min_max_free = (uint32_t)sceKernelMaxFreeMemSize();
    gc_total_at_start_ms = (uint64_t)GC_get_full_gc_total_time();
    gc_last_total_ms = gc_total_at_start_ms;
    alloc_at_frame_start = alloc_after_update = alloc_after_draw = GC_get_total_bytes();
    alloc_update_peak = alloc_draw_peak = alloc_post_draw_peak = 0;
    gc_occupied_peak = 0;
    psp_render_texture_peaks_reset();
    psp_render_stats_snapshot(&stats_at_start);
    psp_game_audio_stats(&audio_at_start);
    printf("perf: capture start scene=%s mode=%s\n", scene_name() ? scene_name() : "auto",
           mode_name());
    fflush(stdout);
}

static void stop_capture(void);

void psp_perf_trace_capture(int start)
{
    if (start && initialized && !capture_active) {
        start_capture();
        psp_trace_start();
    } else if (!start && psp_trace_active()) {
        stop_capture();
    }
}

static void flush_trace(void)
{
    char scene[32], path[192];
    sanitized_scene(scene, sizeof(scene));
    snprintf(path, sizeof(path), "%s/trace-%03u-%s.json", save_dir,
             (unsigned)trace_serial++, scene);
    FILE *file = fopen(path, "w");
    int result = psp_trace_stop(file);
    if (file && fclose(file) != 0) {
        result = -1;
    }
    printf("perf: %s %s\n", result == 0 ? "wrote" : "could not write", path);
}

static void cycle_scene(void)
{
    scene_label_index = (scene_label_index + 1) %
        (int)(sizeof(scene_labels) / sizeof(scene_labels[0]));
    printf("perf: scene label=%s\n", scene_labels[scene_label_index]);
    fflush(stdout);
}

static void poll_controls(void)
{
    SceCtrlData pad;
    memset(&pad, 0, sizeof(pad));
    sceCtrlPeekBufferPositive(&pad, 1);
    uint32_t buttons = pad.Buttons;
    uint32_t pressed = buttons & ~previous_buttons;
    previous_buttons = buttons;
    consumed_buttons = 0;
    const uint32_t trace_chord = PSP_CTRL_START | PSP_CTRL_LTRIGGER | PSP_CTRL_RTRIGGER;
    if ((buttons & trace_chord) == trace_chord) {
        consumed_buttons = trace_chord;
        if (pressed & PSP_CTRL_START) {
            psp_perf_trace_capture(!psp_trace_active());
        }
        return;
    }
    if ((pressed & PSP_CTRL_SELECT) &&
        (buttons & (PSP_CTRL_LTRIGGER | PSP_CTRL_RTRIGGER))) {
        consumed_buttons = PSP_CTRL_SELECT | PSP_CTRL_LTRIGGER | PSP_CTRL_RTRIGGER;
        if ((buttons & PSP_CTRL_LTRIGGER) && (buttons & PSP_CTRL_RTRIGGER)) {
            overlay_enabled = !overlay_enabled;
            printf("perf: overlay=%d\n", overlay_enabled);
        } else if (buttons & PSP_CTRL_LTRIGGER) {
            if (!capture_active) {
                cycle_scene();
            }
        } else if (buttons & PSP_CTRL_RTRIGGER) {
            if (capture_active) {
                stop_capture();
            } else {
                start_capture();
            }
        }
        fflush(stdout);
    }
}

int psp_perf_enabled(void)
{
    return 1;
}

void psp_perf_desktop_cache_rebuilt(void)
{
    if (capture_active)
        desktop_cache_rebuilds++;
}

void psp_perf_title_frame_reused(void)
{
    if (capture_active)
        title_frame_reuses++;
}

void psp_perf_init(void)
{
    if (initialized) {
        return;
    }
    memset(&ring, 0, sizeof(ring));
    memset(&histogram, 0, sizeof(histogram));
    memset(&stats_at_start, 0, sizeof(stats_at_start));
    memset(&audio_at_start, 0, sizeof(audio_at_start));
    scene_label_index = 0;
    current_region = PSP_PERF_REGION_GAME;
    capture_active = 0;
    overlay_enabled = 0;
    initialized = 1;
    sceCtrlSetSamplingCycle(0);
    sceCtrlSetSamplingMode(PSP_CTRL_MODE_ANALOG);
    GC_start_performance_measurement();
    measure_vblank();
    printf("perf: initialized build=%s cpu=%d bus=%d requested=%d/%d ark=%s\n",
           PSP_BUILD_ID, scePowerGetCpuClockFrequency(), scePowerGetBusClockFrequency(),
           PSP_REQUESTED_CPU_MHZ, PSP_REQUESTED_BUS_MHZ, PSP_ARK_EXTRA_RAM);
    fflush(stdout);
}

void psp_perf_shutdown(void)
{
    if (!initialized) {
        return;
    }
    if (capture_active) {
        stop_capture();
    }
}

void psp_perf_set_save_dir(const char *path)
{
    if (!path) {
        return;
    }
    snprintf(save_dir, sizeof(save_dir), "%s", path);
}

void psp_perf_region(int region)
{
    current_region = region;
}

void psp_perf_scene(const char *name)
{
    if (capture_active) {
        stop_capture();
    }
    if (!name) {
        scene_label_index = 0;
        return;
    }
    for (int i = 0; i < (int)(sizeof(scene_labels) / sizeof(scene_labels[0])); ++i) {
        if (strcmp(scene_labels[i], name) == 0) {
            scene_label_index = i;
            printf("perf: scene label=%s\n", scene_labels[i]);
            fflush(stdout);
            return;
        }
    }
    printf("perf: unknown scene label=%s\n", name);
    fflush(stdout);
}

uint32_t psp_perf_consumed_buttons(void)
{
    return consumed_buttons;
}

void psp_perf_begin_frame(void)
{
    if (!initialized) {
        return;
    }
    uint64_t now = perf_now_us();
    if (have_last_present) {
        uint64_t tail = now > last_present_end_us ? now - last_present_end_us : 0;
        trim_us = tail > limiter_us ? tail - limiter_us : 0;
    } else {
        trim_us = 0;
    }
    update_started_us = now;
    update_finished_us = now;
    draw_finished_us = now;
    limiter_us = 0;
    overlay_frame = 0;
    poll_controls();
    psp_render_timings_reset();
}

void psp_perf_after_update(void)
{
    if (!initialized) {
        return;
    }
    update_finished_us = perf_now_us();
    psp_trace_span(update_started_us, update_finished_us, "Update");
    if (capture_active) {
        alloc_after_update = GC_get_total_bytes();
        size_t allocated = alloc_after_update - alloc_at_frame_start;
        if (allocated > alloc_update_peak)
            alloc_update_peak = allocated;
    }
}

static void draw_overlay(void)
{
    if (!overlay_enabled || !psp_render_current_is_screen() || sample_count == 0) {
        return;
    }
    int count = sample_count < PERF_OVERLAY_SEGMENTS ? (int)sample_count : PERF_OVERLAY_SEGMENTS;
    psp_render_fill(0, 0, PSP_RENDER_SCREEN_WIDTH, 6, 0xff000000, 0);
    int first = (int)sample_count - count;
    for (int i = 0; i < count; ++i) {
        const PerfSample *sample = &ring[(first + i) % PERF_RING];
        uint32_t color = sample->interval_us <= vblank_period_us + vblank_period_us / 20
            ? 0xff00c000u
            : sample->interval_us <= vblank_period_us * 2
                ? 0xff00c0ffu
                : 0xff2020ffu;
        int x = i * PSP_RENDER_SCREEN_WIDTH / PERF_OVERLAY_SEGMENTS;
        int w = (i + 1) * PSP_RENDER_SCREEN_WIDTH / PERF_OVERLAY_SEGMENTS - x;
        psp_render_fill(x, 0, w > 0 ? w : 1, 6, color, 0);
    }
    overlay_frame = 1;
}

void psp_perf_after_draw(void)
{
    if (!initialized) {
        return;
    }
    draw_finished_us = perf_now_us();
    psp_trace_span(update_finished_us, draw_finished_us, "Draw");
    if (capture_active) {
        alloc_after_draw = GC_get_total_bytes();
        size_t allocated = alloc_after_draw - alloc_after_update;
        if (allocated > alloc_draw_peak)
            alloc_draw_peak = allocated;
    }
    draw_overlay();
}

void psp_perf_after_present(int map_id, int windowed)
{
    if (!initialized) {
        return;
    }
    current_map_id = map_id;
    current_windowed = windowed;
    uint64_t now = perf_now_us();
    uint64_t interval = have_last_present && now > last_present_us ? now - last_present_us : 0;
    if (interval > 0) {
        psp_trace_frame(last_present_us, now, map_id, windowed);
    }

    if (capture_active && capture_frames % 60u == 0u) {
        uint32_t total_free = (uint32_t)sceKernelTotalFreeMemSize();
        uint32_t max_free = (uint32_t)sceKernelMaxFreeMemSize();
        if (total_free < mem_min_total_free) mem_min_total_free = total_free;
        if (max_free < mem_min_max_free) mem_min_max_free = max_free;
    }

    if (capture_active) {
        size_t total = GC_get_total_bytes();
        size_t allocated = total - alloc_after_draw;
        if (allocated > alloc_post_draw_peak)
            alloc_post_draw_peak = allocated;
        alloc_at_frame_start = alloc_after_update = alloc_after_draw = total;
        size_t heap = GC_get_heap_size(), free = GC_get_free_bytes();
        size_t occupied = heap > free ? heap - free : 0;
        if (occupied > gc_occupied_peak)
            gc_occupied_peak = occupied;
        uint64_t total_gc = (uint64_t)GC_get_full_gc_total_time();
        if (total_gc > gc_last_total_ms) {
            uint64_t delta_us = (total_gc - gc_last_total_ms) * 1000u;
            if (delta_us > gc_max_frame_us) {
                gc_max_frame_us = delta_us;
            }
        }
        gc_last_total_ms = total_gc;
    }

    if (capture_active && have_last_present && !overlay_frame &&
        interval > 0 && interval < 5000000u) {
        capture_frames++;
        record_histogram((uint32_t)interval);
    }
    if (capture_active && have_last_present && !overlay_frame &&
        sample_count < PERF_RING && interval > 0 && interval < 5000000u) {
        uint32_t index = sample_count % PERF_RING;
        PspRenderTimings timings;
        psp_render_timings_snapshot(&timings);
        PerfSample *sample = &ring[index];
        sample->interval_us = (uint32_t)interval;
        sample->update_us = (uint32_t)(update_finished_us > update_started_us
            ? update_finished_us - update_started_us : 0);
        sample->draw_us = (uint32_t)(draw_finished_us > update_finished_us
            ? draw_finished_us - update_finished_us : 0);
        sample->sync_us = (uint32_t)(timings.sync_us > 0xffffffffu ? 0xffffffffu : timings.sync_us);
        sample->vblank_us = (uint32_t)(timings.vblank_us > 0xffffffffu ? 0xffffffffu : timings.vblank_us);
        sample->readback_us = (uint32_t)(timings.readback_us > 0xffffffffu ? 0xffffffffu : timings.readback_us);
        sample->trim_us = (uint32_t)(trim_us > 0xffffffffu ? 0xffffffffu : trim_us);
        sample->limiter_us = (uint32_t)(limiter_us > 0xffffffffu ? 0xffffffffu : limiter_us);
        sample_count++;
    }

    last_present_us = now;
    last_present_end_us = now;
    have_last_present = 1;
    if (!capture_active) {
        sample_count = 0;
    }
}

void psp_perf_limiter(uint64_t elapsed_us)
{
    limiter_us += elapsed_us;
}

static void write_u64(FILE *file, const char *key, uint64_t value)
{
    fprintf(file, "# %s=%llu\n", key, (unsigned long long)value);
}

void psp_perf_flush(void)
{
    if (!initialized || sample_count == 0) {
        return;
    }
    char scene[32];
    sanitized_scene(scene, sizeof(scene));
    char path[192];
    snprintf(path, sizeof(path), "%s/perf-%03u-%s.csv", save_dir,
             (unsigned)capture_serial++, scene);
    FILE *file = fopen(path, "w");
    if (!file) {
        printf("perf: could not write %s\n", path);
        fflush(stdout);
        return;
    }

    PspRenderStats stats_end;
    PspAudioStats audio_end;
    psp_render_stats_snapshot(&stats_end);
    psp_game_audio_stats(&audio_end);
    uint64_t capture_end = perf_now_us();

    fprintf(file, "# oneshot-psp-perf\n");
    fprintf(file, "# version=1\n");
    fprintf(file, "# build=%s\n", PSP_BUILD_ID);
    fprintf(file, "# requested_cpu_mhz=%d\n", PSP_REQUESTED_CPU_MHZ);
    fprintf(file, "# requested_bus_mhz=%d\n", PSP_REQUESTED_BUS_MHZ);
    fprintf(file, "# requested_pll=%d/%d/%d\n", PSP_REQUESTED_CPU_MHZ,
            PSP_REQUESTED_CPU_MHZ, PSP_REQUESTED_BUS_MHZ);
    fprintf(file, "# actual_cpu_mhz=%d\n", scePowerGetCpuClockFrequency());
    fprintf(file, "# actual_bus_mhz=%d\n", scePowerGetBusClockFrequency());
    fprintf(file, "# ark_extra_ram=%s\n", PSP_ARK_EXTRA_RAM);
    fprintf(file, "# scene=%s\n", scene_name() ? scene_name() : scene);
    fprintf(file, "# mode=%s\n", mode_name());
    fprintf(file, "# map_id=%d\n", current_map_id);
    fprintf(file, "# windowed=%d\n", current_windowed);
    fprintf(file, "# vblank_period_us=%u\n", (unsigned)vblank_period_us);
    fprintf(file, "# frames=%u\n", (unsigned)capture_frames);
    fprintf(file, "# samples=%u\n", (unsigned)sample_count);
    fprintf(file, "# capture_seconds=%.3f\n",
            (double)(capture_end - capture_started_us) / 1000000.0);
    fprintf(file, "# kernel_total_free=%u\n", (unsigned)sceKernelTotalFreeMemSize());
    fprintf(file, "# kernel_max_free=%u\n", (unsigned)sceKernelMaxFreeMemSize());
    fprintf(file, "# kernel_min_total_free=%u\n", (unsigned)mem_min_total_free);
    fprintf(file, "# kernel_min_max_free=%u\n", (unsigned)mem_min_max_free);
    fprintf(file, "# gc_heap=%llu\n", (unsigned long long)GC_get_heap_size());
    fprintf(file, "# gc_free=%llu\n", (unsigned long long)GC_get_free_bytes());
    fprintf(file, "# gc_collections=%u\n", (unsigned)((uint32_t)GC_get_gc_no() - gc_at_start));
    fprintf(file, "# gc_total_ms=%llu\n",
            (unsigned long long)((uint64_t)GC_get_full_gc_total_time() - gc_total_at_start_ms));
    fprintf(file, "# gc_max_ms=%.3f\n", (double)gc_max_frame_us / 1000.0);
    write_u64(file, "gc_alloc_update_peak", alloc_update_peak);
    write_u64(file, "gc_alloc_draw_peak", alloc_draw_peak);
    write_u64(file, "gc_alloc_post_draw_peak", alloc_post_draw_peak);
    write_u64(file, "gc_occupied_sample_peak", gc_occupied_peak);

#define PERF_DELTA(field) ((stats_end.field) >= (stats_at_start.field) \
    ? (stats_end.field) - (stats_at_start.field) : 0)
    write_u64(file, "stat.draw_calls", PERF_DELTA(draw_calls));
    write_u64(file, "stat.quads", PERF_DELTA(quads));
    write_u64(file, "stat.vertices", PERF_DELTA(vertices));
    write_u64(file, "stat.vertex_bytes", PERF_DELTA(vertex_bytes));
    write_u64(file, "stat.batch_flushes", PERF_DELTA(batch_flushes));
    write_u64(file, "stat.texture_binds", PERF_DELTA(texture_binds));
    write_u64(file, "stat.target_switches", PERF_DELTA(target_switches));
    write_u64(file, "stat.list_syncs", PERF_DELTA(list_syncs));
    write_u64(file, "stat.readbacks", PERF_DELTA(readbacks));
    write_u64(file, "stat.upload_bytes", PERF_DELTA(upload_bytes));
    write_u64(file, "stat.texture_bytes", stats_end.texture_bytes);
    write_u64(file, "stat.texture_bytes_high", stats_end.texture_bytes_high);
    write_u64(file, "stat.shade_source_bytes", stats_end.shade_source_bytes);
    write_u64(file, "stat.shade_source_bytes_high", stats_end.shade_source_bytes_high);
    write_u64(file, "stat.shade_scratch_bytes", stats_end.shade_scratch_bytes);
    write_u64(file, "stat.shade_scratch_bytes_high", stats_end.shade_scratch_bytes_high);
    write_u64(file, "stat.upload_staging_bytes_high", stats_end.upload_staging_bytes_high);
    write_u64(file, "stat.texture_resident_bytes_high", stats_end.texture_resident_bytes_high);
    write_u64(file, "stat.texture_ram_bytes_high", stats_end.texture_ram_bytes_high);
    write_u64(file, "stat.edram_used", stats_end.edram_used);
    write_u64(file, "stat.edram_free", stats_end.edram_free);
    write_u64(file, "stat.edram_high", stats_end.edram_high);
    write_u64(file, "stat.present_syncs", PERF_DELTA(present_syncs));
    write_u64(file, "stat.readback_syncs", PERF_DELTA(readback_syncs));
    write_u64(file, "stat.other_syncs", PERF_DELTA(list_syncs) -
              PERF_DELTA(present_syncs) - PERF_DELTA(readback_syncs));
    write_u64(file, "stat.desktop_cache_rebuilds", desktop_cache_rebuilds);
    write_u64(file, "stat.title_frame_reuses", title_frame_reuses);
#undef PERF_DELTA

    fprintf(file, "# audio_outputs=%u\n", (unsigned)(audio_end.outputs - audio_at_start.outputs));
    fprintf(file, "# audio_errors=%u\n", (unsigned)(audio_end.errors - audio_at_start.errors));
    fprintf(file, "# audio_overruns=%u\n", (unsigned)(audio_end.overruns - audio_at_start.overruns));
    fprintf(file, "# audio_max_mix_us=%u\n", (unsigned)audio_end.max_mix_us);
    fprintf(file, "# audio_max_wait_us=%u\n", (unsigned)audio_end.max_wait_us);
    fprintf(file, "# audio_me_frames=%u\n", (unsigned)(audio_end.me_frames - audio_at_start.me_frames));
    fprintf(file, "# audio_me_errors=%u\n", (unsigned)(audio_end.me_errors - audio_at_start.me_errors));
    for (int bin = 0; bin < PERF_HIST_BINS; ++bin) {
        if (histogram[bin]) {
            fprintf(file, "# hist_us.%u=%u\n", (unsigned)(bin * PERF_HIST_BUCKET_US),
                    (unsigned)histogram[bin]);
        }
    }
    fprintf(file, "# end\n");

    fprintf(file, "frame,interval_us,update_us,draw_us,sync_us,vblank_us,readback_us,trim_us,limiter_us\n");
    for (uint32_t i = 0; i < sample_count; ++i) {
        const PerfSample *sample = &ring[i % PERF_RING];
        fprintf(file, "%u,%u,%u,%u,%u,%u,%u,%u,%u\n", (unsigned)i,
                (unsigned)sample->interval_us, (unsigned)sample->update_us,
                (unsigned)sample->draw_us, (unsigned)sample->sync_us,
                (unsigned)sample->vblank_us, (unsigned)sample->readback_us,
                (unsigned)sample->trim_us, (unsigned)sample->limiter_us);
    }
    fclose(file);
    printf("perf: wrote %s frames=%u samples=%u\n", path,
           (unsigned)capture_frames, (unsigned)sample_count);
    fflush(stdout);
    sample_count = 0;
}

static void stop_capture(void)
{
    capture_active = 0;
    printf("perf: capture stop scene=%s mode=%s\n",
           scene_name() ? scene_name() : "auto", mode_name());
    if (psp_trace_active()) {
        flush_trace();
    }
    psp_perf_flush();
    sample_count = 0;
    capture_frames = 0;
    fflush(stdout);
}

#else /* PSP_PERF */

int psp_perf_enabled(void) { return 0; }
void psp_perf_desktop_cache_rebuilt(void) {}
void psp_perf_title_frame_reused(void) {}
void psp_perf_init(void) {}
void psp_perf_shutdown(void) {}
void psp_perf_set_save_dir(const char *path) { (void)path; }
void psp_perf_begin_frame(void) {}
void psp_perf_after_update(void) {}
void psp_perf_after_draw(void) {}
void psp_perf_after_present(int map_id, int windowed) { (void)map_id; (void)windowed; }
void psp_perf_limiter(uint64_t elapsed_us) { (void)elapsed_us; }
void psp_perf_region(int region) { (void)region; }
void psp_perf_scene(const char *name) { (void)name; }
uint32_t psp_perf_consumed_buttons(void) { return 0; }
void psp_perf_flush(void) {}
void psp_perf_trace_capture(int start) { (void)start; }

#endif
