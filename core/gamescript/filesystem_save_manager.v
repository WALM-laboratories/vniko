module gamescript

import json

pub struct DesktopSaveData {
pub mut:
	icon_positions             map[string]Vec2 @[json: 'iconPositions']
	current_wallpaper          string          @[json: 'currentWallpaper']
	current_theme              string          @[json: 'currentTheme']
	current_resolution         string          @[json: 'currentResolution']
	unlocked_wallpapers        []string        @[json: 'unlockedWallpapers']
	unlocked_themes            []string        @[json: 'unlockedThemes']
	unlocked_music_tracks      []string        @[json: 'unlockedMusicTracks']
	unlocked_cgs               []string        @[json: 'unlockedCgs']
	unlocked_achievements      []string        @[json: 'unlockedAchievements']
	unlocked_profiles          []string        @[json: 'unlockedProfiles']
	tutorial_completed         bool            @[json: 'tutorialCompleted']
	gamma                      int = 100             @[json: 'Gamma']
	bgm_volume                 int = 100             @[json: 'BGMVolume']
	sfx_volume                 int = 100             @[json: 'SFXVolume']
	unlocked_first_wallpaper   bool            @[json: 'unlockedFirstWallpaper']
	unlocked_first_profile     bool            @[json: 'unlockedFirstProfile']
	unlocked_first_theme       bool            @[json: 'unlockedFirstTheme']
	in_solstice                bool            @[json: 'inSolstice']
	system_scaling_smooth      bool = true            @[json: 'isSystemScalingSmooth']
	vsync_enabled              bool            @[json: 'isVsyncEnabled']
	badge_toasts_enabled       bool = true            @[json: 'isBadgeToastsEnabled']
	fullscreen                 bool            @[json: 'isFullscreen']
	draw_resolution            Vec2            @[json: 'DrawResolution']
	draw_resolution_steam_deck Vec2            @[json: 'DrawResolutionSteamDeck']
}

pub fn (d DesktopSaveData) validate() ! {
	if d.current_theme == '' || d.current_wallpaper == '' {
		return error('desktop theme/wallpaper is missing')
	}
	if d.gamma < 50 || d.gamma > 150 || d.bgm_volume < 0 || d.bgm_volume > 100 || d.sfx_volume < 0
		|| d.sfx_volume > 100 {
		return error('desktop settings out of range')
	}
}

pub fn (mut d DesktopSaveData) set_resolution(size Vec2, alternate_profile bool) {
	if alternate_profile {
		d.draw_resolution_steam_deck = size
	} else {
		d.draw_resolution = size
	}
}

pub fn (d DesktopSaveData) resolution(alternate_profile bool, legacy Vec2) Vec2 {
	if alternate_profile {
		if d.draw_resolution_steam_deck.x > 0 && d.draw_resolution_steam_deck.y > 0 {
			return d.draw_resolution_steam_deck
		}
		return Vec2{1280, 800}
	}
	if d.draw_resolution.x > 0 && d.draw_resolution.y > 0 { return d.draw_resolution }
	if d.current_resolution != '' && legacy.x > 0 && legacy.y > 0 { return legacy }
	return Vec2{1280, 720}
}

pub fn (mut m UnlockManager) load_desktop(d DesktopSaveData) {
	m.wallpapers = d.unlocked_wallpapers.clone()
	m.themes = d.unlocked_themes.clone()
	m.tracks = d.unlocked_music_tracks.clone()
	m.cgs = d.unlocked_cgs.clone()
	m.achievements = d.unlocked_achievements.clone()
	m.profiles = d.unlocked_profiles.clone()
	m.first_wallpaper = d.unlocked_first_wallpaper
	m.first_profile = d.unlocked_first_profile
	m.first_theme = d.unlocked_first_theme
	m.badge_toasts_enabled = d.badge_toasts_enabled
}

pub fn (m UnlockManager) populate_desktop(mut d DesktopSaveData) {
	d.unlocked_wallpapers = m.wallpapers.clone()
	d.unlocked_themes = m.themes.clone()
	d.unlocked_music_tracks = m.tracks.clone()
	d.unlocked_cgs = m.cgs.clone()
	d.unlocked_achievements = m.achievements.clone()
	d.unlocked_profiles = m.profiles.clone()
	d.unlocked_first_wallpaper = m.first_wallpaper
	d.unlocked_first_profile = m.first_profile
	d.unlocked_first_theme = m.first_theme
	d.badge_toasts_enabled = m.badge_toasts_enabled
}

pub struct FilesystemSaveManager {
mut:
	pending_fs      ?string
	pending_desktop ?string
}

pub fn (mut m FilesystemSaveManager) write_fs(data FilesystemSaveData) {
	m.pending_fs = json.encode(data)
}

pub fn (mut m FilesystemSaveManager) write_desktop(data DesktopSaveData) {
	m.pending_desktop = json.encode(data)
}

pub fn (mut m FilesystemSaveManager) take_writes() []SaveRequest {
	mut result := []SaveRequest{}
	if data := m.pending_fs { result << new_save_request('fs.dat', data, true) }
	if data := m.pending_desktop { result << new_save_request('desktop.dat', data, true) }
	m.pending_fs = none
	m.pending_desktop = none
	return result
}

pub fn decode_desktop_save(text string) !DesktopSaveData {
	if !text.trim_space().starts_with('{') { return error('expected desktop object') }
	data := json.decode(DesktopSaveData, text)!
	data.validate()!
	return data
}

pub fn decode_filesystem_save(text string) !FilesystemSaveData {
	if !text.trim_space().starts_with('{') { return error('expected filesystem object') }
	data := json.decode(FilesystemSaveData, text)!
	if '/' !in data.folders { return error('filesystem root missing') }
	for file in data.files {
		if file.parent_path !in data.folders {
			return error('file parent missing: ' + file.parent_path)
		}
	}
	return data
}
