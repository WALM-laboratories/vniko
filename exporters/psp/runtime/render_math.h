#ifndef ONESHOT_PSP_RENDER_MATH_H
#define ONESHOT_PSP_RENDER_MATH_H

typedef struct PspRenderMap {
    float scale;
    float offset_x, offset_y;
    int width, height;
    int snap_edges;
} PspRenderMap;

typedef struct {
    int first, count; /* tiles in the source */
    int start, step;  /* mapped origin and physical pixels per tile */
} PspTileSpan;

/* For a snapped map camera. Allocate one output span per input tile. */
int psp_render_tile_spans(float offset, float scale, int origin, int tiles, PspTileSpan *runs);

/* All dimensions must be positive. */
PspRenderMap psp_render_map_init(int logical_width, int logical_height,
                                  int output_width, int output_height);
PspRenderMap psp_render_map_crop(PspRenderMap map, int x, int y, int view_width, int crop_width);
void psp_render_map_window_to_logical(const PspRenderMap *map, int x, int y,
                                      float *logical_x, float *logical_y);

static inline int psp_render_round_coord(float value)
{
    float shifted = value + 0.5f;
    int rounded = (int)shifted;
    return rounded - (shifted < (float)rounded);
}

static inline void psp_render_map_rect(const PspRenderMap *map, float x, float y,
                                       float w, float h, int *out_x, int *out_y,
                                       int *out_w, int *out_h)
{
    *out_x = psp_render_round_coord(map->offset_x + x * map->scale);
    *out_y = psp_render_round_coord(map->offset_y + y * map->scale);
    if (map->snap_edges) {
        *out_w = psp_render_round_coord(map->offset_x + (x + w) * map->scale) - *out_x;
        *out_h = psp_render_round_coord(map->offset_y + (y + h) * map->scale) - *out_y;
    } else {
        *out_w = psp_render_round_coord(w * map->scale);
        *out_h = psp_render_round_coord(h * map->scale);
    }
}

#endif
