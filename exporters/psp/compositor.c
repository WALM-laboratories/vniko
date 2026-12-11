#include "compositor.h"

#include <malloc.h>
#include <pspdisplay.h>
#include <pspge.h>
#include <pspgu.h>
#include <psputils.h>
#include <stddef.h>
#include <stdlib.h>
#include <string.h>

enum {
    PAGE_SIZE = 512,
    MIN_RGBA_PITCH = 4,
    COMMAND_MARGIN = 256,
    STRIDE = 512,
    SCREEN_BYTES = STRIDE * PSP_SCREEN_HEIGHT * sizeof(uint16_t),
    GAME_OFFSET = 2 * SCREEN_BYTES,
    GAME_TEXTURE_HEIGHT = 512,
    VRAM_BYTES = GAME_OFFSET + STRIDE * GAME_TEXTURE_HEIGHT * sizeof(uint32_t)
};

typedef struct {
    int width, height;
    int pitch;
    uint32_t *pixels;
} TexturePage;

struct PspTexture {
    int width, height;
    int columns, rows;
    TexturePage pages[];
};

static uint32_t command_list[32768] __attribute__((aligned(64)));
static uint16_t screen_readback[32] __attribute__((aligned(64)));
static uintptr_t edram;
static uintptr_t back_buffer;
static PspCompositorTarget current_target;
static int target_width;
static int target_height;

static int smaller(int a, int b)
{
    return a < b ? a : b;
}

static int texture_dimension(int size)
{
    int dimension = 1;
    while (dimension < size) {
        dimension *= 2;
    }
    return dimension;
}

void psp_texture_destroy(PspTexture *texture)
{
    if (!texture) {
        return;
    }
    for (int i = 0; i < texture->columns * texture->rows; ++i) {
        free(texture->pages[i].pixels);
    }
    free(texture);
}

PspTexture *psp_texture_create(const uint32_t *pixels, int width, int height)
{
    if (!pixels || width <= 0 || height <= 0 || width > 8192 || height > 8192) {
        return NULL;
    }
    int columns = (width + PAGE_SIZE - 1) / PAGE_SIZE;
    int rows = (height + PAGE_SIZE - 1) / PAGE_SIZE;
    PspTexture *texture = calloc(1, sizeof(*texture) + columns * rows * sizeof(TexturePage));
    if (!texture) {
        return NULL;
    }
    texture->width = width;
    texture->height = height;
    texture->columns = columns;
    texture->rows = rows;

    for (int row = 0; row < rows; ++row) {
        for (int column = 0; column < columns; ++column) {
            int x = column * PAGE_SIZE;
            int y = row * PAGE_SIZE;
            int copy_width = smaller(PAGE_SIZE, width - x);
            int copy_height = smaller(PAGE_SIZE, height - y);
            TexturePage *page = &texture->pages[row * columns + column];
            page->width = texture_dimension(copy_width);
            page->height = texture_dimension(copy_height);
            page->pitch = page->width < MIN_RGBA_PITCH ? MIN_RGBA_PITCH : page->width;
            size_t bytes = page->pitch * page->height * sizeof(*page->pixels);
            page->pixels = memalign(64, bytes);
            if (!page->pixels) {
                psp_texture_destroy(texture);
                return NULL;
            }
            memset(page->pixels, 0, bytes);
            for (int line = 0; line < copy_height; ++line) {
                memcpy(page->pixels + line * page->pitch, pixels + (y + line) * width + x,
                       copy_width * sizeof(*pixels));
            }
            sceKernelDcacheWritebackRange(page->pixels, bytes);
        }
    }
    return texture;
}

int psp_compositor_init(void)
{
    if (sceGeEdramGetSize() < VRAM_BYTES) {
        return -1;
    }
    edram = (uintptr_t)sceGeEdramGetAddr();
    back_buffer = 0;
    sceGuInit();
    sceGuStart(GU_DIRECT, command_list);
    sceGuDrawBuffer(GU_PSM_5650, (void *)back_buffer, STRIDE);
    sceGuDispBuffer(PSP_SCREEN_WIDTH, PSP_SCREEN_HEIGHT, (void *)SCREEN_BYTES, STRIDE);
    sceGuOffset(2048 - PSP_SCREEN_WIDTH / 2, 2048 - PSP_SCREEN_HEIGHT / 2);
    sceGuViewport(2048, 2048, PSP_SCREEN_WIDTH, PSP_SCREEN_HEIGHT);
    sceGuEnable(GU_SCISSOR_TEST);
    sceGuDisable(GU_DEPTH_TEST);
    sceGuDisable(GU_CULL_FACE);
    sceGuBlendFunc(GU_ADD, GU_SRC_ALPHA, GU_ONE_MINUS_SRC_ALPHA, 0, 0);
    psp_compositor_finish();
    psp_compositor_begin(PSP_COMPOSITOR_SCREEN);
    psp_compositor_clear(0xff000000);
    psp_compositor_finish();
    psp_compositor_present();
    sceGuDisplay(GU_TRUE);
    return 0;
}

