module main

import encoding.binary

#pkgconfig libarchive
#include <archive.h>

fn C.archive_read_new() voidptr
fn C.archive_read_support_format_cab(archive voidptr) int
fn C.archive_read_open_memory(archive voidptr, buffer voidptr, size usize) int
fn C.archive_read_next_header(archive voidptr, entry &voidptr) int
fn C.archive_read_data(archive voidptr, buffer voidptr, size usize) isize
fn C.archive_read_free(archive voidptr) int

const lzx_frame_size = 32768
const xnb_max_payload = 256 * 1024 * 1024

// XNB uses the same LZX stream as a CAB folder with a 64 KiB window.
// Replace the XNB frame headers with CAB CFDATA headers and let libarchive
// keep the dictionary and bitstream state across frames.
fn xnb_lzx_cab(data []u8, output_size int) ![]u8 {
	if output_size <= 0 || output_size > xnb_max_payload {
		return error('xnb: invalid LZX output size')
	}
	// CFHEADER (36), CFFOLDER (8), CFFILE (16 + NUL-terminated name).
	mut cab := []u8{len: 68}
	copy(mut cab[..4], 'MSCF'.bytes())
	binary.little_endian_put_u32_at(mut cab, 44, 16) // offset of CFFILE
	cab[24] = 3 // CAB format version 1.3
	cab[25] = 1
	binary.little_endian_put_u16_at(mut cab, 1, 26) // one folder
	binary.little_endian_put_u16_at(mut cab, 1, 28) // one file
	binary.little_endian_put_u32_at(mut cab, u32(cab.len), 36) // first CFDATA
	binary.little_endian_put_u16_at(mut cab, 0x1003, 42) // LZX, window bits = 16
	binary.little_endian_put_u32_at(mut cab, u32(output_size), 44)
	copy(mut cab[60..67], 'xnb.bin'.bytes())

	mut pos := 0
	mut remaining := output_size
	mut frames := 0
	for remaining > 0 {
		if data.len - pos < 2 {
			return error('xnb: truncated LZX frame header')
		}
		mut unpacked := lzx_frame_size
		if data[pos] == 0xff {
			if data.len - pos < 5 {
				return error('xnb: truncated extended LZX frame header')
			}
			unpacked = int(binary.big_endian_u16_at(data, pos + 1))
			pos += 3
		}
		packed := int(binary.big_endian_u16_at(data, pos))
		pos += 2
		expected := if remaining < lzx_frame_size { remaining } else { lzx_frame_size }
		if unpacked != expected || packed <= 0 || packed > lzx_frame_size + 6144
			|| packed > data.len - pos {
			return error('xnb: invalid LZX frame sizes (${packed}/${unpacked})')
		}
		// A checksum of zero tells CAB no checksum was supplied.
		cab << [u8(0), 0, 0, 0, u8(packed), u8(packed >> 8), u8(unpacked), u8(unpacked >> 8)]
		cab << data[pos..pos + packed]
		pos += packed
		remaining -= unpacked
		frames++
	}
	tail := data[pos..]
	if tail.len != 0 && tail != [u8(0), 0] && tail != [u8(0xff), 0, 0, 0, 0] {
		return error('xnb: unexpected data after LZX frames')
	}
	binary.little_endian_put_u32_at(mut cab, u32(cab.len), 8)
	binary.little_endian_put_u16_at(mut cab, u16(frames), 40)
	return cab
}

fn decompress_xnb_lzx(data []u8, output_size int) ![]u8 {
	cab := xnb_lzx_cab(data, output_size)!
	mut output := []u8{len: output_size}
	archive := C.archive_read_new()
	if archive == unsafe { nil } {
		return error('xnb: could not allocate LZX decoder')
	}
	defer {
		C.archive_read_free(archive)
	}
	mut entry := voidptr(unsafe { nil })
	if C.archive_read_support_format_cab(archive) != C.ARCHIVE_OK
		|| C.archive_read_open_memory(archive, cab.data, usize(cab.len)) != C.ARCHIVE_OK
		|| C.archive_read_next_header(archive, &entry) != C.ARCHIVE_OK {
		return error('xnb: could not open LZX stream')
	}
	mut written := 0
	for written < output.len {
		n := C.archive_read_data(archive, unsafe { &output[written] }, usize(output.len - written))
		if n <= 0 {
			return error('xnb: LZX decompression failed after ${written} bytes')
		}
		written += int(n)
	}
	return output
}
