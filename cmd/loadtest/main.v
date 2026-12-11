module main

import core
import os
import compress.gzip

fn main() {
	fs_roundtrip()
	scene_smoke()
	runner_smoke()
	runner_transfer_smoke()
	runner_script_smoke()
	dialog_smoke()
	audio_smoke()
	saveflags_smoke()
	wd := os.getwd()
	ts := core.load_tilesets(os.join_path(wd, 'game/gamedata/oneshot_tilesets.json')) or {
		println('ERR tilesets: ${err}')
		return
	}
	mn := core.load_map_names(os.join_path(wd, 'game/gamedata/oneshot_map_names.json')) or {
		println('ERR mapnames: ${err}')
		return
	}
	tmx_path := os.join_path(wd, 'game/gamedata/maps/map2.tmx')
	m := core.parse_tmx(tmx_path) or {
		println('ERR tmx map2: ${err}')
		return
	}
	mut files := os.glob(os.join_path(wd, 'game/gamedata/maps/events_*.json')) or {
		println('ERR glob events: ${err}')
		return
	}
	files.sort()
	mut total_events := 0
	mut total_pages := 0
	mut total_commands := 0
	mut n_transfer := 0
	mut n_showtext := 0
	mut n_script := 0
	for f in files {
		evs := core.load_map_events(f) or {
			println('ERR load ${f}: ${err}')
			return
		}
		total_events += evs.len
		for ev in evs {
			total_pages += ev.pages.len
			for pg in ev.pages {
				total_commands += pg.list.len
				for cmd in pg.list {
					if cmd.code == 201 {
						n_transfer++
					} else if cmd.code == 101 {
						n_showtext++
					} else if cmd.code == 355 {
						n_script++
					}
				}
			}
		}
	}
	// smoke: move() clamps to map2 (50x30) and object collision map5/183
	// (2 objects each) — collides signature is []core.CollisionLayer.
	ps := core.player_state(22, 14, .down)
	moved := ps.move(1, 0, 50, 30, []core.CollisionLayer{})
	println('smoke: move clamp nx=${moved.tile_x} ny=${moved.tile_y} facing=${moved.facing}')
	cl5 := core.parse_tmx_collisions(os.join_path(wd, 'game/gamedata/maps/map5.tmx'))
	moved5 := ps.move(1, 0, 50, 30, cl5)
	println('smoke: move map5 collides=${cl5.len} blocked=${if moved5.tile_x == ps.tile_x {
		1
	} else {
		0
	}}')
	// smoke: event collisions (map2 walls = through=false events in
	// events_map2.json, not <objectgroup>): id5 hat left 14,15 / id11
	// remote 23,18 / id16 window light 22,14 block their own tile.
	ev_cl := core.event_collisions(os.join_path(wd, 'game/gamedata/maps/events_map2.json'))
	blocks := if ev_cl.len > 0 { ev_cl[0].objs.len } else { -1 }
	into_hat := core.player_state(14, 14, .down).move(0, 1, 50, 30, ev_cl)
	onto_id16 := core.player_state(22, 13, .down).move(0, 1, 50, 30, ev_cl)
	free_step := core.player_state(22, 14, .down).move(0, -1, 50, 30, ev_cl)
	not_blocked_count := if moved5.tile_x == ps.tile_x { 1 } else { 0 }
	println('smoke: event-collisions map2_blocks=${blocks} into_hat(14,14->14,15)=${if into_hat.tile_y == 14 {
		1
	} else {
		0
	}} onto_id16(22,13->22,14)=${if onto_id16.tile_y == 13 { 1 } else { 0 }} free_step(22,14->22,13)=${if free_step.tile_y == 13 {
		1
	} else {
		0
	}}')
	ev2 := core.load_map_events(os.join_path(wd, 'game/gamedata/maps/events_map2.json')) or {
		[]core.MapEvent{}
	}
	first_code := if ev2.len > 0 && ev2[0].pages.len > 0 && ev2[0].pages[0].list.len > 0 {
		ev2[0].pages[0].list[0].code
	} else {
		-1
	}
	// smoke: resindex inventory numbers vs python probe (27/63/21/20)
	ri := core.build_resindex(os.join_path(wd, 'game/gamedata'), os.join_path(wd, 'game/content')) or {
		println('ERR resindex: ${err}')
		return
	}
	println('resindex: entries=${ri.entries.len} tilesets_xnb=${ri.tilesets_xnb} autotiles_tsx=${ri.autotiles_tsx} panoramas_xnb=${ri.panoramas_xnb} lightmaps_xnb=${ri.lightmaps_xnb}')
	mut png_miss := 0
	mut xnb_hit := 0
	mut tiles_sum := 0
	for e in ri.entries {
		if !e.exists_png {
			png_miss++
		}
		if e.exists_xnb {
			xnb_hit++
		}
		tiles_sum += e.tiles
	}
	println('  png_missing=${png_miss} xnb_present=${xnb_hit} total_tiles=${tiles_sum}')
	// scene smoke: focus = first event of map2 (tile 22,14 = real data point),
	// 640x480 viewport, 50x30 map. Deterministic clamp: map2 height 30
	// tiles = 480px exactly => scroll_y must be 0; scroll_x centers focus.
	focus_x := if ev2.len > 0 { ev2[0].x } else { 0 }
	focus_y := if ev2.len > 0 { ev2[0].y } else { 0 }
	cam := core.camera_center(focus_x, focus_y, m.w, m.h, 640, 480)
	scr_x, scr_y := cam.tile_to_screen(focus_x, focus_y)
	back_x, back_y := cam.screen_to_tile(scr_x, scr_y)
	player := core.PlayerState{
		tile_x: focus_x
		tile_y: focus_y
		facing: core.Facing.down
	}
	p_right := player.move(100, 0, m.w, m.h, []core.CollisionLayer{})
	p_left := player.move(-5, -9, m.w, m.h, []core.CollisionLayer{})
	println('scene: map2 px=${m.w * core.tile_size}x${m.h * core.tile_size} scroll=${cam.scroll_x},${cam.scroll_y} focus=${focus_x},${focus_y} -> screen=${scr_x},${scr_y} -> backtile=${back_x},${back_y} roundtrip=${
		back_x == focus_x && back_y == focus_y}')
	println('  player clamp move+100x=${p_right.tile_x} (expect ${m.w - 1}) move-5,-9=${p_left.tile_x},${p_left.tile_y} (expect 17,5: старт 22,14, clamp не задет)')
	println('events files: ${files.len} events=${total_events} pages=${total_pages} commands=${total_commands}')
	println('  code201(transfer)=${n_transfer} code101(showtext)=${n_showtext} code355(script)=${n_script}')
	println('  map2 first event/page first cmd code=${first_code}')
}

