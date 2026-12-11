module main

import core
import core.gamescript
import os

fn test_original_language_fonts_draw_cyrillic_and_supply_dialog_widths() {
	wd := os.dir(os.dir(os.dir(@DIR)))
	os.setenv('SDL_VIDEODRIVER', 'dummy', true)
	mut e := Exporter{}
	e.open(80, 48, 'Font test')!
	defer {
		e.close()
	}
	mut assets := GameAssets{
		wd:       wd
		renderer: e.renderer
	}
	defer {
		assets.close()
	}
	languages := read_game_data[gamescript.LanguageMetaDatas](wd,
		gamescript.language_meta_datas_path)!
	for language in languages.languages {
		assets.configure_fonts(language)!
	}
	assert assets.fonts.catalog.len == 15
	russian := languages.languages.filter(it.lang_code == 'ru')[0]
	assets.configure_fonts(russian)!
	assert assets.fonts.os_name == 'terminus'
	assert assets.fonts.os_scale == 1
	assert assets.fonts.glyph_width(`Я`) == 10
	assert assets.fonts.glyph_width(`i`) == 6
	assert assets.fonts.measure('Яi', .game, 2) == 32

	e.clear(core.black)
	assets.fonts.draw(e.renderer, 'Я', 2, 3, FontPaint{ color: core.Color{63, 180, 240, 255} })
	rect := SdlRect{2, 7, 8, 13}
	mut pixels := []u8{len: rect.w * rect.h * 4}
	assert C.SDL_RenderReadPixels(e.renderer, voidptr(&rect), C.SDL_PIXELFORMAT_RGBA32,
		pixels.data, rect.w * 4) == 0
	mut visible := 0
	atlas := load_xnb_sprite_font(os.join_path(wd, 'game/content/terminus.xnb'))!
	glyph := atlas.glyphs[`Я`]
	for y in 0 .. rect.h {
		for x in 0 .. rect.w {
			source := ((glyph.source.y + y) * atlas.atlas.w + glyph.source.x + x) * 4
			i := (y * rect.w + x) * 4
			if atlas.atlas.pixels[source + 3] == 255 {
				assert pixels[i..i + 4] == [u8(63), 180, 240, 255]
				visible++
			} else {
				assert pixels[i..i + 3] == [u8(0), 0, 0]
			}
		}
	}
	assert visible > 0
	assets.configure_fonts(default_font_language)!
	font, _ := assets.fonts.resolve(.os, `Я`)
	assert font.name == 'noto_sans'
}

fn test_window_resize_scales_glyph_and_keeps_aspect_ratio() {
	wd := os.dir(os.dir(os.dir(@DIR)))
	os.setenv('SDL_VIDEODRIVER', 'dummy', true)
	mut e := Exporter{}
	e.open(640, 480, 'Resize test')!
	defer {
		e.close()
	}
	mut assets := GameAssets{
		wd:       wd
		renderer: e.renderer
	}
	defer {
		assets.close()
	}
	assets.configure_fonts(default_font_language)!

	e.clear(core.black)
	assets.fonts.draw(e.renderer, 'Я', 2, 3, FontPaint{})
	rect := SdlRect{2, 7, 8, 13}
	mut original := []u8{len: rect.w * rect.h * 4}
	assert C.SDL_RenderReadPixels(e.renderer, voidptr(&rect), C.SDL_PIXELFORMAT_RGBA32,
		original.data, rect.w * 4) == 0
	assert original.filter(it > 0).len > rect.w * rect.h

	// A wider window fits a 2x canvas with a 160-pixel margin on each side.
	C.SDL_SetWindowSize(e.window, 1600, 960)
	e.read_frame_input(false)
	assert (e.logical_pointer(244, 52) or { panic('missing pointer') }) == gamescript.Vec2{42, 26}
	assert e.logical_pointer(159, 52) == none
	assert e.logical_pointer(1440, 52) == none
	e.clear(core.black)
	assets.fonts.draw(e.renderer, 'Я', 2, 3, FontPaint{})
	resized := SdlRect{164, 14, 16, 26}
	mut pixels := []u8{len: resized.w * resized.h * 4}
	assert C.SDL_RenderReadPixels(e.renderer, voidptr(&resized), C.SDL_PIXELFORMAT_RGBA32,
		pixels.data, resized.w * 4) == 0
	for y in 0 .. resized.h {
		for x in 0 .. resized.w {
			a := (y * resized.w + x) * 4
			b := (y / 2 * rect.w + x / 2) * 4
			assert pixels[a..a + 4] == original[b..b + 4]
		}
	}
}
