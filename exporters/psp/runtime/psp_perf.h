#ifndef ONESHOT_PSP_PERF_H
#define ONESHOT_PSP_PERF_H

#include <stdint.h>

#ifndef PSP_PERF
#define PSP_PERF 0
#endif

/* Region selectors shared with the adapted V loops. */
enum {
    PSP_PERF_REGION_GAME = 0,
    PSP_PERF_REGION_TWM = 1,
    PSP_PERF_REGION_BOOT = 2,
    PSP_PERF_REGION_WALM = 3,
    PSP_PERF_REGION_RESTART = 4
};

int psp_perf_enabled(void);
void psp_perf_desktop_cache_rebuilt(void);
void psp_perf_title_frame_reused(void);
/* Renderer memory gauges used by the adapted V loader. */
void psp_render_shade_memory(uint32_t sources, uint32_t scratch);
void psp_render_upload_staging(uint32_t bytes);
void psp_perf_init(void);
void psp_perf_shutdown(void);
void psp_perf_set_save_dir(const char *path);

void psp_perf_begin_frame(void);
void psp_perf_after_update(void);
void psp_perf_after_draw(void);
void psp_perf_after_present(int map_id, int windowed);
void psp_perf_limiter(uint64_t elapsed_us);
void psp_perf_region(int region);
void psp_perf_scene(const char *name);

/* Returns the control bits consumed by a profiler chord for this frame. */
uint32_t psp_perf_consumed_buttons(void);
void psp_perf_flush(void);
void psp_perf_trace_capture(int start);

#endif
