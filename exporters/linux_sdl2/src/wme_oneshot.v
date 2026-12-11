module main

import core
import core.gamescript
import math

fn C.SDL_SetRenderTarget(renderer voidptr, texture voidptr) int
fn C.SDL_RenderCopyF(renderer voidptr, texture voidptr, src voidptr, dst voidptr) int
fn C.SDL_SetTextureScaleMode(texture voidptr, mode int) int

struct SdlFloatRect {
	x f32
	y f32
	w f32
	h f32
}

fn (mut e Exporter) draw_oneshot_frame(mut host WmeBootHost, session GameSession, title ?gamescript.TitleScreenManager) ! {
	e.set_scene_gamma(mut host.assets, session.layout.gamma)
	// Snapshot the last rendered frame once per map transfer, before replacing
	// it with the new map. This is a texture, never another OS/TWM window.
	if session.transition_serial != host.transition_serial {
		host.transition_serial = session.transition_serial
		host.transition_frame_valid = false
		if host.game_frame.texture != 0 {
			e.capture_map_transition(mut host) or { eprintln('map transition: ${err}') }
		}
	}
	if session.transition > 0 && session.transition_mask != '' {
		e.prepare_masked_transition(mut host, session)!
	}
	if host.game_frame.texture == 0 {
		texture := C.SDL_CreateTexture(e.renderer, C.SDL_PIXELFORMAT_RGBA32,
			C.SDL_TEXTUREACCESS_TARGET, game_canvas.x, game_canvas.y)
		if texture == 0 {
			return error('SDL could not allocate the OneShot frame')
		}
		host.game_frame = GameTexture{texture, game_canvas.x, game_canvas.y}
	}
	if C.SDL_SetRenderTarget(e.renderer, host.game_frame.texture) != 0 {
		return error('SDL could not select the OneShot frame')
	}
	// SDL restores the desktop viewport and scale when the target is detached.
	e.render_oneshot_target(mut host, session, title) or {
		C.SDL_SetRenderTarget(e.renderer, unsafe { nil })
		return err
	}
	if session.glitch.enabled() {
		e.apply_game_glitch(mut host, session.glitch) or {
			C.SDL_SetRenderTarget(e.renderer, unsafe { nil })
			return err
		}
	}
	if C.SDL_SetRenderTarget(e.renderer, unsafe { nil }) != 0 {
		return error('SDL could not restore the desktop viewport')
	}
	e.clear(core.black)
	if session.oneshot.window.maximized {
		e.draw_oneshot_maximized(mut host.assets, session, host.game_frame)!
		e.draw_twm_toasts(mut host.assets, session.twm_toasts, session.twm_theme(),
			session.windows.screen)!
		if n := session.desktop_niko { e.draw_desktop_niko(mut host.assets, n)! }
		e.draw_twm_cursor(mut host.assets, session)!
	} else {
		e.draw_desktop_frame(mut host, session, host.game_frame)!
	}
}

fn (e Exporter) capture_map_transition(mut host WmeBootHost) ! {
	if host.transition_frame.texture == 0 {
		texture := C.SDL_CreateTexture(e.renderer, C.SDL_PIXELFORMAT_RGBA32,
			C.SDL_TEXTUREACCESS_TARGET, game_canvas.x, game_canvas.y)
		if texture == 0 { return error('could not allocate previous map frame') }
		host.transition_frame = GameTexture{texture, game_canvas.x, game_canvas.y}
	}
	if C.SDL_SetRenderTarget(e.renderer, host.transition_frame.texture) != 0 {
		return error('could not select previous map frame')
	}
	defer { C.SDL_SetRenderTarget(e.renderer, unsafe { nil }) }
	e.set_canvas(game_canvas)!
	C.SDL_SetTextureScaleMode(host.game_frame.texture, C.SDL_ScaleModeNearest)
	C.SDL_SetTextureBlendMode(host.game_frame.texture, C.SDL_BLENDMODE_NONE)
	C.SDL_SetTextureAlphaMod(host.game_frame.texture, 255)
	C.SDL_SetTextureColorMod(host.game_frame.texture, 255, 255, 255)
	if C.SDL_RenderCopy(e.renderer, host.game_frame.texture, unsafe { nil }, unsafe { nil }) != 0 {
		return error('could not copy previous map frame')
	}
	host.transition_frame_valid = true
}

