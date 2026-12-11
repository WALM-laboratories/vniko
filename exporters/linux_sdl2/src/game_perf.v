module main

import time

// Optional low-volume diagnostics. All times exclude the frame limiter.
struct GamePerf {
 enabled bool
mut:
 timer time.StopWatch
 frames int
 update_ns i64
 draw_ns i64
 present_ns i64
 update_end i64
 draw_end i64
 previous_hits u64
 previous_misses u64
 previous_reuses u64
}

fn (mut p GamePerf) begin_frame() {
 p.timer = time.new_stopwatch()
}

fn (mut p GamePerf) after_update() {
 p.update_end = p.timer.elapsed().nanoseconds()
}

fn (mut p GamePerf) after_draw() {
 p.draw_end = p.timer.elapsed().nanoseconds()
}

fn (mut p GamePerf) after_present(map_id int, assets GameAssets) {
 p.update_ns += p.update_end
 p.draw_ns += p.draw_end - p.update_end
 elapsed := p.timer.elapsed().nanoseconds()
 p.present_ns += elapsed - p.draw_end
 if elapsed > 50_000_000 {
  eprintln('slow_frame map=${map_id} total_ms=${f64(elapsed)/1000000:.2f} update_ms=${f64(p.update_end)/1000000:.2f} draw_ms=${f64(p.draw_end-p.update_end)/1000000:.2f} present_trim_ms=${f64(elapsed-p.draw_end)/1000000:.2f}')
 }
 p.frames++
 if p.frames < 120 { return }
 div := f64(p.frames) * 1000000
 hits := assets.shade_hits - p.previous_hits
 misses := assets.shade_misses - p.previous_misses
 reuses := assets.shade_reuses - p.previous_reuses
 eprintln('perf map=${map_id} update_ms=${f64(p.update_ns)/div:.2f} draw_ms=${f64(p.draw_ns)/div:.2f} present_ms=${f64(p.present_ns)/div:.2f} shade_hits=${hits} shade_misses=${misses} shade_reuses=${reuses} variants=${assets.shaded_count} shade_MiB=${f64(assets.shaded_bytes)/1048576:.2f}')
 p.previous_hits = assets.shade_hits
 p.previous_misses = assets.shade_misses
 p.previous_reuses = assets.shade_reuses
 p.frames = 0
 p.update_ns = 0
 p.draw_ns = 0
 p.present_ns = 0
}
