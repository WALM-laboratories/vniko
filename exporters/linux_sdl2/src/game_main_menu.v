module main

import core
import core.gamescript
import os

fn (s GameSession) game_menu_open() bool {
	return s.debug_menu.state != .closed || s.inventory.state != .closed || s.main_menu.state != .closed
		|| s.fast_menu.state != .closed || s.game_settings.state != .closed
}

fn (mut s GameSession) open_fast_menu(mut host WmeBootHost) ! {
	data := os.join_path(host.wd, 'game/gamedata')
	entries := core.minimap_entries_from_json(os.read_file(os.join_path(data,
		'oneshot_minimap_info.json'))!)
	links := core.minimap_links_from_json(os.read_file(os.join_path(data,
		'oneshot_minimap_nodes.json'))!)
	if entries.len == 0 || links.len == 0 { return error('missing fast travel metadata') }
	mut zones := gamescript.MinimapMetadata{}
	mut nodes := gamescript.MinimapNodeData{}
	for entry in entries {
		zones.zones[entry.zone] << gamescript.MinimapInfo{
			map_id:     entry.map_id.int()
			offset:     gamescript.Vec2{entry.offset_x, entry.offset_y}
			image:      entry.image
			warp_point: gamescript.Vec2{entry.warp_x, entry.warp_y}
		}
	}
	for link in links {
		direction := match link.direction {
			'up' { gamescript.EdgeDirection.up }
			'down' { .down }
			'left' { .left }
			'right' { .right }
			else { return error('invalid fast travel direction') }
		}

		mut maps := nodes.zones[link.zone].clone()
		maps[link.map_id] << gamescript.MinimapEdge{
			id:        link.neigh_id.int()
			direction: direction
		}
		nodes.zones[link.zone] = maps.clone()
	}
	s.world.fast_travel.minimap_zones = zones
	s.world.fast_travel.minimap_nodes = nodes
	s.world.fast_travel.zone_names = read_game_data[map[string]string](host.wd,
		'oneshot_map_zone_names.json')!
	names := read_game_data[gamescript.MapNamesJson](host.wd, 'oneshot_map_names.json')!
	for name in names.map_names {
		s.fast_map_names[name.id] = name.name
	}
	mut sizes := map[string]gamescript.Vec2{}
	for entry in s.world.fast_travel.current_minimap() {
		if entry.map_id <= 0 { continue
		 } // Original uses 16x16 placeholder geometry, never loads the decorative resource.
		tex := host.assets.load('ui/minimap/' + entry.image)!
		sizes[entry.image] = gamescript.Vec2{tex.w, tex.h}
	}
	s.fast_menu.open(s.world.fast_travel, s.world.tilemap.map_id, sizes)!
	s.fast_menu.init_visuals(mut s.rng)!
}

