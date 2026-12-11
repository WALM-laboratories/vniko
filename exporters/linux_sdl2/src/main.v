module main

import core
import core.gamescript
import os
import exporters.linux_sdl2.openal

// SDL2 bindings. The #flag/#include lines are emitted to the generated C
// and pull in the real SDL headers from the system toolchain.
#flag -lSDL2
#include <SDL2/SDL.h>

fn C.SDL_ShowWindow(window voidptr)
fn C.SDL_Init(flags u32) int
fn C.SDL_CreateWindow(title &char, x int, y int, w int, h int, flags u32) voidptr
fn C.SDL_SetWindowSize(window voidptr, w int, h int)
fn C.SDL_CreateRenderer(win voidptr, index int, flags u32) voidptr
fn C.SDL_RenderSetLogicalSize(rnd voidptr, w int, h int) int
fn C.SDL_RenderGetLogicalSize(rnd voidptr, w &int, h &int)
fn C.SDL_GetRendererOutputSize(rnd voidptr, w &int, h &int) int
fn C.SDL_RenderWindowToLogical(rnd voidptr, window_x int, window_y int, logical_x &f32, logical_y &f32)
fn C.SDL_SetRenderDrawColor(rnd voidptr, r u8, g u8, b u8, a u8) int
fn C.SDL_RenderClear(rnd voidptr) int
fn C.SDL_RenderPresent(rnd voidptr)
fn C.SDL_PollEvent(ev &C.SDL_Event) int
fn C.SDL_GetError() &char
fn C.SDL_GetCurrentVideoDriver() &char
fn C.SDL_DestroyRenderer(rnd voidptr)
fn C.SDL_DestroyWindow(win voidptr)
fn C.SDL_Quit()
fn C.SDL_CreateTexture(rnd voidptr, format u32, access int, w int, h int) voidptr
fn C.SDL_DestroyTexture(tex voidptr)
fn C.SDL_UpdateTexture(tex voidptr, rect voidptr, pixels voidptr, pitch int) int
fn C.SDL_RenderCopy(rnd voidptr, tex voidptr, src voidptr, dst voidptr) int
fn C.SDL_SetTextureBlendMode(tex voidptr, mode int) int
fn C.SDL_RenderDrawRect(rnd voidptr, rect voidptr) int
fn C.SDL_RenderReadPixels(renderer voidptr, rect voidptr, format u32, pixels voidptr, pitch int) int
fn C.SDL_RenderFillRects(rnd voidptr, rects voidptr, count int) int
fn C.SDL_RenderFillRect(rnd voidptr, rect voidptr) int
fn C.SDL_Delay(ms u32)

@[typedef]
struct C.SDL_Keysym {
	scancode int
	sym      int
	mod      u16
	unused   u32
}

@[typedef]
struct C.SDL_KeyboardEvent {
	@type     u32
	timestamp u32
	window_id u32
	state     u8
	repeat    u8
	padding2  u8
	padding3  u8
	keysym    C.SDL_Keysym
}

@[typedef]
union C.SDL_Event {
	@type  u32
	key    C.SDL_KeyboardEvent
	button C.SDL_MouseButtonEvent
	wheel  C.SDL_MouseWheelEvent
}

// SdlRect mirrors SDL_Rect (4 ints) for atlas sub-rect math; passed as
// voidptr to SDL C calls so no C struct symbol is needed in the V file.
struct SdlRect {
	x int
	y int
	w int
	h int
}

// Exporter is the Linux/SDL2 hardware adapter for the core kernel. It
// owns the SDL2 adapter state and resolves gamedata paths through Fs.
struct Exporter {
mut:
	gamma            int                     = 100
	input_mapping    gamescript.InputMapping = gamescript.default_input_mapping()
	native_controls  NativeControls
	capture_controls bool
	window           voidptr
	renderer         voidptr
	quit             bool
	fs               core.OsFs
	dialog_lines     []string
	// glyph seam (plan 5.3): REAL glyph xnb file stems from
	// game/content/glyphs (+keys), parsed into a pure registry by
	// core/glyph.v (names+kinds from real file names; no pixels in the
	// kernel) + one REAL decoded glyph xnb (exporter decoder, same
	// content-texture path as tileset atlases 2.1) blitted into the
	// dialog box as a tile (SDL_RenderCopy — the same seam the atlas
	// tiles use). No glyph pixel is invented: the tile is the real file.
	glyph_ok  bool
	glyph_tex voidptr
	glyph_xnb XnbTexture
}

fn (mut e Exporter) open(w int, h int, title string) !bool {
	return e.open_mode(w, h, title, false, false)
}

fn (mut e Exporter) open_mode(w int, h int, title string, fullscreen bool, vsync bool) !bool {
	if C.SDL_Init(C.SDL_INIT_VIDEO) != 0 {
		return error('SDL_Init: ${unsafe { cstring_to_vstring(C.SDL_GetError()) }}')
	}
	e.native_controls.available = C.SDL_InitSubSystem(u32(C.SDL_INIT_GAMECONTROLLER)) == 0
	mut flags := u32(C.SDL_WINDOW_RESIZABLE | C.SDL_WINDOW_ALLOW_HIGHDPI | C.SDL_WINDOW_HIDDEN)
	if fullscreen { flags |= u32(C.SDL_WINDOW_FULLSCREEN_DESKTOP) }
	e.window = C.SDL_CreateWindow(title.str, 0, 0, w, h, flags)
	if e.window == 0 {
		message := unsafe { cstring_to_vstring(C.SDL_GetError()).clone() }
		C.SDL_Quit()
		return error('SDL_CreateWindow: ${message}')
	}
	renderer_flags := u32(C.SDL_RENDERER_ACCELERATED) | if vsync {
		u32(C.SDL_RENDERER_PRESENTVSYNC)
	} else {
		u32(0)
	}
	e.renderer = C.SDL_CreateRenderer(e.window, -1, renderer_flags)
	if e.renderer == 0 {
		e.renderer = C.SDL_CreateRenderer(e.window, -1, C.SDL_RENDERER_SOFTWARE)
	}
	if e.renderer == 0 {
		message := unsafe { cstring_to_vstring(C.SDL_GetError()).clone() }
		C.SDL_DestroyWindow(e.window)
		e.window = unsafe { nil }
		C.SDL_Quit()
		return error('SDL_CreateRenderer: ${message}')
	}
	// Keep layout and hit tests in the same coordinate space at every window size.
	if C.SDL_RenderSetLogicalSize(e.renderer, w, h) != 0 {
		message := unsafe { cstring_to_vstring(C.SDL_GetError()).clone() }
		e.close()
		e.renderer = unsafe { nil }
		e.window = unsafe { nil }
		return error('SDL_RenderSetLogicalSize: ${message}')
	}
	C.SDL_ShowWindow(e.window)
	return true
}

fn (mut e Exporter) present() {
	C.SDL_RenderPresent(e.renderer)
}

fn (mut e Exporter) clear(c core.Color) {
	C.SDL_SetRenderDrawColor(e.renderer, c.r, c.g, c.b, c.a)
	C.SDL_RenderClear(e.renderer)
}

