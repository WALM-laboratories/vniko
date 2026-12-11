#include "SDL2/SDL.h"

#include <pspctrl.h>
#include <stdio.h>
#include <pspdebug.h>
#include <pspkernel.h>
#include <stdatomic.h>
#include <stddef.h>
#include <stdlib.h>
#include <string.h>

#include "psp_render.h"
#include "psp_perf.h"
#include "render_math.h"

extern unsigned long psp_gc_heap_size(void);
extern unsigned long psp_gc_free_bytes(void);

struct SDL_Window {
    int width, height;
    uint32_t flags;
};

struct SDL_GameController {
    int attached;
};

struct SDL_Texture {
    int width, height;
    int access;
    int blend;
    int scale;
    uint8_t alpha;
    uint8_t red, green, blue;
    PspRenderTexture *render;
};

struct SDL_Renderer {
    int logical_width, logical_height;
    int screen_logical_width, screen_logical_height;
    uint8_t red, green, blue, alpha;
    int blend;
    SDL_Texture *target;
    PspRenderMap map;
    PspRenderMap before_camera;
};

static SDL_Window window = {480, 272, SDL_WINDOW_INPUT_FOCUS | SDL_WINDOW_SHOWN};

enum {
    UI_CACHE_TUTORIAL = 3,
    UI_CACHE_LAYERS = 4,
    UI_CACHE_COMMANDS = 256,
    UI_TUTORIAL_COMMANDS = 1280,
    UI_CACHE_KEY = 2048
};
typedef struct {
    PspRenderTexture *texture;
    SDL_Rect src, dst;
    uint32_t color;
    int blend, linear;
} UiCommand;

typedef struct {
    char key[UI_CACHE_KEY];
    PspRenderMap map;
    UiCommand *commands;
    int capacity, count, valid;
    unsigned used_frame;
} UiLayer;

static UiLayer ui_layers[UI_CACHE_LAYERS];
static UiCommand ui_commands[UI_CACHE_TUTORIAL][UI_CACHE_COMMANDS];
static UiCommand tutorial_commands[UI_TUTORIAL_COMMANDS];
static UiLayer *ui_recording;
static unsigned ui_frame;

static void ui_command(UiCommand command)
{
    if (ui_recording) {
        if (ui_recording->count == ui_recording->capacity) {
            ui_recording = NULL;
        } else {
            ui_recording->commands[ui_recording->count++] = command;
        }
    }
}
static SDL_Renderer renderer;
static SDL_GameController controller = {1};
static uint8_t keyboard[SDL_NUM_SCANCODES];
static atomic_int quit_requested;
static int pad_ready;

static uint32_t abgr(uint8_t r, uint8_t g, uint8_t b, uint8_t a)
{
    return ((uint32_t)a << 24) | ((uint32_t)b << 16) | ((uint32_t)g << 8) | r;
}

static void update_render_map(void)
{
    int logical_width = renderer.logical_width > 0 ? renderer.logical_width : 480;
    int logical_height = renderer.logical_height > 0 ? renderer.logical_height : 272;
    int width = PSP_RENDER_SCREEN_WIDTH;
    int height = PSP_RENDER_SCREEN_HEIGHT;
    if (renderer.target && renderer.target->render) {
        width = psp_render_target_stored_width(renderer.target->render);
        height = psp_render_target_stored_height(renderer.target->render);
    }
    renderer.map = psp_render_map_init(logical_width, logical_height, width, height);
}

static void begin_current(void)
{
    if (renderer.target && renderer.target->render) {
        psp_render_begin_target(renderer.target->render);
    } else {
        psp_render_begin_screen();
    }
}

static void sample_pad(SceCtrlData *pad)
{
    if (!pad_ready) {
        sceCtrlSetSamplingCycle(0);
        sceCtrlSetSamplingMode(PSP_CTRL_MODE_ANALOG);
        pad_ready = 1;
    }
    memset(pad, 0, sizeof(*pad));
    sceCtrlPeekBufferPositive(pad, 1);
    /* Profiler chords must not also click, mash text or open a menu. */
    pad->Buttons &= ~psp_perf_consumed_buttons();
}

int SDL_Init(uint32_t flags)
{
    (void)flags;
    memset(&renderer, 0, sizeof(renderer));
    renderer.logical_width = 480;
    renderer.logical_height = 272;
    update_render_map();
    renderer.red = renderer.green = renderer.blue = renderer.alpha = 255;
    renderer.blend = SDL_BLENDMODE_BLEND;
    if (psp_render_init() != 0) {
        printf("[sdl] render init failed\n");
        return -1;
    }
    return 0;
}

