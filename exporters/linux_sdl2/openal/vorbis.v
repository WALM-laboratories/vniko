module openal

#pkgconfig sndfile
#include <sndfile.h>

@[typedef]
struct C.SF_INFO {
mut:
	frames     i64
	samplerate int
	channels   int
	format     int
}

fn C.sf_open(path &char, mode int, info &C.SF_INFO) voidptr
fn C.sf_close(file voidptr) int
fn C.sf_readf_short(file voidptr, samples &i16, frames i64) i64
fn C.sf_readf_float(file voidptr, samples &f32, frames i64) i64
fn C.sf_error(file voidptr) int
fn C.sf_command(file voidptr, command int, data voidptr, data_size int) int

struct AudioPcm {
	samples     []i16
	vorbis      []f32
	sample_rate int
	channels    int
}

fn decode_vorbis(path string) !AudioPcm {
	return decode_pcm(path, C.SF_FORMAT_OGG, C.SF_FORMAT_VORBIS)
}

fn decode_pcm(path string, container int, subtype int) !AudioPcm {
	mut info := C.SF_INFO{}
	file := C.sf_open(&char(path.str), C.SFM_READ, &info)
	if file == unsafe { nil } {
		return error('Could not open audio file: ${path}')
	}
	defer {
		C.sf_close(file)
	}
	sample_format := info.format & C.SF_FORMAT_SUBMASK
	if info.format & C.SF_FORMAT_TYPEMASK != container || (subtype != 0 && sample_format != subtype) {
		return error('Unexpected audio format: ${path}')
	}
	if info.channels !in [1, 2] || info.samplerate <= 0 || info.frames <= 0
		|| info.frames > (256 * 1024 * 1024) / ((if sample_format == C.SF_FORMAT_VORBIS { 4 } else { 2 }) * info.channels) {
		return error('Unsupported PCM layout or size: ${path}')
	}
	if sample_format == C.SF_FORMAT_VORBIS {
		samples := []f32{len: int(info.frames) * info.channels}
		if C.sf_readf_float(file, &f32(samples.data), info.frames) != info.frames
			|| C.sf_error(file) != C.SF_ERR_NO_ERROR {
			return error('Could not decode all audio frames: ${path}')
		}
		return AudioPcm{
			vorbis:      samples
			sample_rate: info.samplerate
			channels:    info.channels
		}
	}
	if sample_format == C.SF_FORMAT_FLOAT {
		C.sf_command(file, C.SFC_SET_SCALE_FLOAT_INT_READ, unsafe { nil }, C.SF_TRUE)
	}
	samples := []i16{len: int(info.frames) * info.channels}
	read := C.sf_readf_short(file, &i16(samples.data), info.frames)
	if read != info.frames || C.sf_error(file) != C.SF_ERR_NO_ERROR {
		return error('Could not decode all audio frames: ${path}')
	}
	return AudioPcm{
		samples:     samples
		sample_rate: info.samplerate
		channels:    info.channels
	}
}

// Vorbis reconstruction can exceed full scale. Saturate before narrowing on
// OpenAL devices without float support; a direct cast can reverse the sign.
fn vorbis_to_pcm16(samples []f32) []i16 {
	mut pcm := []i16{len: samples.len}
	for index, sample in samples {
		pcm[index] = if sample >= 1 { i16(32767) } else if sample <= -1 {
			i16(-32768)
		} else {
			i16(sample * 32768)
		}
	}
	return pcm
}
