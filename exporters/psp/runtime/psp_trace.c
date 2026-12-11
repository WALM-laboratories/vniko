#include "psp_trace.h"

#if PSP_PERF
#include <pspkernel.h>
#include <stdlib.h>

enum { TRACE_CAPACITY = 8192 };

typedef struct {
    uint32_t offset_us;
    uint32_t duration_us;
    const char *name;
    int16_t map_id;
    uint8_t windowed;
} TraceSlice;

static TraceSlice slices[TRACE_CAPACITY];
static unsigned count;
static unsigned dropped;
static uint64_t epoch_us;
static int active;

void psp_trace_start(void)
{
    epoch_us = sceKernelGetSystemTimeWide();
    count = 0;
    dropped = 0;
    active = 1;
}

int psp_trace_active(void)
{
    return active;
}

uint64_t psp_trace_begin(void)
{
    if (!active) {
        return 0;
    }
    if (count == TRACE_CAPACITY) {
        dropped++;
        return 0;
    }
    return sceKernelGetSystemTimeWide();
}

static void record_slice(uint64_t started, uint64_t finished, const char *name, int map_id, int windowed)
{
    if (!active || !started || started < epoch_us) {
        return;
    }
    if (count == TRACE_CAPACITY) {
        dropped++;
        return;
    }
    if (finished < started || finished - epoch_us > UINT32_MAX) {
        dropped++;
        return;
    }
    slices[count++] = (TraceSlice){
        (uint32_t)(started - epoch_us), (uint32_t)(finished - started),
        name, (int16_t)map_id, windowed != 0
    };
}

void psp_trace_end(uint64_t started, const char *name)
{
    if (started && active) {
        psp_trace_span(started, sceKernelGetSystemTimeWide(), name);
    }
}

void psp_trace_span(uint64_t started, uint64_t finished, const char *name)
{
    record_slice(started, finished, name, -1, 0);
}

void psp_trace_frame(uint64_t started, uint64_t finished, int map_id, int windowed)
{
    record_slice(started, finished, "Frame", map_id, windowed);
}

static int compare_slices(const void *left, const void *right)
{
    const TraceSlice *a = left;
    const TraceSlice *b = right;
    if (a->offset_us != b->offset_us) {
        return a->offset_us < b->offset_us ? -1 : 1;
    }
    if (a->duration_us != b->duration_us) {
        return a->duration_us > b->duration_us ? -1 : 1;
    }
    return 0;
}

int psp_trace_stop(FILE *file)
{
    active = 0;
    if (!file) {
        return -1;
    }
    qsort(slices, count, sizeof(slices[0]), compare_slices);
    fputs("{\"traceEvents\":["
          "{\"ph\":\"M\",\"pid\":1,\"tid\":1,\"name\":\"thread_name\","
          "\"args\":{\"name\":\"OneShot main thread\"}},"
          "{\"ph\":\"M\",\"pid\":1,\"tid\":2,\"name\":\"thread_name\","
          "\"args\":{\"name\":\"Present to present\"}}", file);
    for (unsigned i = 0; i < count; ++i) {
        const TraceSlice *slice = &slices[i];
        int frame = slice->map_id >= 0;
        /* Names are internal ASCII literals with no JSON metacharacters. */
        fprintf(file, ",\n{\"ph\":\"X\",\"pid\":1,\"tid\":%d,\"ts\":%u,\"dur\":%u,\"name\":\"%s\"",
                frame ? 2 : 1, (unsigned)slice->offset_us, (unsigned)slice->duration_us, slice->name);
        if (frame) {
            fprintf(file, ",\"args\":{\"map\":%d,\"windowed\":%s}",
                    (int)slice->map_id, slice->windowed ? "true" : "false");
        }
        fputc('}', file);
    }
    fprintf(file, "],\"metadata\":{\"droppedSlices\":%u}}\n", dropped);
    return ferror(file) ? -1 : 0;
}
#endif