int SDL_InitSubSystem(uint32_t flags)
{
    if (flags & SDL_INIT_GAMECONTROLLER) {
        SceCtrlData pad;
        sample_pad(&pad);
        return 0;
    }
    return 0;
}

void SDL_Quit(void)
{
    psp_render_shutdown();
}

char *SDL_GetError(void)
{
    return "PSP SDL shim";
}

char *SDL_GetCurrentVideoDriver(void)
{
    return "psp";
}

SDL_Window *SDL_CreateWindow(const char *title, int x, int y, int w, int h, uint32_t flags)
{
    (void)title;
    (void)x;
    (void)y;
    window.width = w;
    window.height = h;
    window.flags = flags | SDL_WINDOW_INPUT_FOCUS;
    return &window;
}

void SDL_DestroyWindow(SDL_Window *target)
{
    (void)target;
}

void SDL_ShowWindow(SDL_Window *target)
{
    (void)target;
}

void SDL_SetWindowSize(SDL_Window *target, int w, int h)
{
    (void)target;
    (void)w;
    (void)h;
}

int SDL_SetWindowFullscreen(SDL_Window *target, uint32_t flags)
{
    (void)target;
    (void)flags;
    return 0;
}

uint32_t SDL_GetWindowFlags(SDL_Window *target)
{
    (void)target;
    return SDL_WINDOW_INPUT_FOCUS;
}

SDL_Renderer *SDL_CreateRenderer(SDL_Window *target, int index, uint32_t flags)
{
    (void)target;
    (void)index;
    (void)flags;
    return &renderer;
}

void SDL_DestroyRenderer(SDL_Renderer *target)
{
    (void)target;
}

int SDL_RenderSetLogicalSize(SDL_Renderer *target, int w, int h)
{
    if (!target || w <= 0 || h <= 0) {
        printf("[sdl] logical size rejected %p %d %d\n", (void *)target, w, h);
        fflush(stdout);
        return -1;
    }
    target->logical_width = w;
    target->logical_height = h;
    update_render_map();
    return 0;
}

void SDL_RenderGetLogicalSize(SDL_Renderer *target, int *w, int *h)
{
    if (!target) {
        return;
    }
    if (w) *w = target->logical_width;
    if (h) *h = target->logical_height;
}

int SDL_GetRendererOutputSize(SDL_Renderer *target, int *w, int *h)
{
    (void)target;
    psp_render_screen_size(w, h);
    return 0;
}

int psp_sdl_window_area(SDL_Renderer *target, int x, int y, int w, int h, SDL_Rect *area)
{
    if (!target || target->target || !area)
        return -1;
    psp_render_map_rect(&target->map, x, y, w, h, &area->x, &area->y, &area->w, &area->h);
    return area->x >= 0 && area->y >= 0 && area->w > 0 && area->h > 0 &&
           area->w <= PSP_RENDER_SCREEN_WIDTH - area->x &&
           area->h <= PSP_RENDER_SCREEN_HEIGHT - area->y ? 0 : -1;
}

void psp_sdl_begin_game_window(SDL_Renderer *target, const SDL_Rect *area, int w, int h)
{
    target->map = psp_render_map_init(w, h, area->w, area->h);
    target->map.offset_x += area->x;
    target->map.offset_y += area->y;
    psp_render_screen_clip(area->x, area->y, area->w, area->h);
    psp_render_fill(area->x, area->y, area->w, area->h, 0xff000000u, 0);
}

void psp_sdl_end_game_window(void)
{
    psp_render_screen_clip(0, 0, PSP_RENDER_SCREEN_WIDTH, PSP_RENDER_SCREEN_HEIGHT);
    update_render_map();
}

int psp_sdl_begin_game_overlay(SDL_Renderer *target, const SDL_Rect *area, int w, int h)
{
    int x0 = area->x < 0 ? 0 : area->x;
    int y0 = area->y < 0 ? 0 : area->y;
    int x1 = area->x + area->w;
    int y1 = area->y + area->h;
    if (x1 > PSP_RENDER_SCREEN_WIDTH) x1 = PSP_RENDER_SCREEN_WIDTH;
    if (y1 > PSP_RENDER_SCREEN_HEIGHT) y1 = PSP_RENDER_SCREEN_HEIGHT;
    if (x1 <= x0 || y1 <= y0 || target->target)
        return -1;
    target->map = psp_render_map_init(w, h, area->w, area->h);
    target->map.offset_x += area->x;
    target->map.offset_y += area->y;
    psp_render_screen_clip(x0, y0, x1 - x0, y1 - y0);
    return 0;
}

