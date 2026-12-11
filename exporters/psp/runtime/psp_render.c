#include "psp_render.h"
#include "psp_trace.h"

#include <gc.h>

#include <malloc.h>
#include <pspdisplay.h>
#include <pspge.h>
#include <pspgu.h>
#include <pspkernel.h>
#include <psputils.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if PSP_CG_TILES
#include <lz4.h>
#include <pspiofilemgr.h>
#endif

extern unsigned long psp_gc_heap_size(void);
extern unsigned long psp_gc_free_bytes(void);

enum {
    PAGE_SIZE = 512,
    MIN_RGBA_PITCH = 4,
    MAX_TEXTURE_SIDE = 512,
    /* Four live targets with room for free holes and the final free span. */
    MAX_VRAM_BLOCKS = 9,
    /* flush_batch can emit up to BATCH_QUADS*6 vertices in one go, so keep a
       full batch worth of room (plus commands) before recycling the list. */
    COMMAND_MARGIN = 40 * 1024,
    SCREEN_BYTES = PSP_RENDER_STRIDE * PSP_RENDER_SCREEN_HEIGHT * sizeof(uint16_t)
};

typedef struct {
    int width, height, pitch;
    int format;
    size_t bytes;
    void *pixels;
    uint32_t *palette;
    int native_pixels;
} TexturePage;

typedef struct {
    uintptr_t offset;
    size_t size;
    int used;
} VramBlock;

struct PspRenderTexture {
    int width, height;
    int is_target;
    int page_columns, page_rows, page_height;
    TexturePage *pages;
    uintptr_t vram;
    int stored_width, stored_height;
    int pixel_width, pixel_height;
    int format;
    int indexed_split;
    int stride;
    int active_width, active_height;
};

static PspRenderTexture *cg_art;
static uintptr_t cg_art_offset;
static PspRenderTexture *cg_game;
static void *cg_snapshot;
static size_t cg_snapshot_bytes;

static uint32_t command_list[32768] __attribute__((aligned(64)));
static uint16_t readback[PAGE_SIZE * PAGE_SIZE] __attribute__((aligned(64)));
static VramBlock blocks[MAX_VRAM_BLOCKS];
static int block_count;
static uintptr_t edram;
static size_t edram_size;
static uintptr_t back_buffer;
static PspRenderTexture *current_target;
static int list_open;
static int target_width;
static int target_height;

static PspRenderTimings perf_timings;
#if PSP_PERF
static PspRenderStats perf_stats;
static uint64_t perf_edram_high;

static uint64_t perf_now_us(void)
{
    return (uint64_t)sceKernelGetSystemTimeWide();
}

/* Free EDRAM excludes the two display buffers, so edram_size - free is the
   two screen buffers plus all live render targets. */
static uint64_t perf_edram_free_bytes(void)
{
    uint64_t free_bytes = 0;
    for (int i = 0; i < block_count; ++i) {
        if (!blocks[i].used) {
            free_bytes += blocks[i].size;
        }
    }
    uint64_t used = edram_size > free_bytes ? (uint64_t)edram_size - free_bytes : 0;
    if (used > perf_edram_high) {
        perf_edram_high = used;
    }
    return free_bytes;
}
#endif

static int smaller(int a, int b) { return a < b ? a : b; }

static int next_power_of_two(int value)
{
    int result = 1;
    while (result < value) {
        result *= 2;
    }
    return result;
}

static int screen_clip_x, screen_clip_y;
static int screen_clip_w = PSP_RENDER_SCREEN_WIDTH, screen_clip_h = PSP_RENDER_SCREEN_HEIGHT;

static void select_screen(void)
{
    current_target = NULL;
    target_width = PSP_RENDER_SCREEN_WIDTH;
    target_height = PSP_RENDER_SCREEN_HEIGHT;
    sceGuDrawBufferList(GU_PSM_5650, (void *)back_buffer, PSP_RENDER_STRIDE);
    sceGuScissor(screen_clip_x, screen_clip_y, screen_clip_w, screen_clip_h);
}

static size_t psp_texture_bytes;

#if PSP_PERF
static uint32_t upload_staging_bytes;

static void sample_texture_peaks(void)
{
    uint64_t resident = psp_texture_bytes + cg_snapshot_bytes + perf_stats.shade_source_bytes +
                        perf_stats.shade_scratch_bytes;
    uint64_t total = resident + upload_staging_bytes;
    if (psp_texture_bytes > perf_stats.texture_bytes_high)
        perf_stats.texture_bytes_high = psp_texture_bytes;
    if (perf_stats.shade_source_bytes > perf_stats.shade_source_bytes_high)
        perf_stats.shade_source_bytes_high = perf_stats.shade_source_bytes;
    if (perf_stats.shade_scratch_bytes > perf_stats.shade_scratch_bytes_high)
        perf_stats.shade_scratch_bytes_high = perf_stats.shade_scratch_bytes;
    if (upload_staging_bytes > perf_stats.upload_staging_bytes_high)
        perf_stats.upload_staging_bytes_high = upload_staging_bytes;
    if (resident > perf_stats.texture_resident_bytes_high)
        perf_stats.texture_resident_bytes_high = resident;
    if (total > perf_stats.texture_ram_bytes_high)
        perf_stats.texture_ram_bytes_high = total;
}
#endif

void psp_render_texture_peaks_reset(void)
{
#if PSP_PERF
    perf_stats.texture_bytes_high = 0;
    perf_stats.shade_source_bytes_high = 0;
    perf_stats.shade_scratch_bytes_high = 0;
    perf_stats.upload_staging_bytes_high = 0;
    perf_stats.texture_resident_bytes_high = 0;
    perf_stats.texture_ram_bytes_high = 0;
    sample_texture_peaks();
#endif
}

void psp_render_shade_memory(uint32_t sources, uint32_t scratch)
{
#if PSP_PERF
    perf_stats.shade_source_bytes = sources;
    perf_stats.shade_scratch_bytes = scratch;
    sample_texture_peaks();
#else
    (void)sources;
    (void)scratch;
#endif
}

void psp_render_upload_staging(uint32_t bytes)
{
#if PSP_PERF
    upload_staging_bytes = bytes;
    sample_texture_peaks();
#else
    (void)bytes;
#endif
}

static void select_texture_target(PspRenderTexture *target)
{
    current_target = target;
    target_width = target->active_width;
    target_height = target->active_height;
    sceGuDrawBufferList(GU_PSM_5650, (void *)target->vram, target->stride);
    sceGuScissor(0, 0, target_width, target_height);
}

static void flush_batch(void);
static int flushing_batch;
static int list_samples_ram;
static int gu_blend, gu_alpha, gu_filter;
static int gu_textured, gu_texture_format;

static int finish_list(void)
{
    if (!flushing_batch) {
        flush_batch();
    }
    if (!list_open) {
        return 0;
    }
#if PSP_PERF
    uint64_t started = perf_now_us();
#endif
    sceGuFinish();
    sceGuSync(GU_SYNC_FINISH, GU_SYNC_WHAT_DONE);
    list_open = 0;
#if PSP_PERF
    perf_stats.list_syncs++;
    uint64_t finished = perf_now_us();
    perf_timings.sync_us += finished - started;
    psp_trace_span(started, finished, "GE finish / wait");
#endif
    return 1;
}

static void start_list(void)
{
    sceGuStart(GU_DIRECT, command_list);
    list_open = 1;
    list_samples_ram = 0;
    gu_blend = -1;
    gu_alpha = -2;
    gu_filter = -1;
    gu_textured = -1;
    gu_texture_format = -1;
    if (current_target) {
        select_texture_target(current_target);
    } else {
        select_screen();
    }
}

static void reserve_command_space(void)
{
    if ((size_t)sceGuCheckList() >= sizeof(command_list) - COMMAND_MARGIN) {
        finish_list();
        start_list();
    }
}

/*
 * Text and icons issue hundreds of tiny textured quads per desktop frame. A
 * GU draw call for every glyph is far too expensive for the PSP GE, so quads
 * sharing a texture page and blend state are collected and submitted as one
 * triangle list. Solids and texture/page changes flush the batch first, which
 * keeps the original painter's order intact.
 */
enum { BATCH_QUADS = 256 };

typedef struct {
    int16_t u, v;
    uint32_t color;
    int16_t x, y, z;
} BatchVertex;

static BatchVertex batch_vertices[BATCH_QUADS * 6];
static int batch_quads;
static int batch_kind; /* 0 empty, 1 main-memory page, 2 render target, 3 solid */
static const TexturePage *batch_page;
static PspRenderTexture *batch_target;
static int batch_blend;
static int batch_linear;
static int alpha_threshold = -1;

