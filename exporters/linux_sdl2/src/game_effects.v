module main

import core.gamescript
import math
import os
import strconv
import time

fn (mut s GameSession) apply_game_effect(effect gamescript.GameEffect, mut runner gamescript.EventRunner, mut host WmeBootHost, main_event bool) ! {
	args := effect.args
	match effect.kind {
		'special_transition' {
			mask := args[0] or { return error('missing transition mask') }
			// Resolve and validate real resource, even in headless mode.
			path := host.assets.resolve_texture('transitions/' + mask)!
			image := load_xnb_file(path)!
			if image.w != game_canvas.x || image.h != game_canvas.y { return error('unexpected transition mask dimensions') }
			s.transition_mask = mask
			s.transition_total = gamescript.special_transition_frames
			s.transition = s.transition_total
			// ChangeMap captures even when fade is zero; reuse that saved frame.
			if s.transition_serial == 0 { s.transition_serial++ }
		}
		'debug_save_menu' { s.open_debug_menu(.save, mut host)! }
		'debug_load_menu' { s.open_debug_menu(.load, mut host)! }
		'debug_flag_menu' { s.open_debug_menu(.flags, mut host)! }
		'debug_var_menu' { s.open_debug_menu(.variables, mut host)! }
		'legacy_title_script_warning' { eprintln('WME C# legacy script has no handler: ${args[0]}') }
		'story_files_changed' {
			s.save_desktop(host.headless) or { eprintln('story files retained in memory: ${err}') }
		}
		'erase_game_save' {
			if !host.headless && !s.read_only_profile {
				path := os.join_path(s.save_dir, gamescript.game_save_name)
				if os.exists(path) { os.rm(path)! }
				s.save_desktop(false)!
			}
		}
		'stop_speedrun_timer' { s.windows.timer_active = false }
		'plight_bruteforce_skip' {
			s.world.brute_force_start = s.saves.play_time_frame_count - 7561680
			s.saves.plight_brute_force_start_frame = s.world.brute_force_start
		}
		'set_wallpaper_black' {
			if 'black' in s.desktop.wallpapers { s.layout.current_wallpaper = 'black' }
		}
		'wallpaper_override' {
			if wp := s.world.wallpaper_override {
				// Validate the actual asset; the desktop reads the override from world state.
				host.assets.load('the_world_machine/wallpaper/' + wp.image_file)!
			}
		}
		'restore_wallpaper' { s.world.wallpaper_override = none }
		'journal_page' { s.set_open_journal_page(args[0], mut host)! }
		'watcher_clock' {
			s.world.variables.set_variable(22, gamescript.watcher_period(time.now().hour))
		}
		'close_inventory' { s.inventory.close() }
		'shake_game_window' {
			if i := s.oneshot_window_index() { s.window_shake.shake(60, s.windows.windows[i].window.position) }
		}
		'screen_glitch' {
			frames := args[0].int()
			strength := args[1].f32()
			s.pending_vibration = s.glitch.start(frames, strength, s.saves.settings.screen_tear, s.saves.settings.controller_vibration, mut s.rng)
		}
		'maximize' {
			// Original ScriptParser directly toggles the OneShot window, not OS fullscreen.
			if i := s.oneshot_window_index() {
				wanted := args[0] == 'true'
				s.windows.windows[i].window.maximized = wanted
				s.oneshot.window = s.windows.windows[i].window
				s.saves.settings.fullscreen = wanted
			}
		}
		'deploy_desktop_niko' {
			if i := s.oneshot_window_index() {
				solstice := s.world.tilemap.map_id == 255
				pos := s.windows.windows[i].window.position + gamescript.Vec2{150 +
					if solstice { 2 } else { 0 }, 234}
				s.desktop_niko = gamescript.TWMNiko{
					pos:         pos
					solstice:    solstice
					entity_niko: s.world.flags.is_flag_set(160, s.world.flag_context)
				}
			}
		}
		'transfer_player' {
			id := strconv.atoi(args[0])!
			direction := gamescript.direction_from_code(args[3].int())!
			if os.getenv('ONESHOT_WINDOW_TRACE') == '1' {
				eprintln('map transfer: ${s.world.tilemap.map_id} -> ${id}, fade=${args[4]}, oneshot_window=${s.oneshot_id}')
			}
			if os.getenv('ONESHOT_GLEN_TRACE') == '1' {
				eprintln('glen transfer frame=${s.world.frame_count} source=${s.world.tilemap.map_id} tile=${s.world.player_tile()} event=${runner.data.event_id} page=${runner.data.event_page_number} cmd=${runner.data.command_index} dest=${args}')
			}
			s.load_map(id, args[1].f32(), args[2].f32(), direction, mut host)!
			s.transition_total = int(args[4].f32() * 60)
			s.transition = s.transition_total
			s.transition_mask = ''
			s.transition_serial++
			s.scroll_left = 0
		}
		'enter_name' {
			s.dialog.name = gamescript.new_name_input_menu(s.locale.current.lang_code)
			s.dialog.name.open(s.saves.player_name, s.world.flags.is_flag_set(91,
				s.world.flag_context))
			s.dialog.kind = effect.kind
		}
		'text', 'choices', 'number_input' {
			s.open_dialog(effect, mut host)!
		}
		'ed_text' {
			// EdText may originate in a nested common event, not this parent runner.
			page := strconv.atoi(args[1] or { return error('missing EdText locale page') })!
			s.open_script_modal(args[0], page, mut host)!
		}
		'moodbubble' {
			s.spawn_moodbubble(effect.entity_id, args[0].int(), mut host.assets)!
		}
		'visual' {
			if effect.code == 224 {
				rgba := effect_components(args[0], 4)!
				s.flash.start_flash(gamescript.GameColor{u8(math.clamp(rgba[0], 0, 255)), u8(math.clamp(rgba[1],
					0, 255)), u8(math.clamp(rgba[2], 0, 255)), u8(math.clamp(rgba[3], 0, 255))},
					args[1].int() * 2)
			} else {
				s.apply_game_picture(effect, mut host.assets)!
			}
		}
		'fog' {
			if args[1] != '' {
				asset := 'fogs/${args[1]}'
				tex := host.assets.load(asset)!
				s.loaded.fog = gamescript.new_fog(asset, gamescript.Vec2{tex.w, tex.h},
					args[2].int(), args[3].f32() / 255, if args[4].int() == 0 {
					.normal
				} else {
					.additive
				}, args[6].int(), args[7].int())
			}
		}
		'fireflies' {
			s.spawn_fireflies(mut host.assets)!
		}
		'panorama' {
			if args[1] != '' {
				s.loaded.panorama = load_game_panorama(args[1], mut host.assets)!
			}
		}
		'scroll_map' {
			s.scroll_left = args[1].int() * 16 * 256
			direction := gamescript.direction_from_code(args[0].int())!
			speed := args[2].int()
			if speed < 0 || speed > 10 || direction == .none {
				return error('invalid map scroll')
			}
			s.scroll_velocity = gamescript.direction_delta(direction).scale(16 * (2 << speed))
		}
		'audio' {
			host.apply_game_audio(effect)!
		}
		'fade_in_bgm' {
			host.fade_in_song(args[0].int(), args[1].f32())
		}
		'save_game' {
			mut state := ?gamescript.EventRunnerData(none)
			if main_event {
				state = runner.save()
			} else if active := s.main_runner {
				state = active.save()
			}
			s.save_game(host, state)!
		}
		'real_load' {
			s.restore_game(mut host)!
			runner.data.command_index = runner.data.commands.len
		}
		'quit_game_bed', 'quit_game_no_save' {
			if effect.kind == 'quit_game_bed' {
				s.save_game(host, runner.save())!
			}
			s.desktop.restore_wallpaper()
			s.world.wallpaper_override = none
			host.play_song('', 0, 100)!
			host.play_bgs(gamescript.AudioFile{})
			s.closed = true
			runner.data.command_index = runner.data.commands.len
		}
		'start_plight_timer' {
			s.saves.start_plight_timer(time.now().format_rfc3339())
		}
		else {
			if !s.unlocks.handle_effect(effect)! {
				return error('effect has no connected handler')
			}
			for notice in s.unlocks.take_notices() {
				gamescript.apply_unlock_filesystem(notice, mut s.world.filesystem)!
				s.queue_twm_unlock_toast(notice, host.locale)
			}
			s.world.flag_context = s.unlocks.flag_context(s.world.flag_context)
			// Unlock remains in memory if profile storage is temporarily unavailable.
			s.save_desktop(host.headless) or {
				eprintln('unlock save failed; progress retained in memory: ${err}')
			}
		}
	}
}

