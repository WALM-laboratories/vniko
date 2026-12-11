#include "host.h"

#include <malloc.h>
#include <pspctrl.h>
#include <pspdebug.h>
#include <pspdisplay.h>
#include <pspkernel.h>
#include <pspsysmem.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>

PSP_MODULE_INFO("OneShot PSP Map Preview", PSP_MODULE_USER, 1, 0);
PSP_MAIN_THREAD_ATTR(PSP_THREAD_ATTR_USER | PSP_THREAD_ATTR_VFPU);
PSP_MAIN_THREAD_STACK_SIZE_KB(512);
PSP_HEAP_SIZE_KB(16 * 1024);

enum {
    PAN_STEP = 3, STICK_DEAD_ZONE = 32,
    HORIZONTAL = PSP_CTRL_LEFT | PSP_CTRL_RIGHT,
    VERTICAL = PSP_CTRL_UP | PSP_CTRL_DOWN
};

typedef struct {
    const PspTexture *texture;
    int u, v, width, height, x, y;
} PreviewTile;

static PreviewTile *tiles;
static size_t tile_count, tile_capacity;
static unsigned free_memory;
static int status;
static int start_pressed;
static atomic_int exit_requested;

int oneshot_psp_main(int argc, char **argv);

int psp_preview_add_tile(PspTexture *texture, int u, int v, int width, int height, int x, int y)
{
    if (tile_count == tile_capacity) {
        size_t capacity = tile_capacity ? tile_capacity * 2 : 256;
        if (capacity > SIZE_MAX / sizeof(*tiles)) {
            return -1;
        }
        PreviewTile *grown = realloc(tiles, capacity * sizeof(*tiles));
        if (!grown) {
            return -1;
        }
        tiles = grown;
        tile_capacity = capacity;
    }
    tiles[tile_count++] = (PreviewTile){texture, u, v, width, height, x, y};
    return 0;
}

static int draw_map(int camera_x, int camera_y)
{
    int visible = 0;
    psp_compositor_begin(PSP_COMPOSITOR_GAME);
    psp_compositor_clear(0xff000000);
    for (size_t i = 0; i < tile_count; ++i) {
        const PreviewTile *tile = &tiles[i];
        int x = tile->x - camera_x;
        int y = tile->y - camera_y;
        if (x <= -tile->width || x >= PSP_GAME_WIDTH ||
            y <= -tile->height || y >= PSP_GAME_HEIGHT) {
            continue;
        }
        psp_compositor_draw_texture(tile->texture, tile->u, tile->v, tile->width, tile->height, x, y);
        ++visible;
    }
    psp_compositor_target(PSP_COMPOSITOR_SCREEN);
    psp_compositor_clear(0xff000000);
    psp_compositor_draw_game();
    psp_compositor_finish();
    psp_compositor_present();
    return visible;
}

static int count_colored_pixels(void)
{
    size_t count = PSP_GAME_WIDTH * PSP_GAME_HEIGHT;
    uint32_t *pixels = memalign(64, count * sizeof(*pixels));
    if (!pixels) {
        return -1;
    }
    psp_compositor_snapshot(pixels);
    int colored = 0;
    for (size_t i = 0; i < count; ++i) {
        colored += (pixels[i] & 0xffffff) != 0;
    }
    free(pixels);
    return colored;
}

static int clamp_camera(int position, int map_size, int view_size)
{
    int max = map_size > view_size ? map_size - view_size : 0;
    if (position < 0) {
        return 0;
    }
    return position > max ? max : position;
}

static int direction(unsigned buttons, unsigned negative, unsigned positive, unsigned axis)
{
    if (buttons & (negative | positive)) {
        return !!(buttons & positive) - !!(buttons & negative);
    }
    return (axis > 128 + STICK_DEAD_ZONE) - (axis < 128 - STICK_DEAD_ZONE);
}

static int home_exit_callback(int count, int arg, void *common)
{
    (void)count;
    (void)arg;
    (void)common;
    atomic_store_explicit(&exit_requested, 1, memory_order_relaxed);
    return 0;
}

static int home_callback_thread(SceSize args, void *argp)
{
    (void)args;
    (void)argp;
    SceUID callback = sceKernelCreateCallback("OneShot HOME exit", home_exit_callback, NULL);
    if (callback >= 0 && sceKernelRegisterExitCallback(callback) >= 0) {
        sceKernelSleepThreadCB();
    }
    return 0;
}