static void apply_alpha_state(void)
{
    if (gu_alpha == alpha_threshold)
        return;
    if (alpha_threshold < 0) {
        sceGuDisable(GU_ALPHA_TEST);
    } else {
        sceGuAlphaFunc(GU_LEQUAL, alpha_threshold, 0xff);
        sceGuEnable(GU_ALPHA_TEST);
    }
    gu_alpha = alpha_threshold;
}

static void apply_batch_state(void)
{
    int textured = batch_kind == 1 || batch_kind == 2;
    if (gu_textured != textured) {
        if (textured)
            sceGuEnable(GU_TEXTURE_2D);
        else
            sceGuDisable(GU_TEXTURE_2D);
        gu_textured = textured;
    }
    if (textured) {
        int format = batch_kind == 1 ? batch_page->format : GU_PSM_5650;
        if (gu_texture_format < 0) {
            sceGuTexFunc(GU_TFX_MODULATE, GU_TCC_RGBA);
            sceGuTexWrap(GU_CLAMP, GU_CLAMP);
        }
        if (gu_texture_format != format) {
            sceGuTexMode(format, 0, 0, GU_FALSE);
            gu_texture_format = format;
        }
    }
#if PSP_PERF
    if (textured) {
        perf_stats.texture_binds++;
    }
#endif
    if (batch_kind == 1) {
        if (batch_page->palette) {
            sceGuClutMode(GU_PSM_8888, 0, 255, 0);
            sceGuClutLoad(32, batch_page->palette);
        }
        const void *pixels = batch_page->pixels;
        if (cg_art && batch_page == cg_art->pages)
            pixels = (void *)(edram + cg_art_offset);
        sceGuTexImage(0, batch_page->width, batch_page->height, batch_page->pitch, (void *)pixels);
    } else if (batch_kind == 2) {
        sceGuTexFlush();
        /* Framebuffer commands take an EDRAM offset; texture fetches use its address. */
        sceGuTexImage(0, batch_target->stored_width, batch_target->stored_height,
                      batch_target->stride, (void *)(edram + batch_target->vram));
    }
    if (textured && gu_filter != batch_linear) {
        int filter = batch_linear ? GU_LINEAR : GU_NEAREST;
        sceGuTexFilter(filter, filter);
        gu_filter = batch_linear;
    }
    if (gu_blend != batch_blend) {
        if (batch_blend == 2) {
            sceGuEnable(GU_BLEND);
            sceGuBlendFunc(GU_ADD, GU_SRC_ALPHA, GU_FIX, 0, 0xffffffff);
        } else if (batch_blend == 1) {
            sceGuEnable(GU_BLEND);
            sceGuBlendFunc(GU_ADD, GU_SRC_ALPHA, GU_ONE_MINUS_SRC_ALPHA, 0, 0);
        } else {
            sceGuDisable(GU_BLEND);
        }
        gu_blend = batch_blend;
    }
    apply_alpha_state();
}

static void flush_batch(void)
{
    if (batch_quads <= 0) {
        return;
    }
    int sprites = batch_kind == 3 || (batch_kind == 1 && !batch_linear);
    int vertices = batch_quads * (sprites ? 2 : 6);
    /* reserve_command_space may finish and restart the display list, which
     * resets GU state, so textures/blending are applied afterwards. */
    flushing_batch = 1;
    reserve_command_space();
    flushing_batch = 0;
    apply_batch_state();
    list_samples_ram |= batch_kind == 1;
    BatchVertex *dest = sceGuGetMemory(vertices * sizeof(BatchVertex));
    memcpy(dest, batch_vertices, vertices * sizeof(BatchVertex));
    sceGuDrawArray(sprites ? GU_SPRITES : GU_TRIANGLES,
                   GU_COLOR_8888 | GU_TEXTURE_16BIT | GU_VERTEX_16BIT |
                   GU_TRANSFORM_2D, vertices, NULL, dest);
#if PSP_PERF
    perf_stats.draw_calls++;
    perf_stats.quads += (uint64_t)batch_quads;
    perf_stats.vertices += (uint64_t)vertices;
    perf_stats.vertex_bytes += (uint64_t)vertices * sizeof(BatchVertex);
    perf_stats.batch_flushes++;
#endif
    batch_quads = 0;
    batch_kind = 0;
    batch_page = NULL;
    batch_target = NULL;
}

static void batch_quad(int kind, const TexturePage *page, PspRenderTexture *target,
                       int blend, int linear, int u0, int v0, int u1, int v1,
                       int x0, int y0, int x1, int y1, uint32_t color)
{
    if (batch_quads >= BATCH_QUADS) {
        flush_batch();
    }
    if (batch_quads > 0 &&
        (batch_kind != kind || batch_blend != blend || batch_linear != linear ||
         (kind == 1 && batch_page != page) ||
         (kind == 2 && batch_target != target))) {
        flush_batch();
    }
    if (batch_quads == 0) {
        batch_kind = kind;
        batch_page = page;
        batch_target = target;
        batch_blend = blend;
        batch_linear = linear;
    }
    int sprites = kind == 3 || (kind == 1 && !linear);
    BatchVertex *v = &batch_vertices[batch_quads * (sprites ? 2 : 6)];
    v[0] = (BatchVertex){u0, v0, color, x0, y0, 0};
    if (sprites) {
        v[1] = (BatchVertex){u1, v1, color, x1, y1, 0};
    } else {
        v[1] = (BatchVertex){u1, v0, color, x1, y0, 0};
        v[2] = (BatchVertex){u0, v1, color, x0, y1, 0};
        v[3] = (BatchVertex){u1, v0, color, x1, y0, 0};
        v[4] = (BatchVertex){u1, v1, color, x1, y1, 0};
        v[5] = (BatchVertex){u0, v1, color, x0, y1, 0};
    }
    batch_quads++;
}

static uintptr_t allocate_vram(size_t size)
{
    size = (size + 63u) & ~(size_t)63u;
    for (int i = 0; i < block_count; ++i) {
        if (!blocks[i].used && blocks[i].size >= size) {
            uintptr_t address = blocks[i].offset;
            if (blocks[i].size > size) {
                if (block_count == MAX_VRAM_BLOCKS) {
                    continue;
                }
                for (int j = block_count; j > i + 1; --j) {
                    blocks[j] = blocks[j - 1];
                }
                blocks[i + 1] = (VramBlock){address + size, blocks[i].size - size, 0};
                block_count++;
            }
            blocks[i] = (VramBlock){address, size, 1};
#if PSP_PERF
            perf_edram_free_bytes();
#endif
            return address;
        }
    }
    return 0;
}

static void release_vram(uintptr_t address)
{
    for (int i = 0; i < block_count; ++i) {
        if (blocks[i].used && blocks[i].offset == address) {
            blocks[i].used = 0;
            for (int j = 0; j < block_count - 1; ++j) {
                if (!blocks[j].used && !blocks[j + 1].used) {
                    blocks[j].size += blocks[j + 1].size;
                    for (int k = j + 1; k < block_count - 1; ++k) {
                        blocks[k] = blocks[k + 1];
                    }
                    block_count--;
                    j--;
                }
            }
            return;
        }
    }
}

static void release_cg_art(void)
{
    if (!cg_art)
        return;
    finish_list();
    release_vram(cg_art_offset);
    cg_art = NULL;
    cg_art_offset = 0;
}

static void free_cg_snapshot(void)
{
    free(cg_snapshot);
    cg_snapshot = NULL;
    cg_snapshot_bytes = 0;
    cg_game = NULL;
}

static void copy_cg_game(PspRenderTexture *game, void *snapshot, int saving)
{
    finish_list();
    if (saving)
        sceKernelDcacheWritebackInvalidateRange(snapshot, cg_snapshot_bytes);
    void *video = (void *)(edram + game->vram);
    start_list();
    sceGuCopyImage(GU_PSM_5650, 0, 0, game->stored_width, game->stored_height,
                   game->stride, saving ? video : snapshot, 0, 0, game->stride,
                   saving ? snapshot : video);
    sceGuTexSync();
    finish_list();
}

static int cg_has_room(size_t bytes, uintptr_t lent_offset)
{
    size_t contiguous = 0;
    for (int i = 0; i < block_count; ++i) {
        const VramBlock *block = &blocks[i];
        if (!block->used || block->offset == lent_offset) {
            contiguous += block->size;
            if (contiguous >= bytes)
                return 1;
        } else {
            contiguous = 0;
        }
    }
    return 0;
}

