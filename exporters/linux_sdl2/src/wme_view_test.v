module main

import core.gamescript
import os
import time

fn test_title_composes_inside_the_oneshot_window_and_keeps_desktop_coordinates() {
	wd := os.dir(os.dir(os.dir(@DIR)))
	os.setenv('SDL_VIDEODRIVER', 'dummy', true)
	mut e := Exporter{}
	e.open(1280, 720, 'Window composition')!
	defer {
		e.close()
	}
	mut s := GameSession{}
	s.init_desktop(wd, os.join_path(os.temp_dir(), 'oneshot-title-test-${os.getpid()}'))!
	id := s.open_oneshot()!
	mut host := WmeBootHost{
		assets: GameAssets{
			wd:       wd
			renderer: e.renderer
		}
	}
	defer {
		host.assets.close()
	}
	host.assets.configure_fonts(default_font_language)!
	e.set_canvas(s.windows.screen)!
	e.draw_oneshot_frame(mut host, s, gamescript.TitleScreenManager{ state: .open, fade_opacity: 0 })!
	assert e.logical_pointer(320, 200) or { panic('lost desktop mouse coordinates') } == gamescript.Vec2{160, 100}

	w := s.windows.windows[s.windows.index(id)].window
	p := w.content_origin().scale(2)
	rect := SdlRect{p.x + 20, p.y + 40, 1, 1}
	mut pixel := []u8{len: 4}
	assert C.SDL_RenderReadPixels(e.renderer, voidptr(&rect), C.SDL_PIXELFORMAT_RGBA32, pixel.data,
		4) == 0
	title := load_xnb_file(os.join_path(wd, 'game/content/titles/normal.xnb'))!
	src := (20 * title.w + 10) * 4
	assert pixel == title.pixels[src..src + 4]

	C.SDL_SetWindowSize(e.window, 1600, 900)
	e.read_frame_input(false)
	s.resize_desktop(e.desktop_canvas(s.layout)!)!
	e.set_canvas(s.windows.screen)!
	s.saves.settings.fullscreen_border = false
	s.toggle_oneshot_maximize()
	assert s.oneshot.window.maximized
	s.game_settings.selected = 6
	s.change_oneshot_setting(false)
	assert s.fullscreen_game_scaling() == .sharp
	s.change_oneshot_setting(false)
	assert s.fullscreen_game_scaling() == .integer
	e.draw_oneshot_frame(mut host, s, gamescript.TitleScreenManager{ state: .open, fade_opacity: 0 })!
	// 1600×900 fits one 640×480 image in physical pixels, centered at (480, 210).
	integer_pixel := SdlRect{500, 250, 1, 1}
	assert C.SDL_RenderReadPixels(e.renderer, voidptr(&integer_pixel), C.SDL_PIXELFORMAT_RGBA32,
		pixel.data, 4) == 0
	assert pixel == title.pixels[src..src + 4]
	outside := SdlRect{300, 250, 1, 1}
	assert C.SDL_RenderReadPixels(e.renderer, voidptr(&outside), C.SDL_PIXELFORMAT_RGBA32,
		pixel.data, 4) == 0
	assert pixel == [u8(0), 0, 0, 255]
}

fn test_world_machine_splash_fills_widescreen_and_dithers() {
	wd := os.dir(os.dir(os.dir(@DIR)))
	os.setenv('SDL_VIDEODRIVER', 'dummy', true)
	mut e := Exporter{}
	e.open(1280, 720, 'Splash test')!
	defer {
		e.close()
	}
	mut host := WmeBootHost{
		assets: GameAssets{
			wd:       wd
			renderer: e.renderer
		}
	}
	defer {
		host.assets.close()
	}
	boot := gamescript.BootManager{
		step:    .big_logo_after_sound
		opacity: 1
	}
	assert e.boot_canvas(boot)! == gamescript.Vec2{1280, 720}
	e.draw_wme_boot(boot, mut host, GameSession{})!
	rect := SdlRect{0, 320, 64, 64}
	mut full := []u8{len: 64 * 64 * 4}
	assert C.SDL_RenderReadPixels(e.renderer, voidptr(&rect), C.SDL_PIXELFORMAT_RGBA32, full.data,
		64 * 4) == 0
	e.draw_wme_boot(gamescript.BootManager{ ...boot, opacity: 0.5 }, mut host, GameSession{})!
	mut partial := []u8{len: full.len}
	assert C.SDL_RenderReadPixels(e.renderer, voidptr(&rect), C.SDL_PIXELFORMAT_RGBA32,
		partial.data, 64 * 4) == 0
	mut lit, mut cut := 0, 0
	for i := 0; i < full.len; i += 4 {
		if full[i..i + 3] == [u8(0), 0, 0] {
			continue
		}
		if partial[i..i + 3] == full[i..i + 3] {
			lit++
		} else {
			assert partial[i..i + 3] == [u8(0), 0, 0]
			cut++
		}
	}
	assert lit > 200
	assert cut > 200
}

