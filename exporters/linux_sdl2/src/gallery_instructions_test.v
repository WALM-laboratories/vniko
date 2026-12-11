module main

import core.gamescript
import os

fn test_common_event_instructions_uses_controls_card() {
	wd := os.dir(os.dir(os.dir(@DIR)))
	os.setenv('SDL_VIDEODRIVER', 'dummy', true)
	mut e := Exporter{}
	e.open(640, 480, 'Instructions test')!
	defer {
		e.close()
	}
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
	common := read_game_data[gamescript.CommonEvents](wd, 'oneshot_common_events.json')!
	instructions := common.common_events.filter(it.id == 15)[0]
	mut s := GameSession{
		locale: host.locale
	}
	mut runner := gamescript.new_event_runner(instructions.list, 15, -1, -1)
	s.run_event(mut runner, gamescript.EventInput{}, mut host)!
	assert s.dialog.special.kind == .tutorial
	assert s.dialog.special.right_aligned
	assert s.dialog.special.lines[0] == 'УПРАВЛЕНИЕ'
	assert s.dialog.special.lines.last().ends_with('@INVENTORY')
	assert s.dialog.special.tutorial_line_position(12, 'ru', true)!.y == 200
	assert s.dialog.tutorial.bindings[input_glyph_tokens.index('@OK')] == 'glyphs/keys/key_z'
	for _ in 0 .. 30 {
		s.tick_dialog(mut host)!
	}
	assert s.dialog.special.alpha == 1
	e.set_canvas(gamescript.Vec2{640, 480})!
	e.draw_game_dialog(s, mut host.assets)!
	bg := load_xnb_file(os.join_path(wd, 'game/content/pictures/instruction_bg.xnb'))!
	assert bg.w == 320
	index := (12 * bg.w + 8) * 4
	assert gallery_screen_pixel(e, 16, 24) == bg.pixels[index..index + 4]
	line := s.dialog.special.lines.last()
	pos := s.dialog.special.tutorial_line_position(12, 'ru', true)!.scale(2)
	key_x := pos.x + host.assets.fonts.measure(line.all_before('@INVENTORY'), .small, 2)
	key := load_xnb_file(os.join_path(wd, 'game/content/glyphs/keys/key_s.xnb'))!
	mut lit_pixels := 0
	for y in 0 .. key.w {
		for x in 0 .. key.w {
			offset := (y * key.w + x) * 4
			if key.pixels[offset..offset + 4] == [u8(255), 255, 255, 255] {
				assert gallery_screen_pixel(e, key_x + x * 2, pos.y - 16 + y * 2) == [
					u8(255),
					255,
					255,
					255,
				]
				lit_pixels++
			}
		}
	}
	assert lit_pixels > 0

	s.controls_mapping.keyboard['ok'] = 'e'
	s.tick_dialog(mut host)!
	assert s.dialog.tutorial.bindings[input_glyph_tokens.index('@OK')] == 'glyphs/keys/key_e'
}

fn test_gallery_opens_with_cg_from_start() {
	wd := os.dir(os.dir(os.dir(@DIR)))
	mut s := GameSession{}
	s.init_desktop(wd, os.join_path(os.temp_dir(), 'oneshot-gallery-test-${os.getpid()}'))!
	s.windows.tutorial = .complete
	os.setenv('SDL_VIDEODRIVER', 'dummy', true)
	mut e := Exporter{}
	e.open(640, 480, 'Gallery test')!
	defer { e.close() }
	mut host := WmeBootHost{
		wd:       wd
		headless: true
		assets:   GameAssets{
			wd:       wd
			renderer: e.renderer
		}
	}
	defer {
		host.assets.close()
	}
	events := read_game_data[gamescript.MapEvents](wd, 'maps/events_map1.json')!
	init := events.events.filter(it.id == 1)[0]
	first_cg := init.pages[0].list[54].parameters[1]
	assert first_cg == 'cg_wake1'
	s.apply_game_picture(gamescript.GameEffect{ code: 231, args: init.pages[0].list[54].parameters }, mut
		host.assets)!
	s.sync_gallery_unlocks(mut host)!
	root := s.world.filesystem.get_dir('/') or { panic('missing desktop folder') }
	node := root.contents.filter(it.program == .gallery)[0]
	action := gamescript.IconGridAction{
		kind: .launch
		node: node
	}
	assert !s.launch_twm_file(action, mut host)!
	assert s.windows.is_open(.gallery)
	id := s.windows.focused_id()
	gallery := s.desktop_views[id].gallery or { panic('missing Gallery view') }
	assert gallery.images[0].image_id == first_cg
	p := gallery.window.content_origin()
	e.set_canvas(gamescript.Vec2{640, 480})!
	e.draw_gallery(mut host.assets, gallery, host.locale, s.twm_theme())!
	cg := load_xnb_file(os.join_path(wd, 'game/content/pictures/cg_wake1.xnb'))!
	index := (36 * cg.w + 24) * 4
	assert gallery_screen_pixel(e, p.x + 24, p.y + 36) == cg.pixels[index..index + 4]
	s.apply_game_picture(gamescript.GameEffect{ code: 231, args: init.pages[0].list[57].parameters }, mut
		host.assets)!
	s.sync_gallery_unlocks(mut host)!
	updated := s.desktop_views[id].gallery or { panic('missing Gallery view') }
	assert updated.images.map(it.image_id) == ['cg_wake1', 'cg_wake2']
	chooser := updated.chooser_area().translated(p)
	s.tick_twm_window(id, updated.window, FrameInput{
		pointer: gamescript.PointerInput{
			position: gamescript.Vec2{chooser.x + chooser.w - 8, chooser.y + 8}
			clicked:  true
			held:     true
		}
	}, mut host)!
	selection := s.desktop_views[id].gallery or { panic('missing Gallery selection') }
	assert selection.index == 1
	s.toggle_gallery(id)!
	assert s.maximized_gallery_id() or { -1 } == id
	s.toggle_gallery(id)!
	assert s.windows.windows[s.windows.index(id)].window.position == gallery.window.position
}

fn gallery_screen_pixel(e Exporter, x int, y int) []u8 {
	rect := SdlRect{x, y, 1, 1}
	mut pixel := []u8{len: 4}
	assert C.SDL_RenderReadPixels(e.renderer, voidptr(&rect), C.SDL_PIXELFORMAT_RGBA32, pixel.data,
		4) == 0
	return pixel
}