fn (mut s GameSession) tick_game_menus(mut host WmeBootHost) ! {
	if s.debug_menu.state != .closed {
		s.tick_debug_menu(mut host)!
		return
	}
	if s.main_menu.state != .closed {
		actions := s.main_menu.tick(gamescript.MainMenuInput{
			left:                 s.logical.is_pressed(.left)
			right:                s.logical.is_pressed(.right)
			confirm:              s.logical.is_pressed(.ok)
			cancel:               s.logical.is_pressed(.cancel) || s.logical.is_pressed(.main_menu)
			inventory:            s.logical.is_pressed(.inventory)
			in_script:            s.main_runner != none
			fast_travel_unlocked: s.world.fast_travel.unlocked
		})
		for action in actions {
			if action.sound != '' { host.play_sfx(action.sound, 100, 100)! }
			if action.common_event > 0 { s.queued_common = action.common_event }
			match action.menu {
				'inventory' {
					s.inventory.sync_from_world(s.world)
					s.inventory.open()
				}
				'settings' {
					s.main_menu.close()
					s.game_settings = OneshotSettingsMenu{
						state: .opening
					}
				}
				'fast_travel' {
					s.open_fast_menu(mut host) or {
						eprintln('fast travel: ${err}')
						host.play_sfx('menu_buzzer', 100, 100)!
						continue
					}
					s.main_menu.close()
				}
				else {}
			}
		}
	}
	if s.game_settings.state != .closed {
		s.tick_oneshot_settings(mut host)!
		return
	}
	if s.fast_menu.state != .closed {
		action := s.fast_menu.tick(gamescript.FastTravelMenuInput{
			up:      s.logical.is_pressed(.up)
			down:    s.logical.is_pressed(.down)
			left:    s.logical.is_pressed(.left)
			right:   s.logical.is_pressed(.right)
			confirm: s.logical.is_pressed(.ok)
			cancel:  s.logical.is_pressed(.cancel)
		})
		s.fast_menu.tick_visuals(s.world.flags.is_soltice_glitch_time(s.world.flag_context), mut s.rng)
		if action.sound != '' { host.play_sfx(action.sound, 100, 100)! }
		if target := action.transfer {
			s.load_map(target.map_id, target.tile_pos.x, target.tile_pos.y, target.direction, mut
				host)!
		}
		// load_map preserves MapVisualState, including the fully black tone.
		// tick_game_map advances the tone once per logical frame.
		action.apply_screen_tone(mut s.world.tilemap.visual)
		return
	}
	if s.main_menu.state != .closed { return }
	if s.inventory.state == .closed && s.main_runner == none && s.transition == 0
		&& s.queued_common == 0 && s.logical.is_pressed(.main_menu)
		&& !s.logical.is_pressed(.inventory) {
		action := s.main_menu.open()
		host.play_sfx(action.sound, 100, 100)!
		return
	}
	s.tick_inventory(mut host)!
}

fn (e Exporter) draw_game_main_menu(s GameSession, mut assets GameAssets) ! {
	m := s.main_menu
	if m.state == .closed { return }
	e.fill_twm_rect(gamescript.Rect{20, 20, 600, 56}, core.Color{24, 12, 30, u8(m.opacity * 200 / 255)})
	e.draw_game_window_frame(gamescript.Rect{8, 8, 304, 32}, u8(m.opacity), mut assets)!
	e.draw_game_ui_asset('ui/main_menu_cursor', gamescript.Vec2{32 + m.index * 202, 32},
		u8(m.opacity * m.cursor_alpha), mut assets)!
	for i, key in ['mainmenu_fasttravel', 'mainmenu_notes', 'mainmenu_settings'] {
		alpha := if i == 0 && !s.world.fast_travel.unlocked {
			u8(m.opacity / 2)
		} else {
			u8(m.opacity)
		}
		assets.fonts.draw_centered(e.renderer, s.locale.twm_text(key), 116 + i * 202, 37, FontPaint{
			color: core.Color{255, 255, 255, alpha}
		})
	}
}

