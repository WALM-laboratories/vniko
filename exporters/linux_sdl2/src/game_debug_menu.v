module main

import core
import core.gamescript
import os

struct DebugNamedEntry {
	id   int
	name string
}

struct DebugFlagNames {
	flags []DebugNamedEntry
}

struct DebugVarNames {
	vars []DebugNamedEntry
}

fn (mut s GameSession) open_debug_menu(kind gamescript.DebugMenuKind, mut host WmeBootHost) ! {
	s.debug_names.clear()
	match kind {
		.flags {
			data := read_game_data[DebugFlagNames](host.wd, 'oneshot_flag_names.json')!
			for entry in data.flags {
				s.debug_names[entry.id] = entry.name
			}
		}
		.variables {
			data := read_game_data[DebugVarNames](host.wd, 'oneshot_var_names.json')!
			for entry in data.vars {
				s.debug_names[entry.id] = entry.name
			}
		}
		.save, .load {
			s.debug_slots.clear()
			s.debug_map_names.clear()
			names := read_game_data[gamescript.MapNamesJson](host.wd, 'oneshot_map_names.json')!
			for entry in names.map_names {
				s.debug_map_names[entry.id] = entry.name
			}
			for slot in 1 .. 101 {
				path := os.join_path(s.save_dir, 'debug_save${slot}.dat')
				if !os.is_file(path) { continue
				 }
				data := gamescript.decode_save_data(os.read_file(path) or {
					eprintln('debug slot ${slot}: ${err}')
					continue
				}) or {
					eprintln('debug slot ${slot}: ${err}')
					continue
				}
				gamescript.validate_game_save(data) or {
					eprintln('debug slot ${slot}: ${err}')
					continue
				}
				s.debug_slots[slot] = data
			}
		}
	}

	s.debug_menu.open(kind)
	host.play_sfx('menu_decision', 100, 100)!
}

fn (mut s GameSession) tick_debug_menu(mut host WmeBootHost) ! {
	action := s.debug_menu.tick(s.logical, mut s.world)
	if action.sound != '' { host.play_sfx(action.sound, 100, 100)! }
	if action.slot == 0 { return }
	slot := action.slot
	if s.debug_menu.kind == .load {
		if slot !in s.debug_slots {
			host.play_sfx('menu_buzzer', 100, 100)!
			return
		}
		s.restore_game_file('debug_save${slot}.dat', true, mut host) or {
			eprintln('debug load ${slot}: ${err}')
			host.play_sfx('menu_buzzer', 100, 100)!
			return
		}
	} else {
		if host.headless || s.read_only_profile {
			host.play_sfx('menu_buzzer', 100, 100)!
			return
		}
		mut runner := ?gamescript.EventRunnerData(none)
		if active := s.main_runner { runner = active.save() }
		mut data := s.snapshot_game(host, runner)!
		// The original debug save does not replace the permanent profile name.
		data.player_name = ''
		request := gamescript.make_debug_save_request(slot, data)!
		s.write_profile_file(request) or {
			eprintln('debug save ${slot}: ${err}')
			host.play_sfx('menu_buzzer', 100, 100)!
			return
		}
		s.save_desktop(false) or { eprintln('debug save desktop: ${err}') }
		s.debug_slots[slot] = data
	}
	host.play_sfx('menu_decision', 100, 100)!
	s.debug_menu.close()
}

fn (e Exporter) draw_debug_menu(s GameSession, mut assets GameAssets) ! {
	m := s.debug_menu
	if m.state == .closed { return }
	e.fill_screen_alpha(u8(m.opacity * 155 / 255))
	title := match m.kind {
		.save { 'Debug Save' }
		.load { 'Debug Load' }
		.flags { 'Flag Manager' }
		.variables { 'Variable Manager' }
	}

	white := FontPaint{
		color: core.Color{255, 255, 255, u8(m.opacity)}
	}
	if m.kind in [.save, .load] {
		e.draw_game_window_frame(gamescript.Rect{0, 0, 320, 40}, u8(m.opacity), mut assets)!
	}
	assets.fonts.draw_centered(e.renderer, title, 320, 30, white)
	if m.kind in [.save, .load] {
		for i in 0 .. 4 {
			index := m.first + i
			selected := index == m.selected
			x := if selected { 0 } else { 20 }
			y := 40 + 50 * i
			alpha := if selected { u8(m.opacity) } else { u8(m.opacity / 2) }
			paint := FontPaint{
				color: core.Color{255, 255, 255, alpha}
			}
			e.draw_game_window_frame(gamescript.Rect{x, y, 300, 50}, alpha, mut assets)!
			assets.fonts.draw(e.renderer, 'File ${index + 1}', x * 2 + 20, y * 2 + 10, paint)
			if data := s.debug_slots[index + 1] {
				if tile := data.tile_map_save_data {
					name := s.debug_map_names[tile.current_map] or { 'map${tile.current_map}' }
					assets.fonts.draw(e.renderer, name, x * 2 + 20, y * 2 + 35, paint)
					seconds := data.play_time_frame_count / 60
					t := '${seconds / 3600:02}:${seconds / 60 % 60:02}:${seconds % 60:02}'
					assets.fonts.draw(e.renderer, t, x * 2 + 20, y * 2 + 60, paint)
					if tile.player_sheet != '' {
						tex := assets.load('npc/' + tile.player_sheet) or { continue }
						w, h := tex.w / 4, tex.h / 4
						draw_game_texture(e.renderer, tex, SdlRect{0, 0, w, h}, SdlRect{(x + 290 - w) * 2, (
							y + 10) * 2, w * 2, h * 2}, alpha, C.SDL_BLENDMODE_BLEND, 255)
					}
				}
			} else {
				assets.fonts.draw(e.renderer, 'EMPTY', x * 2 + 20, y * 2 + 40, paint)
			}
		}
		return
	}
	count := if m.kind == .flags {
		s.world.flags.total_flags
	} else {
		s.world.variables.total_variables
	}
	for i in 0 .. 20 {
		id := m.first + i
		if id >= count { break
		 }
		selected := id == m.selected
		x := if selected { 40 } else { 20 }
		y := 60 + 20 * i
		mut label := if m.kind == .flags { 'FLAG ${id}' } else { 'VAR ${id}' }
		if name := s.debug_names[id] { label += ' - ' + name }
		label_alpha := if selected && !m.editing { u8(m.opacity) } else { u8(m.opacity / 2) }
		assets.fonts.draw(e.renderer, label, x, y, FontPaint{
			color: core.Color{255, 255, 255, label_alpha}
		})
		value := if m.kind == .flags {
			if s.world.flags.is_flag_set(id, s.world.flag_context) { '[ON]' } else { '[OFF]' }
		} else if selected && m.editing {
			'<${s.world.variables.get_variable(id)}>'
		} else {
			s.world.variables.get_variable(id).str()
		}
		alpha := if selected { u8(m.opacity) } else { u8(m.opacity / 2) }
		assets.fonts.draw(e.renderer, value, x + 400, y, FontPaint{
			color: core.Color{255, 255, 255, alpha}
		})
	}
}
