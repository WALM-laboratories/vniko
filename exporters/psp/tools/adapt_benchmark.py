"""Install benchmark hooks in the isolated PSP build copy."""

import shutil
import sys
from pathlib import Path


def insert(directory, name, old, new):
    path = directory / name
    content = path.read_text()
    if content.count(old) != 1:
        raise ValueError(f"{path}: expected one hook for {old!r}")
    path.write_text(content.replace(old, new))


def main(directory):
    runtime = Path(__file__).resolve().parents[1] / "runtime"
    shutil.copyfile(runtime / "benchmark_psp.v", directory / "benchmark.v")
    insert(directory, "wme_boot.v", "\tif !headless {\n\t\te.play_walm_intro",
           "\tif false {\n\t\te.play_walm_intro")
    insert(directory, "wme_boot.v", "\tfor !boot.complete() && !e.quit {",
           "\tif !headless { return e.psp_start_benchmark(mut host, mut session, mut boot) }\n"
           "\tfor !boot.complete() && !e.quit {")
    insert(directory, "game_loop.v", "\tsession.load_map(1, 17, 17, .none, mut host)!",
           "\tmut benchmark := PspBenchmark{}\n"
           "\tbenchmark.start()\n"
           "\tsession.load_map(1, 17, 17, .none, mut host)!")
    insert(directory, "game_loop.v", "\tfor !e.quit && !session.closed {\n",
           "\tfor !e.quit && !session.closed {\n"
           "\t\tif !benchmark.next_frame(mut session, mut host)! {\n\t\t\tbreak\n\t\t}\n")
    insert(directory, "game_loop.v", "\t\t\te.read_frame_input(true)\n",
           "\t\t\te.read_frame_input(true)\n\t\t\tbenchmark.input(session, ticks)\n")
    insert(directory, "game_loop.v", "\tactors_started := C.psp_trace_begin()\n",
           "\tactors_started := C.psp_trace_begin()\n"
           "\tsample_actors := map_id == 200 && s.world.frame_count % 30 == 0\n"
           "\tmut refresh_us := i64(0)\n"
           "\tmut collision_us := i64(0)\n")
    insert(directory, "game_loop.v", "\t\tactor.refresh_page(s.world)!\n",
           "\t\trefresh_start := if sample_actors { time.sys_mono_now() } else { u64(0) }\n"
           "\t\tactor.refresh_page(s.world)!\n"
           "\t\tif sample_actors { refresh_us += i64((time.sys_mono_now() - refresh_start) / 1000) }\n")
    insert(directory, "game_loop.v", "\t\ts.world.resolve_actor_collisions(mut actor, ids)!\n",
           "\t\tcollision_start := if sample_actors { time.sys_mono_now() } else { u64(0) }\n"
           "\t\ts.world.resolve_actor_collisions(mut actor, ids)!\n"
           "\t\tif sample_actors { collision_us += i64((time.sys_mono_now() - collision_start) / 1000) }\n")
    insert(directory, "game_loop.v", "\tC.psp_trace_end(actors_started, c'Actor updates and collisions')\n\ts.world.player",
           "\tC.psp_trace_end(actors_started, c'Actor updates and collisions')\n"
           "\tif sample_actors {\n"
           "\t\tprintln('bench: actors frame=${s.world.frame_count} count=${ids.len} refresh_us=${refresh_us} collision_us=${collision_us}')\n"
           "\t}\n\ts.world.player")
    insert(directory, "game_map.v", "\twatch := time.new_stopwatch()\n\tmap_file := 'map${id}'\n\tkey :=",
           "\tprintln('bench: before_load from=${s.world.tilemap.map_id} to=${id}')\n"
           "\tC.psp_log_game_memory(id)\n"
           "\twatch := time.new_stopwatch()\n\tmap_file := 'map${id}'\n\tkey :=")
    insert(directory, "game_map.v", "\tprintln('game: map=${id} spawn=",
           "\tprintln('bench: after_load to=${id} us=${watch.elapsed().microseconds()}')\n"
           "\tC.psp_log_game_memory(id)\n"
           "\tprintln('game: map=${id} spawn=")
    insert(directory, "game_map.v",
           "fn psp_read_map_events(path string) !gamescript.MapEvents {\n"
           "\tsize := os.file_size(path)\n",
           "fn C.psp_log_map_input_memory()\n\n"
           "fn psp_read_map_events(path string) !gamescript.MapEvents {\n"
           "\tsize := os.file_size(path)\n"
           "\tif size > 128 * 1024 {\n"
           "\t\tprintln('bench: before event read ${os.file_name(path)} bytes=${size}')\n"
           "\t\tC.psp_log_map_input_memory()\n"
           "\t}\n")
    insert(directory, "game_effects.v", "\t\t\t\ttex := assets.load('pictures/${picture.name}')!\n",
           "\t\t\t\twatch := time.new_stopwatch()\n"
           "\t\t\t\ttex := assets.load('pictures/${picture.name}')!\n"
           "\t\t\t\tprintln('bench: art map=${s.world.tilemap.map_id} ${picture.name} us=${watch.elapsed().microseconds()}')\n")
    insert(directory, "game_color.v",
           "\t\t\t\t\tshade_xnb_gamma_into(source, tone, normalized, assets.gamma, mut assets.shade_scratch)",
           "\t\t\t\t\tif source.pixels.len >= 256 * 1024 && assets.shade_scratch.len < source.pixels.len {\n"
           "\t\t\t\t\t\tprintln('bench: rgba shade scratch grow ${name} bytes=${source.pixels.len}')\n"
           "\t\t\t\t\t}\n"
           "\t\t\t\t\tshade_xnb_gamma_into(source, tone, normalized, assets.gamma, mut assets.shade_scratch)")
    insert(directory, "game_color.v",
           "\t\tpixels := shade_xnb_gamma(source, tone, normalized, assets.gamma)",
           "\t\tif source.pixels.len >= 256 * 1024 {\n"
           "\t\t\tprintln('bench: rgba shade copy ${name} bytes=${source.pixels.len}')\n"
           "\t\t}\n"
           "\t\tpixels := shade_xnb_gamma(source, tone, normalized, assets.gamma)")


if __name__ == "__main__":
    main(Path(sys.argv[1]))
