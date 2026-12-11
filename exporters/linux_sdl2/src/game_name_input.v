module main

import core
import core.gamescript
import math

// Original NameInputMenu.Draw; all text and cursor positions are in the
// 640x480 game target, while window borders use logical 320x240 coordinates.
fn (e Exporter) draw_name_input(s GameSession, mut assets GameAssets) ! {
	menu := s.dialog.name
	alpha := u8(menu.opacity)
	cursor_alpha := u8(f32(menu.opacity) * menu.cursor_alpha)
	paint := FontPaint{
		color: core.Color{255, 255, 255, alpha}
	}
	fonts := assets.fonts
	C.SDL_SetRenderDrawBlendMode(e.renderer, C.SDL_BLENDMODE_BLEND)
	C.SDL_SetRenderDrawColor(e.renderer, 24, 12, 30, u8(menu.opacity * 200 / 255))
	fill := SdlRect{4, 4, 632, 472}
	C.SDL_RenderFillRect(e.renderer, voidptr(&fill))
	e.draw_game_window_frame(gamescript.Rect{0, 0, 320, 64}, alpha, mut assets)!
	e.draw_game_window_frame(gamescript.Rect{0, 64, 320, 176}, alpha, mut assets)!
	chars := menu.value.runes()
	for i in 0 .. 16 {
		pos := gamescript.name_input_slot_position(i)
		if i == chars.len {
			e.draw_game_ui_asset('ui/name_select_letter_cursor', pos, cursor_alpha, mut assets)!
		}
		letter := if i < chars.len { chars[i].str() } else { '_' }
		fonts.draw_centered(e.renderer, letter, pos.x + 15, pos.y + 5, paint)
	}
	if menu.cursor.y < 5 {
		e.draw_game_ui_asset('ui/name_select_letter_cursor', menu.letter_position(menu.cursor),
			cursor_alpha, mut assets)!
	}
	for i, letter in menu.letters {
		pos := menu.letter_position(gamescript.Vec2{i % menu.width, i / menu.width})
		fonts.draw_centered(e.renderer, letter, pos.x + 15, pos.y + 5, paint)
	}
	if menu.cursor.y == 5 {
		e.draw_game_ui_asset('ui/name_select_bottom_cursor', menu.option_position(menu.cursor.x),
			cursor_alpha, mut assets)!
	}
	for i, key in [menu.switch_label(), 'name_input_ok'] {
		pos := menu.option_position(i)
		label := s.locale.twm_text(key)
		if i == 0 {
			fonts.draw_name_switch(e.renderer, label, pos.x + 40, pos.y + 5, paint)
		} else {
			fonts.draw_centered(e.renderer, label, pos.x + 40, pos.y + 5, paint)
		}
	}
	e.draw_name_input_instruction(s, paint, mut assets)!
}

// GetSingleLineTexture(Game, ..., 76) compresses long switch labels in X.
// Draw the same horizontal layout directly, without an extra render target.
fn (fonts GameFonts) draw_name_switch(renderer voidptr, text string, center int, y int, paint FontPaint) {
	width := fonts.measure(text, .game, 1)
	if width <= 72 {
		fonts.draw_centered(renderer, text, center, y, paint)
		return
	}
	xscale := f32(76) / f32(width + 4)
	mut pen := f32(center) - f32(width) * xscale / 2
	c := gamma_color(paint.color, fonts.gamma)
	for character in text.runes() {
		font, glyph := fonts.resolve(.game, character)
		if character !in [` `, `\u00a0`] && font.atlas.texture != 0 {
			src := glyph.source
			dst := SdlFloatRect{pen + f32(int(math.max(glyph.left, 0)) + glyph.crop_x) * xscale, f32(
				y + glyph.crop_y + fonts.paint_offset(font, paint, 1)), f32(src.w) * xscale, f32(src.h)}
			C.SDL_SetTextureBlendMode(font.atlas.texture, C.SDL_BLENDMODE_BLEND)
			C.SDL_SetTextureAlphaMod(font.atlas.texture, c.a)
			C.SDL_SetTextureColorMod(font.atlas.texture, c.r, c.g, c.b)
			C.SDL_RenderCopyF(renderer, font.atlas.texture, voidptr(&src), voidptr(&dst))
		}
		pen += f32(fonts.pixel_advance(font, glyph, character, .game, 1)) * xscale
	}
}

fn (e Exporter) draw_name_input_instruction(s GameSession, paint FontPaint, mut assets GameAssets) ! {
	text := s.locale.twm_text('name_input_delete_instruction')
	runs := input_glyph_runs(text)
	mut glyphs := map[string][]GameTexture{}
	mut width := 0
	for run in runs {
		if run.token {
			index := input_glyph_tokens.index(run.text)
			if run.text !in glyphs {
				mut textures := []GameTexture{}
				for path in input_glyph_binding_paths(s.controls_mapping,
					input_glyph_actions[index], s.logical.glyph_mode != .gamepad) {
					tex := assets.load(path)!
					if tex.w <= 0 || tex.h < tex.w {
						return error('invalid name input glyph: ${path}')
					}
					textures << tex
				}
				glyphs[run.text] = textures
			}
			for tex in glyphs[run.text] {
				width += tex.w * 2
			}
		} else {
			width += assets.fonts.measure(run.text, .game, 1)
		}
	}
	mut x := 320 - width / 2
	for run in runs {
		if run.token {
			for tex in glyphs[run.text] {
				draw_game_texture(e.renderer, tex, input_glyph_source(tex, s.world.frame_count), SdlRect{x, 396, tex.w * 2, tex.w * 2},
					paint.color.a, C.SDL_BLENDMODE_BLEND, 255)
				x += tex.w * 2
			}
		} else {
			assets.fonts.draw(e.renderer, run.text, x, 420, paint)
			x += assets.fonts.measure(run.text, .game, 1)
		}
	}
}