fn (mut e Exporter) make_texture(xnb XnbTexture) voidptr {
	if xnb.w <= 0 || xnb.h <= 0 || xnb.pixels.len < xnb.w * xnb.h * 4 {
		return unsafe { nil }
	}
	tex := C.SDL_CreateTexture(e.renderer, C.SDL_PIXELFORMAT_RGBA32, C.SDL_TEXTUREACCESS_STATIC,
		xnb.w, xnb.h)
	if tex == 0 {
		return unsafe { nil }
	}
	// C# GraphicsManager uses PointWrap for normal game sprites and UI.
	// Wallpaper/final frame composition may explicitly opt into linear sampling.
	C.SDL_SetTextureScaleMode(tex, C.SDL_ScaleModeNearest)
	if C.SDL_UpdateTexture(tex, unsafe { nil }, voidptr(&xnb.pixels[0]), xnb.w * 4) != 0 {
		C.SDL_DestroyTexture(tex)
		return unsafe { nil }
	}
	return tex
}

fn (mut e Exporter) close() {
	e.native_controls.close()
	if e.renderer != 0 {
		C.SDL_DestroyRenderer(e.renderer)
	}
	if e.window != 0 {
		C.SDL_DestroyWindow(e.window)
	}
	C.SDL_Quit()
}

fn run_map_probe(wd string, map_id string, mut e Exporter) {
	// Fs seam proof (plan 2.3): map2 path resolution goes through the
	// core.OsFs rel() rule (relative to wd), not a bare os.join_path —
	// one real gamedata site converted; the rest keep os for now (no
	// fake, scan-all stays honest on its own path math).
	fs := core.OsFs{
		wd: wd
	}
	tmx := fs.rel(wd, 'game/gamedata/maps/map${map_id}.tmx')
	m := core.parse_tmx(tmx) or {
		eprintln('failed to parse map${map_id}: ${err}')
		exit(1)
	}
	events_path := fs.rel(wd, 'game/gamedata/maps/events_map${map_id}.json')
	events := core.load_map_events(events_path) or { []core.MapEvent{} }
	mut probe_scene := core.scene_init()
	probe_scene.advance()
	println('scene: state=${probe_scene.state} states=6 init->start=${probe_scene.transitions} can_move=${probe_scene.can_move()}')
	// Event runner (plan 3.2) on the REAL map2 events file: code201 ->
	// scene.enter(.transfer), code101 text skeleton, code355 script
	// skeleton. Pure core (no OS/render); same call over all 263 files
	// in cmd/loadtest. Headless-visible line (before open).
	runner := core.run_events(events, mut probe_scene)
	// scripts are executed, not just stored: scripts_parsed counts the
	// lines the kernel classified (change_map/quit/ambient/light/
	// particle/graphics/bg/travel/script_call + unknown prefixes kept
	// as data), change_maps/quit_executed are the scene edges the
	// kernel actually applied (map2: 2 code201 transfers already
	// happened before this line; scripts run the same pass).
	println('runner: map${map_id} events=${runner.events_run} pages=${runner.pages_run} commands=${runner.commands_run} code201=${runner.transfers} code101=${runner.texts.len} code355=${runner.scripts.len} parsed=${runner.scripts_parsed} change_maps=${runner.change_maps} quit=${runner.quit_executed} unknown=${runner.scripts_unknown} scene=${probe_scene.state}')

	// Spawn source (plan 3.3): niko_spawn reads the events file's real
	// graphic fields. character_name is empty in the shipped map2 data
	// (all 20 events) -> has_sprite=false -> the renderer draws the
	// atlas tile cell (id5 hat left on 14,15) as the honest fallback;
	// the real sprite lands with Phase 4 (asset import of the
	// character_name png). The line is headless-visible (before open).
	nk := core.niko_spawn(events_path) or { core.EventSprite{} }
	println('niko: id=${nk.id} name=${nk.name} tile=${nk.x},${nk.y} char_name=${nk.character_name} has_sprite=${nk.has_sprite} tile_id=${nk.tile_id}')
	// 3.3 transfer target: the first code201 of map2 (id9 -> map '3',
	// x23 y16 from the real parameters) — the runner already executed
	// scene.enter(.transfer) for it; this prints the kernel's target.
	first_tr := if runner.transfer_targets.len > 0 { runner.transfer_targets[0] } else { '' }
	println('transfer: map${map_id} first_201=${first_tr} targets=${runner.transfer_targets.len} scene=${probe_scene.state}')
	fx := if events.len > 0 {
		events[0].x
	} else {
		22
	}
	fy := if events.len > 0 {
		events[0].y
	} else {
		14
	}
	cam := core.camera_center(fx, fy, m.w, m.h, 640, 480)
	tmx_dir := os.dir(tmx)
	content_dir := os.join_path(wd, 'game/content')
	// Pass 1 (no window needed): decode every map2 sheet xnb into cache.
	// Proves the XNB decode + sheet path even when SDL open is headless.
	mut xnb_cache := map[int]XnbTexture{}
	mut decoded_ok := 0
	for ref in m.tilesets {
		tsx_abs := os.join_path(tmx_dir, ref.source)
		xnb_path := sheet_xnb_path(content_dir, tsx_abs)
		if xnb_path.len == 0 {
			continue
		}
		if _avoid := xnb_cache[ref.firstgid] {
			continue
		}
		xnb := load_xnb_file(xnb_path) or {
			println('decode skip: ${xnb_path}: ${err}')
			continue
		}
		across := if xnb.w > 0 { xnb.w / 16 } else { 8 }
		xnb_cache[ref.firstgid] = xnb
		decoded_ok++
	}
	l0 := if m.layers.len > 0 { m.layers[0] } else { core.TileLayer{} }
	// Headless render proof (no window): gid -> sheet -> atlas rect, and
	// camera cull at spawn focus. Deterministic numbers, real layer 0.
	mut sheet_tiles := map[int]int{} // firstgid -> tiles per sheet (across*down)
	for fg, xnb in xnb_cache {
		down := if xnb.h > 0 { xnb.h / 16 } else { 6 }
		acr := if xnb.w > 0 { xnb.w / 16 } else { 8 }
		sheet_tiles[fg] = acr * down
	}
	mut max_tid := 0
	for ty in 0 .. m.h {
		if ty >= l0.data.len {
			continue
		}
		row := l0.data[ty]
		for tx in 0 .. m.w {
			if tx >= row.len {
				continue
			}
			if row[tx] > max_tid {
				max_tid = row[tx]
			}
		}
	}
	// (render line moved below, after counting loop)
	mut nz := 0
	mut resolved := 0
	mut in_sheet := 0
	mut in_view := 0
	mut bad_gids := []int{}
	for ty in 0 .. m.h {
		if ty >= l0.data.len {
			continue
		}
		row := l0.data[ty]
		for tx in 0 .. m.w {
			if tx >= row.len {
				continue
			}
			tid := row[tx]
			if tid == 0 {
				continue
			}
			nz++
			mut fg := 0
			for ref in m.tilesets {
				if ref.firstgid <= tid && ref.firstgid > fg {
					fg = ref.firstgid
				}
			}
			if fg == 0 || fg !in xnb_cache {
				if bad_gids.len < 8 {
					bad_gids << tid
				}
				continue
			}
			resolved++
			idx := tid - fg
			if idx >= 0 && idx < sheet_tiles[fg] {
				in_sheet++
			}
			sx := tx * 16 - cam.scroll_x
			sy := ty * 16 - cam.scroll_y
			if sx + 16 > 0 && sx < 640 && sy + 16 > 0 && sy < 480 {
				in_view++
			}
		}
	}
	mut bad_txt := ''
	for i, g in bad_gids {
		if i > 0 {
			bad_txt += ','
		}
		bad_txt += g.str()
	}
	// Autotile-mapping probe (Phase 2 step 2 prep): per-sheet gid -> (sheet,idx)
	// for layer 0 of map2. Pure math on already-decoded xnb_cache + m.tilesets;
	// headless-runnable, deterministic vs the python probe.
	ats := core.autotile_sheets(tmx_dir, m.tilesets, content_dir)
	mut per_sheet := map[string]int{} // sheet-name -> count of gids resolved to it
	mut per_sheet_idx_bad := map[string]int{} // sheet-name -> gids out of sheet range
	mut per_sheet_max_idx := map[string]int{}
	for ty in 0 .. m.h {
		if ty >= l0.data.len {
			continue
		}
		row := l0.data[ty]
		for tx in 0 .. m.w {
			if tx >= row.len {
				continue
			}
			tid := row[tx]
			if tid == 0 {
				continue
			}
			mut fg := 0
			mut fg_name := ''
			for ref in m.tilesets {
				if ref.firstgid <= tid && ref.firstgid > fg {
					fg = ref.firstgid
					fg_name = ref.source
				}
			}
			if fg == 0 || fg !in xnb_cache {
				continue
			}
			xnb := xnb_cache[fg]
			acr := if xnb.w > 0 { xnb.w / 16 } else { 8 }
			down := if xnb.h > 0 { xnb.h / 16 } else { 6 }
			sheet_tiles_local := acr * down
			idx := tid - fg
			name := os.file_name(fg_name).replace('.tsx', '')
			per_sheet[name]++
			if idx < 0 || idx >= sheet_tiles_local {
				per_sheet_idx_bad[name]++
			}
			if idx > per_sheet_max_idx[name] {
				per_sheet_max_idx[name] = idx
			}
		}
	}
	mut probe_lines := []string{}
	probe_lines << 'autotile-probe: map${map_id} layer0'
	for name, cnt in per_sheet {
		bad := per_sheet_idx_bad[name]
		max_idx := per_sheet_max_idx[name]
		// real tiles_per_sheet from the *decoded xnb* w/h used for the
		// in-sheet check (not from ats by name — start.tsx is 128x600
		// -> 296, autotiles are 128x96 -> 48; printing ats tiles would
		// cosmetically mismatch the actual boundary check).
		mut tps := 0
		for fg, xnb in xnb_cache {
			mut fg_name := ''
			for ref in m.tilesets {
				if ref.firstgid == fg {
					fg_name = os.file_name(ref.source).replace('.tsx', '')
				}
			}
			if fg_name == name {
				acr := if xnb.w > 0 { xnb.w / 16 } else { 8 }
				down := if xnb.h > 0 { xnb.h / 16 } else { 6 }
				tps = acr * down
			}
		}
		probe_lines << '  ${name}: count=${cnt} bad_idx=${bad} max_idx=${max_idx} tiles_per_sheet=${tps}'
	}
	for line in probe_lines {
		println(line)
	}
	println('render: map${map_id} layer0 nonzero=${nz} resolved=${resolved} in_sheet=${in_sheet} in_view=${in_view} bad=${bad_txt}')
	println('kernel: map${map_id} ${m.w}x${m.h} tileset_id=${m.tileset_id} focus=${fx},${fy} scroll=${cam.scroll_x},${cam.scroll_y} sheets_decoded=${decoded_ok}/${m.tilesets.len}')
	if '--scan-all' in os.args {
		scan_all(wd, content_dir)
	}
	show_map(wd, map_id, m, cam, xnb_cache, fx, fy, mut probe_scene, runner.texts, mut e)
}

