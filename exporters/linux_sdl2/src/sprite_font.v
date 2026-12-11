module main

import encoding.binary
import encoding.utf8.validate
import math
import os

struct SpriteGlyph {
	source SdlRect
	crop_x int
	crop_y int
	left   f32
	width  f32
	right  f32
}

struct XnbSpriteFont {
	atlas  XnbTexture
	glyphs map[rune]SpriteGlyph
}

fn load_xnb_sprite_font(path string) !XnbSpriteFont {
	data := os.read_bytes(path)!
	return decode_xnb_sprite_font(data) or { return error('${path}: ${err}') }
}

fn (mut reader XnbReader) font_count(kind string, stride int) !int {
	reader.expect('ListReader`1[[${kind}')!
	count := int(binary.little_endian_u32(reader.take(4)!))
	if count < 1 || count > 65536 || count > (reader.data.len - reader.pos) / stride {
		return error('xnb: invalid ${kind} list count ${count}')
	}
	return count
}

fn (mut reader XnbReader) font_rects() ![]SdlRect {
	count := reader.font_count('Microsoft.Xna.Framework.Rectangle', 16)!
	mut rects := []SdlRect{cap: count}
	for _ in 0 .. count {
		row := reader.take(16)!
		rects << SdlRect{int(binary.little_endian_u32_at(row, 0)), int(binary.little_endian_u32_at(row, 4)), int(binary.little_endian_u32_at(row, 8)), int(binary.little_endian_u32_at(row, 12))}
	}
	return rects
}

fn (mut reader XnbReader) font_character() !rune {
	if reader.pos >= reader.data.len {
		return error('xnb: missing font character')
	}
	size := utf8_char_len(reader.data[reader.pos])
	s := reader.take(size)!.bytestr()
	if size > 3 || !validate.utf8_string(s) {
		return error('xnb: invalid SpriteFont character')
	}
	return s.runes()[0]
}

fn decode_xnb_sprite_font(data []u8) !XnbSpriteFont {
	mut reader := new_xnb_reader(xnb_payload(data)!)!
	reader.expect('SpriteFontReader')!
	reader.expect('Texture2DReader')!
	atlas := reader.texture()!
	bounds := reader.font_rects()!
	crops := reader.font_rects()!
	count := reader.font_count('System.Char', 1)!
	mut characters := []rune{cap: count}
	for _ in 0 .. count {
		characters << reader.font_character()!
	}
	line_spacing := int(binary.little_endian_u32(reader.take(4)!))
	reader.take(4)! // Inter-character spacing; WME renders one character per DrawString.
	kerning_count := reader.font_count('Microsoft.Xna.Framework.Vector3', 12)!
	if count != bounds.len || count != crops.len || count != kerning_count || line_spacing <= 0 {
		return error('xnb: invalid SpriteFont metrics')
	}
	mut glyphs := map[rune]SpriteGlyph{}
	for i, character in characters {
		source := bounds[i]
		if source.x < 0 || source.y < 0 || source.w <= 0 || source.h <= 0
			|| i64(source.x) + source.w > atlas.w || i64(source.y) + source.h > atlas.h {
			return error('xnb: SpriteFont glyph outside atlas')
		}
		kerning := reader.take(12)!
		glyphs[character] = SpriteGlyph{
			source: source
			crop_x: crops[i].x
			crop_y: crops[i].y
			left:   math.f32_from_bits(binary.little_endian_u32_at(kerning, 0))
			width:  math.f32_from_bits(binary.little_endian_u32_at(kerning, 4))
			right:  math.f32_from_bits(binary.little_endian_u32_at(kerning, 8))
		}
	}
	if reader.take(1)![0] != 0 {
		reader.font_character()!
	}
	return XnbSpriteFont{
		atlas:  atlas
		glyphs: glyphs
	}
}