void psp_compositor_destroy(void)
{
    sceGuDisplay(GU_FALSE);
    sceGuTerm();
}

static void select_target(PspCompositorTarget target)
{
    current_target = target;
    if (target == PSP_COMPOSITOR_GAME) {
        sceGuDrawBufferList(GU_PSM_8888, (void *)GAME_OFFSET, STRIDE);
        target_width = PSP_GAME_WIDTH;
        target_height = PSP_GAME_HEIGHT;
    } else {
        sceGuDrawBufferList(GU_PSM_5650, (void *)back_buffer, STRIDE);
        target_width = PSP_SCREEN_WIDTH;
        target_height = PSP_SCREEN_HEIGHT;
    }
    sceGuScissor(0, 0, target_width, target_height);
}

void psp_compositor_begin(PspCompositorTarget target)
{
    sceGuStart(GU_DIRECT, command_list);
    select_target(target);
}

static void reserve_command_space(void)
{
    // Leave room for the largest single draw (including its vertices)
    // and the list terminator. A new GU_DIRECT list restores the screen.
    if ((size_t)sceGuCheckList() >= sizeof(command_list) - COMMAND_MARGIN) {
        psp_compositor_finish();
        psp_compositor_begin(current_target);
    }
}

void psp_compositor_target(PspCompositorTarget target)
{
    reserve_command_space();
    select_target(target);
}

static void solid_rect(int x, int y, int width, int height, uint32_t abgr)
{
    typedef struct {
        uint32_t color;
        int16_t x, y, z;
        uint16_t padding;
    } Vertex;
    Vertex *vertices = sceGuGetMemory(2 * sizeof(*vertices));
    vertices[0] = (Vertex){abgr, x, y, 0, 0};
    vertices[1] = (Vertex){abgr, x + width, y + height, 0, 0};
    sceGuDisable(GU_TEXTURE_2D);
    sceGuDrawArray(GU_SPRITES, GU_COLOR_8888 | GU_VERTEX_16BIT | GU_TRANSFORM_2D,
                   2, NULL, vertices);
}

void psp_compositor_clear(uint32_t abgr)
{
    reserve_command_space();
    sceGuDisable(GU_BLEND);
    solid_rect(0, 0, target_width, target_height, abgr);
}

void psp_compositor_fill(int x, int y, int width, int height, uint32_t abgr)
{
    if (width <= 0 || height <= 0 || x <= -width || y <= -height ||
        x >= target_width || y >= target_height) {
        return;
    }
    if (x < 0) {
        width += x;
        x = 0;
    }
    if (y < 0) {
        height += y;
        y = 0;
    }
    reserve_command_space();
    sceGuEnable(GU_BLEND);
    solid_rect(x, y, smaller(width, target_width - x), smaller(height, target_height - y), abgr);
}

static void textured_rect(int texture_width, int texture_height, int pitch, const void *pixels,
                          int source_x, int source_y, int width, int height,
                          int dest_x, int dest_y, int alpha)
{
    typedef struct {
        int16_t u, v;
        int16_t x, y, z;
    } Vertex;
    reserve_command_space();
    Vertex *vertices = sceGuGetMemory(2 * sizeof(*vertices));
    vertices[0] = (Vertex){source_x, source_y, dest_x, dest_y, 0};
    vertices[1] = (Vertex){source_x + width, source_y + height, dest_x + width, dest_y + height, 0};
    if (alpha) {
        sceGuEnable(GU_BLEND);
    } else {
        sceGuDisable(GU_BLEND);
    }
    sceGuEnable(GU_TEXTURE_2D);
    sceGuTexMode(GU_PSM_8888, 0, 0, GU_FALSE);
    sceGuTexImage(0, texture_width, texture_height, pitch, pixels);
    sceGuTexFunc(GU_TFX_REPLACE, alpha ? GU_TCC_RGBA : GU_TCC_RGB);
    sceGuTexFilter(GU_NEAREST, GU_NEAREST);
    sceGuTexWrap(GU_CLAMP, GU_CLAMP);
    sceGuDrawArray(GU_SPRITES, GU_TEXTURE_16BIT | GU_VERTEX_16BIT | GU_TRANSFORM_2D,
                   2, NULL, vertices);
}