int psp_render_set_cg_residency(PspRenderTexture *art, PspRenderTexture *game,
                               const int previous_area[4])
{
    if (art == cg_art && (!cg_game || (art && game == cg_game)))
        return 0;
    uint64_t started = psp_trace_begin();
    release_cg_art();
    if (cg_game && (!art || cg_game != game)) {
        cg_game->vram = allocate_vram(cg_snapshot_bytes);
        if (!cg_game->vram) {
            psp_trace_end(started, "CG game restore failed");
            return -1;
        }
        copy_cg_game(cg_game, cg_snapshot, 0);
        free_cg_snapshot();
        psp_trace_end(started, "CG game restored");
        started = psp_trace_begin();
    }
    if (!art || art->is_target || art->format != GU_PSM_8888 ||
        art->page_rows != 1 || art->page_columns != 1 ||
        (game && (!game->is_target || current_target == game)) ||
        !cg_has_room(art->pages[0].bytes, game ? game->vram : 0)) {
        psp_trace_end(started, "CG RAM draw");
        return cg_game ? psp_render_set_cg_residency(NULL, NULL, NULL) : 0;
    }
    if (game && !cg_game && !cg_has_room(art->pages[0].bytes, 0)) {
        size_t bytes = (size_t)game->stride * game->stored_height * sizeof(uint16_t);
        cg_snapshot = memalign(64, bytes);
        if (!cg_snapshot) {
            psp_trace_end(started, "CG snapshot unavailable");
            return 0;
        }
        cg_snapshot_bytes = bytes;
        cg_game = game;
#if PSP_PERF
        sample_texture_peaks();
#endif
        if (previous_area)
            psp_render_capture_screen(game, previous_area[0], previous_area[1],
                                      previous_area[2], previous_area[3]);
        copy_cg_game(game, cg_snapshot, 1);
        if (current_target == game)
            current_target = NULL;
        release_vram(game->vram);
        game->vram = 0;
    }
    TexturePage *page = art->pages;
    uintptr_t offset = allocate_vram(page->bytes);
    if (!offset) {
        psp_trace_end(started, "CG EDRAM unavailable");
        return psp_render_set_cg_residency(NULL, NULL, NULL);
    }
    finish_list();
    memcpy((void *)((edram + offset) | 0x40000000u), page->pixels, page->bytes);
    cg_art_offset = offset;
    cg_art = art;
    psp_trace_end(started, "CG art in EDRAM");
    return 0;
}

static void sample_box(const uint32_t *src, int src_width,
                      int left, int top, int right, int bottom, uint32_t *out)
{
    unsigned columns = right - left, rows = bottom - top;
    unsigned count = columns * rows;
    const uint32_t *first = src + (size_t)top * src_width + left;
    if (count == 1) {
        *out = *first;
        return;
    }
    if (columns <= 2 && rows <= 2) {
        const uint32_t mask = 0x00ff00ffu;
        const uint32_t *last = first + (rows - 1) * src_width;
        uint32_t rb = (first[0] & mask) + (last[columns - 1] & mask);
        uint32_t ga = ((first[0] >> 8) & mask) + ((last[columns - 1] >> 8) & mask);
        if (count == 4) {
            rb += (first[1] & mask) + (last[0] & mask);
            ga += ((first[1] >> 8) & mask) + ((last[0] >> 8) & mask);
        }
        unsigned shift = count == 4 ? 2 : 1;
        *out = ((rb >> shift) & mask) | (((ga >> shift) & mask) << 8);
        return;
    }
    // At most a 32×32 footprint for 8192-pixel inputs, so channel sums fit in 32 bits.
    uint32_t r = 0, g = 0, b = 0, a = 0;
    for (int y = top; y < bottom; ++y) {
        const uint32_t *row = src + (size_t)y * src_width;
        for (int x = left; x < right; ++x) {
            uint32_t p = row[x];
            r += p & 0xffu;
            g += (p >> 8) & 0xffu;
            b += (p >> 16) & 0xffu;
            a += (p >> 24) & 0xffu;
        }
    }
    *out = (r / count) | ((g / count) << 8) | ((b / count) << 16) | ((a / count) << 24);
}

static void resample_into_pages(const uint32_t *pixels, int width, int height,
                                PspRenderTexture *texture)
{
    // Streaming textures are usually already the stored size (the splash is
    // 480x272). A straight row copy avoids the box filter and, more
    // importantly, thousands of divisions on every animation frame.
    if (width == texture->stored_width && height == texture->stored_height) {
        for (int row = 0; row < texture->page_rows; ++row) {
            int y = row * texture->page_height;
            int copy_height = smaller(texture->page_height, texture->stored_height - y);
            for (int column = 0; column < texture->page_columns; ++column) {
                int x = column * PAGE_SIZE;
                int copy_width = smaller(PAGE_SIZE, texture->stored_width - x);
                TexturePage *page = &texture->pages[row * texture->page_columns + column];
                for (int line = 0; line < copy_height; ++line) {
                    memcpy((uint32_t *)page->pixels + (size_t)line * page->pitch,
                           pixels + (size_t)(y + line) * width + x,
                           (size_t)copy_width * sizeof(uint32_t));
                }
                sceKernelDcacheWritebackRange(page->pixels, page->bytes);
            }
        }
        return;
    }
    for (int row = 0; row < texture->page_rows; ++row) {
        for (int column = 0; column < texture->page_columns; ++column) {
            int x = column * PAGE_SIZE;
            int y = row * texture->page_height;
            int copy_width = smaller(PAGE_SIZE, texture->stored_width - x);
            int copy_height = smaller(texture->page_height, texture->stored_height - y);
            TexturePage *page = &texture->pages[row * texture->page_columns + column];
            // Both axes only downsample, so consecutive bounds are strictly increasing.
            int source_x[PAGE_SIZE + 1];
            for (int i = 0; i <= copy_width; ++i)
                source_x[i] = (x + i) * width / texture->stored_width;
            for (int line = 0; line < copy_height; ++line) {
                int stored_y = y + line;
                int src_top = stored_y * height / texture->stored_height;
                int src_bottom = (stored_y + 1) * height / texture->stored_height;
                uint32_t *dest = (uint32_t *)page->pixels + (size_t)line * page->pitch;
                for (int column_pixel = 0; column_pixel < copy_width; ++column_pixel) {
                    sample_box(pixels, width, source_x[column_pixel], src_top,
                               source_x[column_pixel + 1], src_bottom, dest + column_pixel);
                }
            }
            sceKernelDcacheWritebackRange(page->pixels, page->bytes);
        }
    }
}

static int static_texture_format(const uint32_t *pixels, size_t count,
                                 PspStaticTexturePolicy policy)
{
    int transparent = 0, opaque = 0;
    for (size_t i = 0; i < count; ++i) {
        uint32_t alpha = pixels[i] >> 24;
        if (alpha == 255)
            opaque = 1;
        else if (alpha == 0 && policy == PSP_TEXTURE_ALLOW_5551)
            transparent = 1;
        else
            return GU_PSM_8888;
    }
    if (policy == PSP_TEXTURE_ALLOW_5650)
        return GU_PSM_5650;
    return transparent && opaque ? GU_PSM_5551 : GU_PSM_8888;
}

static void pack_static_page(TexturePage *page, const uint32_t *pixels,
                             int source_pitch, int width, int height)
{
    uint16_t *packed = page->pixels;
    int is_cutout = page->format == GU_PSM_5551;
    for (int y = 0; y < height; ++y) {
        for (int x = 0; x < width; ++x) {
            uint32_t rgba = pixels[y * source_pitch + x];
            uint32_t red = (rgba >> 3) & 31u;
            uint32_t green = is_cutout ? (rgba >> 11) & 31u : (rgba >> 10) & 63u;
            uint32_t blue = (rgba >> 19) & 31u;
            packed[y * page->pitch + x] = (uint16_t)(red | (green << 5) |
                (is_cutout ? (blue << 10) | ((rgba >> 16) & 0x8000u) : blue << 11));
        }
    }
    sceKernelDcacheWritebackRange(page->pixels, page->bytes);
}

