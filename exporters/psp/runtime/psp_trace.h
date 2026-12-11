#ifndef ONESHOT_PSP_TRACE_H
#define ONESHOT_PSP_TRACE_H

#include <stdint.h>
#include <stdio.h>

#if PSP_PERF
void psp_trace_start(void);
int psp_trace_active(void);
int psp_trace_stop(FILE *file);
uint64_t psp_trace_begin(void);
/* Names are static string literals and remain valid until the capture ends. */
void psp_trace_end(uint64_t started, const char *name);
void psp_trace_span(uint64_t started, uint64_t finished, const char *name);
void psp_trace_frame(uint64_t started, uint64_t finished, int map_id, int windowed);
#else
static inline uint64_t psp_trace_begin(void) { return 0; }
static inline void psp_trace_end(uint64_t started, const char *name)
{
    (void)started;
    (void)name;
}
#endif

#endif
