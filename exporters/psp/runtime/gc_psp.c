#include <malloc.h>
#include <pspsysmem.h>
#include <pspthreadman.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#include "psp_trace.h"

/* The linker script places writable globals between these symbols. */
extern char _fdata[], _end[];

static void *psp_stack_top(void)
{
    SceKernelThreadInfo thread = {.size = sizeof(thread)};
    uintptr_t frame = (uintptr_t)__builtin_frame_address(0);
    if (sceKernelReferThreadStatus(sceKernelGetThreadId(), &thread) >= 0 &&
        thread.stack && thread.stackSize > 0) {
        uintptr_t base = (uintptr_t)thread.stack;
        uintptr_t top = base + thread.stackSize;
        printf("[gc] stack base=0x%08x size=%u frame=0x%08x\n",
                (unsigned)base, (unsigned)thread.stackSize, (unsigned)frame);
        if (frame >= base && frame < top) {
            return (void *)top;
        }
        printf("[gc] frame outside stack\n");
    } else {
        printf("[gc] refer thread status failed\n");
    }
    fputs("FAIL: Boehm GC could not locate the PSP main thread stack\n", stdout);
    abort();
}

/* Only the main PSP thread runs V and holds managed pointers. */
#define NOSYS 1
#define MIPS 1
#define mach_type_known 1
#define CPP_WORDSZ 32
#define STACKBOTTOM ((ptr_t)psp_stack_top())
#define DATASTART ((ptr_t)_fdata)
#define DATAEND ((ptr_t)_end)
#define GC_BUILTIN_ATOMIC 1
#define GC_ATOMIC_UNCOLLECTABLE 1
#define ALL_INTERIOR_POINTERS 1
#define GC_DISABLE_INCREMENTAL 1
#define IGNORE_DYNAMIC_LOADING 1
#define NO_GETCONTEXT 1
#define GC_NO_SIGSETJMP 1
#define HAVE_BUILTIN_UNWIND_INIT 1
#define GC_NO_VALLOC 1
#define GET_MEM(bytes) memalign(HBLKSIZE, (bytes))

#include "gc-allegrex.inc"

size_t psp_gc_heap_size(void)
{
    return GC_get_heap_size();
}

size_t psp_gc_free_bytes(void)
{
    return GC_get_free_bytes();
}

static void GC_CALLBACK record_free_span(struct hblk *block, int bucket, void *data)
{
    (void)bucket;
    size_t *largest = data;
    size_t bytes = HDR(block)->hb_sz;
    if (bytes > *largest)
        *largest = bytes;
}

static size_t largest_free_span(void)
{
    size_t largest = 0;
    GC_iterate_free_hblks(record_free_span, &largest);
    return largest;
}

int psp_gc_map_needs_collection(size_t events_bytes)
{
    size_t free_bytes = GC_get_free_bytes();
    if (events_bytes <= 128 * 1024 && free_bytes >= 5 * 1024 * 1024)
        return 0;
    size_t largest = largest_free_span();
    /* Leave room for TMX/layer preparation as well as the contiguous JSON input. */
    int collect = free_bytes < 5 * 1024 * 1024 || largest / 2 <= events_bytes;
#if PSP_BENCHMARK
    printf("bench: map preflight events=%zu free=%zu largest_span=%zu collect=%d\n",
           events_bytes, free_bytes, largest, collect);
    fflush(stdout);
#endif
    return collect;
}

#if PSP_PERF
void psp_log_map_input_memory(void)
{
    printf("bench: map input GC free=%zu largest_span=%zu\n", GC_get_free_bytes(), largest_free_span());
    fflush(stdout);
}
#endif

void psp_log_game_memory(int map)
{
    struct mallinfo heap = mallinfo();
    printf("game: memory map=%d native_used=%u native_free=%u gc_heap=%u gc_free=%u kernel_max=%u\n",
           map, (unsigned)heap.uordblks, (unsigned)heap.fordblks, (unsigned)GC_get_heap_size(),
           (unsigned)GC_get_free_bytes(), (unsigned)sceKernelMaxFreeMemSize());
}

void psp_gc_collect_after_startup(void)
{
    uint64_t started = psp_trace_begin();
    GC_gcollect();
    psp_trace_end(started, "GC after startup");
}

void psp_gc_collect_before_map(void)
{
    uint64_t started = psp_trace_begin();
    GC_gcollect();
    psp_trace_end(started, "GC before large map");
}

void psp_gc_collect_under_pressure(void)
{
    enum { CHECK_US = 250000, RETRY_US = 2000000, MIN_BYTES = 1024 * 1024 };
    static uint64_t next_check;
    uint64_t now = sceKernelGetSystemTimeWide();
    if (now < next_check)
        return;
    next_check = now + CHECK_US;
    /* Free bytes are reusable GC heap space, not free kernel memory. */
    if (GC_get_free_bytes() < MIN_BYTES && GC_get_bytes_since_gc() >= MIN_BYTES) {
        uint64_t started = psp_trace_begin();
        GC_gcollect();
        psp_trace_end(started, "GC under memory pressure");
        next_check = sceKernelGetSystemTimeWide() + RETRY_US;
    }
}