static PspRenderTexture *create_texture(const uint32_t *pixels, int width, int height,
                                       int pixel_width, int pixel_height,
                                       int page_height, int keep_resolution,
                                       int allow_static_format, PspStaticTexturePolicy policy)
{
    if (width <= 0 || height <= 0 || width > 8192 || height > 8192 ||
        pixel_width <= 0 || pixel_height <= 0 || pixel_width > width || pixel_height > height) {
        return NULL;
    }
    int stored_width = pixel_width;
    int stored_height = pixel_height;
    int longest = pixel_width > pixel_height ? pixel_width : pixel_height;
    /* The native map2 atlas is a narrow 128×600 strip. Keep the 16-pixel
       tiles intact; each page still obeys the 512×512 GE limit. */
    int start_strip = width == 128 && height == 600 && pixel_width == width && pixel_height == height;
    if (longest > MAX_TEXTURE_SIDE && !start_strip && !keep_resolution) {
        stored_width = (int)((int64_t)pixel_width * MAX_TEXTURE_SIDE / longest);
        stored_height = (int)((int64_t)pixel_height * MAX_TEXTURE_SIDE / longest);
        if (stored_width < 1) stored_width = 1;
        if (stored_height < 1) stored_height = 1;
    }
    /* A resampler can introduce intermediate alpha; keep those inputs RGBA. */
    int format = allow_static_format && longest <= MAX_TEXTURE_SIDE ?
        static_texture_format(pixels, (size_t)pixel_width * pixel_height, policy) : GU_PSM_8888;
    size_t pixel_bytes = format == GU_PSM_8888 ? sizeof(uint32_t) : sizeof(uint16_t);
    int min_pitch = (int)(MIN_RGBA_PITCH * sizeof(uint32_t) / pixel_bytes);
    int columns = (stored_width + PAGE_SIZE - 1) / PAGE_SIZE;
    int rows = (stored_height + page_height - 1) / page_height;
    PspRenderTexture *texture = calloc(1, sizeof(*texture) + columns * rows * sizeof(TexturePage));
    if (!texture) {
        return NULL;
    }
    texture->width = width;
    texture->height = height;
    texture->pixel_width = pixel_width;
    texture->pixel_height = pixel_height;
    texture->format = format;
    texture->stored_width = stored_width;
    texture->stored_height = stored_height;
    texture->page_columns = columns;
    texture->page_rows = rows;
    texture->page_height = page_height;
    texture->pages = (TexturePage *)(texture + 1);
    for (int row = 0; row < rows; ++row) {
        for (int column = 0; column < columns; ++column) {
            int x = column * PAGE_SIZE;
            int y = row * page_height;
            int copy_width = smaller(PAGE_SIZE, stored_width - x);
            int copy_height = smaller(page_height, stored_height - y);
            TexturePage *page = &texture->pages[row * columns + column];
            page->width = next_power_of_two(copy_width);
            page->height = next_power_of_two(copy_height);
            page->pitch = page->width < min_pitch ? min_pitch : page->width;
            page->format = format;
            size_t bytes = (size_t)page->pitch * page->height * pixel_bytes;
            page->bytes = bytes;
            /* Pixels contain no managed pointers. The GE owns the reads and
               the renderer explicitly frees the page after its last use. */
            page->pixels = GC_MALLOC_ATOMIC_UNCOLLECTABLE(bytes);
            if (!page->pixels) {
                printf("psp: rgba texture page allocation failed %dx%d (page %dx%d, %zu bytes, total %zu)\n",
                       width, height, page->width, page->height, bytes, psp_texture_bytes);
                printf("psp: gc heap=%lu free=%lu\n",
                       (unsigned long)psp_gc_heap_size(), (unsigned long)psp_gc_free_bytes());
                fflush(stdout);
                psp_render_texture_destroy(texture);
                return NULL;
            }
            psp_texture_bytes += bytes;
#if PSP_PERF
            sample_texture_peaks();
#endif
            memset(page->pixels, 0, bytes);
            if (format != GU_PSM_8888)
                pack_static_page(page, pixels + (size_t)y * pixel_width + x,
                                 pixel_width, copy_width, copy_height);
        }
    }
    if (pixels && format == GU_PSM_8888)
        resample_into_pages(pixels, pixel_width, pixel_height, texture);
#if PSP_PERF
    if (pixels)
        perf_stats.upload_bytes += (uint64_t)stored_width * stored_height * pixel_bytes;
#endif
    return texture;
}

PspRenderTexture *psp_render_texture_rgba(const uint32_t *pixels, int width, int height,
                                         int pixel_width, int pixel_height)
{
    if (!pixels)
        return NULL;
    return create_texture(pixels, width, height, pixel_width, pixel_height,
                          PAGE_SIZE, 0, 0, PSP_TEXTURE_ALLOW_5650);
}

PspRenderTexture *psp_render_texture_rgba_rows(const uint32_t *pixels, int width, int height,
                                              int pixel_width, int pixel_height, int page_height)
{
    if (!pixels || page_height <= 0 || page_height > PAGE_SIZE)
        return NULL;
    return create_texture(pixels, width, height, pixel_width, pixel_height,
                          page_height, 1, 0, PSP_TEXTURE_ALLOW_5650);
}

enum { ATLAS_PAGE_ROWS = 64 };

PspRenderTexture *psp_render_atlas_create(int width, int height)
{
    if (width > PAGE_SIZE)
        return NULL;
    return create_texture(NULL, width, height, width, height, ATLAS_PAGE_ROWS,
                          1, 0, PSP_TEXTURE_ALLOW_5650);
}

static int valid_atlas_page(const PspRenderTexture *texture, int y, int rows)
{
    return texture && !texture->is_target && texture->format == GU_PSM_8888 &&
           texture->page_height == ATLAS_PAGE_ROWS && texture->page_columns == 1 &&
           texture->width == texture->stored_width && texture->height == texture->stored_height &&
           y >= 0 && y < texture->height && y % ATLAS_PAGE_ROWS == 0 &&
           rows == smaller(ATLAS_PAGE_ROWS, texture->height - y);
}

int psp_render_atlas_write(PspRenderTexture *texture, int y, int rows, const uint32_t *pixels)
{
    if (!pixels || !valid_atlas_page(texture, y, rows))
        return -1;
    if (list_open && (list_samples_ram || batch_kind == 1))
        finish_list();
    TexturePage *page = &texture->pages[y / ATLAS_PAGE_ROWS];
    int width = texture->width;
    for (int row = 0; row < rows; ++row)
        memcpy((uint32_t *)page->pixels + row * page->pitch, pixels + row * width,
               (size_t)width * sizeof(*pixels));
    sceKernelDcacheWritebackRange(page->pixels, page->bytes);
#if PSP_PERF
    perf_stats.upload_bytes += (uint64_t)width * rows * sizeof(*pixels);
#endif
    return 0;
}

int psp_render_atlas_read(const PspRenderTexture *texture, int y, int rows, uint32_t *pixels)
{
    if (!pixels || !valid_atlas_page(texture, y, rows))
        return -1;
    const TexturePage *page = &texture->pages[y / ATLAS_PAGE_ROWS];
    int width = texture->width;
    /* GE only samples these pages; the CPU owns all atlas writes. */
    for (int row = 0; row < rows; ++row)
        memcpy(pixels + row * width, (const uint32_t *)page->pixels + row * page->pitch,
               (size_t)width * sizeof(*pixels));
    return 0;
}

#if PSP_CG_TILES
enum { CG_TILE_ROWS = 64 };

static int read_cg_bytes(SceUID fd, void *dest, unsigned remaining)
{
    uint8_t *bytes = dest;
    while (remaining > 0) {
        int count = sceIoRead(fd, bytes, remaining);
        if (count <= 0)
            return 0;
        bytes += count;
        remaining -= count;
    }
    return 1;
}

static int load_cg_rows(SceUID fd, PspRenderTexture *texture, uint8_t *scratch, unsigned tile_bytes)
{
    const unsigned row_bytes = texture->stored_width * sizeof(uint32_t);
    const TexturePage *page = &texture->pages[0];
    const unsigned pitch = page->pitch * sizeof(uint32_t);
    for (int row = 0; row < texture->stored_height; row += CG_TILE_ROWS) {
        const unsigned rows = smaller(CG_TILE_ROWS, texture->stored_height - row);
        const unsigned expected = rows * row_bytes;
        uint32_t length;
        if (!read_cg_bytes(fd, &length, sizeof(length)) || length == 0 || length > expected ||
            !read_cg_bytes(fd, scratch, length))
            return 0;
        const uint8_t *pixels = scratch;
        if (length != expected) {
            uint8_t *decoded = scratch + tile_bytes;
            if (LZ4_decompress_safe((const char *)scratch, (char *)decoded, length, expected) != (int)expected)
                return 0;
            pixels = decoded;
        }
        uint8_t *dest = (uint8_t *)page->pixels + row * pitch;
        for (unsigned line = 0; line < rows; ++line)
            memcpy(dest + line * pitch, pixels + line * row_bytes, row_bytes);
    }
    uint8_t extra;
    return sceIoRead(fd, &extra, 1) == 0;
}

