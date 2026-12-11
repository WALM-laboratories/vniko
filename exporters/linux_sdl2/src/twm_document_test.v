module main

import core.gamescript
import os

fn test_readme_draws_live_bindings_instead_of_markers() {
	wd := os.dir(os.dir(os.dir(@DIR)))
	mut s := GameSession{}
	s.init_desktop(wd, os.join_path(os.temp_dir(), 'oneshot-readme-test-${os.getpid()}'))!
	s.windows.tutorial = .complete
	s.world.filesystem.create_documents_folder()
	s.world.filesystem.create_help_files()!
	folder := s.world.filesystem.get_dir(gamescript.folder_mydocuments) or {
		panic('missing Documents folder')
	}
	node := folder.contents.filter(it.name == 'readme_filename')[0]

	os.setenv('SDL_VIDEODRIVER', 'dummy', true)
	mut e := Exporter{}
	size := s.windows.screen.scale(2)
	e.open(size.x, size.y, 'README glyph test')!
	defer { e.close() }
	mut host := WmeBootHost{
		wd:       wd
		headless: true
		assets:   GameAssets{
			wd:       wd
			renderer: e.renderer
		}
	}
	defer { host.assets.close() }
	metadata := read_game_data[gamescript.LanguageMetaDatas](wd, 'loc/language_metadata.json')!
	host.locale.load_metadata(metadata)
	host.locale.set_language('ru')!
	load_language_catalogs(wd, mut host.locale)!
	host.assets.configure_fonts(host.locale.current)!
	s.launch_twm_file(gamescript.IconGridAction{ kind: .launch, node: node }, mut host)!
	id := s.windows.focused_id()
	p := s.windows.windows[s.windows.index(id)].window.content_origin()
	s.tick_desktop(FrameInput{
		wheel:   -18
		pointer: gamescript.PointerInput{
			position: p + gamescript.Vec2{8, 8}
		}
	}, mut host)!
	doc := s.desktop_views[id].document or { panic('missing README window') }
	assert doc.slider.value == 18

	mouse := readme_marker_position(doc, p, '@MOVEMOUSE', host.assets.fonts)
	click := readme_marker_position(doc, p, '@CLICK', host.assets.fonts)
	move := readme_marker_position(doc, p, '@MOVE', host.assets.fonts)
	ok := readme_marker_position(doc, p, '@OK', host.assets.fonts)
	e.render_desktop_target(mut host, s, GameTexture{})!
	assert_readme_glyph(e, wd, mouse, 'keys/mouse_move', 0, s.twm_theme())
	assert_readme_glyph(e, wd, click, 'keys/mouse_leftclick', 0, s.twm_theme())
	for i, dir in ['up', 'down', 'left', 'right'] {
		assert_readme_glyph(e, wd, move + gamescript.Vec2{i * 32, 0}, 'keys/key_${dir}', 0,
			s.twm_theme())
	}
	assert_readme_glyph(e, wd, ok, 'keys/key_z', 0, s.twm_theme())

	assert s.controls_mapping.rebind_control('ok', 'e', false)
	for _ in 1 .. 20 {
		s.tick_desktop(FrameInput{}, mut host)!
	}
	e.render_desktop_target(mut host, s, GameTexture{})!
	assert_readme_glyph(e, wd, mouse, 'keys/mouse_move', 1, s.twm_theme())
	assert_readme_glyph(e, wd, ok, 'keys/key_e', 1, s.twm_theme())

	s.logical.tick(gamescript.LogicalInputFrame{ gamepad_used: true })
	e.render_desktop_target(mut host, s, GameTexture{})!
	assert_readme_glyph(e, wd, mouse, 'pad_rstick', 1, s.twm_theme())
	assert_readme_glyph(e, wd, click, 'pad_rtrigger', 1, s.twm_theme())
	assert_readme_glyph(e, wd, move, 'pad_lstick', 1, s.twm_theme())
	assert_readme_glyph(e, wd, ok, 'pad_a', 1, s.twm_theme())
}

fn readme_marker_position(doc gamescript.DocumentWindow, p gamescript.Vec2, marker string, fonts GameFonts) gamescript.Vec2 {
	for row, line in doc.visible_lines() {
		text := line.text()
		if text.ends_with(marker) {
			width := fonts.measure(text[..text.len - marker.len], .small, 1)
			return p + gamescript.Vec2{4 + width, row * 18}
		}
	}
	panic('marker ${marker} is not visible')
}

fn assert_readme_glyph(e Exporter, wd string, pos gamescript.Vec2, name string, frame int, theme gamescript.TwmTheme) {
	atlas := load_xnb_file(os.join_path(wd, 'game/content/glyphs', name + '.xnb')) or { panic(err) }
	side := atlas.w
	area := SdlRect{pos.x * 2, pos.y * 2, side * 2, side * 2}
	mut pixels := []u8{len: area.w * area.h * 4}
	assert C.SDL_RenderReadPixels(e.renderer, voidptr(&area), C.SDL_PIXELFORMAT_RGBA32,
		pixels.data, area.w * 4) == 0
	for y in 0 .. side {
		for x in 0 .. side {
			src := ((frame * side + y) * side + x) * 4
			dst := (y * 2 * area.w + x * 2) * 4
			color := if atlas.pixels[src + 3] == 255 {
				theme.primary_variant
			} else {
				theme.background
			}
			assert pixels[dst..dst + 4] == [color.r, color.g, color.b, u8(255)], '${name}, frame ${frame}, pixel ${x},${y}'
		}
	}
}