fn test_fresh_desktop_starts_before_documents_and_game_icon_appear() {
	wd := os.dir(os.dir(os.dir(@DIR)))
	profile := os.join_path(os.temp_dir(), 'oneshot-twm-fresh-${os.getpid()}')
	assert !os.exists(profile)
	mut session := GameSession{}
	session.init_desktop(wd, profile)!
	assert session.windows.tutorial == .begin
	assert session.icons.entries.len == 0
	assert !session.world.filesystem.file_type_exists(.oneshot)
}

fn (mut s GameSession) desktop_test_frame(mut host WmeBootHost, p gamescript.Vec2, clicked bool, held bool, ok bool) ! {
	input := FrameInput{
		confirm: ok
		pointer: gamescript.PointerInput{
			position: p
			clicked:  clicked
			held:     held
		}
	}
	s.logical.tick(input.logical_frame(true))
	assert !s.tick_desktop(input, mut host)!
}

fn (mut s GameSession) desktop_test_wait(mut host WmeBootHost, p gamescript.Vec2, next gamescript.TutorialStep) ! {
	for _ in 0 .. 200 {
		s.desktop_test_frame(mut host, p, false, false, false)!
	}
	assert s.windows.tutorial == next
}

fn test_desktop_tutorial_uses_real_windows_and_restores_files_after_guides() {
	wd := os.dir(os.dir(os.dir(@DIR)))
	profile := os.join_path(os.temp_dir(),
		'oneshot-twm-guides-${os.getpid()}-${time.now().unix_nano()}')
	mut s := GameSession{
		read_only_profile: true
	}
	s.init_desktop(wd, profile)!
	mut host := WmeBootHost{
		wd:       wd
		headless: true
		assets:   GameAssets{
			wd: wd
		}
	}
	host.locale.load_metadata(read_game_data[gamescript.LanguageMetaDatas](wd,
		gamescript.language_meta_datas_path)!)
	host.locale.initialize('ru', '', '')!
	load_language_catalogs(wd, mut host.locale)!
	host.assets.configure_fonts(host.locale.current)!
	p := gamescript.Vec2{110, 160}
	for _ in 0 .. 1100 {
		press := s.tutorial.hint.fade_in_complete() && s.tutorial.next == none
			&& !s.logical.is_held(.ok)
		s.desktop_test_frame(mut host, p, false, false, press)!
		if s.windows.tutorial == .move_cursor { break
		 }
	}
	assert s.windows.tutorial == .move_cursor
	s.desktop_test_wait(mut host, p + gamescript.Vec2{100, 0}, .drag_file)!
	assert s.icons.entries.len == 1
	doc_position := s.icons.cell_position(s.icons.entries[0].cell) + gamescript.Vec2{42, 22}
	drag_position := doc_position + gamescript.Vec2{100, 90}
	s.desktop_test_frame(mut host, doc_position, true, true, false)!
	s.desktop_test_frame(mut host, drag_position, false, true, false)!
	s.desktop_test_wait(mut host, drag_position, .launch_application)!
	doc_moved := s.icons.cell_position(s.icons.entries[0].cell) + gamescript.Vec2{42, 22}
	assert doc_moved != doc_position
	s.desktop_test_frame(mut host, doc_moved, true, true, false)!
	s.desktop_test_frame(mut host, doc_moved, false, false, false)!
	s.desktop_test_frame(mut host, doc_moved, true, true, false)!
	s.desktop_test_wait(mut host, doc_moved, .move_window)!
	window := s.windows.windows[0].window
	title := window.position + gamescript.Vec2{100, 10}
	s.desktop_test_frame(mut host, title, true, true, false)!
	s.desktop_test_frame(mut host, title + gamescript.Vec2{110, 0}, false, true, false)!
	s.desktop_test_wait(mut host, title, .minimize_window)!
	hide := twm_window_button(s.windows.windows[0].window, 1).xy() + gamescript.Vec2{5, 5}
	s.desktop_test_frame(mut host, hide, true, true, false)!
	s.desktop_test_wait(mut host, hide, .unminimize_window)!
	assert s.windows.windows[0].window.minimized
	bar := s.taskbar.buttons(s.windows)[0].area.xy() + gamescript.Vec2{6, 6}
	s.desktop_test_frame(mut host, bar, true, true, false)!
	s.desktop_test_wait(mut host, bar, .close_window)!
	assert !s.windows.windows[0].window.minimized
	close := twm_window_button(s.windows.windows[0].window, 0).xy() + gamescript.Vec2{5, 5}
	s.desktop_test_frame(mut host, close, true, true, false)!
	for _ in 0 .. 1100 {
		press := s.tutorial.hint.fade_in_complete() && s.tutorial.next == none
			&& !s.logical.is_held(.ok)
		s.desktop_test_frame(mut host, p, false, false, press)!
		if s.windows.tutorial == .complete { break
		 }
	}
	assert s.windows.tutorial == .complete
	assert s.layout.tutorial_completed
	assert s.world.filesystem.file_type_exists(.oneshot)
	assert s.world.filesystem.file_type_exists(.tutorial_delete_file)
	assert s.world.filesystem.file_type_exists(.tutorial_move_file)

	before := s.world.filesystem.get_save_data()
	s.start_twm_guide(.tutorial_delete_file, host)!
	s.desktop_test_wait(mut host, p, .delete_click_file)!
	w := s.windows.windows[0].window
	file := w.content_origin() + gamescript.Vec2{46, 48}
	s.desktop_test_frame(mut host, file, true, true, false)!
	s.desktop_test_wait(mut host, file, .delete_click_delete)!
	trash := twm_browser_toolbar(w, true).xy() + gamescript.Vec2{5, 5}
	s.desktop_test_frame(mut host, trash, true, true, false)!
	s.desktop_test_wait(mut host, trash, .delete_confirm_deletion)!
	yes := twm_modal_button(s.desktop_modal, 0).xy() + gamescript.Vec2{28, 8}
	s.desktop_test_frame(mut host, yes, true, true, false)!
	s.desktop_test_wait(mut host, yes, .delete_congratulations)!
	assert !s.world.filesystem.file_type_exists(.dummy_file_for_tutorials)
	s.desktop_test_frame(mut host, p, false, false, true)!
	for _ in 0 .. 260 {
		s.desktop_test_frame(mut host, p, false, false, false)!
	}
	assert s.windows.tutorial == .complete
	assert s.world.filesystem.get_save_data() == before

	s.start_twm_guide(.tutorial_move_file, host)!
	s.desktop_test_wait(mut host, p, .movefile_drag_file)!
	source := s.windows.windows[0].window.content_origin() + gamescript.Vec2{46, 48}
	dest := s.windows.windows[1].window.content_origin() + gamescript.Vec2{280, 70}
	s.desktop_test_frame(mut host, source, true, true, false)!
	s.desktop_test_frame(mut host, dest, false, true, false)!
	for _ in 0 .. 65 {
		s.desktop_test_frame(mut host, dest, false, true, false)!
	}
	assert s.windows.tutorial == .movefile_drop_file
	s.desktop_test_wait(mut host, dest, .movefile_congratulations)!
	assert s.world.filesystem.file_exists(gamescript.folder_movefile_folder2 +
		gamescript.tutorial_dummy_file_name)
	s.desktop_test_frame(mut host, p, false, false, true)!
	for _ in 0 .. 260 {
		s.desktop_test_frame(mut host, p, false, false, false)!
	}
	assert s.windows.tutorial == .complete
	assert s.world.filesystem.get_save_data() == before
	assert !os.exists(profile)
}

