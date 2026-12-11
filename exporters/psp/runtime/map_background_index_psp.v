module main

import core.gamescript
import encoding.binary
import os

const psp_ground_side = 32 // cells per independently streamed 512x512 block

struct PspGroundBlock {
	area   gamescript.Rect // nonempty texture bounds in world tiles
	offset int
	live   []u16 // local row-major cells drawn from the original ground layers
}

struct PspGroundIndex {
	path    string
	columns int
	blocks  []PspGroundBlock
}

fn psp_ground_word(data []u8, i int) int {
	return int(data[i]) + int(data[i + 1]) * 256
}

fn psp_ground_index(path string, size gamescript.Vec2) !PspGroundIndex {
	if size.x <= 0 || size.y <= 0 || size.x > 1024 || size.y > 1024 {
		return error('unsupported ground map size')
	}
	mut file := os.open(path)!
	defer { file.close() }
	mut header := []u8{len: 12}
	if file.read(mut header)! != header.len || header[..4].bytestr() != 'PBG1'
		|| psp_ground_word(header, 4) != size.x || psp_ground_word(header, 6) != size.y {
		return error('invalid ground map header')
	}
	cols := (size.x + psp_ground_side - 1) / psp_ground_side
	rows := (size.y + psp_ground_side - 1) / psp_ground_side
	count := binary.little_endian_u32_at(header, 8)
	if count > u32(size.x * size.y) { return error('invalid ground cell count') }
	table_size := cols * rows * 14
	mut index := []u8{len: table_size + int(count) * 2}
	if file.read(mut index)! != index.len { return error('truncated ground map index') }
	mut cursor := table_size
	mut offset := 12 + index.len
	mut blocks := []PspGroundBlock{cap: rows * cols}
	for i in 0 .. rows * cols {
		p := i * 14
		left, top := (i % cols) * psp_ground_side, (i / cols) * psp_ground_side
		area := gamescript.Rect{psp_ground_word(index, p), psp_ground_word(index, p + 2),
			psp_ground_word(index, p + 4), psp_ground_word(index, p + 6)}
		page := int(binary.little_endian_u32_at(index, p + 8))
		if page != 0 {
			if page != offset || area.w == 0 || area.h == 0 || area.x < left || area.y < top
				|| area.x + area.w > left + psp_ground_side || area.y + area.h > top + psp_ground_side
				|| area.x + area.w > size.x || area.y + area.h > size.y {
				return error('invalid ground page')
			}
			offset += 1032 + area.w * area.h * 256 // PT8S header, RGBA palette, native indices
		} else if area != gamescript.Rect{} { return error('missing ground page') }
		n := psp_ground_word(index, p + 12)
		if n > psp_ground_side * psp_ground_side || cursor + n * 2 > index.len {
			return error('truncated live cell list')
		}
		mut live := []u16{cap: n}
		for _ in 0 .. n {
			cell := psp_ground_word(index, cursor)
			if cell >= psp_ground_side * psp_ground_side || left + cell % psp_ground_side >= size.x
				|| top + cell / psp_ground_side >= size.y || (live.len > 0 && cell <= live.last()) {
				return error('invalid live ground cell')
			}
			live << u16(cell)
			cursor += 2
		}
		blocks << PspGroundBlock{area, page, live}
	}
	if cursor != index.len || u64(offset) != os.file_size(path) { return error('invalid ground pack length') }
	return PspGroundIndex{path, cols, blocks}
}