fn effect_components(raw string, count int) ![]f32 {
	fields := raw.trim_space().trim('()').split(',')
	// Picture tone takes RGB from an original four-component tuple; flash uses all four.
	if fields.len != count && !(count == 3 && fields.len == 4) {
		return error('expected ${count} color components: ${raw}')
	}
	mut values := []f32{cap: count}
	for field in fields[..count] {
		values << f32(strconv.atof64(field.trim_space())!)
	}
	return values
}

fn (mut s GameSession) apply_game_picture(effect gamescript.GameEffect, mut assets GameAssets) ! {
	args := effect.args
	if effect.code !in [231, 232, 234, 235] {
		return error('unconnected visual command ${effect.code}')
	}
	id := strconv.atoi(args[0])!
	match effect.code {
		231, 232 {
			mut x, mut y := args[4].int(), args[5].int()
			if args[3].int() != 0 {
				x = s.world.variables.get_variable(x)
				y = s.world.variables.get_variable(y)
			}
			picture := gamescript.PictureSaveData{
				id:            id
				name:          if effect.code == 231 { args[1] } else { '' }
				pos:           gamescript.Vec2{x, y}
				is_pos_center: args[2].int() != 0
				x_scale:       args[6].f32() / 100
				y_scale:       args[7].f32() / 100
				opacity:       args[8].int()
				blend_mode:    if args[9].int() == 1 { .additive } else { .normal }
			}
			if effect.code == 231 {
				tex := assets.load('pictures/${picture.name}')!
				s.pictures.show(picture, gamescript.Vec2{tex.w, tex.h})
			} else {
				s.pictures.move(id, args[1].int() * 2, picture)
			}
		}
		234 {
			rgb := effect_components(args[1], 3)!
			s.pictures.shift_tone(id, gamescript.GameTone{i16(math.clamp(rgb[0], -255, 255)), i16(math.clamp(rgb[1],
				-255, 255)), i16(math.clamp(rgb[2], -255, 255))}, args[2].int() * 2)
		}
		235 {
			s.pictures.erase(id)
		}
		else {}
	}
}

