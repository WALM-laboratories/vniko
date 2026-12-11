module gamescript

import strconv

const glen_puzzle_solution = [u8(0), 1, 1, 1, 0, 1, 0, 0, 0, 1, 1, 0, 1, 0, 1, 1, 0, 0, 0, 1, 0,
	1, 1, 1, 0, 0, 0, 1, 0, 0]
const tower_puzzle_solution_1 = [u8(0), 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0,
	0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0,
	0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0,
	0, 0, 1, 0, 0, 0, 0, 0]
const tower_puzzle_solution_3 = [u8(1), 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1,
	1, 0, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 0,
	0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1,
	1, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1, 1,
	1, 1, 1, 0, 0, 0, 0, 0]
const tower_puzzle_solution_5 = [u8(0), 0, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 1,
	1, 0, 1, 1, 0, 1, 1, 1, 1, 1, 0, 1, 1, 1, 0, 1, 1, 0, 0, 0, 1, 1, 0, 1, 1, 0, 1, 0, 0, 0, 0,
	0, 1, 0, 1, 1, 0, 1, 0, 0, 0, 0, 0, 1, 0, 1, 1, 0, 1, 0, 0, 0, 0, 0, 1, 0, 1, 1, 0, 1, 1, 0,
	0, 0, 1, 1, 0, 1, 1, 1, 0, 1, 1, 1, 1, 1, 0, 1, 1, 0, 1, 1, 0, 0, 0, 0, 0, 1, 1, 0, 0, 0, 1,
	1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 1, 1, 1, 0, 0, 0, 0]

pub struct ScriptExecution {
pub:
	yield_frame bool
	wait_ui     bool
}

fn script_pair(s string, prefix string) !Vec2 {
	if !s.starts_with(prefix) || !s.ends_with(')') { return error('invalid coordinate script ${s}') }
	a := s[prefix.len..s.len - 1].split(',')
	if a.len != 2 { return error('expected coordinate pair') }
	return Vec2{strconv.atoi(a[0].trim_space())!, strconv.atoi(a[1].trim_space())!}
}

fn script_quoted(s string) !string {
	for j, c in s.bytes() {
		if c == 39 || c == 34 {
			for k := j + 1; k < s.len; k++ {
				if s[k] == c { return s[j + 1..k] }
			}
			break
		}
	}
	return error('missing quoted script argument')
}

fn script_entity_tile(w GameWorld, id int) Vec2 {
	if entity := w.entities[id] { return entity.current_tile() }
	return Vec2{}
}