fn (e Exporter) draw_fast_travel(s GameSession, mut assets GameAssets) ! {
	m := s.fast_menu
	if m.state == .closed { return }
	// The map is already tinted by MapVisualState. A full-screen overlay
	// here would also darken the additive eye and bulb lightmaps.
	if m.state in [.fast_travel_fade_in, .fast_travel_fade_out] { return }
	alpha := u8(m.opacity)
	e.fill_screen_alpha(u8(m.opacity * 180 / 255))
	zone := s.world.fast_travel.current_zone
	tint := match zone {
		.green { core.Color{51, 168, 114, alpha} }
		.red, .red_ground { core.Color{214, 33, 102, alpha} }
		else { core.Color{84, 76, 209, alpha} }
	}

	chroma := s.saves.settings.chromatic_aberration
	solstice := s.world.flags.is_soltice_glitch_time(s.world.flag_context)
	offsets := m.channel_offsets()
	// Original DrawMinimap: all additive map passes precede all normal map passes.
	if chroma {
		for index, entry in m.minimap {
			if !m.options.any(it.map_id == entry.map_id) { continue }
			base := if entry.map_id == m.current_option { core.Color{255, 255, 255, alpha} } else { tint }
			for channel, offset in offsets {
				color := fast_travel_channel(base, channel, alpha / 2)
				e.draw_fast_travel_piece(mut assets, m, index, entry.offset + offset, color, C.SDL_BLENDMODE_ADD, solstice)!
			}
		}
	}
	for index, entry in m.minimap {
		if !m.options.any(it.map_id == entry.map_id) { continue }
		selected := entry.map_id == m.current_option
		p := entry.offset + if selected { m.shake } else { gamescript.Vec2{} }
		e.draw_fast_travel_piece(mut assets, m, index, p, if selected {
			core.Color{255, 255, 255, alpha}
		} else { tint }, C.SDL_BLENDMODE_BLEND, solstice)!
	}
	white := core.Color{255, 255, 255, alpha}
	niko_pos := m.cursor - gamescript.Vec2{12, 12}
	e.twm_app_sprite(mut assets, 'ui/minimap/niko_icon', niko_pos.scale(2), gamescript.Rect{}, 2, white,
		C.SDL_BLENDMODE_BLEND)!
	if chroma {
		for channel, offset in offsets {
			e.twm_app_sprite(mut assets, 'ui/minimap/niko_icon', (niko_pos + offset).scale(2), gamescript.Rect{}, 2,
				fast_travel_channel(white, channel, alpha / 3), C.SDL_BLENDMODE_ADD)!
		}
	}
	for arrow in m.arrows() {
		e.twm_app_sprite(mut assets, arrow.asset, arrow.position.scale(2), arrow.source, 2, white,
			C.SDL_BLENDMODE_BLEND)!
		if chroma {
			for channel, offset in offsets {
				e.twm_app_sprite(mut assets, arrow.asset, (arrow.position + offset).scale(2), arrow.source, 2,
					fast_travel_channel(white, channel, alpha / 2), C.SDL_BLENDMODE_ADD)!
			}
		}
	}
	zone_key := match zone {
		.blue { 'Blue' }
		.green { 'Green' }
		.red { 'Red' }
		.red_ground { 'RedGround' }
		else { '' }
	}

	zone_name := s.world.fast_travel.current_zone_name() or { '' }
	paint := FontPaint{
		color: core.Color{255, 255, 255, alpha}
	}
	// GetSingleLineTexture(Game) adds 2 pixels of left padding, then MainBlit scales by 2.
	assets.fonts.draw(e.renderer, s.locale.get('zone', zone_key, zone_name), 30, 60, FontPaint{
		...paint
		scale: 2
	})
	name := s.fast_map_names[m.current_option] or { '' }
	assets.fonts.draw_centered(e.renderer, s.locale.get('map_name', m.current_option.str(), name),
		320, 420, paint)
}

fn fast_travel_channel(base core.Color, channel int, alpha u8) core.Color {
	return match channel {
		0 { core.Color{base.r, 0, 0, alpha} }
		1 { core.Color{0, base.g, 0, alpha} }
		else { core.Color{0, 0, base.b, alpha} }
	}
}

fn (e Exporter) draw_fast_travel_piece(mut assets GameAssets, m gamescript.FastTravelMenu, index int, pos gamescript.Vec2, color core.Color, blend int, solstice bool) ! {
	asset := 'ui/minimap/' + m.minimap[index].image
	if solstice && index < m.minimap_glitches.len {
		for slice in m.minimap_glitches[index].slices(pos) {
			// A zero-width wrapping segment is empty, not a request for the full texture.
			if slice.source.w <= 0 || slice.source.h <= 0 { continue }
			tint := core.Color{u8(int(color.r) * int(slice.tint.r) / 255), u8(int(color.g) * int(slice.tint.g) / 255), u8(int(color.b) * int(slice.tint.b) / 255), color.a}
			e.twm_app_sprite(mut assets, asset, slice.position.scale(2), slice.source, 2, tint, blend)!
		}
		return
	}
	e.twm_app_sprite(mut assets, asset, pos.scale(2), gamescript.Rect{}, 2, color, blend)!
}