int psp_preview_show(int map_width, int map_height, int focus_x, int focus_y)
{
    if (psp_compositor_init() != 0) {
        return -1;
    }
    sceCtrlSetSamplingMode(PSP_CTRL_MODE_ANALOG);
    int camera_x = clamp_camera(focus_x - PSP_GAME_WIDTH / 2, map_width, PSP_GAME_WIDTH);
    int camera_y = clamp_camera(focus_y - PSP_GAME_HEIGHT / 2, map_height, PSP_GAME_HEIGHT);
    int visible = draw_map(camera_x, camera_y);
    int colored = count_colored_pixels();
    printf("frame: map2 visible=%d colored_pixels=%d psp_free=%u\n", visible, colored, free_memory);
    if (visible <= 0 || colored <= 0) {
        psp_compositor_destroy();
        return -1;
    }

    int logged_dpad = 0;
    int logged_stick = 0;
    while (!atomic_load_explicit(&exit_requested, memory_order_relaxed)) {
        SceCtrlData pad;
        if (sceCtrlPeekBufferPositive(&pad, 1) <= 0) {
            sceDisplayWaitVblankStart();
            continue;
        }
        if (pad.Buttons & PSP_CTRL_START) {
            start_pressed = 1;
            break;
        }
        int dx = direction(pad.Buttons, PSP_CTRL_LEFT, PSP_CTRL_RIGHT, pad.Lx);
        int dy = direction(pad.Buttons, PSP_CTRL_UP, PSP_CTRL_DOWN, pad.Ly);
        int x = clamp_camera(camera_x + dx * PAN_STEP, map_width, PSP_GAME_WIDTH);
        int y = clamp_camera(camera_y + dy * PAN_STEP, map_height, PSP_GAME_HEIGHT);
        if (x == camera_x && y == camera_y) {
            sceDisplayWaitVblankStart();
            continue;
        }
        draw_map(x, y);
        if (!logged_dpad && ((x != camera_x && (pad.Buttons & HORIZONTAL)) ||
                            (y != camera_y && (pad.Buttons & VERTICAL)))) {
            printf("camera dpad: %d,%d -> %d,%d\n", camera_x, camera_y, x, y);
            logged_dpad = 1;
        }
        if (!logged_stick && ((x != camera_x && !(pad.Buttons & HORIZONTAL)) ||
                             (y != camera_y && !(pad.Buttons & VERTICAL)))) {
            printf("camera stick: %d,%d -> %d,%d\n", camera_x, camera_y, x, y);
            logged_stick = 1;
        }
        camera_x = x;
        camera_y = y;
    }
    psp_compositor_destroy();
    return 0;
}

static void show_error(const char *message)
{
    pspDebugScreenInit();
    pspDebugScreenPrintf("OneShot PSP map preview\n\n%s\n", message);
    sceKernelDelayThread(3000000);
}

void psp_preview_fail(const char *message)
{
    printf("FAIL: %s\n", message);
    status = EXIT_FAILURE;
    show_error(message);
}

int main(int argc, char **argv)
{
    if (!freopen("preview.log", "w", stdout)) {
        show_error("cannot write preview.log next to EBOOT.PBP");
        sceKernelExitGame();
        return EXIT_FAILURE;
    }
    setvbuf(stdout, NULL, _IONBF, 0);
    free_memory = sceKernelTotalFreeMemSize();
    if (free_memory <= 32u * 1024 * 1024) {
        psp_preview_fail("expanded memory unavailable; use PSP-2000/3000");
    } else {
        SceUID home_thread = sceKernelCreateThread("OneShot HOME callback",
                home_callback_thread, 0x11, 4096, PSP_THREAD_ATTR_USER, NULL);
        if (home_thread >= 0) {
            sceKernelStartThread(home_thread, 0, NULL);
        }
        int runtime_status = oneshot_psp_main(argc, argv);
        if (runtime_status != 0) {
            status = runtime_status;
        }
    }
    free(tiles);
    if (status == EXIT_SUCCESS) {
        puts(start_pressed ? "exit: Start (cleanup complete)" : "exit: HOME (cleanup complete)");
    }
    fflush(stdout);
    sceKernelExitGame();
    return status;
}