fn (mut e Exporter) render_oneshot_target(mut host WmeBootHost, session GameSession, title ?gamescript.TitleScreenManager) ! {
	e.set_canvas(game_canvas)!
	e.clear(core.black)
	if screen := title {
		background := host.assets.load('titles/normal')!
		draw_game_texture(e.renderer, background, SdlRect{0, 0, background.w, background.h}, SdlRect{0, 0, game_canvas.x, game_canvas.y},
			255, C.SDL_BLENDMODE_BLEND, 255)
		fonts := host.assets.fonts
		for i, key in screen.options() {
			y := 380 + i * 25
			fonts.draw(e.renderer, host.locale.twm_text(key), 490, y, FontPaint{})
			if i == screen.selected {
				cursor := host.assets.load('ui/title_cursor')!
				draw_game_texture(e.renderer, cursor, SdlRect{0, 0, cursor.w, cursor.h}, SdlRect{478, (
					y + 25) / 2 * 2 - 20, cursor.w * 2, cursor.h * 2}, 255, C.SDL_BLENDMODE_BLEND,
					255)
			}
		}
		for i, key in ['title_help_text_1', 'title_help_text_2'] {
			if screen.help_alpha() == 0 {
				break
			}
			text := host.locale.twm_text(key)
			is_move := text.contains('@MOVE')
			token := if is_move { '@MOVE' } else { '@OK' }
			mut glyphs := []string{}
			if session.logical.glyph_mode == .gamepad {
				action := if is_move { 'move' } else { 'ok' }
				glyphs << 'glyphs/' +
					gamescript.control_pad_glyph(session.controls_mapping.gamepad[action])
			} else {
				actions := if is_move { ['up', 'down', 'left', 'right'] } else { [
						'ok',
					] }
				for action in actions {
					glyphs << 'glyphs/keys/' +
						gamescript.control_key_glyph(session.controls_mapping.keyboard[action])
				}
			}
			before, after := text.all_before(token), text.all_after(token)
			width := fonts.measure(before, .game, 1) + 32 * glyphs.len +
				fonts.measure(after, .game, 1)
			x, y := 620 - width, 32 + i * 52
			paint := FontPaint{
				color: core.Color{255, 255, 255, screen.help_alpha()}
			}
			fonts.draw(e.renderer, before, x, y, paint)
			glyph_x := x + fonts.measure(before, .game, 1)
			for j, glyph in glyphs {
				icon := host.assets.load(glyph)!
				draw_game_texture(e.renderer, icon, SdlRect{0, 0, icon.w, icon.w}, SdlRect{
					glyph_x + j * 32, y - 5, 32, 32}, screen.help_alpha(), C.SDL_BLENDMODE_BLEND,
					255)
			}
			fonts.draw(e.renderer, after, glyph_x + 32 * glyphs.len, y, paint)
		}
		e.fill_screen_alpha(u8(screen.fade_opacity))
	} else {
		e.draw_game(session, mut host.assets, if session.transition > 0 && session.transition_mask != '' {
			host.masked_transition_frame
		} else if host.transition_frame_valid && host.transition_serial == session.transition_serial {
			host.transition_frame
		} else { GameTexture{} })!
	}
	e.draw_oneshot_settings(host, session)
}

fn (s GameSession) fullscreen_game_scaling() gamescript.FullscreenScaling {
	mode := s.saves.settings.fullscreen_scaling
	if mode == .none {
		return if s.saves.settings.fullscreen_scaling_smooth { .smooth } else { .sharp }
	}
	return mode
}