PspRenderTexture *psp_render_load_cg_tiles(const char *path, int *width, int *height)
{
    uint64_t started = psp_trace_begin();
    SceUID fd = sceIoOpen(path, PSP_O_RDONLY, 0);
    if (fd < 0) {
        psp_trace_end(started, "CG tiles unavailable");
        return NULL;
    }
    /* PTL4 stores four little-endian sizes followed by independent RGBA bands. */
    struct {
        char magic[4];
        uint32_t width, height, stored_width, stored_height;
    } header;
    PspRenderTexture *texture = NULL;
    if (read_cg_bytes(fd, &header, sizeof(header)) && memcmp(header.magic, "PTL4", 4) == 0 &&
        header.stored_width > 0 && header.stored_width <= PAGE_SIZE &&
        header.stored_height > 0 && header.stored_height <= PAGE_SIZE &&
        header.width >= header.stored_width && header.width <= 8192 &&
        header.height >= header.stored_height && header.height <= 8192) {
        unsigned rows = smaller(CG_TILE_ROWS, (int)header.stored_height);
        unsigned tile_bytes = header.stored_width * rows * sizeof(uint32_t);
        uint8_t *scratch = memalign(64, 2 * tile_bytes);
        if (scratch) {
            psp_render_upload_staging(2 * tile_bytes);
            texture = create_texture(NULL, header.width, header.height, header.stored_width,
                                     header.stored_height, PAGE_SIZE, 0, 0, PSP_TEXTURE_ALLOW_5650);
            if (texture && !load_cg_rows(fd, texture, scratch, tile_bytes)) {
                psp_render_texture_destroy(texture);
                texture = NULL;
            }
            free(scratch);
            psp_render_upload_staging(0);
        }
    }
    sceIoClose(fd);
    if (texture) {
        /* Commit the padding too, just as the ordinary RGBA uploader does. */
        sceKernelDcacheWritebackRange(texture->pages[0].pixels, texture->pages[0].bytes);
        *width = texture->width;
        *height = texture->height;
#if PSP_PERF
        perf_stats.upload_bytes += (uint64_t)texture->stored_width * texture->stored_height * sizeof(uint32_t);
#endif
    }
    psp_trace_end(started, texture ? "CG tiles load" : "CG tiles rejected");
    return texture;
}
#else
PspRenderTexture *psp_render_load_cg_tiles(const char *path, int *width, int *height)
{
    (void)path;
    (void)width;
    (void)height;
    return NULL;
}
#endif

PspRenderTexture *psp_render_texture_static_rgba(const uint32_t *pixels, int width, int height,
                                                int pixel_width, int pixel_height,
                                                PspStaticTexturePolicy policy)
{
    if (!pixels)
        return NULL;
    return create_texture(pixels, width, height, pixel_width, pixel_height, PAGE_SIZE, 0, 1, policy);
}

static PspRenderTexture *create_indexed(const uint32_t *palette, int width, int height,
                                         int pixel_width, int pixel_height)
{
    /* A 385/255 split leaves room for a neighbour on either side of the
       seam while keeping the right page within a 256-texel pitch. */
    int split = pixel_width == 640 && pixel_height == 480 ? 385 : 0;
    int columns = split ? 2 : 1;
    if (!palette || pixel_width <= 0 || pixel_height <= 0 ||
        (!split && pixel_width > PAGE_SIZE) || pixel_height > PAGE_SIZE ||
        width < pixel_width || height < pixel_height)
        return NULL;
    PspRenderTexture *texture = calloc(1, sizeof(*texture) + columns * sizeof(TexturePage));
    if (!texture)
        return NULL;
    texture->width = width;
    texture->height = height;
    texture->pixel_width = texture->stored_width = pixel_width;
    texture->pixel_height = texture->stored_height = pixel_height;
    texture->format = GU_PSM_T8;
    texture->indexed_split = split;
    texture->page_columns = columns;
    texture->page_rows = 1;
    texture->page_height = PAGE_SIZE;
    texture->pages = (TexturePage *)(texture + 1);
    for (int column = 0; column < columns; ++column) {
        int source_x = column ? split - 1 : 0;
        int copy_width = !split ? pixel_width : (column ? pixel_width - source_x : split + 1);
        TexturePage *page = &texture->pages[column];
        page->width = next_power_of_two(copy_width);
        page->height = next_power_of_two(pixel_height);
        page->pitch = page->width < 16 ? 16 : page->width;
        page->format = GU_PSM_T8;
        size_t index_bytes = (size_t)page->pitch * page->height;
        size_t palette_offset = (index_bytes + 63) & ~(size_t)63;
        page->bytes = palette_offset + 256 * sizeof(*palette);
        page->pixels = memalign(64, page->bytes);
        page->native_pixels = page->pixels != NULL;
        if (!page->pixels)
            page->pixels = GC_MALLOC_ATOMIC_UNCOLLECTABLE(page->bytes);
        if (!page->pixels) {
            psp_render_texture_destroy(texture);
            return NULL;
        }
        memset(page->pixels, 0, palette_offset);
        void *palette_copy = (uint8_t *)page->pixels + palette_offset;
        memcpy(palette_copy, palette, 256 * sizeof(*palette));
        page->palette = palette_copy;
        psp_texture_bytes += page->bytes;
    }
    return texture;
}

static void copy_indexed_rows(PspRenderTexture *texture, const uint8_t *indices, int first, int count)
{
    int width = texture->stored_width;
    int split = texture->indexed_split;
    for (int column = 0; column < texture->page_columns; ++column) {
        TexturePage *page = &texture->pages[column];
        int source_x = column ? split - 1 : 0;
        int copy_width = !split ? width : (column ? width - source_x : split + 1);
        for (int y = 0; y < count; ++y)
            memcpy((uint8_t *)page->pixels + (first + y) * page->pitch,
                   indices + y * width + source_x, copy_width);
    }
}

static void finish_indexed(PspRenderTexture *texture)
{
    for (int column = 0; column < texture->page_columns; ++column) {
        TexturePage *page = &texture->pages[column];
        sceKernelDcacheWritebackRange(page->pixels, page->bytes);
    }
#if PSP_PERF
    perf_stats.upload_bytes += (uint64_t)texture->stored_width * texture->stored_height +
                               1024 * texture->page_columns;
    sample_texture_peaks();
#endif
}

PspRenderTexture *psp_render_texture_indexed(const uint8_t *indices, const uint32_t *palette,
                                            int width, int height, int pixel_width, int pixel_height)
{
    if (!indices)
        return NULL;
    PspRenderTexture *texture = create_indexed(palette, width, height, pixel_width, pixel_height);
    if (texture) {
        copy_indexed_rows(texture, indices, 0, pixel_height);
        finish_indexed(texture);
    }
    return texture;
}

PspRenderTexture *psp_render_read_indexed_texture(FILE *file, int *width, int *height)
{
    enum { ROWS = 16, MAX_WIDTH = 640 };
    char magic[4];
    uint32_t palette[256];
    if (fread(magic, sizeof(magic), 1, file) != 1)
        return NULL;
    int w, h;
    if (memcmp(magic, "PT8W", 4) == 0) {
        w = 320;
        h = 240;
    } else if (memcmp(magic, "PT8Z", 4) == 0) {
        w = 640;
        h = 480;
    } else if (memcmp(magic, "PT8S", 4) == 0) {
        uint16_t dimensions[2];
        if (fread(dimensions, sizeof(dimensions), 1, file) != 1 ||
            dimensions[0] > PAGE_SIZE || dimensions[1] > PAGE_SIZE)
            return NULL;
        w = dimensions[0];
        h = dimensions[1];
    } else {
        return NULL;
    }
    if (fread(palette, sizeof(palette), 1, file) != 1)
        return NULL;
    PspRenderTexture *texture = create_indexed(palette, w, h, w, h);
    if (!texture)
        return NULL;
    uint8_t rows[ROWS * MAX_WIDTH];
    for (int y = 0; y < h; y += ROWS) {
        int count = smaller(ROWS, h - y);
        if (fread(rows, w, count, file) != (size_t)count) {
            psp_render_texture_destroy(texture);
            return NULL;
        }
        copy_indexed_rows(texture, rows, y, count);
    }
    finish_indexed(texture);
    *width = w;
    *height = h;
    return texture;
}

int psp_render_texture_update_palette(PspRenderTexture *texture, const uint32_t *palette)
{
    if (!texture || texture->format != GU_PSM_T8 || !palette)
        return -1;
    if (list_open && (list_samples_ram || batch_kind == 1))
        finish_list();
    size_t bytes = 256 * sizeof(*palette);
    for (int column = 0; column < texture->page_columns; ++column) {
        uint32_t *destination = texture->pages[column].palette;
        memcpy(destination, palette, bytes);
        sceKernelDcacheWritebackRange(destination, bytes);
    }
#if PSP_PERF
    perf_stats.upload_bytes += bytes * texture->page_columns;
#endif
    return 0;
}

