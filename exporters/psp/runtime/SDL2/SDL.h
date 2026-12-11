#ifndef ONESHOT_PSP_SDL_SHIM_H
#define ONESHOT_PSP_SDL_SHIM_H

/* Minimal SDL2 surface used by the unchanged GNU/Linux exporter sources.
   Rendering is implemented on the PSP GU in sdl_psp.c. */

#include <stdint.h>

typedef struct SDL_Window SDL_Window;
typedef struct SDL_Renderer SDL_Renderer;
typedef struct SDL_Texture SDL_Texture;
typedef struct SDL_GameController SDL_GameController;

typedef struct SDL_Rect {
    int x, y, w, h;
} SDL_Rect;

typedef struct SDL_FRect {
    float x, y, w, h;
} SDL_FRect;

typedef struct SDL_Keysym {
    int scancode;
    int sym;
    uint16_t mod;
    uint32_t unused;
} SDL_Keysym;

typedef struct SDL_KeyboardEvent {
    uint32_t type;
    uint32_t timestamp;
    uint32_t windowID;
    uint8_t state;
    uint8_t repeat;
    uint8_t padding2;
    uint8_t padding3;
    SDL_Keysym keysym;
} SDL_KeyboardEvent;

typedef struct SDL_MouseButtonEvent {
    uint32_t type;
    uint32_t timestamp;
    uint32_t windowID;
    uint32_t which;
    uint8_t button;
    uint8_t state;
    uint8_t clicks;
    uint8_t padding1;
    int x;
    int y;
} SDL_MouseButtonEvent;

typedef struct SDL_MouseWheelEvent {
    uint32_t type;
    uint32_t timestamp;
    uint32_t windowID;
    uint32_t which;
    int x;
    int y;
    uint32_t direction;
} SDL_MouseWheelEvent;

typedef union SDL_Event {
    uint32_t type;
    SDL_KeyboardEvent key;
    SDL_MouseButtonEvent button;
    SDL_MouseWheelEvent wheel;
    uint8_t padding[64];
} SDL_Event;

int SDL_Init(uint32_t flags);
int SDL_InitSubSystem(uint32_t flags);
void SDL_Quit(void);
char *SDL_GetError(void);
char *SDL_GetCurrentVideoDriver(void);
SDL_Window *SDL_CreateWindow(const char *title, int x, int y, int w, int h, uint32_t flags);
void SDL_DestroyWindow(SDL_Window *window);
void SDL_ShowWindow(SDL_Window *window);
void SDL_SetWindowSize(SDL_Window *window, int w, int h);
int SDL_SetWindowFullscreen(SDL_Window *window, uint32_t flags);
uint32_t SDL_GetWindowFlags(SDL_Window *window);
SDL_Renderer *SDL_CreateRenderer(SDL_Window *window, int index, uint32_t flags);
void SDL_DestroyRenderer(SDL_Renderer *renderer);
int SDL_RenderSetLogicalSize(SDL_Renderer *renderer, int w, int h);
void SDL_RenderGetLogicalSize(SDL_Renderer *renderer, int *w, int *h);
int SDL_GetRendererOutputSize(SDL_Renderer *renderer, int *w, int *h);
void SDL_RenderWindowToLogical(SDL_Renderer *renderer, int window_x, int window_y,
                               float *logical_x, float *logical_y);
int SDL_SetRenderDrawColor(SDL_Renderer *renderer, uint8_t r, uint8_t g, uint8_t b, uint8_t a);
int SDL_SetRenderDrawBlendMode(SDL_Renderer *renderer, int mode);
int SDL_RenderClear(SDL_Renderer *renderer);
void SDL_RenderPresent(SDL_Renderer *renderer);
int SDL_RenderSetVSync(SDL_Renderer *renderer, int vsync);
int SDL_PollEvent(SDL_Event *event);
uint32_t SDL_GetMouseState(int *x, int *y);
uint8_t *SDL_GetKeyboardState(int *count);
int SDL_GetScancodeFromKey(int key);
int SDL_ShowCursor(int toggle);
void SDL_Delay(uint32_t ms);

SDL_Texture *SDL_CreateTexture(SDL_Renderer *renderer, uint32_t format, int access, int w, int h);
void SDL_DestroyTexture(SDL_Texture *texture);
int SDL_UpdateTexture(SDL_Texture *texture, void *rect, const void *pixels, int pitch);
int psp_sdl_upload_texture(SDL_Texture *texture, const void *pixels, int w, int h);
int psp_sdl_upload_texture_rows(SDL_Texture *texture, const void *pixels, int w, int h, int page_height);
SDL_Texture *psp_sdl_load_cg_tiles(SDL_Renderer *renderer, const char *path, int *w, int *h);
SDL_Texture *psp_sdl_load_indexed_texture(SDL_Renderer *renderer, const char *path, int *w, int *h);
SDL_Texture *psp_sdl_load_ground_page(SDL_Renderer *renderer, const char *path, int offset,
                                      int w, int h, uint8_t *palette);
void psp_sdl_draw_ground_page(SDL_Renderer *renderer, SDL_Texture *texture, int sx, int sy,
                              int cols, int rows, int dx, int dy);