void psp_sdl_begin_map_camera(SDL_Renderer *target, int x, int y, int w, int view_width)
{
    target->before_camera = target->map;
    target->map = psp_render_map_crop(target->map, x, y, view_width, w);
}

void psp_sdl_end_map_camera(SDL_Renderer *target)
{
    target->map = target->before_camera;
}

int psp_sdl_capture_game_window(SDL_Texture *texture, const SDL_Rect *area)
{
    if (!texture || !area)
        return -1;
    int status = psp_render_capture_screen(texture->render, area->x, area->y, area->w, area->h);
    begin_current();
    return status;
}

int psp_sdl_copy_game_target(SDL_Texture *dest, SDL_Texture *source)
{
    if (!dest || !source)
        return -1;
    return psp_render_copy_target(dest->render, source->render);
}

int psp_sdl_masked_overlay(SDL_Texture *overlay, SDL_Texture *source, const uint8_t *red,
                           const uint8_t *alpha)
{
    if (!overlay->render)
        overlay->render = psp_render_masked_overlay_create(source ? source->render : NULL);
    if (!overlay->render)
        return -1;
    psp_render_masked_overlay_alpha(overlay->render, red, alpha);
    return 0;
}

void SDL_RenderWindowToLogical(SDL_Renderer *target, int window_x, int window_y,
                               float *logical_x, float *logical_y)
{
    (void)target;
    psp_render_map_window_to_logical(&renderer.map, window_x, window_y, logical_x, logical_y);
}

int SDL_SetRenderDrawColor(SDL_Renderer *target, uint8_t r, uint8_t g, uint8_t b, uint8_t a)
{
    if (!target) {
        return -1;
    }
    target->red = r;
    target->green = g;
    target->blue = b;
    target->alpha = a;
    return 0;
}

int SDL_SetRenderDrawBlendMode(SDL_Renderer *target, int mode)
{
    if (!target) {
        return -1;
    }
    target->blend = mode;
    return 0;
}

int SDL_RenderClear(SDL_Renderer *target)
{
    if (!target) {
        return -1;
    }
    begin_current();
    uint32_t color = abgr(target->red, target->green, target->blue, target->alpha);
    if (target->target) {
        psp_render_clear(color);
    } else {
        psp_render_clear(0xff000000);
        if (color != 0xff000000) {
            int x, y, w, h;
            psp_render_map_rect(&renderer.map, 0, 0, (float)target->logical_width, (float)target->logical_height,
                     &x, &y, &w, &h);
            psp_render_fill(x, y, w, h, color, 0);
        }
    }
    return 0;
}

void SDL_RenderPresent(SDL_Renderer *target)
{
    (void)target;
    psp_render_present();
    ui_frame++;
    renderer.target = NULL;
}

int SDL_RenderSetVSync(SDL_Renderer *target, int vsync)
{
    (void)target;
    (void)vsync;
    return 0;
}

int SDL_PollEvent(SDL_Event *event)
{
    if (atomic_exchange(&quit_requested, 0)) {
        puts("psp: exit request received");
        if (event) {
            memset(event, 0, sizeof(*event));
            event->type = SDL_QUIT;
        }
        return 1;
    }
    return 0;
}

uint32_t SDL_GetMouseState(int *x, int *y)
{
    if (x) *x = -1;
    if (y) *y = -1;
    return 0;
}

uint8_t *SDL_GetKeyboardState(int *count)
{
    if (count) *count = SDL_NUM_SCANCODES;
    return keyboard;
}

int SDL_GetScancodeFromKey(int key)
{
    (void)key;
    return 0;
}

int SDL_ShowCursor(int toggle)
{
    (void)toggle;
    return 0;
}

void SDL_Delay(uint32_t ms)
{
    sceKernelDelayThread(ms * 1000u);
}

