module main

import os
import encoding.binary
import encoding.hex

// LZX type-3 blocks are stored verbatim, but still require LZX framing,
// bit alignment, and the three repeat-offset words.
fn lzx_fixture(xnb []u8) []u8 {
	payload := xnb[10..]
	mut framed := []u8{}
	for offset := 0; offset < payload.len; offset += 32768 {
		length := if payload.len - offset > 32768 { 32768 } else { payload.len - offset }
		bits := if offset == 0 {
			u32(3) << 28 | u32(length) << 4
		} else {
			u32(3) << 29 | u32(length) << 5
		}
		packed_size := length + 16 + length % 2
		if length != 32768 {
			framed << [u8(0xff), u8(length >> 8), u8(length)]
		}
		framed << [u8(packed_size >> 8), u8(packed_size)]
		framed << [u8(bits >> 16), u8(bits >> 24), u8(bits), u8(bits >> 8)]
		framed << [u8(1), 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0]
		framed << payload[offset..offset + length]
		if length % 2 != 0 {
			framed << u8(0)
		}
	}
	mut data := xnb[..6].clone()
	data[5] |= 0x80
	data << []u8{len: 8}
	binary.little_endian_put_u32(mut data[6..10], u32(14 + framed.len))
	binary.little_endian_put_u32(mut data[10..14], u32(payload.len))
	data << framed
	return data
}

fn test_decode_lzx_texture_across_frames() {
	raw := os.read_bytes('game/content/tilesets/factory in.xnb')!
	expected := decode_xnb(raw)!
	framed := lzx_fixture(raw)
	actual := decode_xnb(framed)!
	assert actual.w == 128
	assert actual.h == 928
	assert actual.pixels == expected.pixels
	mut truncated := framed[..framed.len - 1].clone()
	binary.little_endian_put_u32_at(mut truncated, u32(truncated.len), 6)
	if _ := decode_xnb(truncated) {
		assert false, 'truncated LZX texture was accepted'
	}
}

fn test_decode_huffman_lzx_block() {
	// One literal A, then 127 length-eight matches at distance one.
	framed :=
		hex.decode('ff03f900420010923f00000000000002000f223ff5ffff40e200000000000044001341fffffeff00480000000000008808ff3fffffffcbffffffffffffffffffffffffffff00f8')!
	output := decompress_xnb_lzx(framed, 1017)!
	assert output == []u8{len: 1017, init: `A`}
}