int psp_sdl_set_cg_residency(SDL_Texture *art, SDL_Texture *game, const SDL_Rect *previous);
int psp_sdl_window_area(SDL_Renderer *renderer, int x, int y, int w, int h, SDL_Rect *area);
void psp_sdl_begin_game_window(SDL_Renderer *renderer, const SDL_Rect *area, int w, int h);
int psp_sdl_begin_game_overlay(SDL_Renderer *renderer, const SDL_Rect *area, int w, int h);
void psp_sdl_end_game_window(void);
void psp_sdl_begin_map_camera(SDL_Renderer *renderer, int x, int y, int w, int view_width);
void psp_sdl_end_map_camera(SDL_Renderer *renderer);
int psp_sdl_capture_game_window(SDL_Texture *texture, const SDL_Rect *area);
int psp_sdl_copy_game_target(SDL_Texture *dest, SDL_Texture *source);
int psp_sdl_masked_overlay(SDL_Texture *overlay, SDL_Texture *source, const uint8_t *red,
                           const uint8_t *alpha);
int psp_sdl_ui_layer(SDL_Renderer *renderer, int index, const char *key);
void psp_sdl_ui_layer_end(int succeeded);
int psp_sdl_ui_uses_texture(SDL_Texture *texture);
int psp_sdl_upload_indexed(SDL_Texture *texture, const uint8_t *indices, const uint32_t *palette, int w, int h);
int psp_sdl_update_indexed_palette(SDL_Texture *texture, const uint32_t *palette);
void psp_sdl_draw_tile(SDL_Renderer *target, SDL_Texture *texture,
                      int sx, int sy, int w, int h, int x, int y);
void psp_sdl_draw_threshold(SDL_Renderer *target, SDL_Texture *texture, int threshold);
int psp_walm_play(SDL_Renderer *renderer, int logical_width, int logical_height);
int SDL_SetRenderTarget(SDL_Renderer *renderer, SDL_Texture *texture);
int SDL_RenderCopy(SDL_Renderer *renderer, SDL_Texture *texture,
                   void *src, void *dst);
int SDL_RenderCopyF(SDL_Renderer *renderer, SDL_Texture *texture,
                    void *src, void *dst);
int SDL_RenderDrawRect(SDL_Renderer *renderer, void *rect);
int SDL_RenderFillRect(SDL_Renderer *renderer, void *rect);
int SDL_RenderFillRects(SDL_Renderer *renderer, void *rects, int count);
int SDL_RenderReadPixels(SDL_Renderer *renderer, void *rect, uint32_t format,
                         void *pixels, int pitch);
int SDL_SetTextureBlendMode(SDL_Texture *texture, int mode);
int SDL_SetTextureAlphaMod(SDL_Texture *texture, uint8_t alpha);
int SDL_SetTextureColorMod(SDL_Texture *texture, uint8_t r, uint8_t g, uint8_t b);
int SDL_SetTextureScaleMode(SDL_Texture *texture, int mode);
int SDL_GetTextureScaleMode(SDL_Texture *texture, int *mode);

int SDL_NumJoysticks(void);
int SDL_IsGameController(int index);
SDL_GameController *SDL_GameControllerOpen(int index);
void SDL_GameControllerClose(SDL_GameController *controller);
int SDL_GameControllerGetAttached(SDL_GameController *controller);
uint8_t SDL_GameControllerGetButton(SDL_GameController *controller, int button);
int16_t SDL_GameControllerGetAxis(SDL_GameController *controller, int axis);
int SDL_GameControllerRumble(SDL_GameController *controller, uint16_t low,
                             uint16_t high, uint32_t duration_ms);

void psp_sdl_request_quit(void);
int psp_sdl_quit_requested(void);

enum {
    SDL_INIT_VIDEO = 0x00000020u,
    SDL_INIT_GAMECONTROLLER = 0x00002000u,

    SDL_WINDOW_FULLSCREEN = 0x00000001u,
    SDL_WINDOW_SHOWN = 0x00000004u,
    SDL_WINDOW_HIDDEN = 0x00000008u,
    SDL_WINDOW_RESIZABLE = 0x00000020u,
    SDL_WINDOW_INPUT_FOCUS = 0x00000200u,
    SDL_WINDOW_ALLOW_HIGHDPI = 0x00002000u,
    SDL_WINDOW_FULLSCREEN_DESKTOP = 0x00001001u,

    SDL_RENDERER_SOFTWARE = 0x00000001u,
    SDL_RENDERER_ACCELERATED = 0x00000002u,
    SDL_RENDERER_PRESENTVSYNC = 0x00000004u,

    SDL_TEXTUREACCESS_STATIC = 0,
    SDL_TEXTUREACCESS_STREAMING = 1,
    SDL_TEXTUREACCESS_TARGET = 2,

    SDL_BLENDMODE_NONE = 0x00000000,
    SDL_BLENDMODE_BLEND = 0x00000001,
    SDL_BLENDMODE_ADD = 0x00000002,

    SDL_ScaleModeNearest = 0,
    SDL_ScaleModeLinear = 1,

    SDL_PIXELFORMAT_RGBA32 = 0x16762004,
    SDL_PIXELFORMAT_BGRA32 = 0x16862004,

    SDL_BUTTON_LEFT = 1,

    SDL_QUIT = 0x100,
    SDL_KEYDOWN = 0x300,
    SDL_KEYUP = 0x301,
    SDL_MOUSEBUTTONDOWN = 0x401,
    SDL_MOUSEBUTTONUP = 0x402,
    SDL_MOUSEWHEEL = 0x403,
    SDL_MOUSEWHEEL_FLIPPED = 0x1,

    SDL_ENABLE = 1,
    SDL_DISABLE = 0,

    SDL_NUM_SCANCODES = 512,

    SDLK_ESCAPE = 27,
    SDLK_TAB = 9,
    SDLK_a = 'a',
    SDLK_d = 'd',
    SDLK_m = 'm',
    SDLK_s = 's',
    SDLK_w = 'w',
    SDLK_LEFT = 1073741904,
    SDLK_RIGHT = 1073741903,
    SDLK_UP = 1073741906,
    SDLK_DOWN = 1073741905
};

#endif