fn test_bios_uses_widescreen_canvas_and_original_console_layout() {
	wd := os.dir(os.dir(os.dir(@DIR)))
	os.setenv('SDL_VIDEODRIVER', 'dummy', true)
	mut e := Exporter{}
	e.open(1280, 720, 'BIOS test')!
	defer {
		e.close()
	}
	mut host := WmeBootHost{
		assets: GameAssets{
			wd:       wd
			renderer: e.renderer
		}
	}
	defer {
		host.assets.close()
	}
	host.assets.configure_fonts(default_font_language)!
	boot := gamescript.BootManager{
		step:    .console_text
		opacity: 1
		lines:   []string{len: 12, init: 'Я'}
	}
	e.draw_wme_boot(boot, mut host, GameSession{})!

	// The BIOS logo itself is drawn at 2x, independent of the window size.
	logo_pixel := SdlRect{50, 32, 1, 1}
	mut pixel := []u8{len: 4}
	assert C.SDL_RenderReadPixels(e.renderer, voidptr(&logo_pixel), C.SDL_PIXELFORMAT_RGBA32,
		pixel.data, 4) == 0
	assert pixel == [u8(161), 91, 255, 255]

	// The 720-pixel boot canvas fits eleven lines. The last starts at y=640.
	last_line := SdlRect{20, 640, 20, 36}
	mut pixels := []u8{len: last_line.w * last_line.h * 4}
	assert C.SDL_RenderReadPixels(e.renderer, voidptr(&last_line), C.SDL_PIXELFORMAT_RGBA32,
		pixels.data, last_line.w * 4) == 0
	assert pixels.any(it == 161)
}