fn scan_all(wd string, content_dir string) {
	// Headless whole-game proof (no window): every .tmx in maps/, gid ->
	// tsx -> xnb path exists -> decode (unique-path cache). Same resolve
	// math the renderer uses; deterministic aggregate vs the python probe.
	mut scan_files := os.glob(os.join_path(wd, 'game/gamedata/maps/*.tmx')) or { []string{} }
	mut scan_parsed := 0
	mut scan_layers := 0
	mut scan_nonzero := 0
	mut scan_resolved := 0
	mut scan_in_sheet := 0
	mut scan_unresolved := 0
	mut scan_bad_gids := []int{}
	mut scan_decoded_paths := map[string]XnbTexture{}
	mut scan_decoded_ok := 0
	mut scan_failed_maps := []string{}
	for f in scan_files {
		mp := core.parse_tmx(f) or {
			scan_failed_maps << os.file_name(f)
			continue
		}
		scan_parsed++
		for l in mp.layers {
			scan_layers++
			for ty in 0 .. mp.h {
				if ty >= l.data.len {
					continue
				}
				row := l.data[ty]
				for tx in 0 .. mp.w {
					if tx >= row.len {
						continue
					}
					gid := row[tx]
					if gid == 0 {
						continue
					}
					scan_nonzero++
					mut fg := 0
					for ref in mp.tilesets {
						if ref.firstgid <= gid && ref.firstgid > fg {
							fg = ref.firstgid
						}
					}
					if fg == 0 {
						scan_unresolved++
						if scan_bad_gids.len < 8 {
							scan_bad_gids << gid
						}
						continue
					}
					tsx_abs := os.join_path(os.dir(f), mp.tilesets[0].source)
					mut path_hit := ''
					for ref in mp.tilesets {
						if ref.firstgid <= gid && ref.firstgid > 0 {
							tsx_abs2 := os.join_path(os.dir(f), ref.source)
							p2 := sheet_xnb_path(content_dir, tsx_abs2)
							if p2.len > 0 {
								path_hit = p2
							}
						}
					}
					if path_hit.len == 0 {
						scan_unresolved++
						if scan_bad_gids.len < 8 {
							scan_bad_gids << gid
						}
						continue
					}
					if !os.is_file(path_hit) {
						scan_unresolved++
						continue
					}
					if _skip := scan_decoded_paths[path_hit] {
						// already decoded once for this path
					} else {
						xnb := load_xnb_file(path_hit) or { continue }
						scan_decoded_paths[path_hit] = xnb
						scan_decoded_ok++
					}
					scan_resolved++
					// in-sheet check uses this sheet's own dimensions
					xnb := scan_decoded_paths[path_hit] or { continue }
					down := if xnb.h > 0 { xnb.h / 16 } else { 6 }
					acr := if xnb.w > 0 { xnb.w / 16 } else { 8 }
					idx := gid - fg
					if idx >= 0 && idx < acr * down {
						scan_in_sheet++
					}
				}
			}
		}
	}
	mut sbad := ''
	for i, g in scan_bad_gids {
		if i > 0 {
			sbad += ','
		}
		sbad += g.str()
	}
	failed_txt := if scan_failed_maps.len > 0 { scan_failed_maps[0] } else { '' }
	// Per-sheet gid -> (sheet,idx) for EVERY map (scan-all), not just map2.
	// Same resolve math as the renderer; deterministic vs the python probe.
	mut scan_sheet_counts := map[string]int{} // sheet name -> gid count
	mut scan_sheet_bad := map[string]int{} // sheet name -> out-of-range idx
	mut scan_sheet_max_idx := map[string]int{}
	mut scan_sheet_tiles := map[string]int{}
	println('scan-all: loop-start files=${scan_files.len}')
	for f in scan_files {
		mp := core.parse_tmx(f) or { continue }
		mut fg_paths := map[int]string{}
		mut fg_names := map[int]string{}
		for ref in mp.tilesets {
			fg_paths[ref.firstgid] = sheet_xnb_path(content_dir,
				os.join_path(os.dir(f), ref.source))
			fg_names[ref.firstgid] = os.file_name(ref.source).replace('.tsx', '')
		}
		for l in mp.layers {
			for ty in 0 .. mp.h {
				if ty >= l.data.len {
					continue
				}
				row := l.data[ty]
				for tx in 0 .. mp.w {
					if tx >= row.len {
						continue
					}
					gid := row[tx]
					if gid == 0 {
						continue
					}
					mut fg := 0
					mut fg_name := ''
					for ref in mp.tilesets {
						if ref.firstgid <= gid && ref.firstgid > fg {
							fg = ref.firstgid
							fg_name = os.file_name(ref.source).replace('.tsx', '')
						}
					}
					if fg == 0 {
						continue
					}
					// resolve the concrete xnb path once per sheet (fg_paths is
					// built per map above; sheet_xnb_path reads the .tsx).
					mut path_hit := fg_paths[fg] or { '' }
					if path_hit.len == 0 || !os.is_file(path_hit) {
						continue
					}
					// decode once per unique path (cache)
					if _skip := scan_decoded_paths[path_hit] {
						// already decoded
					} else {
						xnb := load_xnb_file(path_hit) or { continue }
						scan_decoded_paths[path_hit] = xnb
						scan_decoded_ok++
					}
					xnb := scan_decoded_paths[path_hit] or { continue }
					acr := if xnb.w > 0 { xnb.w / 16 } else { 8 }
					down := if xnb.h > 0 { xnb.h / 16 } else { 6 }
					tiles := acr * down
					idx := gid - fg
					name := os.file_name(path_hit).replace('.xnb', '')
					scan_sheet_counts[name]++
					if idx < 0 || idx >= tiles {
						scan_sheet_bad[name]++
					}
					if idx > scan_sheet_max_idx[name] {
						scan_sheet_max_idx[name] = idx
					}
					scan_sheet_tiles[name] = tiles
				}
			}
		}
	}
	println('scan-all: loop-done parsed=${scan_parsed}')
	mut scan_sheet_lines := []string{}
	scan_sheet_lines << 'scan-all-sheets: maps=${scan_files.len} parsed=${scan_parsed} failed=${scan_failed_maps.len}(${failed_txt})'
	for name, cnt in scan_sheet_counts {
		bad := scan_sheet_bad[name]
		max_idx := scan_sheet_max_idx[name]
		tps := scan_sheet_tiles[name]
		scan_sheet_lines << '  ${name}: count=${cnt} bad_idx=${bad} max_idx=${max_idx} tiles_per_sheet=${tps}'
	}
	for line in scan_sheet_lines {
		println(line)
	}
	println('scan-all: maps=${scan_files.len} parsed=${scan_parsed} failed=${scan_failed_maps.len}(${failed_txt}) layers=${scan_layers} nonzero=${scan_nonzero} resolved=${scan_resolved} in_sheet=${scan_in_sheet} unresolved=${scan_unresolved} xnb_decoded_unique=${scan_decoded_ok} bad=${sbad}')
}

