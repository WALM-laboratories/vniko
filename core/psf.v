module core

// PsfFont is a parsed PC Screen Font (the real console-font format the
// kernel reads from the host font data — "glyphs в данных", plan 5.1).
// The parser is pure data: it takes the file bytes the exporter read
// through its own FS and returns the glyph bitmaps; no OS call inside
// core. PSF2 header (32 bytes) -> glyph bitmaps; only the ASCII range
// 32..126 is mapped (glyph index == codepoint for the 256-glyph 8-bit
// console fonts shipped on the system).
pub struct PsfFont {
pub:
	height int // glyph rows (16 for Cyr_a8x16)
	width  int // glyph cols (8)
}

pub struct PsfGlyph {
pub:
	rows []u8 // one byte per row; bit 7..0 = left..right pixel on
}

// psf2 magic: 0x864ab571 little-endian.
// psf2 magic stored little-endian in the file: bytes 72 B5 4A 86.
const psf2_magic = u32(0x864ab572)

pub fn parse_psf(data []u8) !PsfFont {
	if data.len < 32 {
		return error('psf: header too short')
	}
	magic := u32(data[0]) | (u32(data[1]) << 8) | (u32(data[2]) << 16) | (u32(data[3]) << 24)
	if magic != psf2_magic {
		return error('psf: bad magic')
	}
	glyphs := u32(data[16]) | (u32(data[17]) << 8) | (u32(data[18]) << 16) | (u32(data[19]) << 24)
	bpg := u32(data[20]) | (u32(data[21]) << 8) | (u32(data[22]) << 16) | (u32(data[23]) << 24)
	height := u32(data[24]) | (u32(data[25]) << 8) | (u32(data[26]) << 16) | (u32(data[27]) << 24)
	width := u32(data[28]) | (u32(data[29]) << 8) | (u32(data[30]) << 16) | (u32(data[31]) << 24)
	if glyphs < 128 || bpg < 1 || data.len < 32 + int(glyphs) * int(bpg) {
		return error('psf: glyph table truncated')
	}
	return PsfFont{
		height: int(height)
		width:  int(width)
	}
}

// glyph returns the bitmap rows for an ASCII codepoint (32..126). The
// bitmap lives in the raw file, so the returned rows are the real
// console-font pixels for that character — no invented glyph data.
pub fn (f PsfFont) glyph(data []u8, cp int) []u8 {
	mut rows := []u8{cap: f.height}
	if cp < 32 || cp > 126 || cp >= 256 {
		return rows
	}
	bpg := f.height
	off := 32 + cp * bpg
	if off + bpg > data.len {
		return rows
	}
	for i in 0 .. bpg {
		rows << data[off + i]
	}
	return rows
}

// glyph_pixel_on reports whether the glyph pixel at (col,row) is on.
pub fn (f PsfFont) glyph_pixel_on(rows []u8, col int, row int) bool {
	if row < 0 || row >= rows.len || col < 0 || col >= f.width {
		return false
	}
	return (rows[row] >> (7 - col)) & 1 != 0
}
