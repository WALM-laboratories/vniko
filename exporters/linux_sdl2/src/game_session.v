module main

import core
import core.gamescript
import exporters.linux_sdl2.openal
import os
import x.json2

struct ContactUnlock {
	unlock_id string @[json: 'unlockId']
}

struct ContactUnlockCatalog {
	profiles []ContactUnlock
}

struct GameSession {
	read_only_profile bool
mut:
	controls_mapping         gamescript.InputMapping = gamescript.default_input_mapping()
	controls_dialog          ControlsDialog
	controls_dirty           bool
	jukebox_last_track       string
	restart_language         string
	restart_ticks            int
	track_ids                []string
	desktop_niko             ?gamescript.TWMNiko
	world                    gamescript.GameWorld
	oneshot                  gamescript.OneshotWindow
	oneshot_id               int
	fullscreen_border        gamescript.FullscreenBorderManager
	game_close_requested     bool
	game_settings            OneshotSettingsMenu
	main_menu                gamescript.MainMenu
	debug_menu               gamescript.DebugMenu
	debug_slots              map[int]gamescript.SaveData
	debug_names              map[int]string
	debug_map_names          map[int]string
	fast_menu                gamescript.FastTravelMenu
	fast_map_names           map[int]string
	windows                  gamescript.WindowManager
	icons                    gamescript.IconGrid
	taskbar                  gamescript.TWMTaskbar
	cursor                   gamescript.MouseCursorManager
	desktop_views            map[int]TwmWindowView
	tutorial                 TwmTutorial
	dragged_file             ?gamescript.TWMFileNode
	delete_window            int
	delete_message           string
	delete_confirm           bool
	desktop_modal            gamescript.ModalWindow
	modal_noise              gamescript.ModalNotificationState
	shutdown_ticks           int
	desktop_changed          bool
	twm_caps                 gamescript.TwmCapabilities
	twm_hide_ui              bool
	twm_frame_count          i64
	twm_picker               TwmSettingsPicker
	twm_toasts               gamescript.ToastManager
	achievement_catalog      []gamescript.AchievementInfo
	themes                   map[string]gamescript.TwmTheme
	desktop                  gamescript.TWMDesktopManager
	unlocks                  gamescript.UnlockManager
	locale                   gamescript.LanguageManager
	saves                    gamescript.GameSaveManager
	master_save              gamescript.MasterSaveManager
	inventory                gamescript.ItemManager
	pictures                 gamescript.PictureManager
	loaded                   LoadedGameMap
	map_cache                PreparedMapCache
	tilesets                 map[int]gamescript.TilesetInfoJson
	main_runner              ?gamescript.EventRunner
	parallel                 map[int]gamescript.EventRunner
	queued_common            int
	transition               int
	transition_total         int
	transition_serial        u64
	transition_mask          string
	scroll_left              int
	scroll_velocity          gamescript.Vec2
	dialog                   GameDialog
	rng                      GameRandom
	logical                  gamescript.LogicalInput
	flash                    gamescript.FlashManager
	glitch                   gamescript.GlitchEffectManager
	pending_vibration        ?gamescript.VibrationRequest
	window_shake             gamescript.WindowShakeManager
	bubbles                  []MapMoodbubble
	particle_previous_camera gamescript.Vec2
	closed                   bool
	restored                 bool
	layout                   gamescript.DesktopSaveData
	save_dir                 string
}

fn read_optional_game_file(path string) !string {
	if !os.exists(path) {
		return ''
	}
	return os.read_file(path)!
}

fn read_game_data[T](wd string, path string) !T {
	source := os.read_file(os.join_path(wd, 'game/gamedata', path))!
	return json2.decode[T](core.jsonutil_strip_trailing_commas(source)) or {
		return error('${path}: ${err}')
	}
}