void psp_render_texture_update(PspRenderTexture *texture, const uint32_t *pixels)
{
    if (!texture || texture->is_target || texture->format != GU_PSM_8888 || !pixels) {
        return;
    }
    if (texture == cg_art)
        release_cg_art();
    if (list_open && (list_samples_ram || batch_kind == 1))
        finish_list();
    resample_into_pages(pixels, texture->pixel_width, texture->pixel_height, texture);
#if PSP_PERF
    perf_stats.upload_bytes += (uint64_t)texture->stored_width *
                               (uint64_t)texture->stored_height * 4u;
#endif
}

PspRenderTexture *psp_render_target_create(int width, int height)
{
    if (width <= 0 || height <= 0 || width > 4096 || height > 4096) {
        return NULL;
    }
    float scale = 1.0f;
    if (width > PAGE_SIZE) {
        scale = (float)PAGE_SIZE / (float)width;
    }
    if ((float)height * scale > PAGE_SIZE) {
        scale = (float)PAGE_SIZE / (float)height;
    }
    int active_width = (int)((float)width * scale);
    int active_height = (int)((float)height * scale);
    if (active_width < 1) active_width = 1;
    if (active_height < 1) active_height = 1;
    int stored_width = next_power_of_two(active_width);
    int stored_height = next_power_of_two(active_height);
    if (stored_width > PAGE_SIZE) stored_width = PAGE_SIZE;
    if (stored_height > PAGE_SIZE) stored_height = PAGE_SIZE;
    int stride = (stored_width + 3) & ~3;
    size_t bytes = (size_t)stride * stored_height * sizeof(uint16_t);
    uintptr_t address = allocate_vram(bytes);
    if (!address) {
        printf("psp: render target allocation failed %dx%d (%zu bytes)\n", width, height, bytes);
        fflush(stdout);
        return NULL;
    }
    PspRenderTexture *texture = calloc(1, sizeof(*texture));
    if (!texture) {
        release_vram(address);
        return NULL;
    }
    texture->width = width;
    texture->height = height;
    texture->is_target = 1;
    texture->vram = address;
    texture->stored_width = stored_width;
    texture->stored_height = stored_height;
    texture->stride = stride;
    texture->active_width = active_width;
    texture->active_height = active_height;
    return texture;
}

int psp_render_target_logical_width(const PspRenderTexture *texture)
{
    return texture ? texture->width : 0;
}

int psp_render_target_logical_height(const PspRenderTexture *texture)
{
    return texture ? texture->height : 0;
}

int psp_render_target_stored_width(const PspRenderTexture *texture)
{
    return texture ? texture->active_width : 0;
}

int psp_render_target_stored_height(const PspRenderTexture *texture)
{
    return texture ? texture->active_height : 0;
}

int psp_render_target_layout(const PspRenderTexture *texture, PspRenderTargetLayout *out)
{
    if (!texture || !texture->is_target || !out) {
        return -1;
    }
    size_t row_bytes = (size_t)texture->stride * sizeof(uint16_t);
    size_t stored_bytes = row_bytes * texture->stored_height;
    *out = (PspRenderTargetLayout){
        .logical_width = texture->width,
        .logical_height = texture->height,
        .active_width = texture->active_width,
        .active_height = texture->active_height,
        .stored_width = texture->stored_width,
        .stored_height = texture->stored_height,
        .stride = texture->stride,
        .active_bytes = row_bytes * texture->active_height,
        .reserved_bytes = (stored_bytes + 63u) & ~(size_t)63u,
    };
    return 0;
}

void psp_render_texture_destroy(PspRenderTexture *texture)
{
    if (!texture) {
        return;
    }
    finish_list();
    if (texture == cg_art)
        release_cg_art();
    if (texture == cg_game)
        free_cg_snapshot();
    if (texture->is_target) {
        if (current_target == texture)
            current_target = NULL;
        release_vram(texture->vram);
    } else {
        for (int i = 0; i < texture->page_columns * texture->page_rows; ++i) {
            TexturePage *page = &texture->pages[i];
            if (!page->pixels)
                continue;
            psp_texture_bytes -= page->bytes;
            if (page->native_pixels)
                free(page->pixels);
            else
                GC_FREE(page->pixels);
        }
    }
    free(texture);
}

int psp_render_init(void)
{
    edram_size = sceGeEdramGetSize();
    if (edram_size < 2 * SCREEN_BYTES) {
        return -1;
    }
    edram = (uintptr_t)sceGeEdramGetAddr();
    back_buffer = 0;
    screen_clip_x = screen_clip_y = 0;
    screen_clip_w = PSP_RENDER_SCREEN_WIDTH;
    screen_clip_h = PSP_RENDER_SCREEN_HEIGHT;
    block_count = 1;
    blocks[0] = (VramBlock){2 * SCREEN_BYTES, edram_size - 2 * SCREEN_BYTES, 0};
    current_target = NULL;
    list_open = 0;

    sceGuInit();
    printf("[gu] sceGuInit done\n");
    fflush(stdout);
    sceGuStart(GU_DIRECT, command_list);
    list_open = 1;
    sceGuDrawBuffer(GU_PSM_5650, (void *)back_buffer, PSP_RENDER_STRIDE);
    sceGuDispBuffer(PSP_RENDER_SCREEN_WIDTH, PSP_RENDER_SCREEN_HEIGHT,
                    (void *)SCREEN_BYTES, PSP_RENDER_STRIDE);
    sceGuOffset(2048 - PSP_RENDER_SCREEN_WIDTH / 2, 2048 - PSP_RENDER_SCREEN_HEIGHT / 2);
    sceGuViewport(2048, 2048, PSP_RENDER_SCREEN_WIDTH, PSP_RENDER_SCREEN_HEIGHT);
    sceGuEnable(GU_SCISSOR_TEST);
    sceGuDisable(GU_DEPTH_TEST);
    sceGuDisable(GU_CULL_FACE);
    sceGuBlendFunc(GU_ADD, GU_SRC_ALPHA, GU_ONE_MINUS_SRC_ALPHA, 0, 0);
    finish_list();
    psp_render_begin_screen();
    psp_render_clear(0xff000000);
    psp_render_finish();
    psp_render_present();
    sceGuDisplay(GU_TRUE);
    return 0;
}

void psp_render_shutdown(void)
{
    finish_list();
    sceGuDisplay(GU_FALSE);
    sceGuTerm();
}

static void switch_target(PspRenderTexture *target)
{
    if (list_open && current_target == target)
        return;
#if PSP_PERF
    perf_stats.target_switches++;
#endif
    if (!list_open) {
        current_target = target;
        start_list();
        return;
    }
    flush_batch();
    reserve_command_space();
    if (target)
        select_texture_target(target);
    else
        select_screen();
}

void psp_render_begin_screen(void)
{
    switch_target(NULL);
}

void psp_render_screen_clip(int x, int y, int width, int height)
{
    psp_render_begin_screen();
    flush_batch();
    reserve_command_space();
    screen_clip_x = x;
    screen_clip_y = y;
    screen_clip_w = width;
    screen_clip_h = height;
    sceGuScissor(x, y, width, height);
}

void psp_render_begin_target(PspRenderTexture *target)
{
    switch_target(target && target->is_target ? target : NULL);
}

static void solid_rect(int x, int y, int width, int height, uint32_t abgr, int blend)
{
    /* Solid fills historically use conventional alpha blending when enabled. */
    batch_quad(3, NULL, NULL, blend != 0, 0, 0, 0, 0, 0,
               x, y, x + width, y + height, abgr);
}

void psp_render_clear(uint32_t abgr)
{
    if (!list_open) {
        start_list();
    }
    if (alpha_threshold >= 0) {
        solid_rect(0, 0, target_width, target_height, abgr, 0);
        return;
    }
    flush_batch();
    reserve_command_space();
    sceGuClearColor(abgr);
    sceGuClear(GU_COLOR_BUFFER_BIT);
}

void psp_render_fill(int x, int y, int width, int height, uint32_t abgr, int blend)
{
    if (width <= 0 || height <= 0 || x <= -width || y <= -height ||
        x >= target_width || y >= target_height) {
        return;
    }
    if (x < 0) { width += x; x = 0; }
    if (y < 0) { height += y; y = 0; }
    solid_rect(x, y, smaller(width, target_width - x), smaller(height, target_height - y),
               abgr, blend);
}

static void page_draw(const TexturePage *page, int source_x, int source_y,
                      int source_width, int source_height,
                      int dest_x, int dest_y, int dest_width, int dest_height,
                      uint32_t color, int blend, int linear)
{
    batch_quad(1, page, NULL, blend, linear, source_x, source_y,
               source_x + source_width, source_y + source_height,
               dest_x, dest_y, dest_x + dest_width, dest_y + dest_height, color);
}