void psp_compositor_draw_game(void)
{
    const int left = (PSP_SCREEN_WIDTH - PSP_GAME_WIDTH) / 2;
    const int top = (PSP_SCREEN_HEIGHT - PSP_GAME_HEIGHT) / 2;
    textured_rect(STRIDE, GAME_TEXTURE_HEIGHT, STRIDE, (void *)(edram + GAME_OFFSET),
                  0, 0, PSP_GAME_WIDTH, PSP_GAME_HEIGHT, left, top, 0);
}

void psp_compositor_draw_texture(const PspTexture *texture, int source_x, int source_y,
                                 int width, int height, int dest_x, int dest_y)
{
    if (!texture || source_x < 0 || source_y < 0 || width <= 0 || height <= 0 ||
        width > texture->width - source_x || height > texture->height - source_y ||
        dest_x <= -width || dest_x >= target_width || dest_y <= -height || dest_y >= target_height) {
        return;
    }
    if (dest_x < 0) {
        source_x -= dest_x;
        width += dest_x;
        dest_x = 0;
    }
    if (dest_y < 0) {
        source_y -= dest_y;
        height += dest_y;
        dest_y = 0;
    }
    int right = source_x + smaller(width, target_width - dest_x);
    int bottom = source_y + smaller(height, target_height - dest_y);
    for (int y = source_y; y < bottom;) {
        int page_row = y / PAGE_SIZE;
        int end_y = smaller(bottom, (page_row + 1) * PAGE_SIZE);
        for (int x = source_x; x < right;) {
            int page_column = x / PAGE_SIZE;
            int end_x = smaller(right, (page_column + 1) * PAGE_SIZE);
            const TexturePage *page = &texture->pages[page_row * texture->columns + page_column];
            textured_rect(page->width, page->height, page->pitch, page->pixels, x % PAGE_SIZE, y % PAGE_SIZE,
                          end_x - x, end_y - y, dest_x + x - source_x, dest_y + y - source_y, 1);
            x = end_x;
        }
        y = end_y;
    }
}

void psp_compositor_finish(void)
{
    sceGuFinish();
    sceGuSync(GU_SYNC_FINISH, GU_SYNC_WHAT_DONE);
}

void psp_compositor_snapshot(uint32_t pixels[PSP_GAME_WIDTH * PSP_GAME_HEIGHT])
{
    sceKernelDcacheWritebackInvalidateRange(pixels, PSP_GAME_WIDTH * PSP_GAME_HEIGHT * sizeof(*pixels));
    sceGuStart(GU_DIRECT, command_list);
    // A GE transfer makes GPU writes visible in RAM, including in PPSSPP.
    sceGuCopyImage(GU_PSM_8888, 0, 0, PSP_GAME_WIDTH, PSP_GAME_HEIGHT, STRIDE,
                   (void *)(edram + GAME_OFFSET), 0, 0, PSP_GAME_WIDTH, pixels);
    psp_compositor_finish();
}

uint32_t psp_compositor_screen_pixel(int x, int y)
{
    sceKernelDcacheWritebackInvalidateRange(screen_readback, sizeof(screen_readback));
    sceGuStart(GU_DIRECT, command_list);
    sceGuCopyImage(GU_PSM_5650, x, y, 1, 1, STRIDE, (void *)(edram + back_buffer),
                   0, 0, 32, screen_readback);
    psp_compositor_finish();
    uint16_t pixel = screen_readback[0];
    unsigned r = pixel & 31;
    unsigned g = (pixel >> 5) & 63;
    unsigned b = pixel >> 11;
    return 0xff000000u | ((b << 3 | b >> 2) << 16) |
           ((g << 2 | g >> 4) << 8) | (r << 3 | r >> 2);
}

void psp_compositor_present(void)
{
    sceDisplayWaitVblankStart();
    back_buffer = (uintptr_t)sceGuSwapBuffers();
}