SDL_Texture *SDL_CreateTexture(SDL_Renderer *target, uint32_t format, int access, int w, int h)
{
    (void)target;
    (void)format;
    if (w <= 0 || h <= 0) {
        return NULL;
    }
    SDL_Texture *texture = calloc(1, sizeof(*texture));
    if (!texture) {
        return NULL;
    }
    texture->width = w;
    texture->height = h;
    texture->access = access;
    texture->blend = SDL_BLENDMODE_BLEND;
    texture->scale = SDL_ScaleModeNearest;
    texture->alpha = 255;
    texture->red = texture->green = texture->blue = 255;
    if (access == SDL_TEXTUREACCESS_TARGET) {
        texture->render = psp_render_target_create(w, h);
        if (!texture->render) {
            free(texture);
            return NULL;
        }
    }
    return texture;
}

void SDL_DestroyTexture(SDL_Texture *texture)
{
    if (!texture) {
        return;
    }
    for (int i = 0; i < UI_CACHE_LAYERS; ++i) {
        UiLayer *layer = &ui_layers[i];
        for (int j = 0; j < layer->count; ++j) {
            if (layer->commands[j].texture == texture->render) {
                layer->valid = 0;
                layer->count = 0;
                if (ui_recording == layer)
                    ui_recording = NULL;
                break;
            }
        }
    }
    if (renderer.target == texture) {
        SDL_SetRenderTarget(&renderer, NULL);
    }
    psp_render_texture_destroy(texture->render);
    free(texture);
}

int psp_sdl_upload_texture(SDL_Texture *texture, const void *pixels, int w, int h)
{
    if (!texture || texture->render || texture->access == SDL_TEXTUREACCESS_TARGET) {
        return -1;
    }
    texture->render = psp_render_texture_rgba(pixels, texture->width, texture->height, w, h);
    return texture->render ? 0 : -1;
}

int psp_sdl_upload_texture_rows(SDL_Texture *texture, const void *pixels, int w, int h, int page_height)
{
    if (!texture || texture->render || texture->access != SDL_TEXTUREACCESS_STATIC)
        return -1;
    texture->render = psp_render_texture_rgba_rows(pixels, texture->width, texture->height,
                                                   w, h, page_height);
    return texture->render ? 0 : -1;
}

int psp_sdl_create_atlas(SDL_Texture *texture)
{
    if (!texture || texture->render || texture->access != SDL_TEXTUREACCESS_STATIC)
        return -1;
    texture->render = psp_render_atlas_create(texture->width, texture->height);
    return texture->render ? 0 : -1;
}

int psp_sdl_write_atlas(SDL_Texture *texture, int y, int rows, const void *pixels)
{
    return texture ? psp_render_atlas_write(texture->render, y, rows, pixels) : -1;
}

int psp_sdl_read_atlas(SDL_Texture *texture, int y, int rows, void *pixels)
{
    return texture ? psp_render_atlas_read(texture->render, y, rows, pixels) : -1;
}

SDL_Texture *psp_sdl_load_cg_tiles(SDL_Renderer *target, const char *path, int *w, int *h)
{
    PspRenderTexture *render = psp_render_load_cg_tiles(path, w, h);
    if (!render)
        return NULL;
    SDL_Texture *texture = SDL_CreateTexture(target, SDL_PIXELFORMAT_RGBA32, SDL_TEXTUREACCESS_STATIC, *w, *h);
    if (!texture) {
        psp_render_texture_destroy(render);
        return NULL;
    }
    texture->render = render;
    return texture;
}

int psp_sdl_set_cg_residency(SDL_Texture *art, SDL_Texture *game, const SDL_Rect *previous)
{
    int area[4];
    if (previous) {
        area[0] = previous->x;
        area[1] = previous->y;
        area[2] = previous->w;
        area[3] = previous->h;
    }
    return psp_render_set_cg_residency(art ? art->render : NULL, game ? game->render : NULL,
                                      previous ? area : NULL);
}

int psp_sdl_upload_indexed(SDL_Texture *texture, const uint8_t *indices, const uint32_t *palette, int w, int h)
{
    if (!texture || texture->render || texture->access != SDL_TEXTUREACCESS_STATIC)
        return -1;
    texture->render = psp_render_texture_indexed(indices, palette, texture->width, texture->height, w, h);
    return texture->render ? 0 : -1;
}

int psp_sdl_update_indexed_palette(SDL_Texture *texture, const uint32_t *palette)
{
    return texture ? psp_render_texture_update_palette(texture->render, palette) : -1;
}