static void target_draw(PspRenderTexture *texture,
                        int source_x, int source_y, int source_width, int source_height,
                        int dest_x, int dest_y, int dest_width, int dest_height,
                        uint32_t color, int blend, int linear)
{
    int u0 = (int)((int64_t)source_x * texture->active_width / texture->width);
    int v0 = (int)((int64_t)source_y * texture->active_height / texture->height);
    int u1 = (int)((int64_t)(source_x + source_width) * texture->active_width / texture->width);
    int v1 = (int)((int64_t)(source_y + source_height) * texture->active_height / texture->height);
    batch_quad(2, NULL, texture, blend, linear, u0, v0, u1, v1,
               dest_x, dest_y, dest_x + dest_width, dest_y + dest_height, color);
}

int psp_render_rect_visible(int x, int y, int width, int height)
{
    int clip_x = current_target ? 0 : screen_clip_x;
    int clip_y = current_target ? 0 : screen_clip_y;
    int clip_w = current_target ? target_width : screen_clip_w;
    int clip_h = current_target ? target_height : screen_clip_h;
    /* A fully clipped quad cannot contribute pixels; keep edge quads and
       their original UVs so filtering and rasterization stay unchanged. */
    return width > 0 && height > 0 && x >= clip_x - width && y >= clip_y - height &&
           x <= clip_x + clip_w && y <= clip_y + clip_h;
}

void psp_render_draw(PspRenderTexture *texture,
                     int source_x, int source_y, int source_width, int source_height,
                     int dest_x, int dest_y, int dest_width, int dest_height,
                     uint32_t color_abgr, int blend, int linear)
{
    if (!texture || source_width <= 0 || source_height <= 0 ||
        !psp_render_rect_visible(dest_x, dest_y, dest_width, dest_height))
        return;
    if (source_x < 0) {
        int trim = -source_x;
        if (trim >= source_width) return;
        int original_width = source_width;
        int original_dest_width = dest_width;
        dest_x += (int)((int64_t)original_dest_width * trim / original_width);
        dest_width = (int)((int64_t)original_dest_width * (original_width - trim) / original_width);
        source_width -= trim;
        source_x = 0;
    }
    if (source_y < 0) {
        int trim = -source_y;
        if (trim >= source_height) return;
        int original_height = source_height;
        int original_dest_height = dest_height;
        dest_y += (int)((int64_t)original_dest_height * trim / original_height);
        dest_height = (int)((int64_t)original_dest_height * (original_height - trim) / original_height);
        source_height -= trim;
        source_y = 0;
    }
    if (source_x + source_width > texture->width) {
        source_width = texture->width - source_x;
    }
    if (source_y + source_height > texture->height) {
        source_height = texture->height - source_y;
    }
    if (source_width <= 0 || source_height <= 0) {
        return;
    }
    if (texture->is_target) {
        if (texture == current_target)
            return;
        target_draw(texture, source_x, source_y, source_width, source_height,
                    dest_x, dest_y, dest_width, dest_height, color_abgr, blend, linear);
        return;
    }
    if (texture->page_columns == 1 && !texture->indexed_split &&
        texture->width == texture->stored_width && texture->height == texture->stored_height) {
        int row = source_y / texture->page_height;
        int page_y = source_y - row * texture->page_height;
        if (source_height <= texture->page_height - page_y) {
            /* Most native tile quads lie within one page. No resampling or
               proportional destination splits are needed for these draws. */
            page_draw(&texture->pages[row], source_x, page_y, source_width, source_height,
                      dest_x, dest_y, dest_width, dest_height, color_abgr, blend, linear);
            return;
        }
    }
    /* RGBA uploads bound logical coordinates to 8192 and storage to 512. */
    int stored_left = source_x * texture->stored_width / texture->width;
    int stored_right = (source_x + source_width) * texture->stored_width / texture->width;
    int stored_top = source_y * texture->stored_height / texture->height;
    int stored_bottom = (source_y + source_height) * texture->stored_height / texture->height;
    if (stored_right > texture->stored_width) stored_right = texture->stored_width;
    if (stored_bottom > texture->stored_height) stored_bottom = texture->stored_height;
    if (stored_right <= stored_left || stored_bottom <= stored_top) {
        return;
    }
    int stored_width = stored_right - stored_left;
    int stored_height = stored_bottom - stored_top;
    if (texture->page_columns == 1 && texture->page_rows == 1) {
        page_draw(texture->pages, stored_left, stored_top, stored_width, stored_height,
                  dest_x, dest_y, dest_width, dest_height, color_abgr, blend, linear);
        return;
    }
    int page_width = texture->indexed_split ? texture->indexed_split : PAGE_SIZE;
    for (int y = stored_top; y < stored_bottom;) {
        int page_row = y / texture->page_height;
        int end_y = smaller(stored_bottom, (page_row + 1) * texture->page_height);
        for (int x = stored_left; x < stored_right;) {
            int page_column = x / page_width;
            int end_x = smaller(stored_right, (page_column + 1) * page_width);
            const TexturePage *page = &texture->pages[page_row * texture->page_columns + page_column];
            int dest_left = dest_x + (int)((int64_t)(x - stored_left) * dest_width / stored_width);
            int dest_right = dest_x + (int)((int64_t)(end_x - stored_left) * dest_width / stored_width);
            int dest_top = dest_y + (int)((int64_t)(y - stored_top) * dest_height / stored_height);
            int dest_bottom = dest_y + (int)((int64_t)(end_y - stored_top) * dest_height / stored_height);
            if (dest_right > dest_left && dest_bottom > dest_top) {
                int gutter = texture->indexed_split && page_column ? 1 : 0;
                page_draw(page, x % page_width + gutter, y % texture->page_height, end_x - x, end_y - y,
                          dest_left, dest_top, dest_right - dest_left, dest_bottom - dest_top,
                          color_abgr, blend, linear);
            }
            x = end_x;
        }
        y = end_y;
    }
}

int psp_render_copy_target(PspRenderTexture *dest, const PspRenderTexture *source)
{
    if (!source || !dest || source == dest || !source->is_target || !dest->is_target ||
        source->active_width != dest->active_width || source->active_height != dest->active_height)
        return -1;
    if (!list_open)
        start_list();
    flush_batch();
    reserve_command_space();
    sceGuCopyImage(GU_PSM_5650, 0, 0, source->active_width, source->active_height,
                   source->stride, (void *)(edram + source->vram),
                   0, 0, dest->stride, (void *)(edram + dest->vram));
    sceGuTexSync();
    return 0;
}

int psp_render_capture_screen(PspRenderTexture *target, int x, int y, int width, int height)
{
    if (!target || !target->is_target || x < 0 || y < 0 || width <= 0 ||
        height <= 0 || width > PSP_RENDER_SCREEN_WIDTH - x ||
        height > PSP_RENDER_SCREEN_HEIGHT - y)
        return -1;
    // Sample the displayed buffer; the renderer never writes it before the next swap.
    PspRenderTexture front = {
        .width = PSP_RENDER_SCREEN_WIDTH, .height = PSP_RENDER_SCREEN_HEIGHT, .is_target = 1,
        .vram = back_buffer == 0 ? SCREEN_BYTES : 0,
        .stored_width = PSP_RENDER_STRIDE, .stored_height = 512, .stride = PSP_RENDER_STRIDE,
        .active_width = PSP_RENDER_SCREEN_WIDTH, .active_height = PSP_RENDER_SCREEN_HEIGHT,
    };
    psp_render_begin_target(target);
    target_draw(&front, x, y, width, height, 0, 0,
                target->active_width, target->active_height, 0xffffffffu, 0, 0);
    flush_batch();  // front is a stack descriptor; queued GE commands only retain its VRAM address.
    return 0;
}

void psp_render_finish(void)
{
    finish_list();
}

void psp_render_alpha_threshold(int threshold)
{
    flush_batch();
    alpha_threshold = threshold;
    reserve_command_space();
    apply_alpha_state();
}

void psp_render_present(void)
{
#if PSP_PERF
    perf_stats.present_syncs += finish_list();
    uint64_t started = perf_now_us();
#else
    finish_list();
#endif
    sceDisplayWaitVblankStart();
#if PSP_PERF
    uint64_t finished = perf_now_us();
    perf_timings.vblank_us += finished - started;
    psp_trace_span(started, finished, "Wait vblank");
#endif
    back_buffer = (uintptr_t)sceGuSwapBuffers();
    current_target = NULL;
    psp_render_begin_screen();
}

static uint32_t expand565(uint16_t pixel)
{
    unsigned r = pixel & 31;
    unsigned g = (pixel >> 5) & 63;
    unsigned b = pixel >> 11;
    return 0xff000000u | ((b << 3 | b >> 2) << 16) |
           ((g << 2 | g >> 4) << 8) | (r << 3 | r >> 2);
}