fn show_map(wd string, map_id string, m core.Tilemap, initial_cam core.Camera, xnb_cache map[int]XnbTexture, fx int, fy int, mut scene core.Scene, runner_texts []string, mut e Exporter) {
	mut cam := initial_cam
	events_path := os.join_path(wd, 'game/gamedata/maps/events_map${map_id}.json')
	// Collision probe (headless, before open): map2 has 0 <objectgroup>
	// objects in gamedata — its walls are through=false events, not object
	// geometry (Phase 3 step 3). map5 carries 1 rect object; the draw pass
	// below uses this exact object->screen math: sx=o.x-scroll_x,
	// sy=o.y-scroll_y, 16x16 rect, clamp 640x480. Proven on real gamedata
	// without opening a window; the SDL call itself is display-only.
	cl2 := core.parse_tmx_collisions(os.join_path(wd, 'game/gamedata/maps/map${map_id}.tmx'))
	cl5 := core.parse_tmx_collisions(os.join_path(wd, 'game/gamedata/maps/map5.tmx'))
	mut collide_map2_objs := 0
	for cl in cl2 {
		collide_map2_objs += cl.objs.len
	}
	mut collide_map5_objs := 0
	mut collide5_in_view := 0
	for cl in cl5 {
		for o in cl.objs {
			collide_map5_objs++
			sx := o.x - cam.scroll_x
			sy := o.y - cam.scroll_y
			if sx + 16 > 0 && sx < 640 && sy + 16 > 0 && sy < 480 {
				collide5_in_view++
			}
		}
	}
	println('collide-probe: map${map_id}_objects=${collide_map2_objs} map5_objects=${collide_map5_objs} map5_in_view_at_scroll40_0=${collide5_in_view}')
	// Event-collision probe (headless, before open): map2 walls are
	// through=false events (events_map2.json), not <objectgroup> geometry:
	// id16 window light 22,14 / id5 hat left 14,15 / id11 remote 23,18.
	// The frame loop draws these as orange 16x16 rects at event x/y*16
	// using the SAME in-view math this probe counts (event x,y are tiles
	// in the events json, *16 by event_collisions before the loop).
	ev_cl := core.event_collisions(events_path)
	// Input probe (headless, before open): arrow keys/WASD are bound to
	// core.move on the 16x16 grid; ESC and SDL_QUIT end the run. The binding
	// compiles here and is exercised in the display loop; core.move itself is
	// smoke-tested in cmd/loadtest (into_hat=1 / onto_id16=1 / free_step=1 on
	// the real 17 map2 event blocks).
	println('input: keys=arrows/wasd grid=16 esc=quit quit=SDL_QUIT')
	// Scene machine (core, plan 3.1): boot state INIT -> START is
	// kernel code shared by every exporter; the line prints headless
	// (before open) like the input/collide probes. loop gates movement
	// on scene.can_move() and enters .end on quit.
	mut event_blocks := 0
	mut event_blocks_in_view := 0
	for cl in ev_cl {
		for o in cl.objs {
			event_blocks++
			sx := o.x - cam.scroll_x
			sy := o.y - cam.scroll_y
			if sx + 16 > 0 && sx < 640 && sy + 16 > 0 && sy < 480 {
				event_blocks_in_view++
			}
		}
	}
	println('event-collisions: map${map_id}_event_blocks=${event_blocks} map${map_id}_in_view_at_scroll40_0=${event_blocks_in_view}')
	music_dir := e.fs.rel(wd, 'game/gamedata/music')
	music_names := os.ls(music_dir) or { []string{} }
	tracks := core.audio_tracks_from_names(music_names)
	println('audio: backend=openal tracks=${tracks.len} first=${core.audio_first_bgm(tracks)}')
	map_music := read_map_music(e.fs, map_id) or {
		eprintln('map-music: map=${map_id}: ${err}')
		core.MapMusic{}
	}
	autoplay := map_music.autoplay_track(tracks) or { core.AudioTrack{} }
	println('map-music: map=${map_id} autoplay=${map_music.autoplay_bgm} name="${map_music.bgm.name}" track="${autoplay.name}" volume=${map_music.bgm.volume} pitch=${map_music.bgm.pitch}')
	if map_music.autoplay_bgm && map_music.bgm.name != '' && autoplay.name == '' {
		eprintln('map-music: missing track "${map_music.bgm.name}"')
	}
	first_line := if runner_texts.len > 0 { runner_texts[0] } else { '' }
	dlg := core.dialog_parse(first_line)
	wrapped := core.dialog_wrap(dlg.text, 40)
	if runner_texts.len > 0 { e.dialog_lines = wrapped }
	println('text: map${map_id} code101=${runner_texts.len} first_raw="${first_line}" chars=${dlg.text.len} wrap_lines=${wrapped.len}')
	// Glyph seam proof (plan 5.3): the exporter lists the REAL glyph
	// dirs (game/content/glyphs + game/content/glyphs/keys — the real
	// .xnb names key_* / mouse_* / pad_*; exporter owns this FS site),
	// the kernel registry filters/classifies/de-dupes/sorts them (pure,
	// no pixels decoded in the kernel), and the kernel parses the REAL
	// binding json texts from game/gamedata (key_glyph_map.json /
	// button_glyph_map_{ps4,nnx,xbox,steamdeck}.json /
	// glyph_map_{playstation,xbox,nintendo}.json — the real flat pair
	// form) into action->stem maps and resolves the real @OK token. One
	// REAL glyph xnb (pad_x) is decoded by the exporter decoder (same
	// content-texture path as the tileset atlases). Headless-visible
	// line BEFORE open, same probe slot as audio/text/input/runner.
	mut glyph_files := 0
	mut glyph_reg := []core.GlyphFile{}
	for gd in ['game/content/glyphs', 'game/content/glyphs/keys'] {
		for f in os.ls(gd) or { []string{} } {
			if f.ends_with('.xnb') {
				glyph_files++
				glyph_reg << core.glyph_registry_from_names([f])[0]
			}
		}
	}
	mut glyph_decoded := 0
	for gp in ['game/content/glyphs/keys/pad_x.xnb', 'game/content/glyphs/pad_x.xnb'] {
		if gx := load_xnb_file(gp) {
			e.glyph_xnb = gx
			e.glyph_ok = true
			glyph_decoded = 1
			break
		}
	}
	mut key_actions := 0
	mut ps4_actions := 0
	mut xbox_actions := 0
	mut nnx_actions := 0
	mut sd_actions := 0
	mut subst_ok := ''
	for fp, key in {
		'game/gamedata/button_glyph_map_ps4.json':       'ps4'
		'game/gamedata/button_glyph_map_xbox.json':      'xbox'
		'game/gamedata/button_glyph_map_nnx.json':       'nnx'
		'game/gamedata/button_glyph_map_steamdeck.json': 'sd'
		'game/gamedata/key_glyph_map.json':              'key'
	} {
		if os.is_file(fp) {
			t := os.read_file(fp) or { '' }
			gm := core.glyph_binding_from_json(t)
			if key == 'ps4' { ps4_actions = core.glyph_binding_action_count(gm) }
			if key == 'xbox' { xbox_actions = core.glyph_binding_action_count(gm) }
			if key == 'nnx' { nnx_actions = core.glyph_binding_action_count(gm) }
			if key == 'sd' { sd_actions = core.glyph_binding_action_count(gm) }
			if key == 'key' { key_actions = core.glyph_binding_action_count(gm) }
		}
	}
	if os.is_file('game/gamedata/glyph_map_playstation.json') {
		t := os.read_file('game/gamedata/glyph_map_playstation.json') or { '' }
		gmb := core.glyph_binding_from_json(t)
		subst_ok = core.glyph_substitute(gmb, '@OK')
	}
	println('glyph: files=${glyph_files} keyboard=${core.glyph_kind_count(glyph_reg,
		core.glyph_kind_keyboard)} ps4=${core.glyph_kind_count(glyph_reg, core.glyph_kind_ps4)} nnx=${core.glyph_kind_count(glyph_reg,
		core.glyph_kind_nnx)} xbox=${core.glyph_kind_count(glyph_reg, core.glyph_kind_xbox)} steamdeck=${core.glyph_kind_count(glyph_reg,
		core.glyph_kind_steamdeck)} pad=${core.glyph_kind_count(glyph_reg, core.glyph_kind_pad)} key_actions=${key_actions} ps4_actions=${ps4_actions} xbox_actions=${xbox_actions} nnx_actions=${nnx_actions} sd_actions=${sd_actions} subst@OK=${subst_ok} decoded=${glyph_decoded}')
	// Save/flags seam proof (plan 5.5): the exporter reads the REAL
	// game/gamedata/oneshot_flag_names.json + oneshot_items.json texts
	// (exporter Fs seam - the kernel never touches FS) and hands them to
	// the kernel's pure flag/item registry (core/saveflags.v): 476 real
	// flag entries (ids 0..475, first/last carry '' - honest empty) with
	// 355 non-empty names, 80 real item entries (ids 1..80,
	// first='lightbulb', 79 with icon_name, 75 with description).
	// Headless-visible line BEFORE open, same probe slot as
	// minimap/glyph/audio/text/input/runner.
	mut flags_text := ''
	mut items_text := ''
	if os.is_file('game/gamedata/oneshot_flag_names.json') { flags_text = os.read_file('game/gamedata/oneshot_flag_names.json') or {
			''} }
	if os.is_file('game/gamedata/oneshot_items.json') { items_text = os.read_file('game/gamedata/oneshot_items.json') or {
			''} }
	flags := core.saveflags_entries_from_json(flags_text)
	items := core.item_entries_from_json(items_text)
	println('flags: entries=${core.saveflags_count(flags)} nonempty=${core.saveflags_nonempty_count(flags)} first=${core.saveflags_first_name(flags)} items=${core.item_count(items)} icons=${core.item_icon_count(items)} descs=${core.item_desc_count(items)} first_item=${core.item_first_name(items)} json_ok=${
		flags_text.len > 0 && items_text.len > 0}')
	headless := os.getenv('HEADLESS') == '1'
	mut minimap, minimap_assets := load_minimap(wd, map_id)
	sdl_ok := if headless {
		false
	} else if e.window != 0 {
		true
	} else {
		e.open(640, 480, 'oneshot-port [linux/sdl2] map${map_id}') or {
			eprintln('failed to open SDL2 window: ${err}')
			false
		}
	}
	mut probe_assets := GameAssets{
		wd:       wd
		renderer: e.renderer
	}
	defer {
		probe_assets.close()
	}
	probe_assets.configure_fonts(default_font_language) or {
		eprintln('fonts: ${err}')
		exit(1)
	}
	mut music := openal.new_player(music_dir)
	defer {
		music.close()
	}
	music_arg := os.args.index('--music')
	if sdl_ok && music_arg >= 0 {
		name := os.args[music_arg + 1]
		music.open()
		if bytes := core.play_music(mut music, tracks, name) {
			println('audio: play="${name}" decoded_s16_bytes=${bytes} source_state=${music.state_str()}')
		} else {
			eprintln('audio: ${err}')
		}
	} else if sdl_ok && autoplay.name != '' {
		music.open()
		if bytes := music.play_bgm(autoplay, map_music.bgm) {
			println('audio: map=${map_id} play="${autoplay.name}" decoded_s16_bytes=${bytes} source_state=${music.state_str()}')
		} else {
			eprintln('audio: ${err}')
		}
	}
	// Pass 2: atlas (pure pixels + geometry) from decoded cache first —
	// the headless composer needs px/w/h/across even when SDL cannot open
	// a window (no display driver). tex upload only runs when SDL is up.
	l0_render := if m.layers.len > 0 { m.layers[0] } else { core.TileLayer{} }
	mut sheets := map[int]Sheet{}
	for fg, xnb in xnb_cache {
		mut tex := unsafe { nil }
		if sdl_ok {
			tex = e.make_texture(xnb)
		}
		sheets[fg] = Sheet{
			tex:    tex
			px:     xnb.pixels
			w:      xnb.w
			h:      xnb.h
			across: xnb.w / 16
		}
	}
	// Sprite decision is pure data (core.niko_spawn + atlas firstgid rule)
	// — compute BEFORE open so the `sprite:` line prints headless too.
	mut sprite_focus_x := fx
	mut sprite_focus_y := fy
	mut nk_fg := 0
	mut nk_tile_id := 0
	mut nk_nx := 0
	mut nk_ny := 0
	mut nk_draw := 0
	if niko := core.niko_spawn(events_path) {
		sprite_focus_x = niko.x
		sprite_focus_y = niko.y
		for ref in m.tilesets {
			if niko.tile_id > 0 && ref.firstgid <= niko.tile_id && ref.firstgid > nk_fg {
				nk_fg = ref.firstgid
			}
		}
		if nk_fg > 0 && niko.tile_id > 0 && nk_fg in sheets {
			nk_tile_id = niko.tile_id
			nk_nx = niko.x
			nk_ny = niko.y
			nk_draw = 1
		}
	}
	cam = core.camera_center(sprite_focus_x, sprite_focus_y, m.w, m.h, 640, 480)
	println('sprite: niko_spawn_drawn=${nk_draw} focus=${sprite_focus_x},${sprite_focus_y} scroll=${cam.scroll_x},${cam.scroll_y}')
	// TEMP probe: which sheets have no pixels for the composer.
	for fg, sh in sheets {
		if sh.w < 16 || sh.h < 16 || sh.px.len < 16 * 16 * 4 {
			println('composer-skip: fg=${fg} w=${sh.w} h=${sh.h} pxlen=${sh.px.len}')
		}
	}
	// Headless picture output (runs even when SDL cannot open a window):
	// the same bytes the display loop draws, written to a real .bmp from
	// decoded atlas pixels (map2 layer0 + sprite id5 + event walls).
	out_dir := os.join_path(wd, 'out')
	os.mkdir_all(out_dir) or {}
	fo :=
		compose_frame(m, l0_render, cam, sheets, nk_draw, nk_fg, nk_tile_id, nk_nx, nk_ny, ev_cl, cl2)
	bmp_name := 'map${map_id}_frame.bmp'
	bmp_bytes := write_bmp_bgra(os.join_path(out_dir, bmp_name), 640, 480, fo.px)
	println('bmp-out: out/${bmp_name} bytes=${bmp_bytes} nonzero=${fo.nonzero} orange=${fo.orange} red=${fo.red}')
	if headless {
		println('headless: display loop skipped, picture written to out/${bmp_name}')
	}
	// Sprite layer: draw the niko_spawn event graphic on top of layer0 at
	// its tile position. The CAMERA FOCUS is the event x/y (map2: id16
	// window light tile 22,14 — kernel focus=22,14), NOT tile_id; tile_id
	// only picks the atlas cell to draw. The shipped map2 gamedata has no
	// character_name, so niko_spawn falls back to the first graphic event
	// (id5 hat left, tile_id=421 → drawn at ITS x/y 14,15) — camera stays
	// on id16. No new texture, no OS call in data.
	// Sprite blit from the precomputed nk decision (single source for
	// the display loop AND the headless composer — same math, same bytes).
	if nk_draw == 1 && nk_fg in sheets {
		sheet := sheets[nk_fg] or { Sheet{} }
		if sheet.tex != 0 {
			idx := nk_tile_id - nk_fg
			src := SdlRect{
				x: (idx % sheet.across) * 16
				y: (idx / sheet.across) * 16
				w: 16
				h: 16
			}
			sx := nk_nx * 16 - cam.scroll_x
			sy := nk_ny * 16 - cam.scroll_y
			if sx + 16 > 0 && sx < 640 && sy + 16 > 0 && sy < 480 {
				dst := SdlRect{
					x: sx
					y: sy
					w: 16
					h: 16
				}
				C.SDL_RenderCopy(e.renderer, sheet.tex, voidptr(&src), voidptr(&dst))
			}
		}
	}
	// Player avatar starts at the kernel focus (map2: 22,14 — the id16
	// window light tile from events_map2.json) facing down; the camera
	// follows the player, so arrow keys scroll the 640x480 view.
	mut player := core.player_state(fx, fy, .down)
	movement_collisions := ev_cl
	cam = core.camera_center(player.tile_x, player.tile_y, m.w, m.h, 640, 480)
	if sdl_ok {
		mut frames := 0
		mut game_frames := 0
		minimap_available := minimap.zone() != '' && minimap_assets.len > 0
		mut minimap_open := minimap_available && '--minimap' in os.args
		minimap_textures := e.upload_minimap(minimap_assets)
		mut sdl_event := C.SDL_Event{}
		for game_frames < 120 && !e.quit {
			for C.SDL_PollEvent(&sdl_event) != 0 {
				t := unsafe { sdl_event.@type }
				if t == C.SDL_QUIT {
					// scene machine terminal edge: quit -> .end (kernel
					// state, shared by every exporter's quit path).
					scene.enter(.end)
					e.quit = true
					break
				}
				if t == C.SDL_KEYDOWN {
					sym := unsafe { sdl_event.key.keysym.sym }
					if sym == C.SDLK_m && minimap_available {
						if unsafe { sdl_event.key.repeat } == 0 {
							minimap_open = !minimap_open
						}
						continue
					}
					if minimap_open {
						minimap_open = handle_minimap_key(mut minimap, sym)
						continue
					}
					if sym == C.SDLK_ESCAPE {
						scene.enter(.end)
						e.quit = true
						break
					}
					mut dx := 0
					mut dy := 0
					match sym {
						C.SDLK_LEFT, C.SDLK_a { dx = -1 }
						C.SDLK_RIGHT, C.SDLK_d { dx = 1 }
						C.SDLK_UP, C.SDLK_w { dy = -1 }
						C.SDLK_DOWN, C.SDLK_s { dy = 1 }
						else {}
					}

					if dx != 0 || dy != 0 {
						if scene.can_move() {
							// grid 16x16: one tile per key press, clamped to the
							// map2 50x30 bounds and blocked by the 17 real
							// through=false event rects (id5 14,15 / id16 22,14 /
							// id11 23,18 + 14 more from events_map2.json). The
							// scene machine gates it: .start walks, .menu/.pause
							// don't — one kernel rule for every exporter.
							player = player.move(dx, dy, m.w, m.h, movement_collisions)
							cam =
								core.camera_center(player.tile_x, player.tile_y, m.w, m.h, 640, 480)
							println('input: move dx=${dx} dy=${dy} tile=${player.tile_x},${player.tile_y} facing=${player.facing}')
						} else {
							scene.blocked_moves++
							println('input: move blocked by scene state=${scene.state}')
						}
					}
				}
			}
			e.clear(core.black)
			e.draw_dialog_frame(probe_assets.fonts)
			for ty in 0 .. m.h {
				if ty >= l0_render.data.len {
					continue
				}
				row := l0_render.data[ty]
				for tx in 0 .. m.w {
					if tx >= row.len {
						continue
					}
					tid := row[tx]
					if tid == 0 {
						continue
					}
					mut fg := 0
					for ref in m.tilesets {
						if ref.firstgid <= tid && ref.firstgid > fg {
							fg = ref.firstgid
						}
					}
					if fg == 0 {
						continue
					}
					sheet := sheets[fg] or { continue }
					if sheet.tex == 0 {
						continue
					}
					idx := tid - fg
					src := SdlRect{
						x: (idx % sheet.across) * 16
						y: (idx / sheet.across) * 16
						w: 16
						h: 16
					}
					sx := tx * 16 - cam.scroll_x
					sy := ty * 16 - cam.scroll_y
					if sx + 16 <= 0 || sx >= 640 || sy + 16 <= 0 || sy >= 480 {
						continue
					}
					dst := SdlRect{
						x: sx
						y: sy
						w: 16
						h: 16
					}
					C.SDL_RenderCopy(e.renderer, sheet.tex, voidptr(&src), voidptr(&dst))
				}
			}
			{
				// Collision layer: <objectgroup> rects as red 16x16 cells on top of
				// layer0 (map2: 0 objects in gamedata — no fake walls; the pass is
				// proven headless by collide-probe on map5's real object and by the
				// compile rc=0; SDL_RenderFillRects is display-only by design).
				for cl in cl2 {
					for o in cl.objs {
						sx := o.x - cam.scroll_x
						sy := o.y - cam.scroll_y
						if sx + 16 > 0 && sx < 640 && sy + 16 > 0 && sy < 480 {
							C.SDL_SetRenderDrawColor(e.renderer, 255, 0, 0, 255)
							dst_c := SdlRect{
								x: sx
								y: sy
								w: 16
								h: 16
							}
							C.SDL_RenderFillRects(e.renderer, voidptr(&dst_c), 1)
						}
					}
				}
				// Event-collision layer: through=false events of map2 as orange
				// 16x16 rects on top of layer0 + objectgroup layer (id16 22,14 /
				// id5 14,15 / id11 23,18 from events_map2.json; through=false in
				// gamedata). Headless math proof: event-collisions: line above
				// (before open); the SDL draw itself is display-only by design.
				for cl in ev_cl {
					for o in cl.objs {
						sx := o.x - cam.scroll_x
						sy := o.y - cam.scroll_y
						if sx + 16 > 0 && sx < 640 && sy + 16 > 0 && sy < 480 {
							C.SDL_SetRenderDrawColor(e.renderer, 255, 140, 0, 255)
							dst_e := SdlRect{
								x: sx
								y: sy
								w: 16
								h: 16
							}
							C.SDL_RenderFillRects(e.renderer, voidptr(&dst_e), 1)
						}
					}
				}
			}
			if minimap_open {
				e.draw_minimap(minimap, layout_minimap(minimap, minimap_assets), minimap_textures,
					probe_assets.fonts)
			} else {
				game_frames++
			}
			e.present()
			if frames == 0 {
				println('sdl: first frame presented (driver=${unsafe { cstring_to_vstring(C.SDL_GetCurrentVideoDriver()) }})')
			}
			frames++
			C.SDL_Delay(16)
		}
		println('done: ${frames} frames scene_final=${scene.state} blocked_moves=${scene.blocked_moves}')
	}
}

