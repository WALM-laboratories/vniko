module main

import os
import encoding.binary

// XnbTexture is the level-0 payload of an XNB Texture2D. The original
// SurfaceFormat.Color assets store RGBA8 and use straight-alpha blending.
pub struct XnbTexture {
pub:
	w      int
	h      int
	format int
	mip    int
	pixels []u8
}

// rd7 decodes one XNB 7-bit encoded integer at pos; returns (value, new_pos).
fn rd7(data []u8, pos int) !(int, int) {
	mut p := pos
	mut v := u32(0)
	for shift := 0; shift < 35 && p < data.len; shift += 7 {
		b := data[p]
		p++
		if shift == 28 && b > 7 {
			break
		}
		v |= u32(b & 0x7f) << shift
		if b & 0x80 == 0 {
			return int(v), p
		}
	}
	return error('xnb: invalid 7-bit integer')
}

// scan_attr is the tiny Tiled-attribute scanner (main's private copy;
// core.attr is module-private in core, not importable here).
fn scan_attr(raw string, name string) string {
	key := name + '="'
	pos := raw.index(key) or { return '' }
	after := raw[pos + key.len..]
	end := after.index('"') or { return '' }
	return after[..end]
}

// base_no_ext strips the final extension from the last path segment (hand
// rolled: V 0.5.2 string has no reliable rsplit/last_index_of here).
fn base_no_ext(p string) string {
	last := p.split('/').last()
	mut dot := -1
	for i in 0 .. last.len {
		if last[i] == `.` {
			dot = i
		}
	}
	if dot >= 0 {
		return last[..dot]
	}
	return last
}

// sheet_xnb_path maps a .tsx file to the concrete .xnb the exporter can
// load: tsx <image source="../../Content/<cat>/<name>.png"> ->
// <content_dir>/<cat(lowercase)>/<name>.xnb (repo ships lowercase
// content/, e.g. game/content/autotiles/start_interior2.xnb).
fn sheet_xnb_path(content_dir string, tsx_abs string) string {
	t := os.read_file(tsx_abs) or { return '' }
	src := scan_attr(t, 'source')
	if src.len == 0 {
		return ''
	}
	prefix := '../../Content/'
	cat_raw := if src.starts_with(prefix) { src[prefix.len..].split('/')[0] } else { 'tilesets' }
	cat := cat_raw.to_lower()
	bn := base_no_ext(src)
	return content_dir + '/' + cat + '/' + bn + '.xnb'
}

pub fn decode_xnb(data []u8) !XnbTexture {
	mut reader := new_xnb_reader(xnb_payload(data)!)!
	reader.expect('Texture2DReader')!
	return reader.texture()
}

fn xnb_payload(data []u8) ![]u8 {
	if data.len < 10 || data[0..3] != [u8(0x58), 0x4e, 0x42] {
		return error('xnb: bad magic')
	}
	if binary.little_endian_u32_at(data, 6) != u32(data.len) {
		return error('xnb: header size does not match file')
	}
	flags := data[5]
	if flags & 0x40 != 0 {
		return error('xnb: LZ4 compression is not supported')
	}
	if flags & 0x80 != 0 {
		if data.len < 14 {
			return error('xnb: truncated LZX header')
		}
		return decompress_xnb_lzx(data[14..], int(binary.little_endian_u32_at(data, 10)))
	}
	return data[10..]
}

struct XnbReader {
	data  []u8
	types []string
mut:
	pos int
}

fn new_xnb_reader(data []u8) !XnbReader {
	count, start := rd7(data, 0)!
	mut pos := start
	mut readers := []string{}
	for _ in 0 .. count {
		length, name_pos := rd7(data, pos)!
		if data.len - name_pos < 4 || length > data.len - name_pos - 4 {
			return error('xnb: bad reader table')
		}
		name_end := name_pos + length
		readers << data[name_pos..name_end].bytestr()
		pos = name_end + 4 // u32 reader version
	}
	shared_count, object_pos := rd7(data, pos)!
	if shared_count != 0 {
		return error('xnb: shared resources not supported')
	}
	return XnbReader{
		data:  data
		types: readers
		pos:   object_pos
	}
}

fn (mut reader XnbReader) expect(type_prefix string) ! {
	index, pos := rd7(reader.data, reader.pos)!
	expected := 'Microsoft.Xna.Framework.Content.' + type_prefix
	actual := if index >= 1 && index <= reader.types.len { reader.types[index - 1] } else { '' }
	if actual != expected && !actual.starts_with(expected + ',') {
		return error('xnb: expected ${type_prefix} at byte ${reader.pos}')
	}
	reader.pos = pos
}

fn (mut reader XnbReader) take(size int) ![]u8 {
	if size < 0 || size > reader.data.len - reader.pos {
		return error('xnb: truncated object at byte ${reader.pos}')
	}
	start := reader.pos
	reader.pos += size
	return reader.data[start..reader.pos]
}

fn (mut reader XnbReader) texture() !XnbTexture {
	data := reader.take(16)!
	hdr := 0
	fmt_code := binary.little_endian_u32_at(data, hdr)
	w_val := int(binary.little_endian_u32_at(data, hdr + 4))
	h_val := int(binary.little_endian_u32_at(data, hdr + 8))
	mip_count := int(binary.little_endian_u32_at(data, hdr + 12))
	if fmt_code != 0 || w_val <= 0 || h_val <= 0 || w_val > 8192 || h_val > 8192 || mip_count <= 0 {
		return error('xnb: unsupported surface format=${fmt_code} w=${w_val} h=${h_val} mip=${mip_count}')
	}
	level0 := w_val * h_val * 4
	mut pixels := []u8{}
	for mip in 0 .. mip_count {
		size := binary.little_endian_u32(reader.take(4)!)
		if mip == 0 && size != u32(level0) {
			return error('xnb: invalid level-0 payload size')
		}
		level := reader.take(int(size))!
		if mip == 0 {
			pixels = level.clone()
		}
	}
	return XnbTexture{
		w:      w_val
		h:      h_val
		format: int(fmt_code)
		mip:    mip_count
		pixels: pixels
	}
}

// load_xnb_file reads an .xnb from disk and decodes its level-0 payload.
pub fn load_xnb_file(path string) !XnbTexture {
	b := os.read_bytes(path) or { return error('xnb read ${path}: ${err}') }
	return decode_xnb(b)
}

// Sheet is one decoded tileset sheet: texture + tiles-per-row for atlas
// sub-rect math (tiles are 16px, sheets are 128px => across=8).
// SheetAtlas is the pure (no SDL) part of a decoded sheet: pixels in
// RGBA8 (same layout SDL_UpdateTexture consumes) + geometry. The headless
// composer converts the atlas pixels to BGRA for the BMP writer.
pub struct Sheet {
pub:
	tex    voidptr
	px     []u8
	w      int
	h      int
	across int
}
