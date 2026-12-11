module main

import core.gamescript
import os

fn test_native_controls_bindings_and_view() {
	mut m := gamescript.default_input_mapping()
	physical := PhysicalControls{
		keys:    ['x']
		buttons: ['right_trigger']
		left:    gamescript.Vec2{50, 80}
	}
	assert physical.held(m, 'cancel')
	assert !physical.held(m, 'ok')
	assert physical.held(m, 'mouse_button')
	assert m.rebind_control('ok', 'x', false)
	assert physical.held(m, 'ok')
	assert !physical.held(m, 'cancel')
	assert physical.stick(m.gamepad['move']) == gamescript.Vec2{50, 80}
	assert gamescript.control_key_glyph('x') == 'key_x'
	assert gamescript.control_pad_glyph('right_trigger') == 'pad_rtrigger'
	v := new_twm_controls(m, true, gamescript.TwmCapabilities{})
	assert v.pad && v.scroll.max == 4 && v.edits.len == 5
	keyboard := new_twm_controls(m, true, gamescript.TwmCapabilities{ gamepad_controls: false })
	assert !keyboard.pad && keyboard.scroll.max == 6
}

fn test_controls_binding_glyphs_align_and_animate_on_the_desktop() {
	wd := os.dir(os.dir(os.dir(@DIR)))
	mut s := GameSession{}
	s.init_desktop(wd, os.join_path(os.temp_dir(), 'oneshot-controls-glyphs-${os.getpid()}'))!
	s.windows.tutorial = .complete
	os.setenv('SDL_VIDEODRIVER', 'dummy', true)
	size := s.windows.screen.scale(2)
	mut e := Exporter{}
	e.open(size.x, size.y, 'Controls glyph test')!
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
	assert host.assets.fonts.os_scale == 1
	s.launch_twm_file(gamescript.IconGridAction{
		kind: .launch
		node: gamescript.TWMFileNode{
			name:    'controls_app_name'
			program: .controls
		}
	}, mut host)!
	id := s.windows.focused_id()
	w := s.windows.windows[s.windows.index(id)].window
	p := w.content_origin()
	key := load_xnb_file(os.join_path(wd, 'game/content/glyphs/keys/key_up.xnb'))!
	trigger := load_xnb_file(os.join_path(wd, 'game/content/glyphs/pad_rtrigger.xnb'))!
	stick := load_xnb_file(os.join_path(wd, 'game/content/glyphs/pad_rstick.xnb'))!
	assert key.h == key.w * 2
	assert trigger.h == trigger.w * 2
	assert stick.h == stick.w * 8

	e.render_desktop_target(mut host, s, GameTexture{})!
	assert_controls_glyph_frame(e, p + gamescript.Vec2{154, 34}, key, 0, s.twm_theme())

	tab := p + gamescript.Vec2{28, 16}
	s.tick_desktop(FrameInput{
		pointer: gamescript.PointerInput{
			position: tab
			clicked:  true
			held:     true
		}
	}, mut host)!
	s.tick_desktop(FrameInput{
		pointer: gamescript.PointerInput{
			position: tab
		}
	}, mut host)!
	assert s.desktop_views[id].controls.pad
	for _ in 2 .. 19 {
		s.tick_desktop(FrameInput{}, mut host)!
	}
	e.render_desktop_target(mut host, s, GameTexture{})!
	assert_controls_glyph_frame(e, p + gamescript.Vec2{154, 34}, trigger, 0, s.twm_theme())
	assert_controls_glyph_frame(e, p + gamescript.Vec2{154, 68}, stick, 0, s.twm_theme())

	s.tick_desktop(FrameInput{}, mut host)!
	e.render_desktop_target(mut host, s, GameTexture{})!
	assert_controls_glyph_frame(e, p + gamescript.Vec2{154, 34}, trigger, 1, s.twm_theme())
	assert_controls_glyph_frame(e, p + gamescript.Vec2{154, 68}, stick, 1, s.twm_theme())

	for _ in 20 .. 40 {
		s.tick_desktop(FrameInput{}, mut host)!
	}
	assert s.world.frame_count == 0
	e.render_desktop_target(mut host, s, GameTexture{})!
	assert_controls_glyph_frame(e, p + gamescript.Vec2{154, 34}, trigger, 0, s.twm_theme())
	assert_controls_glyph_frame(e, p + gamescript.Vec2{154, 68}, stick, 2, s.twm_theme())

	for _ in 40 .. 58 {
		s.tick_desktop(FrameInput{}, mut host)!
	}
	keyboard_tab := p + gamescript.Vec2{76, 16}
	s.tick_desktop(FrameInput{
		pointer: gamescript.PointerInput{
			position: keyboard_tab
			clicked:  true
			held:     true
		}
	}, mut host)!
	s.tick_desktop(FrameInput{
		pointer: gamescript.PointerInput{
			position: keyboard_tab
		}
	}, mut host)!
	assert !s.desktop_views[id].controls.pad
	e.render_desktop_target(mut host, s, GameTexture{})!
	assert_controls_glyph_frame(e, p + gamescript.Vec2{154, 34}, key, 1, s.twm_theme())

	host.locale.set_language('en')!
	load_language_catalogs(wd, mut host.locale)!
	host.assets.configure_fonts(host.locale.current)!
	assert host.assets.fonts.os_scale == 2
	e.render_desktop_target(mut host, s, GameTexture{})!
	assert_controls_glyph_frame(e, p + gamescript.Vec2{154, 34}, key, 1, s.twm_theme())
}

fn assert_controls_glyph_frame(e Exporter, p gamescript.Vec2, tex XnbTexture, frame int, theme gamescript.TwmTheme) {
	area := SdlRect{p.x * 2, p.y * 2, tex.w * 2, tex.w * 2}
	mut pixels := []u8{len: area.w * area.h * 4}
	assert C.SDL_RenderReadPixels(e.renderer, voidptr(&area), C.SDL_PIXELFORMAT_RGBA32,
		pixels.data, area.w * 4) == 0
	for y in 0 .. tex.w {
		for x in 0 .. tex.w {
			src := ((frame * tex.w + y) * tex.w + x) * 4
			dst := (y * 2 * area.w + x * 2) * 4
			color := if tex.pixels[src + 3] == 255 { theme.primary } else { theme.background }
			assert pixels[dst..dst + 4] == [color.r, color.g, color.b, u8(255)], 'frame ${frame} at pixel (${x}, ${y})'
		}
	}
}
