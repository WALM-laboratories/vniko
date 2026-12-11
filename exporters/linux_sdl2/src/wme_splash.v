module main

import core.gamescript
import os

fn C.SDL_SetWindowFullscreen(window voidptr, flags u32) int
fn C.SDL_GetWindowFlags(window voidptr) u32

struct TwmSplash {
mut:
	logo    XnbTexture
	bayer   XnbTexture
	texture voidptr
	size    gamescript.Vec2
	opacity f32
	pixels  []u8
}

fn (mut s TwmSplash) close() {
	if s.texture != 0 {
		C.SDL_DestroyTexture(s.texture)
	}
	s = TwmSplash{}
}

fn (e Exporter) draw_twm_splash(mut host WmeBootHost, canvas gamescript.Vec2, opacity f32) ! {
	if opacity <= 0 {
		return
	}
	mut splash := &host.splash
	if splash.texture == 0 || splash.size != canvas {
		splash.close()
		dir := os.join_path(host.assets.wd, 'game/content')
		splash.logo = load_xnb_file(os.join_path(dir, 'the_world_machine/logo_full.xnb'))!
		splash.bayer = load_xnb_file(os.join_path(dir, 'transitions/BayerDither8x8.xnb'))!
		splash.texture = C.SDL_CreateTexture(e.renderer, C.SDL_PIXELFORMAT_RGBA32,
			C.SDL_TEXTUREACCESS_STREAMING, canvas.x, canvas.y)
		if splash.texture == 0 {
			return error('SDL could not create the splash texture')
		}
		C.SDL_SetTextureBlendMode(splash.texture, C.SDL_BLENDMODE_BLEND)
		splash.size = canvas
		splash.pixels = []u8{len: canvas.x * canvas.y * 4}
	}
	if splash.opacity != opacity {
		splash.compose(opacity)
		if C.SDL_UpdateTexture(splash.texture, unsafe { nil }, splash.pixels.data, canvas.x * 4) != 0 {
			return error('SDL could not update the splash texture')
		}
		splash.opacity = opacity
	}
	C.SDL_RenderCopy(e.renderer, splash.texture, unsafe { nil }, unsafe { nil })
}

fn (mut s TwmSplash) compose(opacity f32) {
	w, h := s.size.x, s.size.y
	logo := s.logo
	mut crop_w, mut crop_h := logo.w, logo.h
	if w * logo.h >= h * logo.w {
		crop_h = h * logo.w / w
	} else {
		crop_w = w * logo.h / h
	}
	x0, y0 := (logo.w - crop_w) / 2, (logo.h - crop_h) / 2
	mut source_x := []int{len: w}
	for x in 0 .. w {
		source_x[x] = (x0 + x * crop_w / w) * 4
	}
	bayer := s.bayer
	for y in 0 .. h {
		source_y := (y0 + y * crop_h / h) * logo.w * 4
		row := y * w * 4
		bayer_row := (y / 4 % bayer.h) * bayer.w * 4
		// DitherShader: a vertical opacity sweep modulated by the Bayer texture.
		cutoff := ((f32(y / 4) + 0.5 + 50) - opacity * (f32(h) / 4 + 50)) * (255.0 / 50)
		for x in 0 .. w {
			out := row + x * 4
			src := source_y + source_x[x]
			s.pixels[out] = logo.pixels[src]
			s.pixels[out + 1] = logo.pixels[src + 1]
			s.pixels[out + 2] = logo.pixels[src + 2]
			s.pixels[out + 3] = if opacity >= 1
				|| bayer.pixels[bayer_row + (x / 4 % bayer.w) * 4] >= cutoff {
				u8(255)
			} else {
				u8(0)
			}
		}
	}
}
