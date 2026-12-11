// Source: src/Entities/ScriptParser.cs: conditional branch and selected helpers.
// The main HandleScript dispatch and EdText rendering/localization remain unported.
module gamescript

import strconv

pub enum ScriptConditionalResult {
	no
	yes
	ed_text
}
pub struct ScriptClock {
pub:
	second      int
	minute      int
	hour        int
	day_of_year int
}

pub struct ScriptConditionalInput {
pub:
	player_tile            Vec2
	player_direction       Direction
	player_has_control     bool
	ok_pressed             bool
	cancel_pressed         bool
	save_exists            bool
	player_name            string
	host_player_name       string
	name_swear_words       string
	name_niko              string
	name_like_niko         string
	name_like_mom_dad      string
	name_gross             string
	is_maximized           bool
	film_cleared           bool
	journal_open           bool
	password_input         string
	play_time_frame_count  i64
	clock                  ScriptClock
	map_id                 int
	triggering_entity_tile Vec2
}

pub struct ScriptConditionalState {
pub mut:
	brute_force_start_frame ?i64
	variables               VariableManager = new_variable_manager(false)
	filesystem              TWMFilesystem
	fast_travel             FastTravelManager
}

pub struct ScriptConditionalOutput {
pub:
	result             ScriptConditionalResult
	wallpaper_override ?WallpaperInfoSaveData
	ed_text_script     ?string
}

fn condition_result(value bool) ScriptConditionalOutput {
	return ScriptConditionalOutput{
		result: if value { ScriptConditionalResult.yes } else { ScriptConditionalResult.no }
	}
}

pub fn (mut s ScriptConditionalState) countdown_update(clock ScriptClock) bool {
	digits := [clock.second % 10, clock.second / 10, clock.minute % 10, clock.minute / 10, clock.hour % 10,
		clock.hour / 10, clock.day_of_year % 10, clock.day_of_year / 10 % 10, clock.day_of_year / 100]
	mut changed := false
	for i, digit in digits {
		if s.variables.get_variable(101 + i) != digit {
			s.variables.set_variable(101 + i, digit)
			changed = true
		}
	}
	return changed
}

pub fn parse_unlock_map(script string, map_id int, entity_tile Vec2) !FastTravelLocation {
	if !script.starts_with('unlock_map ') { return error('not an unlock_map script') }
	args := script['unlock_map '.len..].split(',')
	if args.len < 3 { return error('unlock_map requires three arguments') }
	zone := match args[0].trim_space().to_lower() {
		':blue' { FastTravelZone.blue }
		':green' { FastTravelZone.green }
		':red' { FastTravelZone.red }
		':red_ground' { FastTravelZone.red_ground }
		else { FastTravelZone.none }
	}

	direction := match args[2].trim_space().to_lower() {
		':down' { Direction.down }
		':up' { Direction.up }
		':left' { Direction.left }
		':right' { Direction.right }
		else { Direction.none }
	}

	return FastTravelLocation{
		zone:      zone
		map_id:    map_id
		tile_pos:  entity_tile
		direction: direction
	}
}