static SDL_Texture *read_indexed_texture(SDL_Renderer *target, FILE *file, int *w, int *h)
{
    PspRenderTexture *render = psp_render_read_indexed_texture(file, w, h);
    if (!render)
        return NULL;
    SDL_Texture *texture = SDL_CreateTexture(target, SDL_PIXELFORMAT_RGBA32, SDL_TEXTUREACCESS_STATIC, *w, *h);
    if (texture)
        texture->render = render;
    else
        psp_render_texture_destroy(render);
    return texture;
}

SDL_Texture *psp_sdl_load_indexed_texture(SDL_Renderer *target, const char *path, int *w, int *h)
{
    FILE *file = fopen(path, "rb");
    if (!file)
        return NULL;
    SDL_Texture *texture = read_indexed_texture(target, file, w, h);
    fclose(file);
    return texture;
}

SDL_Texture *psp_sdl_load_ground_page(SDL_Renderer *target, const char *path, int offset,
                                      int w, int h, uint8_t *palette)
{
    FILE *file = fopen(path, "rb");
    if (!file)
        return NULL;
    uint8_t header[8];
    SDL_Texture *texture = NULL;
    if (fseek(file, offset, SEEK_SET) == 0 && fread(header, 1, 8, file) == 8 &&
        memcmp(header, "PT8S", 4) == 0 && (header[4] + header[5] * 256) == w &&
        (header[6] + header[7] * 256) == h && fread(palette, 1, 1024, file) == 1024 &&
        fseek(file, offset, SEEK_SET) == 0)
        texture = read_indexed_texture(target, file, &w, &h);
    fclose(file);
    return texture;
}

int SDL_UpdateTexture(SDL_Texture *texture, void *rect_ptr, const void *pixels, int pitch)
{
    (void)pitch;
    const SDL_Rect *rect = (const SDL_Rect *)rect_ptr;
    if (!texture || !pixels || texture->access == SDL_TEXTUREACCESS_TARGET) {
        return texture && texture->access == SDL_TEXTUREACCESS_TARGET ? 0 : -1;
    }
    int x = rect ? rect->x : 0;
    int y = rect ? rect->y : 0;
    int w = rect ? rect->w : texture->width;
    int h = rect ? rect->h : texture->height;
    if (x != 0 || y != 0 || w != texture->width || h != texture->height) {
        return -1;
    }
    if (!texture->render) {
        return psp_sdl_upload_texture(texture, pixels, w, h);
    }
    psp_render_texture_update(texture->render, (const uint32_t *)pixels);
    return 0;
}

int SDL_SetRenderTarget(SDL_Renderer *target, SDL_Texture *texture)
{
    if (!target) {
        return -1;
    }
    if (texture && (!texture->render || texture->access != SDL_TEXTUREACCESS_TARGET)) {
        return -1;
    }
    if (target->target == texture) {
        return 0;
    }
    if (!target->target) {
        target->screen_logical_width = target->logical_width;
        target->screen_logical_height = target->logical_height;
    }
    target->target = texture;
    if (texture) {
        target->logical_width = texture->width;
        target->logical_height = texture->height;
        psp_render_begin_target(texture->render);
    } else {
        target->logical_width = target->screen_logical_width;
        target->logical_height = target->screen_logical_height;
        psp_render_begin_screen();
    }
    update_render_map();
    return 0;
}

static int copy_texture(SDL_Renderer *target, SDL_Texture *texture,
                        const SDL_Rect *src, float dx, float dy, float dw, float dh)
{
    if (!target || !texture || !texture->render) {
        return 0;
    }
    if (texture == target->target)
        return -1;
    int sx = src ? src->x : 0;
    int sy = src ? src->y : 0;
    int sw = src ? src->w : texture->width;
    int sh = src ? src->h : texture->height;
    if (sw <= 0 || sh <= 0) {
        return 0;
    }
    int x, y, w, h;
    psp_render_map_rect(&renderer.map, dx, dy, dw, dh, &x, &y, &w, &h);
    begin_current();
    uint32_t color = abgr(texture->red, texture->green, texture->blue, texture->alpha);
    int linear = texture->scale == SDL_ScaleModeLinear;
    if (ui_recording)
        ui_command((UiCommand){texture->render, {sx, sy, sw, sh}, {x, y, w, h},
                               color, texture->blend, linear});
    psp_render_draw(texture->render, sx, sy, sw, sh, x, y, w, h,
                    color, texture->blend, linear);
    return 0;
}