fn (mut s GameSession) init_desktop(wd string, save_dir string) ! {
	s.save_dir = save_dir
	tracks := read_game_data[gamescript.MusicTrackMetadata](wd, 'music/tracklist.json')!
	s.track_ids = tracks.tracklist.map(it.track_id)
	settings := read_profile_data(save_dir, 'settings.conf', !s.read_only_profile && os.getenv('HEADLESS') != '1')!
	if settings != '' {
		s.saves.settings = json2.decode[gamescript.SettingsSaveData](settings)!
	}
	items := read_game_data[gamescript.ItemsData](wd, 'oneshot_items.json')!
	s.inventory = gamescript.new_item_manager(items.items)
	common := read_game_data[gamescript.CommonEvents](wd, 'oneshot_common_events.json')!
	for event in common.common_events {
		s.world.common_events[event.id] = event
	}
	tilesets := read_game_data[gamescript.TilesetsInfoJson](wd, 'oneshot_tilesets.json')!
	for tileset in tilesets.tilesets {
		s.tilesets[tileset.id] = tileset
	}
	wallpapers := read_game_data[gamescript.WallpaperMetadata](wd, 'twm/wallpapers_metadata.json')!
	// The original catalog encodes some optional display flags as strings.
	// This bridge uses the contact records only for their unlock IDs.
	profiles :=
		read_game_data[ContactUnlockCatalog](wd, gamescript.character_profile_metadata_path)!
	achievements := read_game_data[gamescript.AchievementsMetadata](wd,
		gamescript.achievements_metadata_path)!
	themes := read_game_data[gamescript.TwmThemeData](wd, 'twm/themes_metadata.json')!
	for theme in themes.themes {
		s.themes[theme.id] = theme
	}
	s.desktop.load_wallpaper_metadata(wallpapers)
	s.unlocks.known_wallpapers = wallpapers.wallpapers.map(it.image_file)
	s.unlocks.known_profiles = profiles.profiles.map(it.unlock_id)
	s.achievement_catalog = achievements.achievements.clone()
	s.unlocks.known_achievements = achievements.achievements.map(it.id)
	s.unlocks.known_themes = themes.themes.map(it.id)
	s.windows.screen = gamescript.Vec2{640, 360}
	s.windows.capacity = 6
	s.cursor.hidden = true
	s.taskbar.resize(s.windows.screen, twm_clock_width, false)
	s.fullscreen_border.load(read_game_data[gamescript.BorderColorsData](wd,
		'oneshot_map_colors.json')!)
	s.world.filesystem.create_default_files()
	fs := read_profile_data(save_dir, 'fs.dat', !s.read_only_profile && os.getenv('HEADLESS') != '1')!
	if fs != '' {
		s.world.filesystem.load_save_data(gamescript.decode_filesystem_save(fs)!)!
	}
	desktop := read_profile_data(save_dir, 'desktop.dat', !s.read_only_profile && os.getenv('HEADLESS') != '1')!
	s.twm_caps = gamescript.TwmCapabilities{}
	s.layout = gamescript.DesktopSaveData{
		current_theme:     'purple'
		current_wallpaper: 'default'
	}
	if desktop != '' {
		layout := gamescript.decode_desktop_save(desktop)!
		s.layout = layout
		s.unlocks.load_desktop(layout)
		if s.unlocks.wallpapers.len == 0 {
			s.unlocks.wallpapers = gamescript.default_wallpapers.clone()
		}
		if s.unlocks.themes.len == 0 {
			s.unlocks.themes = ['purple']
		}
	}
	s.windows.screen = gamescript.twm_desktop_resolution(s.layout).div(2)
	s.taskbar.resize(s.windows.screen, twm_clock_width, false)
	s.desktop.in_solstice = s.layout.in_solstice
	s.windows.tutorial = .begin
	// Earlier Linux saves never set tutorialCompleted; their existing worlds
	// should load directly into the desktop.
	if s.layout.tutorial_completed || fs != '' || os.is_file(os.join_path(save_dir, 'save.dat')) {
		s.world.filesystem.create_documents_folder()
		if !s.world.filesystem.file_type_exists(.oneshot) {
			s.world.filesystem.create_oneshot_file()!
		}
		if s.world.filesystem.get_dir(gamescript.folder_help) == none {
			s.world.filesystem.create_tutorial_complete_files(s.unlocks.wallpapers,
				s.unlocks.themes)!
		} else {
			s.world.filesystem.create_wallpaper_files(s.unlocks.wallpapers)!
			s.world.filesystem.create_theme_files(s.unlocks.themes)!
			s.world.filesystem.create_extra_system_files()!
		}
		s.windows.tutorial = .complete
		s.layout.tutorial_completed = true
	}
	s.icons = gamescript.new_icon_grid('/', s.desktop_icon_size(), false, mut s.world.filesystem)!
	for entry in s.icons.entries.clone() {
		cell := s.layout.icon_positions[entry.icon.file.name] or { continue }
		s.icons.reposition(entry.icon.file, s.icons.cell_position(cell))
	}
	s.world.filesystem.take_events()
}

