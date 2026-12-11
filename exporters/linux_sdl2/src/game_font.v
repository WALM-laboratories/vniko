module main

import core
import core.gamescript
import math
import os

enum FontRole {
	game
	small
	os
}

struct GameFont {
	name   string
	atlas  GameTexture
	glyphs map[rune]SpriteGlyph
}

struct GameFonts {
mut:
	gamma    int = 100
	catalog  map[string]GameFont
	game     string = 'terminus'
	small    string = 'terminus_doc'
	os_name  string = 'volter'
	os_scale int    = 2
}

fn (mut assets GameAssets) configure_fonts(locale gamescript.LanguageMetaData) ! {
	for name in [locale.font_game, locale.font_game_small, locale.font_os, 'noto_sans',
		'noto_sans_jp', 'noto_sans_small', 'noto_sans_jp_small'] {
		if name in assets.fonts.catalog {
			continue
		}
		decoded := load_xnb_sprite_font(os.join_path(assets.wd, 'game/content', name + '.xnb'))!
		texture := assets.upload(name, decoded.atlas)!
		assets.fonts.catalog[name] = GameFont{
			name:   name
			atlas:  texture
			glyphs: decoded.glyphs.clone()
		}
	}
	assets.language = locale.lang_code
	assets.fonts.game = locale.font_game
	assets.fonts.small = locale.font_game_small
	assets.fonts.os_name = locale.font_os
	assets.fonts.os_scale = locale.font_os_scale
}

const default_font_language = gamescript.LanguageMetaData{
	font_game:       'terminus'
	font_game_small: 'terminus_doc'
	font_os:         'volter'
	font_os_scale:   2
}

fn (fonts GameFonts) resolve(role FontRole, character rune) (GameFont, SpriteGlyph) {
	name := match role {
		.game { fonts.game }
		.small { fonts.small }
		.os { fonts.os_name }
	}

	primary := fonts.catalog[name] or { GameFont{} }
	if glyph := primary.glyphs[character] {
		return primary, glyph
	}
	suffix := if role == .small { '_small' } else { '' }
	backup := fonts.catalog['noto_sans${suffix}'] or { GameFont{} }
	if glyph := backup.glyphs[character] {
		return backup, glyph
	}
	japanese := fonts.catalog['noto_sans_jp${suffix}'] or { GameFont{} }
	return japanese, japanese.glyphs[character] or { japanese.glyphs[`?`] }
}

fn (font GameFont) advance(glyph SpriteGlyph, character rune) int {
	space, gap := font.spacing()
	if character in [` `, `\u00a0`] {
		return space + gap
	}
	return int(math.ceil(math.max(glyph.left, 0) + glyph.width + math.max(glyph.right, 0))) + gap
}

fn (font GameFont) spacing() (int, int) {
	match font.name {
		'terminus', 'noto_sans', 'noto_sans_jp' {
			return 10, 2
		}
		'terminus_doc', 'noto_sans_small', 'noto_sans_jp_small' {
			return 8, 1
		}
		'volter' {
			return 4, 1
		}
		'higashi_ome' {
			return 10, 3
		}
		else {
			if font.name.starts_with('wqy-microhei') { return 4, 2 }
			return 6, 1
		}
	}
}

fn (fonts GameFonts) glyph_width(character rune) int {
	font, glyph := fonts.resolve(.game, character)
	return font.advance(glyph, character)
}

fn (fonts GameFonts) line_width(text string, small_font bool, _glyphs bool) int {
	role := if small_font { FontRole.small } else { .game }
	mut total := 0
	for part in text_color_runs(text) {
		total += fonts.measure(part.text, role, 1)
	}
	return total
}

fn (fonts GameFonts) measure(text string, role FontRole, scale int) int {
	mut width := 0
	for character in text.runes() {
		font, glyph := fonts.resolve(role, character)
		width += fonts.pixel_advance(font, glyph, character, role, scale)
	}
	return width
}

// WME rounds each half-width fallback glyph up before advancing the pen.
fn (fonts GameFonts) pixel_advance(font GameFont, glyph SpriteGlyph, character rune, role FontRole, scale int) int {
	advance := font.advance(glyph, character)
	actual := fonts.glyph_scale(font, role, scale)
	if role == .os && scale == 2 && fonts.os_scale == 2 && actual == 1 {
		return (advance + 1) / 2 * 2
	}
	return advance * actual
}

fn (fonts GameFonts) glyph_scale(font GameFont, role FontRole, scale int) int {
	if role == .os && scale == 2
		&& (fonts.os_scale == 1 || font.name in ['noto_sans', 'noto_sans_jp']) {
		return 1
	}
	return scale
}

