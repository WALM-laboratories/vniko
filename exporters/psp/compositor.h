#ifndef ONESHOT_PSP_COMPOSITOR_H
#define ONESHOT_PSP_COMPOSITOR_H

#include <stdint.h>

enum {
    PSP_SCREEN_WIDTH = 480,
    PSP_SCREEN_HEIGHT = 272,
    PSP_GAME_WIDTH = 360,
    PSP_GAME_HEIGHT = 270
};

typedef enum {
    PSP_COMPOSITOR_SCREEN,
    PSP_COMPOSITOR_GAME
} PspCompositorTarget;

typedef struct PspTexture PspTexture;

/* Copies tightly packed RGBA8888 pixels into GPU-readable texture pages. */
PspTexture *psp_texture_create(const uint32_t *pixels, int width, int height);
void psp_texture_destroy(PspTexture *texture);

int psp_compositor_init(void);
void psp_compositor_destroy(void);

/* Drawing and target changes belong between begin and finish. */
void psp_compositor_begin(PspCompositorTarget target);
void psp_compositor_target(PspCompositorTarget target);
void psp_compositor_clear(uint32_t abgr);
void psp_compositor_fill(int x, int y, int width, int height, uint32_t abgr);
void psp_compositor_draw_texture(const PspTexture *texture, int source_x, int source_y,
                                 int width, int height, int dest_x, int dest_y);
void psp_compositor_draw_game(void);
void psp_compositor_finish(void);

/* Read the finished frame before swapping. Align the snapshot to 64 bytes. */
void psp_compositor_snapshot(uint32_t pixels[PSP_GAME_WIDTH * PSP_GAME_HEIGHT]);
uint32_t psp_compositor_screen_pixel(int x, int y);
void psp_compositor_present(void);

#endif