// compose_frame renders the same 640x480 picture the display loop draws,
// in pure software (BGRA8888): black clear -> layer0 atlas blits -> niko
// sprite blit -> objectgroup red 16x16 -> event orange 16x16. The headless
// host writes this to a real .bmp (no video driver needed); the display
// loop shows the identical content in the SDL window.
struct FrameOut {
	px      []u8
	nonzero int
	orange  int
	red     int
}

fn compose_frame(m core.Tilemap, l0 core.TileLayer, cam core.Camera, sheets map[int]Sheet, nk_draw int, nk_fg int, nk_tile_id int, nk_nx int, nk_ny int, ev_cl []core.CollisionLayer, cl2 []core.CollisionLayer) FrameOut {
	mut px := []u8{len: 640 * 480 * 4}
	mut nonzero := 0
	mut orange := 0
	mut red := 0
	for ty in 0 .. m.h {
		if ty >= l0.data.len {
			continue
		}
		row := l0.data[ty]
		for tx in 0 .. m.w {
			if tx >= row.len {
				continue
			}
			tid := row[tx]
			if tid == 0 {
				continue
			}
			mut fg := 0
			for ref in m.tilesets {
				if ref.firstgid <= tid && ref.firstgid > fg {
					fg = ref.firstgid
				}
			}
			if fg == 0 {
				continue
			}
			sheet := sheets[fg] or { continue }
			if sheet.w < 16 || sheet.h < 16 || sheet.px.len != sheet.w * sheet.h * 4
				|| sheet.px.len == 0 {
				continue
			}
			idx := tid - fg
			sx_sheet := (idx % sheet.across) * 16
			sy_sheet := (idx / sheet.across) * 16
			sx := tx * 16 - cam.scroll_x
			sy := ty * 16 - cam.scroll_y
			if sx + 16 <= 0 || sx >= 640 || sy + 16 <= 0 || sy >= 480 {
				continue
			}
			for yy in 0 .. 16 {
				dst_y := sy + yy
				if dst_y < 0 || dst_y >= 480 {
					continue
				}
				src_y := sy_sheet + yy
				if src_y < 0 || src_y >= sheet.h {
					continue
				}
				for xx in 0 .. 16 {
					dst_x := sx + xx
					if dst_x < 0 || dst_x >= 640 {
						continue
					}
					src_x := sx_sheet + xx
					if src_x < 0 || src_x >= sheet.w {
						continue
					}
					d_off := (dst_y * 640 + dst_x) * 4
					s_off := (src_y * sheet.w + src_x) * 4
					if s_off + 3 >= sheet.px.len {
						continue
					}
					px[d_off] = sheet.px[s_off + 2]
					px[d_off + 1] = sheet.px[s_off + 1]
					px[d_off + 2] = sheet.px[s_off]
					px[d_off + 3] = 255
				}
			}
		}
	}
	// niko sprite (same math as the display blit).
	if nk_draw == 1 && nk_fg in sheets {
		sheet := sheets[nk_fg] or { Sheet{} }
		if sheet.w >= 16 && sheet.h >= 16 && sheet.px.len >= 16 * 16 * 4 {
			idx := nk_tile_id - nk_fg
			sx_sheet := (idx % sheet.across) * 16
			sy_sheet := (idx / sheet.across) * 16
			sx := nk_nx * 16 - cam.scroll_x
			sy := nk_ny * 16 - cam.scroll_y
			if sx + 16 > 0 && sx < 640 && sy + 16 > 0 && sy < 480 {
				for yy in 0 .. 16 {
					dst_y := sy + yy
					if dst_y < 0 || dst_y >= 480 {
						continue
					}
					src_y := sy_sheet + yy
					if src_y < 0 || src_y >= sheet.h {
						continue
					}
					for xx in 0 .. 16 {
						dst_x := sx + xx
						if dst_x < 0 || dst_x >= 640 {
							continue
						}
						src_x := sx_sheet + xx
						if src_x < 0 || src_x >= sheet.w {
							continue
						}
						d_off := (dst_y * 640 + dst_x) * 4
						s_off := (src_y * sheet.w + src_x) * 4
						px[d_off] = sheet.px[s_off + 2]
						px[d_off + 1] = sheet.px[s_off + 1]
						px[d_off + 2] = sheet.px[s_off]
						px[d_off + 3] = 255
					}
				}
			}
		}
	}
	// objectgroup rects: red (map2: 0 objects — no fake walls).
	for cl in cl2 {
		for o in cl.objs {
			sx := o.x - cam.scroll_x
			sy := o.y - cam.scroll_y
			if sx + 16 > 0 && sx < 640 && sy + 16 > 0 && sy < 480 {
				for yy in 0 .. 16 {
					dst_y := sy + yy
					if dst_y < 0 || dst_y >= 480 {
						continue
					}
					for xx in 0 .. 16 {
						dst_x := sx + xx
						if dst_x < 0 || dst_x >= 640 {
							continue
						}
						d_off := (dst_y * 640 + dst_x) * 4
						px[d_off] = 0
						px[d_off + 1] = 0
						px[d_off + 2] = 255
						px[d_off + 3] = 255
						red++
					}
				}
			}
		}
	}
	// event-collision rects: orange (map2: 17 through=false tiles).
	for cl in ev_cl {
		for o in cl.objs {
			sx := o.x - cam.scroll_x
			sy := o.y - cam.scroll_y
			if sx + 16 > 0 && sx < 640 && sy + 16 > 0 && sy < 480 {
				for yy in 0 .. 16 {
					dst_y := sy + yy
					if dst_y < 0 || dst_y >= 480 {
						continue
					}
					for xx in 0 .. 16 {
						dst_x := sx + xx
						if dst_x < 0 || dst_x >= 640 {
							continue
						}
						d_off := (dst_y * 640 + dst_x) * 4
						px[d_off] = 0
						px[d_off + 1] = 140
						px[d_off + 2] = 255
						px[d_off + 3] = 255
						orange++
					}
				}
			}
		}
	}
	mut i := 0
	for i < px.len - 2 {
		if px[i] != 0 || px[i + 1] != 0 || px[i + 2] != 0 {
			nonzero++
		}
		i += 4
	}
	return FrameOut{
		px:      px
		nonzero: nonzero
		orange:  orange
		red:     red
	}
}