fn (s GameSession) has_save() bool {
	return gamescript.save_should_exist(s.world.filesystem, os.is_file(os.join_path(s.save_dir,
		'save.dat')))
}

fn (mut s GameSession) open_oneshot() !int {
	s.debug_menu = gamescript.DebugMenu{}
	s.transition_mask = ''
	s.world = gamescript.GameWorld{
		smooth_scale_window: s.world.smooth_scale_window
		common_events: s.world.common_events.clone()
		filesystem:    s.world.filesystem
		flag_context:  s.unlocks.flag_context(gamescript.FlagContext{
			colorblind_mode: s.saves.settings.colorblind_mode
		})
	}
	s.saves = gamescript.GameSaveManager{
		player_name: os.getenv('USER')
		settings:    s.saves.settings
	}
	permanent := read_profile_data(s.save_dir, gamescript.permanent_save_name, !s.read_only_profile && os.getenv('HEADLESS') != '1')!
	if permanent != '' {
		perma := json2.decode[gamescript.PermaSaveData](permanent)!
		s.saves.apply_permanent(mut s.world, perma)!
	}
	s.main_runner = none
	s.parallel.clear()
	s.queued_common = 0
	s.pictures = gamescript.PictureManager{}
	s.inventory.state = .closed
	s.inventory.opacity = 0
	s.dialog = GameDialog{}
	s.flash = gamescript.FlashManager{}
	s.transition = 0
	s.scroll_left = 0
	s.oneshot = gamescript.new_oneshot_window()
	s.oneshot.window.maximized = s.saves.settings.fullscreen
	s.logical.automash_enabled = s.saves.settings.automash_enabled
	s.game_settings = OneshotSettingsMenu{}
	s.main_menu = gamescript.MainMenu{}
	s.fast_menu = gamescript.FastTravelMenu{}
	id := s.windows.add_window(.oneshot, '', s.oneshot.window)!
	s.oneshot_id = id
	if os.getenv('ONESHOT_WINDOW_TRACE') == '1' { eprintln('TWM open OneShot window: ${id}') }
	s.game_close_requested = false
	s.taskbar.add_window(id)
	s.fullscreen_border.shift_instantly(1)
	s.oneshot.window = s.windows.windows[s.windows.index(id)].window
	s.closed = false
	s.restored = false
	return id
}

fn (mut s GameSession) close_oneshot(id int) {
	if os.getenv('ONESHOT_WINDOW_TRACE') == '1' { eprintln('TWM close OneShot window: ${id}') }
	s.windows.request_close(id)
	s.windows.flush_removals()
	s.taskbar.remove_window(id)
	s.oneshot_id = 0
	s.oneshot.window.maximized = false
	s.game_close_requested = false
}

fn play_game_song(mut player openal.AlPlayer, name string, volume int, pitch int) ! {
	if !player.open() {
		return error('OpenAL could not open a playback device')
	}
	player.play_bgm(core.AudioTrack{ name: name + '.ogg' }, core.MapBgm{
		volume: volume
		pitch:  pitch
	})!
}
