module main

#include "psp_trace.h"

fn C.psp_trace_begin() u64
fn C.psp_trace_end(started u64, name &char)

// PSP build of the optional diagnostics shim. It keeps the Linux exporter's
// GamePerf call sites while routing the real accounting to runtime/psp_perf.c.
// A release build still calls the same symbols, but they compile to no-ops.

fn C.psp_perf_enabled() int
fn C.psp_perf_begin_frame()
fn C.psp_perf_after_update()
fn C.psp_perf_after_draw()
fn C.psp_perf_after_present(map_id int, windowed int)
fn C.psp_perf_limiter(elapsed_us u64)
fn C.psp_perf_region(region int)

struct GamePerf {
	enabled bool
}

fn (mut p GamePerf) begin_frame() {
	C.psp_perf_begin_frame()
}

fn (mut p GamePerf) after_update() {
	C.psp_perf_after_update()
}

fn (mut p GamePerf) after_draw() {
	C.psp_perf_after_draw()
}

fn (mut p GamePerf) after_present(map_id int, maximized bool) {
	C.psp_perf_after_present(map_id, if maximized { 0 } else { 1 })
}