pub fn (mut s ScriptConditionalState) evaluate(script string, input ScriptConditionalInput) !ScriptConditionalOutput {
	if script.starts_with('unlock_map ') {
		s.fast_travel.unlock_location(parse_unlock_map(script, input.map_id,
			input.triggering_entity_tile)!)
		return condition_result(false)
	}
	if script.starts_with('Script.px ') || script.starts_with('Script.py ') {
		args := script.split(' ')
		if args.len != 3 { return error('invalid position condition') }
		a := if args[0] == 'Script.px' { input.player_tile.x } else { input.player_tile.y }
		b := strconv.atoi(args[2])!
		return condition_result(match args[1] {
			'==' { a == b }
			'>' { a > b }
			'<' { a < b }
			'>=' { a >= b }
			'<=' { a <= b }
			'!=' { a != b }
			else { false }
		})
	}
	if script.starts_with('EdText') { return ScriptConditionalOutput{
			result:         .ed_text
			ed_text_script: script
		} }
	name := input.player_name.to_lower()
	match script {
		'$debug', "$persistent.langcode == 'ja'", 'false' {
			return condition_result(false)
		}
		"$persistent.langcode != 'zh_CN'", 'fake_save_exists', 'Script.countdown_over == true' {
			return condition_result(true)
		}
		'save_exists' {
			return condition_result(input.save_exists)
		}
		'$game_player.y == 17' {
			return condition_result(input.player_tile.y == 17)
		}
		'Game_Oneshot.get_user_name == $game_oneshot.player_name' {
			return condition_result(input.player_name == input.host_player_name)
		}
		'Script.is_name_swear' {
			return condition_result(input.name_swear_words.split(' ').any(it != '' && name.contains(it)))
		}
		'Script.is_name_niko' {
			return condition_result(name == input.name_niko)
		}
		'Script.is_name_like_niko' {
			return condition_result(name in input.name_like_niko.split(' '))
		}
		'Script.is_name_like_mom_dad' {
			return condition_result(name in input.name_like_mom_dad.split(' '))
		}
		'Script.is_name_gross' {
			return condition_result(name in input.name_gross.split(' '))
		}
		'$console' {
			return condition_result(input.is_maximized)
		}
		"Wallpaper.set_persistent('desktop', 0x1a041f)" {
			return ScriptConditionalOutput{
				result:             .yes
				wallpaper_override: WallpaperInfoSaveData{
					image_file:   'desktop'
					display_name: 'asdf'
					mode:         .centered
					bg_color:     GameColor{26, 4, 31, 255}
				}
			}
		}
		"Wallpaper.set_persistent('save_w32', 0x0)" {
			return ScriptConditionalOutput{
				result:             .yes
				wallpaper_override: WallpaperInfoSaveData{
					image_file:   'save_w32'
					display_name: 'asdf'
					mode:         .centered
					bg_color:     color_black
				}
			}
		}
		'activate_balcony? 17' {
			return condition_result(input.player_has_control && input.player_tile.y == 17
				&& input.player_direction == .up && input.ok_pressed)
		}
		'Oneshot.obscured_cleared?' {
			return condition_result(input.film_cleared)
		}
		'button_pressed?' {
			return condition_result(input.ok_pressed || input.cancel_pressed)
		}
		'Script.check_bruteforce' {
			start := s.brute_force_start_frame or {
				s.brute_force_start_frame = input.play_time_frame_count
				input.play_time_frame_count
			}

			return condition_result(input.play_time_frame_count - start > 7561680)
		}
		'Journal.active?' {
			return condition_result(input.journal_open)
		}
		'$game_temp.countdown_password.downcase == "solstice"' {
			return condition_result(input.password_input.to_lower() == 'solstice')
		}
		'$game_temp.countdown_password.downcase == "hello penguin"' {
			return condition_result(input.password_input.to_lower() == 'hello penguin')
		}
		'Script.countdown_update == true' {
			return condition_result(s.countdown_update(input.clock))
		}
		'Script.is_key_in_bigbox(1)' {
			return condition_result(s.filesystem.file_exists('/portals_foldername/big_portal_foldername/key_b_filename'))
		}
		'Script.is_key_in_bigbox(2)' {
			return condition_result(s.filesystem.file_exists('/portals_foldername/big_portal_foldername/key_g_filename'))
		}
		'Script.is_key_in_bigbox(3)' {
			return condition_result(s.filesystem.file_exists('/portals_foldername/big_portal_foldername/key_r_filename'))
		}
		'Script.is_key_in_box(1)' {
			return condition_result(s.filesystem.file_exists('/portals_foldername/portal_1_foldername/key_b_filename'))
		}
		'Script.is_key_in_box(2)' {
			return condition_result(s.filesystem.file_exists('/portals_foldername/portal_2_foldername/key_g_filename'))
		}
		'Script.is_key_in_box(3)' {
			return condition_result(s.filesystem.file_exists('/portals_foldername/portal_3_foldername/key_r_filename'))
		}
		else {
			return error('unimplemented conditional script: ' + script)
		}
	}
}
