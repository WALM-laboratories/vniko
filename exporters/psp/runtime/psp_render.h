#ifndef ONESHOT_PSP_RENDER_H
#define ONESHOT_PSP_RENDER_H

#include <stddef.h>
#include <stdint.h>
#include <stdio.h>

#ifndef PSP_PERF
#define PSP_PERF 0
#endif

/* Cumulative renderer counters. Profile builds update them; release builds
   return zeroes so the hot path stays free of instrumentation. */
typedef struct PspRenderStats {
    uint64_t draw_calls;
    uint64_t quads;
    uint64_t vertices;
    uint64_t vertex_bytes;
    uint64_t batch_flushes;
    uint64_t texture_binds;
    uint64_t target_switches;
    uint64_t list_syncs;
    uint64_t readbacks;
    uint64_t upload_bytes;
    uint64_t texture_bytes;
    uint64_t texture_bytes_high;
    uint64_t shade_source_bytes;
    uint64_t shade_source_bytes_high;
    uint64_t shade_scratch_bytes;
    uint64_t shade_scratch_bytes_high;
    uint64_t upload_staging_bytes_high;
    uint64_t texture_resident_bytes_high;
    uint64_t texture_ram_bytes_high;
    uint64_t edram_used;
    uint64_t edram_free;
    uint64_t edram_high;
    uint64_t present_syncs;
    uint64_t readback_syncs;
} PspRenderStats;

/* Per-frame accumulated wall time for the three GE wait classes. */
typedef struct PspRenderTimings {
    uint64_t sync_us;
    uint64_t vblank_us;
    uint64_t readback_us;
} PspRenderTimings;

enum {
    PSP_RENDER_SCREEN_WIDTH = 480,
    PSP_RENDER_SCREEN_HEIGHT = 272,
    PSP_RENDER_STRIDE = 512
};

typedef struct PspRenderTexture PspRenderTexture;

/* Creates a paged RGBA8888 texture in main memory. */
PspRenderTexture *psp_render_texture_rgba(const uint32_t *pixels, int width, int height,
                                         int pixel_width, int pixel_height);
PspRenderTexture *psp_render_texture_rgba_rows(const uint32_t *pixels, int width, int height,
                                              int pixel_width, int pixel_height, int page_height);
PspRenderTexture *psp_render_atlas_create(int width, int height);
int psp_render_atlas_write(PspRenderTexture *texture, int y, int rows, const uint32_t *pixels);
int psp_render_atlas_read(const PspRenderTexture *texture, int y, int rows, uint32_t *pixels);
int psp_render_rect_visible(int x, int y, int width, int height);
typedef enum PspStaticTexturePolicy {
    PSP_TEXTURE_ALLOW_5650,
    PSP_TEXTURE_ALLOW_5551
} PspStaticTexturePolicy;

/* Opt-in for immutable textures. Ineligible texels retain RGBA8888. */
PspRenderTexture *psp_render_texture_static_rgba(const uint32_t *pixels, int width, int height,
                                                int pixel_width, int pixel_height,
                                                PspStaticTexturePolicy policy);
void psp_render_texture_update(PspRenderTexture *texture, const uint32_t *pixels);
PspRenderTexture *psp_render_masked_overlay_create(PspRenderTexture *source);
void psp_render_masked_overlay_alpha(PspRenderTexture *overlay, const uint8_t *red,
                                     const uint8_t *alpha);
PspRenderTexture *psp_render_texture_indexed(const uint8_t *indices, const uint32_t *palette,
                                            int width, int height, int pixel_width, int pixel_height);
int psp_render_texture_update_palette(PspRenderTexture *texture, const uint32_t *palette);
PspRenderTexture *psp_render_read_indexed_texture(FILE *file, int *width, int *height);
PspRenderTexture *psp_render_load_cg_tiles(const char *path, int *width, int *height);

/* Creates a 16-bit render target in EDRAM. The logical size is width x height;
   the stored size is the largest power-of-two area that fits the PSP GE. */
PspRenderTexture *psp_render_target_create(int width, int height);
int psp_render_target_logical_width(const PspRenderTexture *texture);
int psp_render_target_logical_height(const PspRenderTexture *texture);
int psp_render_target_stored_width(const PspRenderTexture *texture);
int psp_render_target_stored_height(const PspRenderTexture *texture);

typedef struct PspRenderTargetLayout {
    int logical_width, logical_height;
    int active_width, active_height;
    int stored_width, stored_height;
    int stride;
    size_t active_bytes;   /* active rows, including stride padding */
    size_t reserved_bytes; /* full stored rows, including allocator alignment */
} PspRenderTargetLayout;

int psp_render_target_layout(const PspRenderTexture *texture, PspRenderTargetLayout *out);
void psp_render_texture_destroy(PspRenderTexture *texture);
/* Only pass a game target that will not be drawn to or sampled while lent. */
int psp_render_set_cg_residency(PspRenderTexture *art, PspRenderTexture *game,
                               const int previous_area[4]);

int psp_render_init(void);
void psp_render_shutdown(void);

void psp_render_begin_screen(void);
void psp_render_screen_clip(int x, int y, int width, int height);
int psp_render_capture_screen(PspRenderTexture *target, int x, int y, int width, int height);
int psp_render_copy_target(PspRenderTexture *dest, const PspRenderTexture *source);
void psp_render_begin_target(PspRenderTexture *target);
void psp_render_clear(uint32_t abgr);
void psp_render_fill(int x, int y, int width, int height, uint32_t abgr, int blend);
void psp_render_draw(PspRenderTexture *texture,
                     int source_x, int source_y, int source_width, int source_height,
                     int dest_x, int dest_y, int dest_width, int dest_height,
                     uint32_t color_abgr, int blend, int linear);
void psp_render_finish(void);
void psp_render_present(void);
void psp_render_alpha_threshold(int threshold);

/* Main game thread only, also before GU init. A synchronous savedata operation
   may borrow this aligned buffer until it returns; do not render or read targets meanwhile. */
unsigned char *psp_render_readback_workspace(size_t *size);

/* Reads a target back as RGBA8888. The rectangle uses the logical target size. */
int psp_render_read(PspRenderTexture *target, int x, int y, int width, int height,
                    uint32_t *pixels, int pitch);
void psp_render_screen_size(int *width, int *height);

/* Profiler support. Safe to call in release builds. */
void psp_render_stats_snapshot(PspRenderStats *out);
void psp_render_texture_peaks_reset(void);
void psp_render_shade_memory(uint32_t sources, uint32_t scratch);
void psp_render_upload_staging(uint32_t bytes);
void psp_render_timings_snapshot(PspRenderTimings *out);
void psp_render_timings_reset(void);
int psp_render_current_is_screen(void);

#endif
