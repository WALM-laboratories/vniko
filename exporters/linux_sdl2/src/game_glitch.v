module main

import core
import core.gamescript

// GraphicsManager.DrawGlitchSegments: copy the already composited OneShot frame,
// rotate each horizontal band, and tint both pieces. No CPU readback or scaling changes.
fn (mut e Exporter) apply_game_glitch(mut host WmeBootHost, glitch gamescript.GlitchEffectManager) ! {
	if glitch.segments.len == 0 { return }
	if host.glitch_frame.texture == 0 {
		texture := C.SDL_CreateTexture(e.renderer, C.SDL_PIXELFORMAT_RGBA32,
			C.SDL_TEXTUREACCESS_TARGET, game_canvas.x, game_canvas.y)
		if texture == 0 { return error('could not allocate glitch frame') }
		host.glitch_frame = GameTexture{texture, game_canvas.x, game_canvas.y}
	}
	if C.SDL_SetRenderTarget(e.renderer, host.glitch_frame.texture) != 0 {
		return error('could not select glitch frame')
	}
	e.set_canvas(game_canvas)!
	C.SDL_SetTextureScaleMode(host.game_frame.texture, C.SDL_ScaleModeNearest)
	C.SDL_SetTextureBlendMode(host.game_frame.texture, C.SDL_BLENDMODE_NONE)
	C.SDL_SetTextureAlphaMod(host.game_frame.texture, 255)
	C.SDL_SetTextureColorMod(host.game_frame.texture, 255, 255, 255)
	if C.SDL_RenderCopy(e.renderer, host.game_frame.texture, unsafe { nil }, unsafe { nil }) != 0 {
		return error('could not snapshot glitch frame')
	}
	if C.SDL_SetRenderTarget(e.renderer, host.game_frame.texture) != 0 {
		return error('could not restore OneShot frame')
	}
	e.set_canvas(game_canvas)!
	e.clear(core.black)
	tex := host.glitch_frame.texture
	C.SDL_SetTextureScaleMode(tex, C.SDL_ScaleModeNearest)
	C.SDL_SetTextureBlendMode(tex, C.SDL_BLENDMODE_NONE)
	C.SDL_SetTextureAlphaMod(tex, 255)
	mut y := 0
	for seg in glitch.segments {
		C.SDL_SetTextureColorMod(tex, seg.color.r, seg.color.g, seg.color.b)
		if seg.offset < game_canvas.x {
			src := SdlRect{seg.offset, y, game_canvas.x - seg.offset, seg.height}
			dst := SdlRect{0, y, src.w, src.h}
			C.SDL_RenderCopy(e.renderer, tex, voidptr(&src), voidptr(&dst))
		}
		if seg.offset > 0 {
			src := SdlRect{0, y, seg.offset, seg.height}
			dst := SdlRect{game_canvas.x - seg.offset, y, src.w, src.h}
			C.SDL_RenderCopy(e.renderer, tex, voidptr(&src), voidptr(&dst))
		}
		y += seg.height
	}
	C.SDL_SetTextureColorMod(tex, 255, 255, 255)
}