fn (mut host WmeBootHost) apply_game_audio(effect gamescript.GameEffect) ! {
	file := effect.audio or { gamescript.AudioFile{} }
	match effect.code {
		241 {
			host.play_song(file.name, file.volume, file.pitch)!
		}
		242 {
			host.fade_song(effect.args[0].f32())
		}
		245 {
			host.play_bgs(file)
		}
		246 {
			host.fade_bgs(effect.args[0].f32())
		}
		247 {
			host.memorized_song = host.song
			host.memorized_bgs = host.bgs
		}
		248 {
			host.play_song(host.memorized_song.name, host.memorized_song.volume,
				host.memorized_song.pitch)!
			host.play_bgs(host.memorized_bgs)
		}
		249 {
			if !host.headless && file.name != '' {
				if os.getenv('ONESHOT_AUDIO_TRACE') == '1' {
					eprintln('audio ME: ${file.name} volume=${file.volume} pitch=${file.pitch} bgm=${host.song.name}')
				}
				host.audio.play_jingle(os.join_path(host.wd, 'game/gamedata/music_effects',
					file.name + '.ogg'), file.volume * host.sfx_percent / 100, file.pitch) or {
					eprintln('audio: ${err}')
					return
				}
				host.music_effect_active = true
				host.apply_song_gain()
			}
		}
		250 {
			host.play_sfx(file.name, file.volume, file.pitch)!
		}
		251 {
			host.audio.stop_effect()
		}
		else {
			return error('unconnected audio command ${effect.code}')
		}
	}
}