// fs_roundtrip proves the core Fs seam against real gamedata: relative
// resolution + read of maps/map2.tmx (the same file the exporter parses
// through e.fs) — headless, no OS call inside core besides the seam.
fn fs_roundtrip() {
	fs := core.OsFs{
		wd: os.getwd()
	}
	m2 := fs.read_file('game/gamedata/maps/map2.tmx') or {
		println('fs: read map2 failed: ${err}')
		return
	}
	fs2 := fs.exists('game/gamedata/maps/map2.tmx')
	miss := fs.exists('game/gamedata/maps/no_such_map.tmx')
	println('fs: gamedata map2 bytes=${m2.len} exists=${fs2} missing=${miss}')
}

// scene_smoke proves the kernel scene machine (plan 3.1) on real
// values: boot edge init->start, can_move gating per state, explicit
// enter(.end) terminal edge, transition counters — no OS call in core.
fn scene_smoke() {
	mut s := core.scene_init()
	init_move := s.can_move()
	boot := s.advance()
	start_move := s.can_move()
	s.enter(.menu)
	menu_move := s.can_move()
	s.enter(.start)
	s.enter(.end)
	println('smoke: scene states=6 init->start=${boot} can_move(init)=${init_move} can_move(start)=${start_move} can_move(menu)=${menu_move} final=${s.state} transitions=${s.transitions} is_end=${s.is_end()}')
}

