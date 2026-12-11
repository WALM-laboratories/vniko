module main

import core
import core.gamescript
import math

// DocBox.cs: a 200x216 paper at (60,12), text inside at (8,8),
// 11 lines and 18px baseline step in the original 320x240 coordinates.
fn (e Exporter) draw_document_box(box gamescript.SpecialBox, red bool, mut assets GameAssets) ! {
	suffix := if red { 'red' } else { 'blue' }
	paper := 'pictures/lined_paper_${suffix}'
	e.draw_document_asset(paper, gamescript.Vec2{120, 24}, u8(box.alpha * 0.86 * 255), mut assets)!
	if box.start_line > 0 {
		e.draw_document_asset('pictures/scroll_up_${suffix}', gamescript.Vec2{524, 24},
			u8(box.alpha * 255), mut assets)!
	}
	if box.start_line + 11 < box.lines.len {
		e.draw_document_asset('pictures/scroll_down_${suffix}', gamescript.Vec2{524, 424},
			u8(box.alpha * 255), mut assets)!
	}
	paint := FontPaint{
		role:  .small
		scale: 2
		color: if red {
			core.Color{255, 92, 100, u8(180 * box.alpha)}
		} else {
			core.Color{100, 92, 255, u8(180 * box.alpha)}
		}
	}
	for i, line in box.visible_document_lines() {
		assets.fonts.draw(e.renderer, line, 136, 40 + i * 36, paint)
	}
}

fn (e Exporter) draw_document_asset(name string, p gamescript.Vec2, alpha u8, mut assets GameAssets) ! {
	tex := assets.load_shaded(name, gamescript.GameTone{}, 0)!
	C.SDL_SetTextureScaleMode(tex.texture, C.SDL_ScaleModeNearest)
	draw_game_texture(e.renderer, tex, SdlRect{0, 0, tex.w, tex.h}, SdlRect{p.x, p.y, tex.w * 2, tex.h * 2},
		alpha, C.SDL_BLENDMODE_BLEND, 255)
}

// Follow the exact rectangle used by wme_oneshot.v, without modifying the
// renderer's logical size. PointerInput is in the desktop logical coordinates.
fn (s GameSession) collectible_pointer(point gamescript.Vec2, renderer voidptr) ?gamescript.Vec2 {
	if s.oneshot_id == 0 || s.windows.keyboard_focused_id() != s.oneshot_id || s.oneshot.window.minimized
		|| s.oneshot.window.held || s.dialog.kind != '' || s.main_runner != none || s.transition > 0
		|| s.game_menu_open() || s.delete_window != 0 || s.controls_dialog.owner != 0
		|| s.twm_picker.kind != .none || s.dragged_file != none || point.x < 0 || point.y < 0 {
		return none
	}
	if !s.oneshot.window.maximized {
		if s.journal_blocks_game_pointer(point) { return none }
		w := s.oneshot.window
		p := w.content_origin()
		return gamescript.game_view_pointer(point, gamescript.Rect{p.x, p.y, w.content_size.x, w.content_size.y})
	}
	if oneshot_maximize_button(s.windows.screen).is_vec2_in_rect(point) { return none }
	mut width, mut height := 0, 0
	if C.SDL_GetRendererOutputSize(renderer, &width, &height) != 0 || width <= 0 || height <= 0 {
		return none
	}
	canvas := s.windows.screen
	if canvas.x <= 0 || canvas.y <= 0 { return none }
	scale := math.min(f64(width) / canvas.x, f64(height) / canvas.y)
	physical := gamescript.Vec2{int((width - canvas.x * scale) / 2 + point.x * scale), int(
		(height - canvas.y * scale) / 2 + point.y * scale)}
	area := gamescript.game_fullscreen_rect(gamescript.Vec2{width, height},
		s.fullscreen_game_scaling()) or { return none }
	return gamescript.game_view_pointer(physical, area)
}

fn (s GameSession) collectible_cursor_hover() bool {
	if s.main_runner != none || s.dialog.kind != '' || s.game_menu_open()
		|| s.windows.keyboard_focused_id() != s.oneshot_id || s.oneshot.window.minimized {
		return false
	}
	for id in s.loaded.collectible_ids {
		actor := s.world.entities[id] or { continue }
		if actor.state.active && actor.is_collectible() && actor.collectible_hovering { return true }
	}
	return false
}