void psp_sdl_draw_tile(SDL_Renderer *target, SDL_Texture *texture,
                      int sx, int sy, int w, int h, int dx, int dy)
{
    if (!target || !texture || !texture->render)
        return;
    SDL_Rect src = {sx, sy, w, h};
    texture->red = texture->green = texture->blue = texture->alpha = 255;
    texture->blend = SDL_BLENDMODE_BLEND;
    copy_texture(target, texture, &src, dx, dy, 2 * w, 2 * h);
}

int psp_sdl_sprite_visible(SDL_Renderer *target, int x, int y, int w, int h)
{
    int mapped_x, mapped_y, mapped_w, mapped_h;
    psp_render_map_rect(&target->map, x, y, w, h, &mapped_x, &mapped_y, &mapped_w, &mapped_h);
    return psp_render_rect_visible(mapped_x, mapped_y, mapped_w, mapped_h);
}

/* The camera snaps each 16px tile's two edges independently. A single scaled
   quad across unequal steps would shift texels as the camera scrolls. */
void psp_sdl_draw_ground_page(SDL_Renderer *target, SDL_Texture *texture, int sx, int sy,
                              int cols, int rows, int dx, int dy)
{
    PspTileSpan xs[32], ys[32];
    if (cols <= 0 || rows <= 0 || cols > 32 || rows > 32)
        return;
    int nx = psp_render_tile_spans(target->map.offset_x, target->map.scale, dx, cols, xs);
    int ny = psp_render_tile_spans(target->map.offset_y, target->map.scale, dy, rows, ys);
    begin_current();
    for (int y = 0; y < ny; ++y) {
        for (int x = 0; x < nx; ++x) {
            psp_render_draw(texture->render, sx + xs[x].first * 16, sy + ys[y].first * 16,
                            xs[x].count * 16, ys[y].count * 16, xs[x].start, ys[y].start,
                            xs[x].count * xs[x].step, ys[y].count * ys[y].step,
                            0xffffffff, SDL_BLENDMODE_BLEND, 0);
        }
    }
}

int SDL_RenderCopy(SDL_Renderer *target, SDL_Texture *texture,
                   void *src_ptr, void *dst_ptr)
{
    const SDL_Rect *src = (const SDL_Rect *)src_ptr;
    const SDL_Rect *dst = (const SDL_Rect *)dst_ptr;
    if (!target) {
        return -1;
    }
    float dx = dst ? (float)dst->x : 0.0f;
    float dy = dst ? (float)dst->y : 0.0f;
    float dw = dst ? (float)dst->w : (float)target->logical_width;
    float dh = dst ? (float)dst->h : (float)target->logical_height;
    return copy_texture(target, texture, src, dx, dy, dw, dh);
}

int SDL_RenderCopyF(SDL_Renderer *target, SDL_Texture *texture,
                    void *src_ptr, void *dst_ptr)
{
    const SDL_Rect *src = (const SDL_Rect *)src_ptr;
    const SDL_FRect *dst = (const SDL_FRect *)dst_ptr;
    if (!target) {
        return -1;
    }
    float dx = dst ? dst->x : 0.0f;
    float dy = dst ? dst->y : 0.0f;
    float dw = dst ? dst->w : (float)target->logical_width;
    float dh = dst ? dst->h : (float)target->logical_height;
    return copy_texture(target, texture, src, dx, dy, dw, dh);
}

void psp_sdl_draw_threshold(SDL_Renderer *target, SDL_Texture *texture, int threshold)
{
    begin_current();
    psp_render_alpha_threshold(threshold);
    SDL_RenderCopy(target, texture, NULL, NULL);
    psp_render_alpha_threshold(-1);
}

int SDL_RenderFillRect(SDL_Renderer *target, void *rect_ptr)
{
    const SDL_Rect *rect = (const SDL_Rect *)rect_ptr;
    if (!target || !rect) {
        return -1;
    }
    int x, y, w, h;
    psp_render_map_rect(&renderer.map, (float)rect->x, (float)rect->y,
             (float)rect->w, (float)rect->h,
             &x, &y, &w, &h);
    begin_current();
    uint32_t color = abgr(target->red, target->green, target->blue, target->alpha);
    int blend = target->blend == SDL_BLENDMODE_BLEND ? 1 :
                target->blend == SDL_BLENDMODE_ADD ? 2 : 0;
    if (ui_recording)
        ui_command((UiCommand){NULL, {0, 0, 0, 0}, {x, y, w, h}, color, blend, 0});
    psp_render_fill(x, y, w, h, color, blend);
    return 0;
}

