module main

import core.gamescript

// SDL2 has no fragment shader API. Read the saved RGB once, use the original
// mask's red channel and upload a straight-alpha overlay for each of 40 ticks.
// Never touch display scale, viewport geometry or the final screen filter.
fn (e Exporter) prepare_masked_transition(mut host WmeBootHost, s GameSession) ! {
	w, h := game_canvas.x, game_canvas.y
	if host.masked_transition_name != s.transition_mask
		|| host.masked_transition_serial != s.transition_serial
		|| host.masked_transition_pixels.len != w * h * 4 {
		path := host.assets.resolve_texture('transitions/' + s.transition_mask)!
		mask := load_xnb_file(path)!
		if mask.w != w || mask.h != h || mask.pixels.len < w * h * 4 {
			return error('invalid transition texture dimensions')
		}
		host.masked_transition_red = []u8{len: w * h}
		for i in 0 .. w * h {
			host.masked_transition_red[i] = mask.pixels[i * 4]
		}
		host.masked_transition_pixels = []u8{len: w * h * 4}
		if host.transition_frame_valid && host.transition_serial == s.transition_serial {
			if C.SDL_SetRenderTarget(e.renderer, host.transition_frame.texture) != 0 {
				return error('cannot read transition snapshot')
			}
			region := SdlRect{0, 0, w, h}
			result := C.SDL_RenderReadPixels(e.renderer, voidptr(&region), C.SDL_PIXELFORMAT_RGBA32,
				voidptr(&host.masked_transition_pixels[0]), w * 4)
			C.SDL_SetRenderTarget(e.renderer, unsafe { nil })
			if result != 0 { return error('transition snapshot readback failed') }
		}
		host.masked_transition_name = s.transition_mask
		host.masked_transition_serial = s.transition_serial
		host.masked_transition_opacity = -1
	}
	opacity := s.transition * 255 / s.transition_total
	if host.masked_transition_opacity == opacity && host.masked_transition_frame.texture != 0 {
		return
	}
	gamescript.apply_transition_mask(mut host.masked_transition_pixels, host.masked_transition_red,
		u8(opacity))!
	if host.masked_transition_frame.texture == 0 {
		tex := C.SDL_CreateTexture(e.renderer, C.SDL_PIXELFORMAT_RGBA32,
			C.SDL_TEXTUREACCESS_STREAMING, w, h)
		if tex == 0 { return error('cannot allocate transition overlay') }
		host.masked_transition_frame = GameTexture{tex, w, h}
	}
	if C.SDL_UpdateTexture(host.masked_transition_frame.texture, unsafe { nil },
		voidptr(&host.masked_transition_pixels[0]), w * 4) != 0 {
		return error('transition overlay upload failed')
	}
	host.masked_transition_opacity = opacity
}
