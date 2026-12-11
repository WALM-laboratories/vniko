#include "render_math.h"

int psp_render_tile_spans(float offset, float scale, int origin, int tiles, PspTileSpan *runs)
{
    int count = 0;
    int left = psp_render_round_coord(offset + origin * scale);
    for (int i = 0; i < tiles; ++i) {
        int right = psp_render_round_coord(offset + (origin + (i + 1) * 32) * scale);
        int step = right - left;
        if (count && runs[count - 1].step == step)
            runs[count - 1].count++;
        else
            runs[count++] = (PspTileSpan){i, 1, left, step};
        left = right;
    }
    return count;
}

PspRenderMap psp_render_map_init(int logical_width, int logical_height,
                                 int output_width, int output_height)
{
    float sx = (float)output_width / logical_width;
    float sy = (float)output_height / logical_height;
    float scale = sx < sy ? sx : sy;
    return (PspRenderMap){
        .scale = scale,
        .offset_x = (output_width - logical_width * scale) * 0.5f,
        .offset_y = (output_height - logical_height * scale) * 0.5f,
        .width = output_width,
        .height = output_height,
    };
}

PspRenderMap psp_render_map_crop(PspRenderMap map, int x, int y, int view_width, int crop_width)
{
    map.scale *= (float)view_width / crop_width;
    map.offset_x -= x * map.scale;
    map.offset_y -= y * map.scale;
    map.snap_edges = 1;
    return map;
}

void psp_render_map_window_to_logical(const PspRenderMap *map, int x, int y,
                                      float *logical_x, float *logical_y)
{
    if (logical_x)
        *logical_x = ((float)x - map->offset_x) / map->scale;
    if (logical_y)
        *logical_y = ((float)y - map->offset_y) / map->scale;
}