int psp_sdl_ui_layer(SDL_Renderer *target, int index, const char *key)
{
    if (!target || !key || ui_recording || target->target || index < 0 || index >= UI_CACHE_LAYERS)
        return -1;
    UiLayer *layer = &ui_layers[index];
    const PspRenderMap *map = &target->map;
    if (layer->valid && strcmp(layer->key, key) == 0 &&
        layer->map.scale == map->scale && layer->map.offset_x == map->offset_x &&
        layer->map.offset_y == map->offset_y && layer->map.snap_edges == map->snap_edges) {
        layer->used_frame = ui_frame;
        begin_current();
        for (int i = 0; i < layer->count; ++i) {
            const UiCommand *cmd = &layer->commands[i];
            const SDL_Rect d = cmd->dst, s = cmd->src;
            if (cmd->texture)
                psp_render_draw(cmd->texture, s.x, s.y, s.w, s.h, d.x, d.y, d.w, d.h,
                                cmd->color, cmd->blend, cmd->linear);
            else
                psp_render_fill(d.x, d.y, d.w, d.h, cmd->color, cmd->blend);
        }
        return 1;
    }
    size_t len = strlen(key);
    if (len >= sizeof(layer->key))
        return -1;
    memcpy(layer->key, key, len + 1);
    layer->map = *map;
    layer->commands = index == UI_CACHE_TUTORIAL ? tutorial_commands : ui_commands[index];
    layer->capacity = index == UI_CACHE_TUTORIAL ? UI_TUTORIAL_COMMANDS : UI_CACHE_COMMANDS;
    layer->count = 0;
    layer->valid = 0;
    layer->used_frame = ui_frame;
    ui_recording = layer;
    return 0;
}

void psp_sdl_ui_layer_end(int succeeded)
{
    if (ui_recording) {
        ui_recording->valid = succeeded;
        ui_recording = NULL;
    }
}

int psp_sdl_ui_uses_texture(SDL_Texture *texture)
{
    if (!texture || !texture->render)
        return 0;
    for (int i = 0; i < UI_CACHE_LAYERS; ++i) {
        const UiLayer *layer = &ui_layers[i];
        if (!layer->valid || ui_frame - layer->used_frame > 1)
            continue;
        for (int j = 0; j < layer->count; ++j)
            if (layer->commands[j].texture == texture->render)
                return 1;
    }
    return 0;
}

int SDL_RenderFillRects(SDL_Renderer *target, void *rects_ptr, int count)
{
    const SDL_Rect *rects = (const SDL_Rect *)rects_ptr;
    for (int i = 0; i < count; ++i) {
        SDL_RenderFillRect(target, (void *)&rects[i]);
    }
    return 0;
}

int SDL_RenderDrawRect(SDL_Renderer *target, void *rect_ptr)
{
    const SDL_Rect *rect = (const SDL_Rect *)rect_ptr;
    if (!target || !rect || rect->w <= 0 || rect->h <= 0) {
        return -1;
    }
    SDL_Rect top = {rect->x, rect->y, rect->w, 1};
    SDL_Rect bottom = {rect->x, rect->y + rect->h - 1, rect->w, 1};
    SDL_Rect left = {rect->x, rect->y, 1, rect->h};
    SDL_Rect right = {rect->x + rect->w - 1, rect->y, 1, rect->h};
    SDL_RenderFillRect(target, (void *)&top);
    SDL_RenderFillRect(target, (void *)&bottom);
    SDL_RenderFillRect(target, (void *)&left);
    SDL_RenderFillRect(target, (void *)&right);
    return 0;
}

int SDL_RenderReadPixels(SDL_Renderer *target, void *rect_ptr, uint32_t format,
                         void *pixels, int pitch)
{
    const SDL_Rect *rect = (const SDL_Rect *)rect_ptr;
    (void)format;
    if (!target || !target->target || !target->target->render || !pixels) {
        return -1;
    }
    int x = rect ? rect->x : 0;
    int y = rect ? rect->y : 0;
    int w = rect ? rect->w : target->target->width;
    int h = rect ? rect->h : target->target->height;
    return psp_render_read(target->target->render, x, y, w, h, (uint32_t *)pixels, pitch / 4);
}

