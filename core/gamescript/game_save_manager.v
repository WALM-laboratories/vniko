module gamescript

import json

pub const game_save_name = 'save.dat'
pub const permanent_save_name = 'p-settings.dat'
pub const settings_save_name = 'settings.conf'
pub const virtual_save_file = 'fakesave_filename'
pub const permanent_flags_start = 151
pub const permanent_vars_start = 76

@[json_as_number]
pub enum FullscreenScaling {
	none
	smooth
	sharp
	integer
}
pub struct SettingsSaveData {
pub mut:
	fullscreen                bool
	default_movement_run      bool = true              @[json: 'isDefaultMovementRun']
	colorblind_mode           bool              @[json: 'isColorblindMode']
	automash_enabled          bool              @[json: 'isAutomashEnabled']
	controller_vibration      bool = true              @[json: 'isControllerVibrationEnabled']
	screen_tear               bool = true              @[json: 'isScreenTearEnabled']
	chromatic_aberration      bool = true              @[json: 'isChromaticAberrationEnabled']
	fullscreen_scaling_smooth bool = true              @[json: 'isFullscreenScalingSmooth']
	fullscreen_border         bool = true              @[json: 'isFullscreenBorderEnabled']
	fullscreen_scaling        FullscreenScaling @[json: 'fullscreenScaling']
}

pub struct GameSaveManager {
pub mut:
	player_name                    string
	play_time_frame_count          i64
	plight_brute_force_start_frame ?i64
	plight_time_start              ?string
	settings                       SettingsSaveData
}

pub fn (mut m GameSaveManager) start_plight_timer(timestamp string) {
	m.plight_time_start = timestamp
}

pub fn (m GameSaveManager) permanent_data(w GameWorld) PermaSaveData {
	mut flags := new_flag_manager(true)
	mut vars := new_variable_manager(true)
	for i in 0 .. 25 {
		vars.set_variable(i, w.variables.get_variable(i + permanent_vars_start))
		if w.flags.is_flag_set(i + permanent_flags_start, w.flag_context) { flags.set_flag(i) }
	}
	return PermaSaveData{
		perma_flag_data: flags.get_raw_flag_data()
		perma_var_data:  vars.get_raw_var_data()
		player_name:     m.player_name
	}
}

pub fn (mut m GameSaveManager) apply_permanent(mut w GameWorld, data PermaSaveData) ! {
	if data.perma_flag_data.len < 1 || data.perma_var_data.len != 25 {
		return error('invalid permanent data')
	}
	for i in 0 .. 25 {
		w.variables.set_variable(i + permanent_vars_start, data.perma_var_data[i])
		if data.perma_flag_data[0] & (u64(1) << i) != 0 {
			w.flags.set_flag(i + permanent_flags_start)
		} else {
			w.flags.unset_flag(i + permanent_flags_start)
		}
	}
	m.player_name = data.player_name
}

pub fn (mut w GameWorld) kill_permanent_flags() {
	for i in 0 .. 25 {
		w.variables.set_variable(i + permanent_vars_start, 0)
		w.flags.unset_flag(i + permanent_flags_start)
	}
}

// Map and sound snapshots are supplied by the game coordinator/host, because the
// complete original map loader and sound restoration are not yet ported.
pub fn (m GameSaveManager) snapshot(w GameWorld, pictures PictureManager, inventory ItemManager, tile_data TileMapSaveData, sound SoundSaveData, followers []FollowerType) SaveData {
	return SaveData{
		version:                        1
		flag_data:                      w.flags.get_raw_flag_data()
		var_data:                       w.variables.get_raw_var_data()
		picture_data:                   pictures.save_data()
		plight_time_start:              m.plight_time_start
		play_time_frame_count:          m.play_time_frame_count
		plight_brute_force_start_frame: m.plight_brute_force_start_frame
		current_overriding_wallpaper:   w.wallpaper_override
		sound_save_data:                sound
		inventory_data:                 inventory.inventory.clone()
		self_switch_data:               w.self_switches.get_self_switches_data()
		fast_travel_data:               w.fast_travel.get_save_data()
		tile_map_save_data:             tile_data
		followers:                      followers.clone()
	}
}

pub fn validate_game_save(data SaveData) ! {
	if data.flag_data.len < 8 || data.var_data.len != 125 || data.inventory_data.len != 81 {
		return error('invalid game state array sizes')
	}
	if data.fast_travel_data == none || data.sound_save_data == none
		|| data.tile_map_save_data == none {
		return error('missing game state')
	}
}

pub fn (m GameSaveManager) make_write_requests(w GameWorld, data SaveData) ![]SaveRequest {
	validate_game_save(data)!
	return [new_save_request(game_save_name, encode_save_data(data)!, true),
		new_save_request(permanent_save_name, json.encode(m.permanent_data(w)), true),
		new_save_request(settings_save_name, json.encode(m.settings), true)]
}

pub fn make_debug_save_request(slot int, data SaveData) !SaveRequest {
	validate_game_save(data)!
	return new_save_request('debug_save${slot}.dat', encode_save_data(data)!, true)
}

pub fn ensure_virtual_save_file(mut fs TWMFilesystem) ! {
	fs.create_documents_folder()
	if !fs.file_exists(folder_mygamesoneshot + virtual_save_file) {
		mut file := new_twm_file('save', virtual_save_file, .document, [
			'save_progress_text',
		])
		file.move_restricted = true
		fs.write_file(folder_mygamesoneshot, file)!
	}
}

pub fn erase_virtual_save(mut fs TWMFilesystem) {
	fs.delete(folder_mygamesoneshot + 'app_journal')
}

pub fn save_should_exist(fs TWMFilesystem, host_has_file bool) bool {
	return host_has_file && fs.file_exists(folder_mygamesoneshot + virtual_save_file)
}

// Restore pure state, returning the remaining map/audio/event work as data.
pub struct SaveRestorePlan {
pub:
	tile_map     TileMapSaveData
	sound        ?SoundSaveData
	followers    []FollowerType
	common_event int
	solstice     bool
}

pub fn (mut m GameSaveManager) apply_save(mut w GameWorld, mut pictures PictureManager, mut inventory ItemManager, data SaveData, sizes map[string]Vec2, debug_save bool) !SaveRestorePlan {
	validate_game_save(data)!
	tile := data.tile_map_save_data or { return error('missing map') }
	pictures.load_data(data.picture_data, sizes)!
	inventory.load_inventory(data.inventory_data)!
	w.flags.set_raw_flag_data(data.flag_data)
	w.variables.set_raw_var_data(data.var_data)
	w.self_switches.load_self_switches_data(data.self_switch_data)
	w.fast_travel.load_save_data(data.fast_travel_data)
	w.items.clear()
	for id, present in data.inventory_data {
		if present { w.items[id] = true }
	}
	m.plight_time_start = data.plight_time_start
	m.plight_brute_force_start_frame = data.plight_brute_force_start_frame
	m.play_time_frame_count = data.play_time_frame_count
	w.wallpaper_override = data.current_overriding_wallpaper
	w.frame_count = data.play_time_frame_count
	w.brute_force_start = data.plight_brute_force_start_frame
	mut sound := data.sound_save_data
	for id in [181, 183, 186, 188, 190] {
		if w.flags.is_flag_set(id, w.flag_context) {
			sound = none
			break
		}
	}
	return SaveRestorePlan{
		tile_map:     tile
		sound:        sound
		followers:    data.followers.clone()
		common_event: if !debug_save && !w.flags.is_flag_set(198, w.flag_context) { 42 } else { 0 }
		solstice:     w.flags.is_soltice_glitch_time(w.flag_context)
	}
}