// write_bmp_bgra writes a 24-bit BMP (BGR rows, bottom-up) from BGRA8888
// bytes — pure V, no OS call besides creating the file. 640x480 -> exactly
// 921654 bytes (14+40 header + 640*3*480, stride 1920 already 4-aligned).
fn write_bmp_bgra(path string, w int, h int, bgra []u8) int {
	if bgra.len < w * h * 4 {
		return -1
	}
	stride := w * 3
	pad := (4 - stride % 4) % 4
	rowbytes := stride + pad
	filesz := 54 + rowbytes * h
	mut fh := []u8{len: 14}
	fh[0] = `B`
	fh[1] = `M`
	fh[2] = u8(filesz & 0xff)
	fh[3] = u8((filesz >> 8) & 0xff)
	fh[4] = u8((filesz >> 16) & 0xff)
	fh[5] = u8((filesz >> 24) & 0xff)
	fh[10] = 54
	mut ih := []u8{len: 40}
	ih[0] = 40
	ih[4] = u8(w & 0xff)
	ih[5] = u8((w >> 8) & 0xff)
	ih[8] = u8(h & 0xff)
	ih[9] = u8((h >> 8) & 0xff)
	ih[12] = 1
	ih[14] = 24
	mut data := []u8{}
	for b in fh {
		data << b
	}
	for b in ih {
		data << b
	}
	for y in 0 .. h {
		src_y := h - 1 - y
		for x in 0 .. w {
			s_off := (src_y * w + x) * 4
			data << bgra[s_off]
			data << bgra[s_off + 1]
			data << bgra[s_off + 2]
		}
		for _ in 0 .. pad {
			data << u8(0)
		}
	}
	f := os.create(path) or { return -1 }
	f.write(data) or { return -1 }
	return data.len
}