fn (s GameSession) oneshot_window_index() ?int {
	i := s.windows.index(s.oneshot_id)
	if i < 0 {
		return none
	}
	return i
}

fn (mut s GameSession) toggle_oneshot_maximize() {
	if i := s.oneshot_window_index() {
		s.oneshot.window = s.windows.windows[i].window
		if s.oneshot.request_maximize(s.world.flags, s.world.flag_context) {
			s.windows.windows[i].window = s.oneshot.window
			s.windows.bring_to_front(s.oneshot_id)
			s.saves.settings.fullscreen = s.oneshot.window.maximized
		}
	}
}

fn oneshot_maximize_button(canvas gamescript.Vec2) gamescript.Rect {
	return gamescript.Rect{canvas.x - 18, 2, 16, 16}
}

fn (e Exporter) draw_oneshot_maximized(mut assets GameAssets, s GameSession, frame GameTexture) ! {
	canvas := s.windows.screen
	mut width, mut height := 0, 0
	if C.SDL_GetRendererOutputSize(e.renderer, &width, &height) != 0 || width <= 0 || height <= 0 {
		return error('SDL could not read the OneShot output size')
	}
	screen := gamescript.Vec2{width, height}
	// Integer mode must be applied in output pixels, not on an intermediate
	// desktop surface that SDL would then scale a second time.
	e.set_canvas(screen)!
	e.draw_oneshot_fullscreen_image(mut assets, s, frame, screen) or {
		e.set_canvas(canvas) or {}
		return err
	}
	e.set_canvas(canvas)!
	e.draw_twm_button(mut assets, .maximize, oneshot_maximize_button(canvas), s.twm_theme())!
}

fn (e Exporter) draw_oneshot_fullscreen_image(mut assets GameAssets, s GameSession, frame GameTexture, screen gamescript.Vec2) ! {
	mode := s.fullscreen_game_scaling()
	rect := gamescript.game_fullscreen_rect(screen, mode)!
	dst := SdlRect{rect.x, rect.y, rect.w, rect.h}
	C.SDL_SetTextureScaleMode(frame.texture, if mode == .smooth {
		C.SDL_ScaleModeLinear
	} else {
		C.SDL_ScaleModeNearest
	})
	C.SDL_RenderCopy(e.renderer, frame.texture, unsafe { nil }, voidptr(&dst))
	if s.saves.settings.fullscreen_border {
		wide := i64(screen.x) * 3 >= i64(screen.y) * 4
		sides := if wide { ['left', 'right'] } else { ['up', 'down'] }
		for side in sides {
			tex := assets.load('the_world_machine/fullscreen_border_' + side)!
			w, h := if wide { tex.w / 2 } else { tex.w }, if wide { tex.h } else { tex.h / 2 }
			i := s.oneshot.border_frame
			src := if wide { SdlRect{i * w, 0, w, h} } else { SdlRect{0, i * h, w, h} }
			scale := if wide { f32(screen.y) / h } else { f32(screen.x) / w }
			width, height := int(math.round(w * scale)), int(math.round(h * scale))
			pos := match side {
				'left' { gamescript.Vec2{dst.x - width, 0} }
				'right' { gamescript.Vec2{dst.x + dst.w, 0} }
				'up' { gamescript.Vec2{0, dst.y - height} }
				else { gamescript.Vec2{0, dst.y + dst.h} }
			}

			color := s.fullscreen_border.current
			area := SdlRect{pos.x, pos.y, width, height}
			C.SDL_SetTextureScaleMode(tex.texture, C.SDL_ScaleModeNearest)
			C.SDL_SetTextureBlendMode(tex.texture, C.SDL_BLENDMODE_BLEND)
			C.SDL_SetTextureAlphaMod(tex.texture, 255)
			C.SDL_SetTextureColorMod(tex.texture, color.r, color.g, color.b)
			C.SDL_RenderCopy(e.renderer, tex.texture, voidptr(&src), voidptr(&area))
		}
	}
}
