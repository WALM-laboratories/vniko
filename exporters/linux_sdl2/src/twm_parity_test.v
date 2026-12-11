module main

import core.gamescript

fn test_twm_settings_geometry_and_capability_defaults() {
	p := gamescript.Vec2{10, 20}
	assert twm_setting_area(p, 0, 24) == gamescript.Rect{14, 44, 232, 16}
	assert twm_setting_area(p, 1, 144) == gamescript.Rect{254, 164, 232, 16}
	controls :=
		new_twm_settings_controls(gamescript.DesktopSaveData{ bgm_volume: 16, sfx_volume: 23 })
	assert controls.music.value == 16
	assert controls.sound.value == 23
	assert controls.music.pos == gamescript.Vec2{244, 48}
	caps := linux_twm_capabilities(WmeBootHost{ headless: true })
	assert !caps.fullscreen && !caps.resolution && !caps.vsync && !caps.brightness
	assert caps.music && caps.sound
}

fn test_twm_os_font_baseline_and_width() {
	fonts := GameFonts{
		os_scale: 1
	}
	font := GameFont{
		name: 'terminus'
	}
	assert fonts.paint_offset(font, twm_font, 1) == 0
	assert fonts.paint_offset(GameFont{ name: 'volter' }, twm_font, 2) == 2
	fallback := GameFont{
		name: 'noto_sans'
	}
	f := GameFonts{
		os_scale: 2
	}
	glyph := SpriteGlyph{
		width: 7
	}
	assert f.pixel_advance(fallback, glyph, `a`, .os, 2) == 10
}

fn test_folder_navigation_preserves_window_and_taskbar_identity() {
 mut s := GameSession{}
 s.world.filesystem.create_default_files()
 s.world.filesystem.create_documents_folder()
 s.windows.screen = gamescript.Vec2{960,540}
 id := s.open_twm_folder(gamescript.folder_mydocuments)!
 original := s.windows.windows[s.windows.index(id)].window.position
 mut view := s.desktop_views[id] or { panic('missing browser') }
 s.navigate_twm_folder(id, mut view, gamescript.folder_mygames)!
 s.desktop_views[id] = view
 assert s.windows.windows.len == 1
 assert s.windows.windows[0].id == id
 assert s.windows.windows[0].window.position == original
 assert s.windows.windows[0].content_key == gamescript.folder_mygames
 assert view.browser.path == gamescript.folder_mygames
 assert view.grid.path == gamescript.folder_mygames
 assert view.grid.row_start == 0
 s.navigate_twm_folder(id, mut view, gamescript.folder_mydocuments)!
 assert s.windows.windows.len == 1
 assert view.browser.path == gamescript.folder_mydocuments
}