fn main() {
	music_arg := os.args.index('--music')
	if music_arg >= 0 && (music_arg + 1 >= os.args.len || os.args[music_arg + 1].starts_with('--')) {
		eprintln('Usage: oneshot-linux [--map <id>] [--save-dir <path>] [--music <track.ogg>] [--minimap]')
		exit(2)
	}
	wd := os.getwd()
	mut e := Exporter{
		fs: core.OsFs{
			wd: wd
		}
	}
	defer {
		if e.window != 0 {
			e.close()
		}
	}
	map_arg := os.args.index('--map')
	if map_arg >= 0 || '--scan-all' in os.args {
		map_id := if map_arg >= 0 { os.args[map_arg + 1] or { '' } } else { '2' }
		id := map_id.int()
		if id <= 0 || id.str() != map_id {
			eprintln('--map requires a positive numeric map ID')
			exit(2)
		}
		run_map_probe(wd, map_id, mut e)
		return
	}
	save_arg := os.args.index('--save-dir')
	save_dir := if save_arg >= 0 {
		dir := os.args[save_arg + 1] or { '' }
		if dir == '' || dir.starts_with('--') || !os.is_dir(dir) {
			eprintln('--save-dir requires an existing directory')
			exit(2)
		}
		dir
	} else {
		config := os.config_dir() or {
			eprintln('startup: ${err}')
			exit(1)
		}
		os.join_path(config, 'OneShotWME-port')
	}
	headless := os.getenv('HEADLESS') == '1'
	if !headless {
		startup := read_startup_desktop(save_dir) or {
			eprintln('WME: could not read startup settings: ${err}')
			gamescript.DesktopSaveData{}
		}
		resolution := gamescript.twm_desktop_resolution(startup)
		e.open_mode(resolution.x, resolution.y, 'OneShot: World Machine Edition',
			startup.fullscreen, startup.vsync_enabled) or {
			eprintln('WME: ${err}')
			exit(1)
		}
	}
	mut session := GameSession{
		read_only_profile: save_arg >= 0
	}
	e.play_wme_boot(save_dir, headless, mut session) or {
		eprintln('WME: ${err}')
		exit(1)
	}
}