fn (font GameFont) vertical_offset(role FontRole, scale int) int {
	return match role {
		.game {
			if font.name in ['noto_sans', 'noto_sans_jp'] {
				-2 * scale
			} else {
				0
			}
		}
		.small {
			match font.name {
				'higashi_ome_doc' {
					-2 * scale
				}
				'noto_sans_small', 'noto_sans_jp_small' {
					scale
				}
				else {
					if font.name.starts_with('wqy-microhei_doc') {
						-scale
					} else {
						0
					}
				}
			}
		}
		.os {
			match font.name {
				'noto_sans', 'noto_sans_jp' { 7 }
				'supertext' { 0 }
				'volter' { 5 * scale }
				else { 8 * scale }
			}
		}
	}
}

struct FontPaint {
	role    FontRole
	scale   int        = 1
	color   core.Color = core.white
	density int        = 1 // source-resolution pixels per logical coordinate
	raw_os  bool // original direct TextBlit, not GetSingleLineTexture
}

fn (fonts GameFonts) paint_offset(font GameFont, paint FontPaint, scale int) int {
	mut offset := font.vertical_offset(paint.role, scale)
	if paint.role == .os && fonts.os_scale == 1 && font.name in ['noto_sans', 'noto_sans_jp'] {
		offset = 8 * scale
	}
	// GetSingleLineTexture(OS): text is drawn at y=-4 in the 2x target.
	if paint.role == .os && paint.density == 2 && !paint.raw_os { offset -= 8 }
	return offset
}

// TextSize(OS) rounds per character; do not round the total width.
fn (fonts GameFonts) os_logical_width(text string) int {
	mut width := 0
	for r in text.runes() {
		font, glyph := fonts.resolve(.os, r)
		advance := font.advance(glyph, r)
		width += if fonts.os_scale == 1 || font.name in ['noto_sans', 'noto_sans_jp'] {
			(advance + 1) / 2
		} else {
			advance
		}
	}
	return width
}

fn (fonts GameFonts) draw(renderer voidptr, text string, x int, y int, paint FontPaint) {
	mut pen := x * paint.density
	for character in text.runes() {
		font, glyph := fonts.resolve(paint.role, character)
		scale := fonts.glyph_scale(font, paint.role, paint.scale)
		if character !in [` `, `\u00a0`] && font.atlas.texture != 0 {
			src := glyph.source
			dst := SdlRect{pen + (int(math.max(glyph.left, 0)) + glyph.crop_x) * scale,
				y * paint.density + glyph.crop_y * scale + fonts.paint_offset(font, paint, scale), src.w * scale, src.h * scale}
			c := gamma_color(paint.color, fonts.gamma)
			C.SDL_SetTextureBlendMode(font.atlas.texture, C.SDL_BLENDMODE_BLEND)
			C.SDL_SetTextureAlphaMod(font.atlas.texture, c.a)
			C.SDL_SetTextureColorMod(font.atlas.texture, c.r, c.g, c.b)
			if paint.density == 1 {
				C.SDL_RenderCopy(renderer, font.atlas.texture, voidptr(&src), voidptr(&dst))
			} else {
				d := f32(paint.density)
				area := SdlFloatRect{f32(dst.x) / d, f32(dst.y) / d, f32(dst.w) / d, f32(dst.h) / d}
				C.SDL_RenderCopyF(renderer, font.atlas.texture, voidptr(&src), voidptr(&area))
			}
		}
		pen += fonts.pixel_advance(font, glyph, character, paint.role, paint.scale)
	}
}

fn (fonts GameFonts) draw_centered(renderer voidptr, text string, center int, y int, paint FontPaint) {
	fonts.draw(renderer, text, center - (if paint.role == .os && paint.density == 2 {
		fonts.os_logical_width(text) / 2
	} else {
		fonts.measure(text, paint.role, paint.scale) / (2 * paint.density)
	}), y, paint)
}

struct TextColorRun {
	text string
	code int = -1
}

fn text_color_runs(text string) []TextColorRun {
	mut out := []TextColorRun{}
	mut start := 0
	mut code := -1
	for i := 0; i + 4 < text.len; i++ {
		if text[i..i + 3] != '\\c[' || text[i + 4] != `]` || text[i + 3] < `0` || text[i + 3] > `9` {
			continue
		}
		if i > start {
			out << TextColorRun{text[start..i], code}
		}
		code = int(text[i + 3] - `0`)
		start = i + 5
		i += 4
	}
	if start < text.len {
		out << TextColorRun{text[start..], code}
	}
	return out
}