unsigned char *psp_render_readback_workspace(size_t *size)
{
    /* read_target_rgb565 waits for the GE, and its callers consume the pixels
       before returning. No display list retains this buffer between calls. */
    *size = sizeof(readback);
    return (unsigned char *)readback;
}

static void read_target_rgb565(PspRenderTexture *target, int x, int y, int width, int height)
{
#if PSP_PERF
    uint64_t started = perf_now_us();
    perf_stats.readbacks++;
    perf_stats.readback_syncs += finish_list();
#else
    finish_list();
#endif
    sceKernelDcacheWritebackInvalidateRange(readback, width * height * sizeof(uint16_t));
    sceGuStart(GU_DIRECT, command_list);
    list_open = 1;
    sceGuCopyImage(GU_PSM_5650, x, y, width, height, target->stride,
                   (void *)(edram + target->vram), 0, 0, width, readback);
#if PSP_PERF
    perf_stats.readback_syncs += finish_list();
    perf_timings.readback_us += perf_now_us() - started;
#else
    finish_list();
#endif
}

enum {
    MASK_WIDTH = 640, MASK_HEIGHT = 480, MASK_STORED_WIDTH = 512, MASK_STORED_HEIGHT = 384,
    MASK_PAGE_HEIGHT = 64
};

PspRenderTexture *psp_render_masked_overlay_create(PspRenderTexture *source)
{
    if (source && (!source->is_target || source->width != MASK_WIDTH ||
                   source->height != MASK_HEIGHT || source->active_width != MASK_STORED_WIDTH ||
                   source->active_height != MASK_STORED_HEIGHT))
        return NULL;
    PspRenderTexture *overlay = create_texture(NULL, MASK_WIDTH, MASK_HEIGHT,
                                                MASK_STORED_WIDTH, MASK_STORED_HEIGHT,
                                                MASK_PAGE_HEIGHT, 0, 0, PSP_TEXTURE_ALLOW_5650);
    if (!overlay || !source)
        return overlay;
    read_target_rgb565(source, 0, 0, MASK_STORED_WIDTH, MASK_STORED_HEIGHT);
    int sx0[MASK_STORED_WIDTH], sx1[MASK_STORED_WIDTH];
    for (int x = 0; x < MASK_STORED_WIDTH; ++x) {
        sx0[x] = (x * 5 / 4) * 4 / 5;
        sx1[x] = (((x + 1) * 5 / 4) - 1) * 4 / 5;
    }
    // Match the old nearest readback expansion followed by the RGBA box filter.
    for (int y = 0; y < MASK_STORED_HEIGHT; ++y) {
        int sy0 = (y * 5 / 4) * 4 / 5, sy1 = (((y + 1) * 5 / 4) - 1) * 4 / 5;
        const uint16_t *top = readback + sy0 * MASK_STORED_WIDTH;
        const uint16_t *bottom = readback + sy1 * MASK_STORED_WIDTH;
        TexturePage *page = &overlay->pages[y / MASK_PAGE_HEIGHT];
        uint32_t *dst = (uint32_t *)page->pixels + (y % MASK_PAGE_HEIGHT) * page->pitch;
        for (int x = 0; x < MASK_STORED_WIDTH; ++x) {
            uint32_t box[4] = {expand565(top[sx0[x]]), expand565(top[sx1[x]]),
                               expand565(bottom[sx0[x]]), expand565(bottom[sx1[x]])};
            sample_box(box, 2, 0, 0, 2, 2, &dst[x]);
        }
    }
    return overlay;
}

static inline void set_mask_alpha(uint32_t *pixel, unsigned alpha)
{
    *pixel = (*pixel & 0x00ffffffu) | (alpha << 24);
}

void psp_render_masked_overlay_alpha(PspRenderTexture *overlay, const uint8_t *red,
                                     const uint8_t *alpha)
{
    if (list_open && (list_samples_ram || batch_kind == 1))
        finish_list();
    // At 5:4, each group of four outputs covers 1, 1, 1, 2 inputs on both axes.
    for (int y = 0; y < MASK_STORED_HEIGHT; ++y) {
        const uint8_t *top = red + (y * 5 / 4) * MASK_WIDTH;
        TexturePage *page = &overlay->pages[y / MASK_PAGE_HEIGHT];
        uint32_t *dst = (uint32_t *)page->pixels + (y % MASK_PAGE_HEIGHT) * page->pitch;
        if (y % 4 != 3) {
            for (int x = 0; x < MASK_WIDTH; x += 5, dst += 4) {
                set_mask_alpha(dst, alpha[top[x]]);
                set_mask_alpha(dst + 1, alpha[top[x + 1]]);
                set_mask_alpha(dst + 2, alpha[top[x + 2]]);
                set_mask_alpha(dst + 3, (alpha[top[x + 3]] + alpha[top[x + 4]]) >> 1);
            }
        } else {
            const uint8_t *bottom = top + MASK_WIDTH;
            for (int x = 0; x < MASK_WIDTH; x += 5, dst += 4) {
                set_mask_alpha(dst, (alpha[top[x]] + alpha[bottom[x]]) >> 1);
                set_mask_alpha(dst + 1, (alpha[top[x + 1]] + alpha[bottom[x + 1]]) >> 1);
                set_mask_alpha(dst + 2, (alpha[top[x + 2]] + alpha[bottom[x + 2]]) >> 1);
                unsigned sum = alpha[top[x + 3]] + alpha[top[x + 4]] +
                               alpha[bottom[x + 3]] + alpha[bottom[x + 4]];
                set_mask_alpha(dst + 3, sum >> 2);
            }
        }
    }
    for (int i = 0; i < overlay->page_rows; ++i)
        sceKernelDcacheWritebackRange(overlay->pages[i].pixels, overlay->pages[i].bytes);
#if PSP_PERF
    perf_stats.upload_bytes += MASK_STORED_WIDTH * MASK_STORED_HEIGHT * sizeof(uint32_t);
#endif
}

int psp_render_read(PspRenderTexture *target, int x, int y, int width, int height,
                    uint32_t *pixels, int pitch)
{
    if (!target || !target->is_target || !pixels || width <= 0 || height <= 0) {
        return -1;
    }
    int stored_x = (int)((int64_t)x * target->active_width / target->width);
    int stored_y = (int)((int64_t)y * target->active_height / target->height);
    int stored_w = (int)((int64_t)width * target->active_width / target->width);
    int stored_h = (int)((int64_t)height * target->active_height / target->height);
    if (stored_x < 0) stored_x = 0;
    if (stored_y < 0) stored_y = 0;
    if (stored_w > target->active_width - stored_x) stored_w = target->active_width - stored_x;
    if (stored_h > target->active_height - stored_y) stored_h = target->active_height - stored_y;
    if (stored_w <= 0 || stored_h <= 0) {
        return -1;
    }
    read_target_rgb565(target, stored_x, stored_y, stored_w, stored_h);
    for (int row = 0; row < height; ++row) {
        int source_row = (int)((int64_t)(y + row) * target->active_height / target->height) - stored_y;
        if (source_row < 0) source_row = 0;
        if (source_row >= stored_h) source_row = stored_h - 1;
        for (int column = 0; column < width; ++column) {
            int source_column = (int)((int64_t)(x + column) * target->active_width / target->width) - stored_x;
            if (source_column < 0) source_column = 0;
            if (source_column >= stored_w) source_column = stored_w - 1;
            pixels[(size_t)row * pitch + column] = expand565(readback[source_row * stored_w + source_column]);
        }
    }
    return 0;
}

void psp_render_screen_size(int *width, int *height)
{
    if (width) *width = PSP_RENDER_SCREEN_WIDTH;
    if (height) *height = PSP_RENDER_SCREEN_HEIGHT;
}

void psp_render_stats_snapshot(PspRenderStats *out)
{
    if (!out) {
        return;
    }
#if PSP_PERF
    *out = perf_stats;
    uint64_t free_bytes = perf_edram_free_bytes();
    out->texture_bytes = (uint64_t)psp_texture_bytes;
    out->edram_free = free_bytes;
    out->edram_used = edram_size > free_bytes ? (uint64_t)edram_size - free_bytes : 0;
    out->edram_high = perf_edram_high;
#else
    memset(out, 0, sizeof(*out));
#endif
}

void psp_render_timings_snapshot(PspRenderTimings *out)
{
    if (!out) {
        return;
    }
    *out = perf_timings;
}

void psp_render_timings_reset(void)
{
    memset(&perf_timings, 0, sizeof(perf_timings));
}

int psp_render_current_is_screen(void)
{
    return current_target == NULL;
}
