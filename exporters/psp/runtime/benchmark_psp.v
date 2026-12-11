module main

import core.gamescript
import rand
import time

fn C.psp_perf_trace_capture(start int)

struct PspBenchmarkScene {
	name      string
	map_id    int
	x         int
	y         int
	direction gamescript.Direction
	frames    int
	event_id  int
}

const psp_benchmark_scenes = [
	PspBenchmarkScene{name: 'wake', map_id: 1, frames: 1800},
	PspBenchmarkScene{name: 'settings_window', map_id: 2, frames: 120},
	PspBenchmarkScene{name: 'map2_fullscreen', map_id: 2, frames: 180},
	PspBenchmarkScene{name: 'basement', map_id: 2, frames: 340},
	PspBenchmarkScene{name: 'bathroom', map_id: 3, x: 8, y: 8, direction: .down, frames: 120},
	PspBenchmarkScene{name: 'door', map_id: 4, x: 17, y: 12, direction: .left, frames: 745},
	PspBenchmarkScene{name: 'mosaic', map_id: 63, x: 26, y: 15, direction: .down, frames: 150},
	PspBenchmarkScene{name: 'glitch', map_id: 91, x: 65, y: 39, direction: .up, frames: 180, event_id: 64},
	PspBenchmarkScene{name: 'bed_zoom', map_id: 188, x: 14, y: 14, direction: .down, frames: 180},
	PspBenchmarkScene{name: 'dense_dock', map_id: 200, x: 15, y: 17, direction: .down, frames: 360},
	PspBenchmarkScene{name: 'dense_dock_return', map_id: 200, x: 15, y: 17, direction: .down, frames: 240},
]

struct PspBenchmark {
mut:
	phase int
	frame int
}

fn (mut e Exporter) psp_start_benchmark(mut host WmeBootHost, mut session GameSession, mut boot gamescript.BootManager) ! {
	rand.seed([u32(0x4f534854), u32(1)])
	host.handle(gamescript.BootCommand{kind: .init_desktop}, mut boot, mut session)!
	session.locale = host.locale
	session.finish_headless_desktop()!
	session.resize_desktop(e.desktop_canvas(session.layout)!)!
	session.open_oneshot()!
	session.windows.reset_timer()
	host.play_song('MyBurdenIsLight', 100, 100)!
	println('bench: suite=1 scenes=${psp_benchmark_scenes.len}')
	e.play_game(mut host, mut session)!
}

fn (benchmark PspBenchmark) start() {
	scene := psp_benchmark_scenes[benchmark.phase]
	println('bench: begin ${benchmark.phase} ${scene.name} map=${scene.map_id}')
	C.psp_perf_trace_capture(1)
}

fn (mut benchmark PspBenchmark) next_frame(mut s GameSession, mut host WmeBootHost) !bool {
	scene := psp_benchmark_scenes[benchmark.phase]
	wake_done := benchmark.phase == 0 && s.world.tilemap.map_id == 2 && s.main_runner == none
		&& s.world.variables.get_variable(3) == 2
	if wake_done || benchmark.frame >= scene.frames {
		C.psp_perf_trace_capture(0)
		if benchmark.phase == 0 && !wake_done {
			return error('benchmark wake did not complete')
		}
		if scene.name == 'door' && s.world.tilemap.map_id != 13 {
			return error('benchmark door did not reach map13')
		}
		if scene.name == 'mosaic' && s.world.tilemap.map_id != 179 {
			return error('benchmark mosaic did not reach map179')
		}
		if scene.name == 'basement' && s.world.tilemap.map_id != 20 {
			return error('benchmark basement did not reach map20')
		}
		println('bench: end ${benchmark.phase} ${scene.name} frames=${benchmark.frame} map=${s.world.tilemap.map_id}')
		benchmark.phase++
		benchmark.frame = 0
		if benchmark.phase == psp_benchmark_scenes.len {
			println('bench: complete')
			return false
		}
		benchmark.start()
		benchmark.prepare(mut s, mut host)!
	}
	benchmark.frame++
	active := psp_benchmark_scenes[benchmark.phase]
	if active.event_id != 0 && benchmark.frame == 16 {
		psp_benchmark_trigger(active.name, active.event_id, mut s, mut host)!
	}
	if active.name == 'basement' {
		match benchmark.frame {
			16 { psp_benchmark_trigger(active.name, 10, mut s, mut host)! }
			116, 216 { psp_benchmark_trigger(active.name, 2, mut s, mut host)! }
			else {}
		}
	}
	return true
}

fn psp_benchmark_trigger(scene string, id int, mut s GameSession, mut host WmeBootHost) ! {
	actor := s.world.entities[id] or {
		return error('benchmark ${scene}: missing event ${id} on map${s.world.tilemap.map_id}')
	}
	println('bench: triggered ${scene} map=${s.world.tilemap.map_id} event=${id}')
	mut runner := gamescript.new_event_runner(actor.commands, id, actor.state.current_page_index, id)
	s.run_main(mut runner, false, gamescript.EventInput{}, mut host)!
}

fn (benchmark PspBenchmark) prepare(mut s GameSession, mut host WmeBootHost) ! {
	scene := psp_benchmark_scenes[benchmark.phase]
	s.game_settings = OneshotSettingsMenu{}
	if scene.name == 'settings_window' {
		s.game_settings = OneshotSettingsMenu{state: .open, opacity: 255}
	}
	if i := s.oneshot_window_index() {
		s.windows.windows[i].window.maximized = scene.name != 'settings_window'
		s.oneshot.window = s.windows.windows[i].window
	}
	s.saves.settings.fullscreen_scaling = .sharp
	if scene.name == 'basement' {
		s.world.flags.set_flag(178)
		s.world.flags.set_flag(7)
		s.world.flags.unset_flag(8)
	}
	if scene.x == 0 { return }
	s.main_runner = none
	s.dialog.kind = ''
	s.pictures.pictures.clear()
	s.world.variables.set_variable(4, 3)
	if scene.name == 'door' { s.world.variables.set_variable(1, 1) }
	if scene.name == 'glitch' { s.saves.settings.screen_tear = true }
	if scene.name == 'bed_zoom' { s.world.variables.set_variable(3, 1) }
	watch := time.new_stopwatch()
	s.load_map(scene.map_id, f32(scene.x), f32(scene.y), scene.direction, mut host)!
	s.transition_serial++
	println('bench: mapload ${scene.name} map=${scene.map_id} us=${watch.elapsed().microseconds()}')
}

fn (benchmark PspBenchmark) input(s GameSession, ticks int) FrameInput {
	scene := psp_benchmark_scenes[benchmark.phase].name
	if scene == 'wake' { return s.probe_input(ticks) }
	return FrameInput{
		confirm: (scene in ['door', 'bed_zoom']) && benchmark.frame % 6 == 0
		down: scene == 'settings_window' && benchmark.frame % 9 == 0
		left: (scene in ['map2_fullscreen', 'dense_dock', 'dense_dock_return']) && benchmark.frame % 80 in 16..29
		right: (scene in ['map2_fullscreen', 'dense_dock', 'dense_dock_return']) && benchmark.frame % 80 in 48..61
	}
}