pub fn handle_game_script(mut w GameWorld, s string, triggering_id int, locale_page ...int) !ScriptExecution {
	if s.starts_with('check_exit ') {
		if w.flags.is_flag_set(11, w.flag_context) {
			w.set_flag(22, false)
			return ScriptExecution{}
		}
		a := s['check_exit '.len..].split(' ')
		if a.len != 4 { return error('invalid check_exit') }
		lo := strconv.atoi(a[0].trim_right(','))!
		hi := strconv.atoi(a[1].trim_right(','))!
		fixed := strconv.atoi(a[3])!
		p := w.player_tile()
		w.set_flag(22, if a[2] == 'x:' {
			p.x == fixed && p.y >= lo && p.y <= hi
		} else {
			p.y == fixed && p.x >= lo && p.x <= hi
		})
		return ScriptExecution{}
	}
	if s.starts_with('EdText') {
		page_number := if locale_page.len > 0 { locale_page[0] } else { 0 }
		page_name := page_number.str()
		w.effects << GameEffect{
			kind: 'ed_text'
			args: [s, page_name]
		}
		return ScriptExecution{
			wait_ui:     true
			yield_frame: true
		}
	}
	for name in ['UnlockProfile', 'UnlockWallpaper', 'UnlockTheme', 'Steam.unlock'] {
		if s.starts_with(name) {
			value := script_quoted(s)!
			match name {
				'UnlockProfile' {
					if value !in w.flag_context.profiles { w.flag_context.profiles << value }
				}
				'UnlockWallpaper' {
					if value !in w.flag_context.wallpapers { w.flag_context.wallpapers << value }
				}
				'UnlockTheme' {
					if value !in w.flag_context.themes { w.flag_context.themes << value }
				}
				else {}
			}

			w.effects << GameEffect{
				kind: match name {
					'UnlockProfile' { 'unlock_profile' }
					'UnlockWallpaper' { 'unlock_wallpaper' }
					'UnlockTheme' { 'unlock_theme' }
					else { 'unlock_achievement' }
				}
				args: [value]
			}
			return ScriptExecution{}
		}
	}
	if s.starts_with('unlock_map ') {
		e := w.entities[triggering_id] or { Entity{} }
		w.fast_travel.unlock_location(parse_unlock_map(s, w.tilemap.map_id, e.current_tile())!)
		return ScriptExecution{}
	}
	if s.starts_with('Journal.set ') {
		page := script_quoted(s)!
		w.effects << GameEffect{
			kind: 'journal_page'
			args: [page]
		}
		return ScriptExecution{}
	}
	if s.starts_with('Script.fix_footsplashes(') {
		w.move_footsplashes_relative(script_pair(s, 'Script.fix_footsplashes(')!)
		return ScriptExecution{}
	}
	if s.starts_with('Script.move_player_relative(') {
		delta := script_pair(s, 'Script.move_player_relative(')!
		w.player.entity.state.pos = w.player.entity.state.pos + delta.scale(4096)
		w.tilemap.update_camera(w.player.entity.pixel_pos(), w.flags.is_flag_set(100,
			w.flag_context), w.flags.is_flag_set(98, w.flag_context))
		return ScriptExecution{}
	}
	if s.starts_with('change_map ') {
		id := strconv.atoi(s['change_map '.len..])!
		p := w.player.entity.state.pos
		w.effects << GameEffect{
			kind: 'transfer_player'
			args: [id.str(), (f32(p.x) / 4096 - 0.5).str(), (f32(p.y) / 4096 - 0.5).str(),
				'0', '0']
		}
		return ScriptExecution{}
	}
	if s.starts_with('Script.move_player(') {
		w.player.entity.set_tile(script_pair(s, 'Script.move_player(')!)
		return ScriptExecution{}
	}
	match s {
		'$scene = Scene_Load.new' {
			w.effects << GameEffect{kind: 'debug_load_menu'}
			return ScriptExecution{yield_frame: true}
		}
		'open_debug_flag_menu' {
			w.effects << GameEffect{kind: 'debug_flag_menu'}
			return ScriptExecution{yield_frame: true}
		}
		'open_var_flag_menu' {
			w.effects << GameEffect{kind: 'debug_var_menu'}
			return ScriptExecution{yield_frame: true}
		}
		'$game_temp.to_title = true' {
			// This exact legacy script is present in common event 18, but the
			// WME C# ScriptParser has no branch: it logs and continues.
			w.effects << GameEffect{kind: 'legacy_title_script_warning', args: [s]}
		}
		'Script.password1', 'Script.password2' {
			w.filesystem.write_password_photos(if s == 'Script.password1' { 1 } else { 2 })!
			w.effects << GameEffect{kind: 'story_files_changed'}
		}
		'safe_puzzle_write', 'safe_puzzle_postgame_write' {
			w.filesystem.write_safe_document(w.variables.get_variable(20), s == 'safe_puzzle_postgame_write')!
			w.effects << GameEffect{kind: 'story_files_changed'}
		}
		'Script.copy_journal' {
			w.filesystem.copy_journal()!
			w.effects << GameEffect{kind: 'story_files_changed'}
		}
		'Script.create_boxes' {
			w.filesystem.create_portal_boxes()
			w.effects << GameEffect{kind: 'story_files_changed'}
		}
		'Script.clear_boxes' {
			w.filesystem.clear_portal_boxes()
			w.effects << GameEffect{kind: 'story_files_changed'}
		}
		'Script.put_key_in_box(1)', 'Script.put_key_in_box(2)', 'Script.put_key_in_box(3)' {
			w.filesystem.put_portal_key(s[s.len - 2..s.len - 1].int())!
			w.effects << GameEffect{kind: 'story_files_changed'}
		}
		'create_author_prof_file' {
			w.filesystem.create_final_gifts(w.flag_context)!
			w.effects << GameEffect{kind: 'story_files_changed'}
		}
		'kill_perma_flags' {
			w.kill_permanent_flags()
		}
		'erase_game\nload_perma_flags' {
			erase_virtual_save(mut w.filesystem)
			w.effects << GameEffect{kind: 'erase_game_save'}
			return ScriptExecution{yield_frame: true}
		}
		'stop_speedrun_timer' {
			w.effects << GameEffect{kind: 'stop_speedrun_timer'}
		}
		'set_wallpaper_black' {
			w.effects << GameEffect{kind: 'set_wallpaper_black'}
		}
		'plight_bruteforce_skip' {
			w.effects << GameEffect{kind: 'plight_bruteforce_skip'}
			return ScriptExecution{yield_frame: true}
		}
		'pixel_puzzle_niko_correct("s5")' {
			if p := tower5_correct_tile(w.player_tile()) {
				w.variables.set_variable(7, p.x)
				w.variables.set_variable(8, p.y)
			}
		}
		'demo_end_check' {
			// Original only ends the demo. Do not silently support a demo host.
			if w.flag_context.demo_mode { return error('demo end requires a demo host') }
		}
		'loadQASave("Save12_redsky_done")', 'loadQASave("Save2_tutorial_done")',
		'loadQASave("Save9_ReachedGlen")', 'loadQASave("Save4_barrens_done")',
		'loadQASave("Save14_ReachedRefugeSky")', 'loadQASave("Save9_glen_done")',
		'loadQASave("Save16_ReachedRedGround")', 'loadQASave \\\n("Save2_RightBeforeEnteringMines")' {
			// Explicit empty switch cases in original ScriptParser.cs:1207-1214.
		}
		'Script.fadein_bgm(90,5)', 'Script.fadein_bgm(90,3)' {
			// ScriptParser.cs:890-894: no wait; fade the already playing song.
			w.effects << GameEffect{
				kind: 'fade_in_bgm'
				args: ['90', if s == 'Script.fadein_bgm(90,5)' { '5' } else { '3' }]
			}
		}
		'Graphics.smooth = true', 'Graphics.smooth = false' {
			// WME ScriptParser.cs:761-766 sets the legacy GraphicsManager field.
			// DrawOneshotTexture uses the explicit fullscreen setting, not this field.
			w.smooth_scale_window = s == 'Graphics.smooth = true'
		}
		'save' {
			w.effects << GameEffect{kind: 'save_game'}
			// The host must snapshot before the next command mutates game state.
			return ScriptExecution{yield_frame: true}
		}
		'Niko.do_your_thing' {
			w.effects << GameEffect{
				kind: 'deploy_desktop_niko'
			}
		}
		'Script.niko_reflection_update', 'Script.niko_reflection_enc_update',
		'Script.niko_reflection_peng_update' {
			// C# ScriptParser.cs:330–396. A common event can have no triggering NPC.
			if mut reflection := w.entities[triggering_id] {
				player := w.player.entity
				mut pos := player.state.pos
				if s == 'Script.niko_reflection_update' {
					pos.y = 2 * 57344 - pos.y
				} else {
					pos.y = 2 * 83968 - pos.y
					if pos.y > 79872 { pos.y = 79872 }
				}
				reflection.state.pos = pos
				if s != 'Script.niko_reflection_peng_update' {
					reflection.state.frame_index = player.state.frame_index
					if player.state.direction != .none {
						reflection.state.direction = match player.state.direction {
							.up { Direction.down }
							.down { Direction.up }
							else { player.state.direction }
						}
					}
				}
				if s == 'Script.niko_reflection_update' {
					mut sheet := player.graphic.character_name.to_lower()
					if sheet.starts_with('niko') && w.flags.is_flag_set(160, w.flag_context) {
						sheet = sheet.replace('niko', 'en')
					}
					reflection.graphic.character_name = sheet
					reflection.graphic.character_hue = 0
				}
				w.entities[triggering_id] = reflection
			}
		}
		// Original ScriptParser coordinate predicates and variable assignments.
		'$game_variables[22] = $game_player.x\n$game_variables[23] = $game_player.y' {
			p := w.player_tile()
			w.variables.set_variable(22, p.x)
			w.variables.set_variable(23, p.y)
		}
		'Script.tmp_s1 = Script.px == 26 && \nScript.py >= 23' {
			p := w.player_tile()
			w.set_flag(22, p.x == 26 && p.y >= 23)
		}
		'Script.tmp_s1 = Script.px == 33' {
			w.set_flag(22, w.player_tile().x == 33)
		}
		'Script.tmp_s1 = Script.py >= 29' {
			w.set_flag(22, w.player_tile().y >= 29)
		}
		'Script.tmp_v2 = Script.py + 2' {
			w.variables.set_variable(23, w.player_tile().y + 2)
		}
		'Script.tmp_s1 = Script.py >= 29\nScript.tmp_v2 = Script.py' {
			p := w.player_tile()
			w.set_flag(22, p.y >= 29)
			w.variables.set_variable(23, p.y)
		}
		'Script.tmp_s1 = Script.px == 59 && \nScript.py >= 34' {
			p := w.player_tile()
			w.set_flag(22, p.x == 59 && p.y >= 34)
		}
		'Script.tmp_s1 = Script.py >= 14' {
			w.set_flag(22, w.player_tile().y >= 14)
		}
		'lightbulb_room_fix' {
			p := w.player_tile()
			if p.x < 5 || p.x > 15 || p.y < 2 || p.y > 13 { w.player.entity.set_tile(Vec2{10, 13}) }
		}
		'Script.tmp_s1 = Script.py < \nScript.eve_y("calamus npc") - 2' {
			w.set_flag(22, w.player_tile().y < script_entity_tile(w, 37).y - 2)
		}
		'Script.tmp_s1 = Script.py > \nScript.eve_y("calamus npc") + 2' {
			w.set_flag(22, w.player_tile().y > script_entity_tile(w, 37).y + 2)
		}
		'Script.tmp_s1 = Script.px > \nScript.eve_x("calamus npc") + 2' {
			w.set_flag(22, w.player_tile().x > script_entity_tile(w, 37).x + 2)
		}
		'Script.tmp_s1 = Script.px < \nScript.eve_x("calamus npc") - 2' {
			w.set_flag(22, w.player_tile().x < script_entity_tile(w, 37).x - 2)
		}
		'Script.tmp_s1 = Script.py > \nScript.eve_y("cedric npc")' {
			w.set_flag(22, w.player_tile().y > script_entity_tile(w, 129).y)
		}
		'Script.tmp_s1 = Script.py < \nScript.eve_y("cedric npc")' {
			w.set_flag(22, w.player_tile().y < script_entity_tile(w, 129).y)
		}
		'Script.tmp_s1 = Script.px > \nScript.eve_x("cedric npc") + 2' {
			w.set_flag(22, w.player_tile().x > script_entity_tile(w, 129).x + 2)
		}
		'Script.tmp_s1 = Script.px < \nScript.eve_x("cedric npc") - 2' {
			w.set_flag(22, w.player_tile().x < script_entity_tile(w, 129).x - 2)
		}
		'Script.tmp_s1 = Script.px == \nScript.eve_x("rue")' {
			w.set_flag(22, w.player_tile().x == script_entity_tile(w, 12).x)
		}
		'Script.tmp_s1 = Script.py == \nScript.eve_y("rue")' {
			w.set_flag(22, w.player_tile().y == script_entity_tile(w, 12).y)
		}
		'Script.tmp_s1 = Script.px > \nScript.eve_x("silver")' {
			w.set_flag(22, w.player_tile().x > script_entity_tile(w, 63).x)
		}
		'Script.tmp_s1 = Script.px < \nScript.eve_x("silver")' {
			w.set_flag(22, w.player_tile().x < script_entity_tile(w, 63).x)
		}
		'Script.tmp_s1 = 46 > \nScript.eve_y("calamus npc") ' {
			w.set_flag(22, 46 > script_entity_tile(w, 37).y)
		}
		'Script.tmp_s1 = 46 < \nScript.eve_y("calamus npc")' {
			w.set_flag(22, 46 < script_entity_tile(w, 37).y)
		}
		'Script.tmp_s1 = 60 > \nScript.eve_x("calamus npc") ' {
			w.set_flag(22, 60 > script_entity_tile(w, 37).x)
		}
		'Script.tmp_s1 = 60 < \nScript.eve_x("calamus npc")' {
			w.set_flag(22, 60 < script_entity_tile(w, 37).x)
		}
		'Script.tmp_s1 = 57 > \nScript.eve_y("cedric npc") ' {
			w.set_flag(22, 57 > script_entity_tile(w, 129).y)
		}
		'Script.tmp_s1 = 57 < \nScript.eve_y("cedric npc")' {
			w.set_flag(22, 57 < script_entity_tile(w, 129).y)
		}
		'Script.tmp_s1 = 73 > \nScript.eve_x("cedric npc") ' {
			w.set_flag(22, 73 > script_entity_tile(w, 129).x)
		}
		'Script.tmp_s1 = 73 < \nScript.eve_x("cedric npc")' {
			w.set_flag(22, 73 < script_entity_tile(w, 129).x)
		}
		'Script.tmp_s1 = \nScript.eve_x("silver walk") >= 47' {
			w.set_flag(22, script_entity_tile(w, 23).x >= 47)
		}
		'disable_travel' {
			w.fast_travel.disable_fast_travel()
		}
		'enable_travel' {
			w.fast_travel.enable_fast_travel()
		}
		'blue_ambient' {
			w.tilemap.ambient = GameTone{-40, -40, -40}
		}
		'green_ambient' {
			w.tilemap.ambient = GameTone{-30, -20, -30}
		}
		'particles :fireflies', 'particles :fireflies\ngreen_ambient',
		'particles :fireflies\n#green_ambient' {
			if s == 'particles :fireflies\ngreen_ambient' {
				w.tilemap.ambient = GameTone{-30, -20, -30}
			}
			w.effects << GameEffect{
				kind: 'fireflies'
			}
		}
		"blue_ambient\nbg 'blue_mine'\n$game_temp.footstep_sfx = \n['step_gravel']" {
			w.tilemap.ambient = GameTone{-40, -40, -40}
			w.tilemap.background = 'blue_mine'
			w.tilemap.override_steps = [['step_gravel']]
		}
		"ambient -30, -30, -30\nbg 'green_maize'\n$game_temp.footstep_sfx = ['step_grass']" {
			w.tilemap.ambient = GameTone{-30, -30, -30}
			w.tilemap.background = 'green_maize'
			w.tilemap.override_steps = [['step_grass']]
		}
		"$game_temp.footstep_sfx = \\\n['step_tile_soft',\\\n   'step_wood',\\\n   'step_grate_soft']" {
			w.tilemap.override_steps = [['step_tile_soft01', 'step_tile_soft02', 'step_tile_soft03', 'step_tile_soft04'], ['step_wood'], ['step_grate_soft']]
		}
		'watcher_tell_time' {
			w.effects << GameEffect{kind: 'watcher_clock'}
			return ScriptExecution{yield_frame: true}
		}
		'$scene = Scene_Map.new' {
			w.effects << GameEffect{kind: 'close_inventory'}
		}
		'Oneshot.shake' {
			w.effects << GameEffect{kind: 'shake_game_window'}
		}
		'GlitchPixelEffect()', 'GlitchPixelEffectLong()', 'GlitchPixelEffectWeak()',
		'GlitchPixelEffectWeakest()', 'GlitchPixelEffectWeakLong()' {
			frames := if s in ['GlitchPixelEffectLong()', 'GlitchPixelEffectWeakest()', 'GlitchPixelEffectWeakLong()'] { 40 } else { 20 }
			strength := if s == 'GlitchPixelEffectWeakest()' { '0.02' } else if s in ['GlitchPixelEffectWeak()', 'GlitchPixelEffectWeakLong()'] { '0.1' } else { '1' }
			w.effects << GameEffect{kind: 'screen_glitch', args: [frames.str(), strength]}
		}
		// Explicit no-op cases in the original WME, not unknown-script suppression.
		'Screen.start', 'Screen.finish', "Screen.set 'test1'", "Screen.set 'test2'",
		"Wallpaper.set 'test'", 'Wallpaper.reset', 'clamp_panorama', 'fake_save',
		"add_light :bulb,\n'bulb_ground', 0.70, 304, 688" {}
		"house_ambient\nadd_light :eyes, 'niko_eyes', 1.0, \n14 * 32, 16 * 32", 'house_ambient' {
			w.tilemap.ambient = GameTone{-8, -8, -8}
		}
		"add_light :window, \n'start_window', 2.0, 680, 370", 'del_light :eyes',
		'Window_Settings.load_settings' {
			// These legacy script cases are explicitly inert in WME.
		}
		'enter_name' {
			w.effects << GameEffect{
				kind: 'enter_name'
			}
			return ScriptExecution{
				wait_ui: true
			}
		}
		'real_load' {
			w.effects << GameEffect{
				kind: 'real_load'
			}
			return ScriptExecution{
				yield_frame: true
			}
		}
		'quit_game_bed', 'quit_game_no_save' {
			w.effects << GameEffect{
				kind: s
			}
			return ScriptExecution{
				yield_frame: true
			}
		}
		'ram_integrity_check' {
			w.set_flag(22, w.ram_puzzle_check())
		}
		'pixel_puzzle_check' {
			w.set_flag(22, w.pixel_puzzle_check(glen_puzzle_solution, Vec2{31, 34}, Vec2{5, 6})!)
		}
		'puzzle_check("s1")' {
			w.set_flag(22, w.pixel_puzzle_check(tower_puzzle_solution_1, Vec2{5, 2}, Vec2{11, 11})!)
		}
		'puzzle_check("s3")' {
			w.set_flag(22, w.pixel_puzzle_check(tower_puzzle_solution_3, Vec2{5, 2}, Vec2{11, 11})!)
		}
		'puzzle_check("s4")' {
			mut a := []u8{len: 121}
			a[60] = 1
			w.set_flag(22, w.pixel_puzzle_check(a, Vec2{5, 2}, Vec2{11, 11})!)
		}
		'puzzle_check("s5")' {
			w.set_flag(22, w.pixel_puzzle_check(tower_puzzle_solution_5, Vec2{5, 2}, Vec2{11, 12})!)
		}
		'pixel_puzzle_reset' {
			w.pixel_puzzle_reset()
		}
		'ambient -100, -100, -100' {
			w.tilemap.ambient = GameTone{-100, -100, -100}
		}
		"bg 'black'" {
			w.tilemap.background = 'black'
		}
		"bg 'summit'" {
			w.tilemap.background = 'summit'
		}
		'pan_offset_y -64\nwrap_map' {
			w.tilemap.wrapping = true
		}
		'film_puzzle_begin' {
			w.film.puzzle_begin()
		}
		'Graphics.fullscreen = false\nfilm_puzzle_begin' {
			w.effects << GameEffect{
				kind: 'maximize'
				args: ['false']
			}
			w.film.puzzle_begin()
		}
		'film_puzzle_end' {
			w.film.puzzle_end()
		}
		'Graphics.fullscreen = true' {
			w.effects << GameEffect{
				kind: 'maximize'
				args: ['true']
			}
		}
		'Graphics.fullscreen = false' {
			w.effects << GameEffect{
				kind: 'maximize'
				args: ['false']
			}
		}
		'Wallpaper.reset_persistent' {
			w.wallpaper_override = none
			w.effects << GameEffect{
				kind: 'restore_wallpaper'
			}
		}
		'plight_start_timer' {
			w.effects << GameEffect{
				kind: 'start_plight_timer'
			}
		}
		'plight_update_timer' {
			w.variables.set_variable(22, w.plight_elapsed_minutes)
		}
		'Interpreter.take_a_chill_pill' {
			return ScriptExecution{
				yield_frame: true
			}
		}
		'Script.start_bruteforce' {
			w.brute_force_start = w.frame_count
		}
		'Script.bruteforce_vars' {
			start := w.brute_force_start or {
				w.brute_force_start = w.frame_count
				w.frame_count
			}

			mut n := int((w.frame_count - start) / 120)
			for id := 30; id >= 26; id-- {
				w.variables.set_variable(id, n % 10)
				n /= 10
			}
		}
		'Script.lose_all_items' {
			for id in w.items.keys() {
				if id !in [54, 79, 80] { w.items.delete(id) }
			}
		}
		'Script.set_cam(0,0)' {
			w.tilemap.camera = Vec2{}
		}
		'Script.set_cam(64,0)' {
			w.tilemap.camera = Vec2{8, 0}
		}
		'Script.set_cam(48,0)' {
			w.tilemap.camera = Vec2{6, 0}
		}
		else {
			return error('unported game script: ${s}')
		}
	}

	return ScriptExecution{}
}