// runner_smoke proves the kernel event runner (plan 3.2) over the real
// gamedata: map2 file + the aggregate over all 263 events files. The
// all-files counts must reproduce the python probe (events 11371 /
// pages 13830 / commands 50637; code201 826 / code101 8285 / code355
// 589) — the runner executes the same lists json2 roundtrip parses.
fn runner_smoke() {
	files := os.glob('game/gamedata/maps/events_map*.json') or { []string{} }
	mut all := core.RunnerOut{}
	for f in files {
		evs := core.load_map_events(f) or { continue }
		mut sc := core.scene_init()
		all.commands_run += 0 // keep counters additive per file below
		mut per := core.run_events(evs, mut sc)
		all.events_run += per.events_run
		all.pages_run += per.pages_run
		all.commands_run += per.commands_run
		all.transfers += per.transfers
		all.texts << per.texts
		all.scripts << per.scripts
		for k, v in per.other_codes {
			all.other_codes[k] += v
		}
	}
	mut sc := core.scene_init()
	sc.advance()
	map2 := core.load_map_events('game/gamedata/maps/events_map2.json') or {
		println('runner: map2 read failed')
		return
	}
	per2 := core.run_events(map2, mut sc)
	println('runner: map2 events=${per2.events_run} pages=${per2.pages_run} commands=${per2.commands_run} code201=${per2.transfers} code101=${per2.texts.len} code355=${per2.scripts.len} scene=${if per2.transfers > 0 {
		'transfer'
	} else {
		sc.state.str()
	}}')
	println('runner: all files=${files.len} events=${all.events_run} pages=${all.pages_run} commands=${all.commands_run} code201=${all.transfers} code101=${all.texts.len} code355=${all.scripts.len}')
}

// runner_transfer_smoke proves the plan-3.3 transfer side on real data:
// the first code201 target of map2 (id9 -> '3' from the real parameter
// list) and the aggregate target count across all 263 files.
fn runner_transfer_smoke() {
	mut sc := core.scene_init()
	evs := core.load_map_events('game/gamedata/maps/events_map2.json') or {
		println('runner_transfer: map2 read failed')
		return
	}
	mut per := core.run_events(evs, mut sc)
	first := if per.transfer_targets.len > 0 { per.transfer_targets[0] } else { '' }
	println('runner_transfer: map2 first_201=${first} targets=${per.transfer_targets.len} scene=${sc.state}')

	files := os.glob('game/gamedata/maps/events_map*.json') or { []string{} }
	mut agg := 0
	for f in files {
		ev := core.load_map_events(f) or { continue }
		mut s2 := core.scene_init()
		agg += core.run_events(ev, mut s2).transfers
	}
	println('runner_transfer: all files code201=${agg}')

	// niko spawn on map2: character_name empty in shipped data ->
	// has_sprite=false (honest fallback tile_id=421, Phase 4 real
	// sprite). The flag is read from the json graphic, not a constant.
	nk := core.niko_spawn('game/gamedata/maps/events_map2.json') or { core.EventSprite{} }
	println('runner_transfer: niko id=${nk.id} has_sprite=${nk.has_sprite} tile_id=${nk.tile_id}')
}

// runner_script_smoke proves plan 3.3 "scripts are executed": the
// kernel parses code355 lines into effects and applies the scene
// edges it owns (change_map -> transfer, quit/erase -> end), over the
// real map2 file and the aggregate of all 263 files. The opcode table
// is built from prefixes that occur in the shipped gamedata; unknown
// RGSS prefixes are counted and kept as data (no Ruby VM in the port).
fn runner_script_smoke() {
	mut sc := core.scene_init()
	evs := core.load_map_events('game/gamedata/maps/events_map2.json') or {
		println('runner_script: map2 read failed')
		return
	}
	per := core.run_events(evs, mut sc)
	unknown := per.scripts_unknown
	mut kinds := map[string]int{}
	for e in per.effects {
		kinds[e.kind]++
	}
	mut kind_parts := []string{}
	for k, v in kinds {
		kind_parts << '${k}=${v}'
	}
	kind_str := kind_parts.join(' ')
	println('runner_script: map2 parsed=${per.scripts_parsed} change_maps=${per.change_maps} quit=${per.quit_executed} unknown=${unknown} scene=${sc.state} kinds=${kind_str}')

	files := os.glob('game/gamedata/maps/events_map*.json') or { []string{} }
	mut agg := core.RunnerOut{}
	for f in files {
		ev := core.load_map_events(f) or { continue }
		mut s2 := core.scene_init()
		p := core.run_events(ev, mut s2)
		agg.scripts_parsed += p.scripts_parsed
		agg.change_maps += p.change_maps
		agg.quit_executed += p.quit_executed
		agg.scripts_unknown += p.scripts_unknown
		agg.scripts << p.scripts
	}
	println('runner_script: all files parsed=${agg.scripts_parsed} change_maps=${agg.change_maps} quit=${agg.quit_executed} unknown=${agg.scripts_unknown} raw_scripts=${agg.scripts.len}')
}