int SDL_SetTextureBlendMode(SDL_Texture *texture, int mode)
{
    if (!texture) {
        return -1;
    }
    texture->blend = mode;
    return 0;
}

int SDL_SetTextureAlphaMod(SDL_Texture *texture, uint8_t alpha)
{
    if (!texture) {
        return -1;
    }
    texture->alpha = alpha;
    return 0;
}

int SDL_SetTextureColorMod(SDL_Texture *texture, uint8_t r, uint8_t g, uint8_t b)
{
    if (!texture) {
        return -1;
    }
    texture->red = r;
    texture->green = g;
    texture->blue = b;
    return 0;
}

int SDL_SetTextureScaleMode(SDL_Texture *texture, int mode)
{
    if (!texture) {
        return -1;
    }
    texture->scale = mode;
    return 0;
}

int SDL_GetTextureScaleMode(SDL_Texture *texture, int *mode)
{
    if (!texture || !mode) {
        return -1;
    }
    *mode = texture->scale;
    return 0;
}

int SDL_NumJoysticks(void)
{
    return 1;
}

int SDL_IsGameController(int index)
{
    return index == 0 ? 1 : 0;
}

SDL_GameController *SDL_GameControllerOpen(int index)
{
    return index == 0 ? &controller : NULL;
}

void SDL_GameControllerClose(SDL_GameController *target)
{
    (void)target;
}

int SDL_GameControllerGetAttached(SDL_GameController *target)
{
    return target ? target->attached : 0;
}

uint8_t SDL_GameControllerGetButton(SDL_GameController *target, int button)
{
    if (!target) {
        return 0;
    }
    SceCtrlData pad;
    sample_pad(&pad);
    unsigned pressed = pad.Buttons;
    switch (button) {
    case 0: return (pressed & PSP_CTRL_CROSS) != 0;
    case 1: return (pressed & PSP_CTRL_CIRCLE) != 0;
    case 2: return (pressed & PSP_CTRL_SQUARE) != 0;
    case 3: return (pressed & PSP_CTRL_TRIANGLE) != 0;
    case 4: return (pressed & PSP_CTRL_SELECT) != 0;
    case 6: return (pressed & PSP_CTRL_START) != 0;
    case 9: return (pressed & PSP_CTRL_LTRIGGER) != 0;
    case 10: return (pressed & PSP_CTRL_RTRIGGER) != 0;
    case 11: return (pressed & PSP_CTRL_UP) != 0;
    case 12: return (pressed & PSP_CTRL_DOWN) != 0;
    case 13: return (pressed & PSP_CTRL_LEFT) != 0;
    case 14: return (pressed & PSP_CTRL_RIGHT) != 0;
    default: return 0;
    }
}

int16_t SDL_GameControllerGetAxis(SDL_GameController *target, int axis)
{
    if (!target) {
        return 0;
    }
    SceCtrlData pad;
    sample_pad(&pad);
    int x = ((int)pad.Lx - 128) * 256;
    int y = ((int)pad.Ly - 128) * 256;
    if (x < -32768) x = -32768;
    if (x > 32767) x = 32767;
    if (y < -32768) y = -32768;
    if (y > 32767) y = 32767;
    switch (axis) {
    case 0: return (int16_t)x;
    case 1: return (int16_t)y;
    // The PSP has one analog nub. It drives the mouse cursor (left stick).
    // The D-pad drives character movement through the right-stick binding.
    case 2:
        if (pad.Buttons & PSP_CTRL_LEFT) return -32767;
        if (pad.Buttons & PSP_CTRL_RIGHT) return 32767;
        return 0;
    case 3:
        if (pad.Buttons & PSP_CTRL_UP) return -32767;
        if (pad.Buttons & PSP_CTRL_DOWN) return 32767;
        return 0;
    case 4: return (pad.Buttons & PSP_CTRL_LTRIGGER) ? 32767 : 0;
    case 5:
        return (pad.Buttons & PSP_CTRL_RTRIGGER) ? 32767 : 0;
    default: return 0;
    }
}

int SDL_GameControllerRumble(SDL_GameController *target, uint16_t low,
                             uint16_t high, uint32_t duration_ms)
{
    (void)target;
    (void)low;
    (void)high;
    (void)duration_ms;
    return -1;
}

void psp_sdl_request_quit(void)
{
    atomic_store(&quit_requested, 1);
}

int psp_sdl_quit_requested(void)
{
    return atomic_load(&quit_requested);
}