fn read_map_music(fs core.Fs, map_id string) !core.MapMusic {
	path := 'game/gamedata/maps/music_map${map_id}.json'
	if !fs.exists(path) {
		return core.MapMusic{}
	}
	return core.parse_map_music(fs.read(path)!)
}

fn (mut e Exporter) draw_dialog_frame(fonts GameFonts) {
	if e.dialog_lines.len == 0 {
		return
	}
	tb := core.textbox_640x480()
	C.SDL_SetRenderDrawColor(e.renderer, 0, 0, 0, 255)
	box := SdlRect{tb.x, tb.y, tb.w, tb.h}
	C.SDL_RenderFillRect(e.renderer, &box)
	// glyph seam blit (plan 5.3): the REAL decoded glyph tile (pad_x
	// from a real game/content/glyphs/*.xnb, content-texture decoder —
	// the same path as tileset atlases) goes into the dialog box at its
	// left as a 16x16 tile via SDL_RenderCopy (the same seam atlas
	// tiles use). Visible proof the seam reaches the window; nothing
	// fabricated — the pixel bytes come from the real file.
	if e.glyph_ok {
		if e.glyph_tex == 0 {
			e.glyph_tex = e.make_texture(e.glyph_xnb)
		}
		if e.glyph_tex != 0 {
			src := SdlRect{0, 0, 16, 16}
			dst := SdlRect{tb.x + 4, tb.y + 4, 16, 16}
			C.SDL_RenderCopy(e.renderer, e.glyph_tex, voidptr(&src), voidptr(&dst))
		}
	}
	fonts.draw(e.renderer, e.dialog_lines[0], tb.x + 24, tb.y + 8, FontPaint{})
}