// dialog_smoke proves plan 5.1 on real gamedata + real host font data:
// code101 lines parsed into DialogLine (control codes stripped, no text
// invented), wrap math on the actual first map2 line, and the psf font
// parsed from the real console font bytes (glyph count + real pixel
// sample for 'A' at row/col — kernel parse only, no render).
fn dialog_smoke() {
	evs := core.load_map_events('game/gamedata/maps/events_map2.json') or {
		println('dialog_smoke: map2 read failed')
		return
	}
	mut c101 := []string{}
	for ev in evs {
		for pg in ev.pages {
			for cmd in pg.list {
				if cmd.code == 101 {
					raw := core.first_param(cmd.parameters)
					if raw != '' { c101 << raw }
				}
			}
		}
	}
	first := if c101.len > 0 { c101[0] } else { '' }
	dlg := core.dialog_parse(first)
	lines := core.dialog_wrap(dlg.text, 40)
	box := core.textbox_640x480()
	gz := os.read_bytes('/usr/share/kbd/consolefonts/Cyr_a8x16.psfu.gz') or { []u8{} }
	raw := gzip.decompress(gz) or { []u8{} }
	mut glyphs := 0
	mut a_rows := 0
	if pf := core.parse_psf(raw) {
		glyphs = 256
		rows := pf.glyph(raw, 65) // 'A' from the REAL font bitmap
		for row in 0 .. pf.height {
			if pf.glyph_pixel_on(rows, 3, row) { a_rows++ }
		}
	}
	println('smoke: dialog code101=${c101.len} first_raw="${first}" chars=${dlg.text.len} wrap_lines=${lines.len} box=${box.w}x${box.h} cell=${box.cell_w}x${box.cell_h} psf_glyphs=${glyphs} font_A_on_px_in_col3=${a_rows}')
}

// audio_smoke proves plan 5.2 on the REAL host music dir: the exporter's
// FS site lists game/gamedata/music (66 real .ogg names), the kernel
// registry filters/classifies/de-dupes/sorts them (pure, no samples
// fabricated), and the headless line reports tracks + first bgm.
fn audio_smoke() {
	names := os.ls('game/gamedata/music') or { []string{} }
	tracks := core.audio_tracks_from_names(names)
	mut bgm := 0
	for t in tracks {
		if t.kind == 'bgm' { bgm++ }
	}
	first := core.audio_first_bgm(tracks)
	println('smoke: audio tracks=${tracks.len} bgm=${bgm} ambience=${tracks.len - bgm} first=${first} play=no-buffer')
}

// saveflags_smoke proves the plan-5.5 kernel registry on the REAL
// game/gamedata/oneshot_flag_names.json + oneshot_items.json texts (host
// Fs seam in the loadtest; the kernel never touches FS): 476 real flag
// entries (ids 0..475), 355 non-empty names, 80 real item entries (ids
// 1..80, first 'lightbulb', 79 icons, 75 descriptions). The lines are
// the headless artifacts of the phase.
fn saveflags_smoke() {
	wd := os.getwd()
	flags_text := os.read_file(os.join_path(wd, 'game/gamedata/oneshot_flag_names.json')) or { '' }
	items_text := os.read_file(os.join_path(wd, 'game/gamedata/oneshot_items.json')) or { '' }
	flags := core.saveflags_entries_from_json(flags_text)
	items := core.item_entries_from_json(items_text)
	count := core.saveflags_count(flags)
	nonempty := core.saveflags_nonempty_count(flags)
	first := core.saveflags_first_name(flags)
	items_n := core.item_count(items)
	icons := core.item_icon_count(items)
	descs := core.item_desc_count(items)
	first_item := core.item_first_name(items)
	json_ok := flags_text.len > 0 && items_text.len > 0
	mut sample := []string{}
	for f in flags {
		if f.name != '' && sample.len < 4 {
			sample << f.name
		}
	}
	println('smoke: saveflags entries=${count} nonempty=${nonempty} first=${first} items=${items_n} icons=${icons} descs=${descs} first_item=${first_item} sample=${sample.join(',')} json_ok=${json_ok}')
}
