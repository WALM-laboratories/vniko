module main

import core.gamescript
import os

const splash_width = 480
const splash_height = 272

fn C.SDL_SetWindowFullscreen(window voidptr, flags u32) int
fn C.SDL_GetWindowFlags(window voidptr) u32
fn C.psp_sdl_draw_threshold(renderer voidptr, texture voidptr, threshold int)

struct TwmSplash {
mut:
	texture voidptr
}

fn (mut s TwmSplash) close() {
	if s.texture != 0 {
		C.SDL_DestroyTexture(s.texture)
		s.texture = unsafe { nil }
	}
}

fn (e Exporter) draw_twm_splash(mut host WmeBootHost, _ gamescript.Vec2, opacity f32) ! {
	if opacity <= 0 {
		return
	}
	if host.splash.texture == 0 {
		dir := os.join_path(host.assets.wd, 'game/content')
		logo := load_xnb_file(os.join_path(dir, 'the_world_machine/logo_full.xnb'))!
		bayer := load_xnb_file(os.join_path(dir, 'transitions/BayerDither8x8.xnb'))!
		pixels := splash_threshold_pixels(logo, bayer)
		tex := C.SDL_CreateTexture(e.renderer, C.SDL_PIXELFORMAT_RGBA32,
			C.SDL_TEXTUREACCESS_STATIC, splash_width, splash_height)
		if tex == 0 {
			return error('SDL could not create the splash texture')
		}
		if C.SDL_UpdateTexture(tex, unsafe { nil }, pixels.data, splash_width * 4) != 0 {
			C.SDL_DestroyTexture(tex)
			return error('SDL could not upload the splash texture')
		}
		C.SDL_SetTextureBlendMode(tex, C.SDL_BLENDMODE_NONE)
		host.splash.texture = tex
	}
	threshold := if opacity >= 1 { 255 } else { int(opacity * 255) }
	C.psp_sdl_draw_threshold(e.renderer, host.splash.texture, threshold)
}

fn splash_threshold_pixels(logo XnbTexture, bayer XnbTexture) []u8 {
	w, h := splash_width, splash_height
	logo_w, logo_h := logo.pixel_width(), logo.pixel_height()
	mut crop_w, mut crop_h := logo_w, logo_h
	if w * logo_h >= h * logo_w {
		crop_h = h * logo_w / w
	} else {
		crop_w = w * logo_h / h
	}
	x0, y0 := (logo_w - crop_w) / 2, (logo_h - crop_h) / 2
	mut pixels := []u8{len: w * h * 4}
	denominator := h / 2 + 100
	for y in 0 .. h {
		source_y := (y0 + y * crop_h / h) * logo_w
		bayer_row := (y / 4 % bayer.h) * bayer.w
		row_threshold := (y / 4 * 2 + 101) * 255
		for x in 0 .. w {
			out := (y * w + x) * 4
			src := (source_y + x0 + x * crop_w / w) * 4
			level := int(bayer.pixels[(bayer_row + x / 4 % bayer.w) * 4])
			// Alpha stores the first opacity at which the original Bayer
			// sweep reveals this pixel. The GE compares it on every draw.
			numerator := row_threshold - level * 100
			reveal := (numerator + denominator - 1) / denominator
			pixels[out] = logo.pixels[src]
			pixels[out + 1] = logo.pixels[src + 1]
			pixels[out + 2] = logo.pixels[src + 2]
			pixels[out + 3] = u8(if reveal > 255 { 255 } else { reveal })
		}
	}
	return pixels
}
