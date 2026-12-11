module gamescript

pub enum UnlockKind {
	profile
	wallpaper
	theme
	track
	cg
	achievement
}
pub struct UnlockNotice {
pub:
	kind         UnlockKind
	id           string
	first        bool
	toast        bool
	save_desktop bool
}

pub struct UnlockManager {
pub mut:
	profiles             []string
	wallpapers           []string = default_wallpapers.clone()
	themes               []string = ['purple']
	tracks               []string
	cgs                  []string
	achievements         []string
	first_wallpaper      bool
	first_profile        bool
	first_theme          bool
	badge_toasts_enabled bool = true
	known_profiles       []string
	known_wallpapers     []string
	known_themes         []string
	known_achievements   []string
mut:
	notices []UnlockNotice
}

pub fn (mut m UnlockManager) take_notices() []UnlockNotice {
	result := m.notices.clone()
	m.notices.clear()
	return result
}

pub fn (m UnlockManager) is_unlocked(kind UnlockKind, id string) bool {
	return match kind {
		.profile { id in m.profiles }
		.wallpaper { id in m.wallpapers }
		.theme { id in m.themes }
		.track { id in m.tracks }
		.cg { id in m.cgs }
		.achievement { id in m.achievements }
	}
}

fn unlock_all_present(known []string, owned []string) bool {
	return known.len > 0 && known.all(it in owned)
}

pub fn (mut m UnlockManager) check_profiles() {
	if m.known_profiles.len == 0 { return }
	mut george := false
	for id in m.known_profiles {
		if id in ['george1', 'george2', 'george3', 'george4', 'george5', 'george6'] {
			if id in m.profiles { george = true }
		} else if id !in m.profiles {
			return
		}
	}
	if george { m.unlock(.achievement, 'FRIEND') }
}

pub fn (mut m UnlockManager) check_achievements() {
	if m.known_achievements.len > 0 && m.known_achievements.all(it == 'EVERYTHING'
		|| it in m.achievements) {
		m.unlock(.achievement, 'EVERYTHING')
	}
}

pub fn (mut m UnlockManager) unlock(kind UnlockKind, id string) bool {
	if m.is_unlocked(kind, id) { return false }
	mut first := false
	match kind {
		.profile {
			if id !in m.known_profiles { return false }
			m.profiles << id
			first = !m.first_profile
			m.first_profile = true
		}
		.wallpaper {
			if id !in m.known_wallpapers { return false }
			m.wallpapers << id
			first = !m.first_wallpaper
			m.first_wallpaper = true
		}
		.theme {
			if id !in m.known_themes { return false }
			m.themes << id
			first = !m.first_theme
			m.first_theme = true
		}
		.track {
			m.tracks << id
		}
		.cg {
			m.cgs << id
		}
		.achievement {
			if id !in m.known_achievements { return false }
			m.achievements << id
		}
	}

	m.notices << UnlockNotice{
		kind:         kind
		id:           id
		first:        first
		toast:        kind !in [.track, .cg] && (kind != .achievement || m.badge_toasts_enabled)
		save_desktop: kind !in [.track, .cg]
	}
	match kind {
		.profile {
			m.check_profiles()
		}
		.wallpaper {
			if unlock_all_present(m.known_wallpapers, m.wallpapers) {
				m.unlock(.achievement, 'WALLPAPER')
			}
		}
		.theme {
			if unlock_all_present(m.known_themes, m.themes) { m.unlock(.achievement, 'COLOR') }
		}
		.achievement {
			if id != 'EVERYTHING' { m.check_achievements() }
		}
		else {}
	}

	return true
}

pub fn (mut m UnlockManager) unlock_all(kind UnlockKind, ids []string) {
	for id in ids {
		m.unlock(kind, id)
	}
}

pub fn (m UnlockManager) flag_context(base FlagContext) FlagContext {
	mut result := base
	result.profiles = m.profiles.clone()
	result.wallpapers = m.wallpapers.clone()
	result.themes = m.themes.clone()
	return result
}

// Apply virtual filesystem effects; host consumes notices separately for localization and external achievements.
pub fn apply_unlock_filesystem(notice UnlockNotice, mut fs TWMFilesystem) ! {
	match notice.kind {
		.wallpaper {
			fs.add_dir(folder_wallpapers)
			fs.create_wallpaper_file(notice.id)!
		}
		.theme {
			fs.add_dir(folder_themes)
			fs.create_theme_file(notice.id)!
		}
		.profile {
			if !fs.file_type_exists(.contacts) {
				fs.put('/', 'contacts', 'contacts_app', .contacts, [], true, false)!
			}
		}
		.track {
			if !fs.file_type_exists(.jukebox) {
				fs.put('/', 'jukebox', 'musicbox_appname', .jukebox, [], true, false)!
			}
		}
		.cg {
			if !fs.file_type_exists(.gallery) {
				fs.put('/', 'gallery', 'gallery_app', .gallery, [], true, false)!
			}
		}
		.achievement {
			if !fs.file_type_exists(.achievement) {
				fs.put('/', 'achievements', 'achievements_app_name', .achievement, [], true, false)!
			}
		}
	}
}
