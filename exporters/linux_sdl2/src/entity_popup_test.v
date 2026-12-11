module main

import core.gamescript
import core
import os

fn test_start_computer_draws_entity_reply_on_original_popup() {
	wd := os.dir(os.dir(os.dir(@DIR)))
	os.setenv('SDL_VIDEODRIVER', 'dummy', true)
	mut e := Exporter{}
	e.open(640, 480, 'Entity popup test')!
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
	host.assets.configure_fonts(default_font_language)!
	mut s := GameSession{}
	open_start_pc_text(mut s, 89, mut host)!
	assert s.dialog.special.lines == ['You found me.']
	assert s.dialog.special.alpha == 0
	s.tick_dialog(mut host)!
	assert s.dialog.special.alpha == 0.5
	s.tick_dialog(mut host)!
	assert s.dialog.special.alpha == 1
	e.set_canvas(game_canvas)!
	base := core.Color{60, 100, 140, 255}
	e.clear(base)
	e.draw_game_dialog(s, mut host.assets)!

	popup := load_xnb_file(os.join_path(wd, 'game/content/pictures/cg_desktop_messagebox.xnb'))!
	bg := (240 / 2 * popup.w + 320 / 2) * 4
	assert popup.pixels[bg + 3] == 255
	assert entity_popup_pixel(e, 320, 240) == popup.pixels[bg..bg + 4]
	assert entity_popup_pixel(e, 0, 0) == [u8(60), 100, 140, 255]

	mut bounds := SdlRect{240, 228, 160, 24}
	mut text_pixels := []u8{len: bounds.w * bounds.h * 4}
	assert C.SDL_RenderReadPixels(e.renderer, voidptr(&bounds), C.SDL_PIXELFORMAT_RGBA32,
		text_pixels.data, bounds.w * 4) == 0
	mut black_text_pixels := 0
	for y in 0 .. bounds.h {
		for x in 0 .. bounds.w {
			src := ((bounds.y + y) / 2 * popup.w + (bounds.x + x) / 2) * 4
			dst := (y * bounds.w + x) * 4
			if popup.pixels[src + 3] == 255 && popup.pixels[src] > 128
				&& text_pixels[dst..dst + 4] == [u8(0), 0, 0, 255] {
				black_text_pixels++
			}
		}
	}
	assert black_text_pixels > 0
}

fn test_start_computer_draws_entity_narration_with_original_dimming() {
	wd := os.dir(os.dir(os.dir(@DIR)))
	os.setenv('SDL_VIDEODRIVER', 'dummy', true)
	mut e := Exporter{}
	e.open(640, 480, 'Entity narration test')!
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
	host.assets.configure_fonts(default_font_language)!
	mut s := GameSession{}
	open_start_pc_text(mut s, 137, mut host)!
	assert s.dialog.special.lines == ['[Niko hears the sound of a door unlocking.]']
	for _ in 0 .. 13 {
		s.tick_dialog(mut host)!
	}
	assert s.dialog.special.alpha == 1
	e.set_canvas(game_canvas)!
	e.clear(core.white)
	e.draw_game_dialog(s, mut host.assets)!
	assert entity_popup_pixel(e, 0, 0) == [u8(127), 127, 127, 255]
}

fn open_start_pc_text(mut s GameSession, index int, mut host WmeBootHost) ! {
	events := read_game_data[gamescript.MapEvents](host.wd, 'maps/events_map2.json')!
	pc := events.events.filter(it.id == 8)[0]
	mut runner := gamescript.new_event_runner(pc.pages[0].list, pc.id, 0, pc.id)
	assert runner.data.commands[index].code == 101
	runner.data.command_index = index
	s.run_main(mut runner, false, gamescript.EventInput{}, mut host)!
	assert s.dialog.kind == 'special'
}

fn entity_popup_pixel(e Exporter, x int, y int) []u8 {
	rect := SdlRect{x, y, 1, 1}
	mut pixel := []u8{len: 4}
	assert C.SDL_RenderReadPixels(e.renderer, voidptr(&rect), C.SDL_PIXELFORMAT_RGBA32, pixel.data,
		4) == 0
	return pixel
}

fn test_start_computer_opens_localized_entity_popup_and_waits() {
	wd := os.dir(os.dir(os.dir(@DIR)))
	mut s := GameSession{}
	s.init_desktop(wd, os.join_path(os.temp_dir(), 'oneshot-entity-popup-${os.getpid()}'))!
	id := s.open_oneshot()!
	s.saves.player_name = 'Player'
	metadata := read_game_data[gamescript.LanguageMetaDatas](wd, 'loc/language_metadata.json')!
	s.locale.load_metadata(metadata)
	s.locale.set_language('ru')!
	catalog := s.locale.map_file(2)
	s.locale.load_catalog(catalog, os.read_file(os.join_path(wd, 'game/gamedata', catalog.path))!)!
	mut host := WmeBootHost{
		wd:       wd
		headless: true
		assets:   GameAssets{
			wd: wd
		}
	}
	host.assets.configure_fonts(s.locale.current)!
	defer {
		host.assets.close()
	}
	events := read_game_data[gamescript.MapEvents](wd, 'maps/events_map2.json')!
	pc := events.events.filter(it.id == 8)[0]
	mut runner := gamescript.new_event_runner(pc.pages[0].list, pc.id, 0, pc.id)
	assert runner.data.commands[122].code == 355
	assert runner.data.commands[123].code == 655
	runner.data.command_index = 122
	s.run_main(mut runner, false, gamescript.EventInput{}, mut host)!
	assert s.dialog.kind == 'modal'
	assert s.dialog.modal.kind == .info
	assert s.dialog.modal.lines.join(' ') == 'У тебя только одна попытка, Player.'
	assert s.windows.focused_id() == id
	assert s.oneshot.window.modal_open

	s.tick_game(FrameInput{}, mut host)!
	waiting := s.main_runner or { panic('the event ended before the popup was acknowledged') }
	assert waiting.data.command_index == 124
	assert s.dialog.kind == 'modal'

	button := twm_modal_button(s.dialog.modal, 0).xy() + gamescript.Vec2{28, 8}
	s.tick_desktop(FrameInput{
		pointer: gamescript.PointerInput{
			position: button
			clicked:  true
			held:     true
		}
	}, mut host)!
	s.tick_desktop(FrameInput{
		pointer: gamescript.PointerInput{
			position: button
		}
	}, mut host)!
	s.tick_game(FrameInput{}, mut host)!
	assert s.dialog.kind == ''
	assert s.oneshot.window.last_modal_response == .ok
	resumed := s.main_runner or { panic('the event did not resume after OK') }
	assert resumed.data.command_index == 125
}
