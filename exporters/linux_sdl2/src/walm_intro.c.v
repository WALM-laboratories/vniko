module main

import core
import core.gamescript
import exporters.linux_sdl2.openal
import os
import time

#pkgconfig libwebpdemux
#include <webp/demux.h>

@[typedef]
struct C.WebPData {
	bytes &u8
	size  usize
}

@[typedef]
struct C.WebPAnimInfo {
	canvas_width  u32
	canvas_height u32
	frame_count   u32
}

fn C.WebPAnimDecoderNew(data &C.WebPData, options voidptr) voidptr
fn C.WebPAnimDecoderDelete(decoder voidptr)
fn C.WebPAnimDecoderGetInfo(decoder voidptr, info &C.WebPAnimInfo) int
fn C.WebPAnimDecoderGetNext(decoder voidptr, frame &&u8, end_ms &int) int

fn (mut e Exporter) play_walm_intro(stem string, mut audio openal.AlPlayer, mut input gamescript.LogicalInput) ! {
	encoded := os.read_bytes('${stem}.webp')!
	defer {
		// The decoder borrows the encoded bytes until it is deleted.
		unsafe { encoded.free() }
	}
	data := C.WebPData{
		bytes: &u8(encoded.data)
		size:  usize(encoded.len)
	}
	decoder := C.WebPAnimDecoderNew(&data, unsafe { nil })
	if decoder == 0 {
		return error('could not open the WebP animation')
	}
	defer {
		C.WebPAnimDecoderDelete(decoder)
	}
	mut info := C.WebPAnimInfo{}
	if C.WebPAnimDecoderGetInfo(decoder, &info) == 0 || info.frame_count == 0
		|| info.canvas_width != 1920 || info.canvas_height != 1080 {
		return error('unexpected dimensions or frame count for the WALM animation')
	}
	video_width, video_height := int(info.canvas_width), int(info.canvas_height)
	texture := C.SDL_CreateTexture(e.renderer, C.SDL_PIXELFORMAT_RGBA32,
		C.SDL_TEXTUREACCESS_STREAMING, video_width, video_height)
	if texture == 0 {
		return error('SDL_CreateTexture: ${unsafe { cstring_to_vstring(C.SDL_GetError()) }}')
	}
	defer {
		C.SDL_DestroyTexture(texture)
	}
	mut width, mut height := 0, 0
	C.SDL_RenderGetLogicalSize(e.renderer, &width, &height)
	dst := SdlRect{0, 0, width, height}
	mut audio_bytes := 0
	mut audio_duration := time.Duration(0)
	mut clock := time.new_stopwatch()
	defer {
		if audio_bytes > 0 {
			audio.stop_jingle()
		}
	}
	mut frame := &u8(unsafe { nil })
	mut end_ms := 0
	for i in 0 .. int(info.frame_count) {
		keys := e.read_frame_input(false)
		input.tick(keys.logical_frame(false))
		if e.quit {
			return
		}
		if C.WebPAnimDecoderGetNext(decoder, &frame, &end_ms) == 0 {
			return error('could not decode WALM frame ${i}')
		}
		e.clear(core.black)
		if C.SDL_UpdateTexture(texture, unsafe { nil }, frame, video_width * 4) != 0
			|| C.SDL_RenderCopy(e.renderer, texture, unsafe { nil }, voidptr(&dst)) != 0 {
			return error('SDL intro frame: ${unsafe { cstring_to_vstring(C.SDL_GetError()) }}')
		}
		if i == 0 {
			audio_bytes, audio_duration = audio.play_wav_jingle('${stem}.wav') or {
				eprintln('WALM audio: ${err}')
				0, time.Duration(0)
			}
			clock = time.new_stopwatch()
		}
		e.present()
		remaining := i64(end_ms) * time.millisecond - clock.elapsed()
		if remaining > 0 {
			time.sleep(remaining)
		}
	}
	audio_tail := audio_duration - clock.elapsed()
	if audio_tail > 0 && audio_tail < time.second / 10 {
		time.sleep(audio_tail)
	}
	println('walm: frames=${info.frame_count} audio_bytes=${audio_bytes}')
}
