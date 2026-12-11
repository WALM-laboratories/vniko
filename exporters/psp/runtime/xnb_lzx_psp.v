module main

// Every shipped XNB in the original game data is uncompressed, so the
// PSP build does not need libarchive. A compressed file fails clearly.
fn decompress_xnb_lzx(_ []u8, _ int) ![]u8 {
	return error('xnb: compressed XNB is unavailable in the PSP build')
}