fn (mut s GameSession) tick_collectibles(pointer gamescript.PointerInput, mut host WmeBootHost) ! {
	point := if host.headless {
		?gamescript.Vec2(none)
	} else {
		s.collectible_pointer(pointer.position, host.assets.renderer)
	}
	mut target := -1
	for id in s.loaded.collectible_ids {
		mut actor := s.world.entities[id] or { continue }
		if !actor.is_collectible() { continue
		 }
		actor.collectible_hovering = false
		if actor.state.active {
			actor.collectible_aberration.tick(mut s.rng)
			if p := point {
				actor.collectible_hovering = actor.collectible_hit(s.world.tilemap.camera, p)
				if actor.collectible_hovering && pointer.clicked && target == -1 { target = id }
			}
		}
		s.world.entities[id] = actor
	}
	if target < 0 { return }
	// The mouse bypasses the normal action-button page and selects page 0.
	// That page executes the original unlock common event (not an invented flag).
	mut actor := s.world.entities[target] or { return }
	actor.set_page(0, false)!
	actor.collectible_hovering = false
	s.world.entities[target] = actor
	mut runner := gamescript.new_event_runner(actor.commands, target, 0, target)
	s.run_main(mut runner, false, gamescript.EventInput{}, mut host)!
}

fn (e Exporter) draw_collectible(actor gamescript.Entity, s GameSession, draw gamescript.SpriteDraw, mut assets GameAssets) ! {
	theme := s.themes[actor.collectible_theme_id()] or { s.twm_theme() }
	alpha := u8(math.clamp(draw.opacity * 255, 0, 255))
	if actor.collectible_hovering && s.main_runner == none {
		r := actor.collectible_hit_rect(s.world.tilemap.camera)
		area := gamescript.Rect{r.x * 2, r.y * 2, r.w * 2, r.h * 2}
		e.fill_twm_rect(area, core.Color{theme.primary.r, theme.primary.g, theme.primary.b, alpha / 2})
		e.fill_twm_rect(area.shrink(2), core.Color{theme.background.r, theme.background.g, theme.background.b, alpha / 2})
	}
	tex := assets.load_shaded(draw.asset,
		s.world.tilemap.visual.draw_tone(s.world.tilemap.ambient), draw.hue)!
	C.SDL_SetTextureScaleMode(tex.texture, C.SDL_ScaleModeNearest)
	r := draw.source
	src := SdlRect{r.x, r.y, r.w, r.h}
	p := draw.position
	blend := if draw.blend == .additive { C.SDL_BLENDMODE_ADD } else { C.SDL_BLENDMODE_BLEND }
	// Black shadow, three shifted channels, and the theme-colored image.
	draw_game_texture(e.renderer, tex, src, SdlRect{p.x + 2, p.y + 2, r.w * 2, r.h * 2}, alpha,
		blend, 0)
	c := theme.primary
	if s.saves.settings.chromatic_aberration {
		for i, tint in [gamescript.GameColor{c.r, 0, 0, alpha / 2},
			gamescript.GameColor{0, c.g, 0, alpha / 2}, gamescript.GameColor{0, 0, c.b, alpha / 2}] {
			offset := actor.collectible_aberration.offsets[i].scale(2)
			C.SDL_SetTextureBlendMode(tex.texture, C.SDL_BLENDMODE_ADD)
			C.SDL_SetTextureAlphaMod(tex.texture, tint.a)
			C.SDL_SetTextureColorMod(tex.texture, tint.r, tint.g, tint.b)
			channel_dst := SdlRect{p.x + offset.x, p.y + offset.y, r.w * 2, r.h * 2}
			C.SDL_RenderCopy(e.renderer, tex.texture, voidptr(&src), voidptr(&channel_dst))
		}
	}
	C.SDL_SetTextureBlendMode(tex.texture, blend)
	C.SDL_SetTextureAlphaMod(tex.texture, alpha)
	C.SDL_SetTextureColorMod(tex.texture, c.r, c.g, c.b)
	dst := SdlRect{p.x, p.y, r.w * 2, r.h * 2}
	C.SDL_RenderCopy(e.renderer, tex.texture, voidptr(&src), voidptr(&dst))
}
