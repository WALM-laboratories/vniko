#ifndef ONESHOT_PSP_PREVIEW_HOST_H
#define ONESHOT_PSP_PREVIEW_HOST_H

#include "compositor.h"

int psp_preview_add_tile(PspTexture *texture, int u, int v, int width, int height, int x, int y);
int psp_preview_show(int map_width, int map_height, int focus_x, int focus_y);
void psp_preview_fail(const char *message);

#endif