fn test_bios_recomputes_canvas_on_resize_and_restores_the_game_view() {
	os.setenv('SDL_VIDEODRIVER', 'dummy', true)
	mut e := Exporter{}
	e.open(1600, 1000, 'BIOS resize test')!
	defer {
		e.close()
	}
	boot := gamescript.BootManager{
		step: .console_text
	}
	assert e.boot_canvas(boot)! == gamescript.Vec2{1152, 720}
	C.SDL_SetWindowSize(e.window, 960, 720)
	e.read_frame_input(false)
	assert e.boot_canvas(boot)! == gamescript.Vec2{960, 720}
	C.SDL_SetWindowSize(e.window, 900, 1200)
	e.read_frame_input(false)
	assert e.boot_canvas(boot)! == gamescript.Vec2{720, 960}
	assert e.boot_canvas(gamescript.BootManager{ step: .break_before_big_logo })! == gamescript.Vec2{640, 480}
}

fn test_map_transition_snapshot_does_not_change_desktop_coordinates() {
	os.setenv('SDL_VIDEODRIVER', 'dummy', true)
	mut e := Exporter{}
	e.open(1280, 720, 'Map transition capture')!
	defer { e.close() }
	e.set_canvas(gamescript.Vec2{640, 360})!
	mut host := WmeBootHost{
		game_frame: GameTexture{C.SDL_CreateTexture(e.renderer, C.SDL_PIXELFORMAT_RGBA32,
			C.SDL_TEXTUREACCESS_TARGET, 640, 480), 640, 480}
	}
	defer {
		C.SDL_DestroyTexture(host.game_frame.texture)
		if host.transition_frame.texture != 0 { C.SDL_DestroyTexture(host.transition_frame.texture) }
	}
	assert host.game_frame.texture != 0
	assert C.SDL_SetRenderTarget(e.renderer, host.game_frame.texture) == 0
	e.set_canvas(game_canvas)!
	C.SDL_SetRenderDrawColor(e.renderer, 200, 0, 0, 255)
	C.SDL_RenderClear(e.renderer)
	assert C.SDL_SetRenderTarget(e.renderer, unsafe { nil }) == 0
	e.capture_map_transition(mut host)!
	assert host.transition_frame_valid
	assert e.logical_pointer(320, 200) or { panic('lost desktop mouse coordinates') } == gamescript.Vec2{160, 100}
	assert C.SDL_SetRenderTarget(e.renderer, host.game_frame.texture) == 0
	e.set_canvas(game_canvas)!
	C.SDL_SetRenderDrawColor(e.renderer, 0, 0, 200, 255)
	C.SDL_RenderClear(e.renderer)
	draw_game_texture(e.renderer, host.transition_frame, SdlRect{0, 0, 640, 480}, SdlRect{0, 0, 640, 480}, 128, C.SDL_BLENDMODE_BLEND, 255)
	mut pixel := []u8{len: 4}
	r := SdlRect{100, 100, 1, 1}
	assert C.SDL_RenderReadPixels(e.renderer, voidptr(&r), C.SDL_PIXELFORMAT_RGBA32, pixel.data, 4) == 0
	assert pixel[0] in [99, 100, 101]
	assert pixel[2] in [98, 99, 100]
	assert C.SDL_SetRenderTarget(e.renderer, unsafe { nil }) == 0
}