fn (mut s GameSession) restore_game(mut host WmeBootHost) ! {
	s.restore_game_file(gamescript.game_save_name, false, mut host)!
}

fn (mut s GameSession) restore_game_file(name string, debug_save bool, mut host WmeBootHost) ! {
	recovery := read_game_save_recovery(s.save_dir, name)!
	data := gamescript.decode_save_data(recovery.plan.data)!
	gamescript.validate_game_save(data)!
	mut sizes := map[string]gamescript.Vec2{}
	for picture in data.picture_data {
		tex := host.assets.load('pictures/${picture.name}')!
		sizes[picture.name] = gamescript.Vec2{tex.w, tex.h}
	}
	plan := s.saves.apply_save(mut s.world, mut s.pictures, mut s.inventory, data, sizes, debug_save)!
	tile := plan.tile_map
	s.world.followers = plan.followers.map(int(it))
	s.load_map(tile.current_map, tile.player_tile_x, tile.player_tile_y, tile.player_direction, mut
		host)!
	s.world.player.entity.graphic.character_name = tile.player_sheet
	s.world.tilemap.ambient = tile.map_ambient_tone
	s.world.tilemap.background = tile.map_background
	if tile.override_step_sounds.len > 0 {
		s.world.tilemap.override_steps = tile.override_step_sounds
	}
	if tile.has_firefly_particles { s.spawn_fireflies(mut host.assets)! }
	if panorama := tile.panorama_save_data {
		s.loaded.panorama = gamescript.new_panorama(panorama.name, panorama.size)!
	}
	mut states := map[int]gamescript.EntitySaveData{}
	for state in tile.entity_save_datas {
		if state.id !in states {
			states[state.id] = state
		}
	}
	for id in s.loaded.event_ids {
		if state := states[id] {
			mut actor := s.world.entities[id]
			solid := s.world.tilemap.tile_id_solid(actor.graphic.tile_id)
			actor.restore(state, data.version or { 0 }, solid)!
			// Pre-fix saves store the visible special entity as solid, with no clones.
			if gamescript.has_special_collision_layout(actor.event.name) && !state.move_route_forcing && !state.jumping {
				actor.state.ignore_map_collision = true
				actor.state.ignore_npc_collision = true
			}
			s.world.entities[id] = actor
		} else {
			actor := s.world.entities[id] or { continue }
			// Retain newly generated collision children when loading an older save.
			if actor.special_collision_parent >= 0 && actor.special_collision_parent in states { continue }
			s.world.entities.delete(id)
		}
	}
	if player := states[s.world.player.entity.state.id] {
		s.world.player.entity.state = player
		s.world.player.entity.old_pos = player.pos
	}
	if !debug_save && s.world.recover_mines_exit_position() {
		eprintln('game: recovered invalid Mines Exit position to 114,16')
		s.update_camera()
	}
	s.main_runner = none
	s.parallel.clear()
	s.dialog = GameDialog{}
	s.transition = 0
	s.transition_total = 0
	s.transition_mask = ''
	if runner := tile.main_event_runner_data {
		s.main_runner = *gamescript.restore_event_runner(runner)!
	}
	s.world.spawn_followers()!
	s.queued_common = plan.common_event
	s.desktop.in_solstice = plan.solstice
	if !debug_save && data.player_name != '' {
		s.saves.player_name = data.player_name
	}
	if sound := plan.sound {
		host.play_song(sound.bg_mname, int(sound.bg_mvol * 100), int(sound.bg_mpitch * 100))!
		host.play_bgs(gamescript.AudioFile{
			name:   sound.bg_sname
			volume: int(sound.bg_svol * 100)
			pitch:  int(sound.bg_spitch * 100)
		})
	}
	if recovery.plan.source != name {
		eprintln('game: recovered ${name} from ${recovery.plan.source}')
		if !host.headless && !s.read_only_profile {
			repair_recovered_game_save(s.save_dir, name, recovery) or {
				eprintln('game: recovery succeeded in memory, disk repair skipped: ${err}')
			}
		}
	}
	s.restored = true
	println('game: restored map=${tile.current_map} save_version=${data.version or { 0 }}')
}
