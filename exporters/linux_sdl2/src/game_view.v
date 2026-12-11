module main

import core
import core.gamescript
import math

fn game_sprite_visible(dst SdlRect) bool {
	return dst.w > 0 && dst.h > 0 && dst.x < game_canvas.x && dst.y < game_canvas.y
		&& i64(dst.x) + dst.w > 0 && i64(dst.y) + dst.h > 0
}

fn (e Exporter) draw_game_sprite(sprite gamescript.SpriteDraw, offset gamescript.Vec2, tone gamescript.GameTone, mut assets GameAssets) ! {
	r := sprite.source
	src := SdlRect{r.x, r.y, r.w, r.h}
	dst :=
		SdlRect{sprite.position.x + offset.x, sprite.position.y + offset.y, int(r.w * sprite.scale_x), int(r.h * sprite.scale_y)}
	// SDL would clip these draws anyway. Do it before resolving/shading the
	// whole atlas, especially when hundreds of offscreen NPCs share a map.
	if !game_sprite_visible(dst) { return }
	tex := assets.load_shaded(sprite.asset, tone, sprite.hue)!
	blend := if sprite.blend == .additive { C.SDL_BLENDMODE_ADD } else { C.SDL_BLENDMODE_BLEND }
	draw_game_texture(e.renderer, tex, src, dst, u8(math.clamp(sprite.opacity * 255, 0, 255)),
		blend, 255)
}

fn (e Exporter) draw_game(session GameSession, mut assets GameAssets, previous_frame GameTexture) ! {
	for phase in session.oneshot.draw_phases(false, false) {
		match phase {
			.selected_item {
				e.draw_equipped_item(session, mut assets)!
			}
			.menus {
				e.draw_game_main_menu(session, mut assets)!
				e.draw_inventory(session, mut assets)!
				e.draw_fast_travel(session, mut assets)!
				e.draw_debug_menu(session, mut assets)!
			}
			.tilemap {
				e.draw_game_map(session, mut assets)!
			}
			.pictures {
				for picture in session.pictures.draw_states() {
					e.draw_game_sprite(picture.sprite, gamescript.Vec2{}, picture.tone, mut assets)!
				}
			}
			.event_runners {
				e.draw_game_dialog(session, mut assets)!
			}
			.film {
				if film := session.world.film.draw_state() {
					e.draw_game_sprite(gamescript.SpriteDraw{asset: film.texture, source: film.source, position: film.pos, scale_x: 1, scale_y: 1}, gamescript.Vec2{}, gamescript.GameTone{}, mut assets)!
				}
			}
			.flash {
				if flash := session.flash.draw_state() {
					e.fill_game_screen(core.Color{flash.color.r, flash.color.g, flash.color.b, flash.color.a})
				}
			}
			.map_transition {
				if session.transition > 0 && session.transition_total > 0 {
					alpha := if session.transition_mask != '' && previous_frame.texture != 0 { u8(255) } else { u8(session.transition * 255 / session.transition_total) }
					if previous_frame.texture != 0 {
						C.SDL_SetTextureScaleMode(previous_frame.texture, C.SDL_ScaleModeNearest)
						draw_game_texture(e.renderer, previous_frame, SdlRect{0, 0, game_canvas.x, game_canvas.y},
							SdlRect{0, 0, game_canvas.x, game_canvas.y}, alpha, C.SDL_BLENDMODE_BLEND, 255)
					} else {
						e.fill_screen_alpha(alpha)
					}
				}
			}
			else {}
		}
	}
}

fn (e Exporter) draw_game_map(s GameSession, mut assets GameAssets) ! {
	m := s.world.tilemap
	tone := m.visual.draw_tone(m.ambient)
	assets.transient_shading = m.visual.tone_is_animating() || (m.visual.bulb_timer > 0 && m.visual.bulb_timer < 120)
	defer { assets.transient_shading = false }
	if p := s.loaded.panorama {
		for layer in p.draw_layers(m.camera, s.world.player.entity.pixel_pos(), m.size,
			m.tile_size, tone)! {
			if layer.source.w <= 0 || layer.source.h <= 0 {
				continue
			}
			for y := layer.offset.y; y < 240; y += layer.source.h {
				for x := layer.offset.x; x < 320; x += layer.source.w {
					e.draw_game_sprite(gamescript.SpriteDraw{
						asset:    layer.asset
						position: gamescript.Vec2{x * 2, y * 2}
						source:   layer.source
						scale_x:  2
						scale_y:  2
						opacity:  layer.opacity
						blend:    layer.blend
						hue:      layer.hue
					}, gamescript.Vec2{}, layer.tone, mut assets)!
				}
			}
		}
	}
	if m.background != '' {
		asset := 'panoramas/${m.background}'
		tex := assets.load(asset)!
		e.draw_game_sprite(gamescript.SpriteDraw{
			asset:    asset
			position: m.camera.scale(-2)
			source:   gamescript.Rect{0, 0, tex.w, tex.h}
			scale_x:  2
			scale_y:  2
		}, gamescript.Vec2{}, tone, mut assets)!
	} else {
		for layer in s.loaded.layers[0] {
			for sprite in layer.visible_tiles(s.loaded.sets, m.camera, m.tile_size, m.wrapping, 1)! {
				e.draw_game_sprite(sprite, sprite.position, tone, mut
					assets)!
			}
		}
	}
	if m.map_id == 243 { e.draw_port_walk_credits(s, assets.fonts) }
	// Footprint.cs: bottom-most, shaded by the map tone, before actors.
	for footprint in s.world.footprints {
		mut cameras := [m.camera]
		if m.wrapping {
			width := m.size.x * m.tile_size.x
			cameras << m.camera + gamescript.Vec2{width, 0}
			cameras << m.camera - gamescript.Vec2{width, 0}
		}
		for cam in cameras {
			base := footprint.draw(cam)
			e.draw_game_sprite(gamescript.SpriteDraw{
				...base
				position: base.position.scale(2)
			}, gamescript.Vec2{}, tone, mut assets)!
		}
	}
    for splash in s.world.footsplashes {
        mut cameras := [m.camera]
        if m.wrapping {
            width := m.size.x * m.tile_size.x
            cameras << m.camera + gamescript.Vec2{width, 0}
            cameras << m.camera - gamescript.Vec2{width, 0}
        }
        for cam in cameras {
            base := splash.draw(cam)
            e.draw_game_sprite(gamescript.SpriteDraw{...base, position: base.position.scale(2)}, gamescript.Vec2{}, tone, mut assets)!
        }
    }
	mut actors := []DepthActor{cap: s.loaded.event_ids.len + 1 + s.world.follower_manager.active.len}
	for id in s.loaded.event_ids {
		if actor := s.world.entities[id] {
			if actor.state.active {
				actors << DepthActor{
					actor:  actor
					bottom: gamescript.crate_adjusted_draw_bottom(actor, s.world.player.entity, m)
					order:  actors.len
				}
			}
		}
	}
	actors << DepthActor{
		actor:  s.world.player.entity
		bottom: s.world.player.entity.draw_bottom(m)
		order:  actors.len
	}
	// Follower entities are drawn in the same depth pass as the player and NPCs.
	for follower in s.world.follower_manager.active {
		if actor := follower.draw_entity() {
			actors << DepthActor{
				actor: actor
				bottom: actor.draw_bottom(m)
				order: actors.len
			}
		}
	}
	actors.sort_with_compare(fn (a &DepthActor, b &DepthActor) int {
		return if a.bottom < b.bottom {
			-1
		} else if a.bottom > b.bottom {
			1
		} else {
			a.order - b.order
		}
	})
	mut actor_index := 0
	first := if m.wrapping {
		m.camera.y / m.tile_size.y - 1
	} else {
		math.max(0, m.camera.y / m.tile_size.y)
	}
	last := (m.camera.y + 240) / m.tile_size.y + 1
	for row in first .. last + 7 {
		if m.background == '' {
			e.draw_game_priority_row(s, row, first, last, mut assets)!
		}
		for actor_index < actors.len && actors[actor_index].bottom <= (row + 1) * m.tile_size.y {
			e.draw_game_actor(actors[actor_index].actor, s, mut assets)!
			actor_index++
		}
	}
	for actor_index < actors.len {
		e.draw_game_actor(actors[actor_index].actor, s, mut assets)!
		actor_index++
	}
	// Moodbubble.cs: always on top; coordinates returned in logical pixels.
	for bubble in s.bubbles {
		for camera in gamescript.entity_draw_cameras(m) {
			base := bubble.state.draw(camera)
			sprite := gamescript.SpriteDraw{
				...base
				position: base.position.scale(2)
			}
			e.draw_game_sprite(sprite, gamescript.Vec2{}, tone, mut assets)!
		}
	}
	// TileMapManager.Draw: fog, then fireflies, then the bulb mask.
	if fog := s.loaded.fog {
		if layer := fog.draw_state(m.camera, tone) {
			for y := layer.offset.y; y < 480; y += layer.source.h {
				for x := layer.offset.x; x < 640; x += layer.source.w {
					e.draw_game_sprite(gamescript.SpriteDraw{
						asset:    layer.asset
						position: gamescript.Vec2{x, y}
						source:   layer.source
						opacity:  layer.opacity
						hue:      layer.hue
						blend:    layer.blend
					}, gamescript.Vec2{}, layer.tone, mut assets)!
				}
			}
		}
	}
	for particle in s.loaded.particles {
		e.draw_game_sprite(particle.draw_state(), gamescript.Vec2{}, gamescript.GameTone{}, mut
			assets)!
	}
	// Original TileMapManager draws the bulb mask after world entities.
	if m.visual.bulb_timer > 0 {
		tex := assets.load('lightmaps/bulb')!
		e.draw_game_sprite(gamescript.SpriteDraw{
			asset:    'lightmaps/bulb'
			position: gamescript.Vec2{((320 - tex.w) / 2 - int(m.shake_offset / 2)) * 2, 0}
			source:   gamescript.Rect{0, 0, tex.w, tex.h}
			scale_x:  2
			scale_y:  2
			opacity:  f32(m.visual.bulb_timer) / 120
		}, gamescript.Vec2{}, gamescript.GameTone{}, mut assets)!
	}
}

struct DepthActor {
	actor  gamescript.Entity
	bottom int
	order  int
}

fn resolve_event_tile_sprite(sets []gamescript.TileSet, tile_id int, pos gamescript.Vec2, opacity f32) !gamescript.SpriteDraw {
	if tile_id <= 384 {
		return error('event tile id must be > 384')
	}
	if sets.len == 0 {
		return error('no tilesets loaded for event tile ${tile_id}')
	}
	set := sets[sets.len - 1]
	source_id := tile_id - 384 + set.first_id
	return gamescript.SpriteDraw{
		asset:    set.image
		position: (pos - gamescript.Vec2{8, 8}).scale(2)
		source:   set.source_rect(source_id)!
		scale_x:  2
		scale_y:  2
		opacity:  opacity
	}
}

fn (e Exporter) draw_game_priority_row(s GameSession, row int, first int, last int, mut assets GameAssets) ! {
	m := s.world.tilemap
	tone := m.visual.draw_tone(m.ambient)
	mut x0 := m.camera.x / m.tile_size.x
	mut x1 := (m.camera.x + 320) / m.tile_size.x + 1
	if m.wrapping {
		if x0 <= 0 { x0-- }
	} else {
		x0 = math.max(0, x0)
		x1 = math.min(m.size.x - 1, x1)
	}
	for height in 1 .. 6 {
		y := row - height
		if y < first || y > last || (!m.wrapping && y >= m.size.y) {
			continue
		}
		for layer in s.loaded.layers[height] {
			for x in x0 .. x1 + 1 {
				pos :=
					gamescript.Vec2{x * m.tile_size.x - m.camera.x, y * m.tile_size.y - m.camera.y}
				col := ((x % m.size.x) + m.size.x) % m.size.x
				graphic := layer.draw_tile(pos, col, row, s.loaded.sets, height, 1)!
				if graphic.asset != '' {
					e.draw_game_sprite(graphic, pos, tone, mut assets)!
				}
			}
		}
	}
}

fn (e Exporter) draw_game_actor(actor gamescript.Entity, s GameSession, mut assets GameAssets) ! {
	for camera in gamescript.entity_draw_cameras(s.world.tilemap) {
		e.draw_game_actor_at(actor, s, camera, mut assets)!
	}
}

fn (e Exporter) draw_game_actor_at(actor gamescript.Entity, s GameSession, camera gamescript.Vec2, mut assets GameAssets) ! {
	if mut credits := s.loaded.credits_text[actor.state.id] {
		// Runtime position and active state belong to the ordinary entity scheduler.
		// Only the initial text and its font are kept in the specialized wrapper.
		credits.entity = actor
		if pos := credits.draw_position(camera) {
			tint := gamescript.credits_entity_tint
			assets.fonts.draw_centered(e.renderer, s.locale.map_text(0, credits.text), pos.x, pos.y, FontPaint{
				role: if credits.small_font { .small } else { .game }
				scale: credits.scale
				color: core.Color{tint.r, tint.g, tint.b, tint.a}
			})
		}
		return
	}
	graphic := actor.graphic
	pos := actor.pixel_pos() - camera -
		gamescript.Vec2{0, actor.jump_visual_height()}
	if graphic.opacity <= 0 {
		return
	}
	if graphic.character_name != '' {
		sheet := gamescript.actor_sheet(graphic.character_name, s.world.flags.is_flag_set(160, s.world.flag_context))
		asset := 'npc/${sheet}'
		tex := assets.load_plain(asset) or {
			return error('map${s.world.tilemap.map_id} entity=${actor.state.id} page=${actor.state.current_page_index} sheet=${graphic.character_name} draw actor: ${err}')
		}
		w, h := tex.w / 4, tex.h / 4
		dir := math.max(0, (int(actor.state.direction) - 2) / 2)
		draw := gamescript.SpriteDraw{
			asset:    asset
			source:   gamescript.Rect{(actor.state.frame_index % 4) * w, dir * h, w, h}
			position: gamescript.Vec2{(pos.x - w / 2) * 2, (pos.y + 8 - h) * 2}
			scale_x:  2
			scale_y:  2
			opacity:  f32(graphic.opacity) / 255
			hue:      graphic.character_hue
			blend:    if graphic.blend_type == 1 { .additive } else { .normal }
		}
		if actor.is_collectible() {
			e.draw_collectible(actor, s, draw, mut assets)!
			return
		}
		e.draw_game_sprite(draw, gamescript.Vec2{},
			s.world.tilemap.visual.draw_tone(s.world.tilemap.ambient), mut assets)!
		if sheet.starts_with('en') && s.saves.settings.chromatic_aberration {
			e.draw_actor_aberration(draw, actor.character_aberration, s.world.tilemap.visual.draw_tone(s.world.tilemap.ambient), mut assets)!
		}
		lightmap := 'lightmaps/${sheet}'
		if assets.exists(lightmap) {
			source :=
				gamescript.Rect{draw.source.x * 2, draw.source.y * 2, draw.source.w * 2, draw.source.h * 2}
			e.draw_game_sprite(gamescript.SpriteDraw{
				...draw
				asset:   lightmap
				blend:   .additive
				source:  source
				scale_x: 1
				scale_y: 1
			}, gamescript.Vec2{}, gamescript.GameTone{}, mut assets)!
		}
	} else if graphic.tile_id > 384 {
		draw := resolve_event_tile_sprite(s.loaded.sets, graphic.tile_id, pos,
			f32(graphic.opacity) / 255) or {
			return error('map${s.world.tilemap.map_id} entity=${actor.state.id} page=${actor.state.current_page_index} tile_id=${graphic.tile_id} draw event tile: ${err}')
		}
		e.draw_game_sprite(draw, gamescript.Vec2{},
			s.world.tilemap.visual.draw_tone(s.world.tilemap.ambient), mut assets)!
	}
}

fn (e Exporter) draw_game_dialog(s GameSession, mut assets GameAssets) ! {
	fonts := assets.fonts
	match s.dialog.kind {
		'modal' {} // TWM child window is composited on the desktop, not baked into the game.
		'enter_name' {
			e.draw_name_input(s, mut assets)!
		}
		'special' {
			box := s.dialog.special
			if box.kind == .tutorial {
				e.draw_game_tutorial(s, mut assets)!
				return
			}
			if box.kind == .document {
				e.draw_document_box(box, box.red_document, mut assets)!
				return
			}
			alpha := u8(box.alpha * 255)
			if box.kind == .credits {
				e.draw_game_credits(box, s.world.flags.is_flag_set(104, s.world.flag_context), fonts)
				return
			}
			if box.kind == .desktop {
				bg := assets.load('pictures/cg_desktop_messagebox')!
				draw_game_texture(e.renderer, bg, SdlRect{0, 0, bg.w, bg.h},
					SdlRect{0, 0, bg.w * 2, bg.h * 2}, alpha, C.SDL_BLENDMODE_BLEND, 255)
				y := game_canvas.y / 2 - box.lines.len * 12
				for i, line in box.lines {
					fonts.draw_centered(e.renderer, line, game_canvas.x / 2, y + i * 24,
						FontPaint{color: core.Color{0, 0, 0, alpha}})
				}
				return
			}
			ending := box.kind == .ending
			e.fill_screen_alpha(u8(box.alpha * if ending { 128 } else { 230 }))
			lines := if ending { box.lines } else { box.visible_document_lines() }
			y := if ending { game_canvas.y / 2 - lines.len * 12 } else { 170 }
			role := if box.kind == .document { FontRole.small } else { .game }
			mut tint := gamescript.color_white
			for i, line in lines {
				runs := text_color_runs(line)
				mut x := game_canvas.x / 2 - fonts.measure(runs.map(it.text).join(''), role, 1) / 2
				for run in runs {
					if run.code >= 0 {
						tint = gamescript.text_color(run.code)
					}
					fonts.draw(e.renderer, run.text, x, y + i * 24, FontPaint{
						role:  role
						color: core.Color{tint.r, tint.g, tint.b, alpha}
					})
					x += fonts.measure(run.text, role, 1)
				}
			}
		}
		'text', 'choices', 'number_input' {
			box := s.dialog.text
			bounds := box.bounds
			dst := SdlRect{bounds.x * 2, bounds.y * 2, bounds.w * 2, bounds.h * 2}
			C.SDL_SetRenderDrawBlendMode(e.renderer, C.SDL_BLENDMODE_BLEND)
			if box.style == .gold_border {
				inner := SdlRect{dst.x + 8, dst.y + 8, dst.w - 16, dst.h - 16}
				C.SDL_SetRenderDrawColor(e.renderer, 24, 12, 30, u8(box.alpha * 210))
				C.SDL_RenderFillRect(e.renderer, voidptr(&inner))
				e.draw_game_window_frame(bounds, u8(box.alpha * 255), mut assets)!
			}
			if box.portrait != '' && assets.exists('facepics/${box.portrait}') {
				asset := 'facepics/${box.portrait}'
				face := assets.load(asset)!
				e.draw_game_sprite(gamescript.SpriteDraw{
					asset:    asset
					position: gamescript.Vec2{dst.x + dst.w - 112, dst.y + 16}
					source:   gamescript.Rect{0, 0, face.w, face.h}
					scale_x:  if box.portrait == 'af' { f32(1) } else { f32(2) }
					scale_y:  if box.portrait == 'af' { f32(1) } else { f32(2) }
					opacity:  box.alpha
				}, gamescript.Vec2{}, gamescript.GameTone{}, mut assets)!
			}
			base := gamescript.Vec2{(bounds.x + box.padding.x) * 2, (bounds.y + box.padding.y) * 2}
			if box.number_var >= 0 && !box.rolling() {
				ja := s.locale.current.lang_code == 'ja'
				asset := if ja { 'ui/name_select_letter_cursor' } else { 'ui/number_cursor' }
				tex := assets.load(asset)!
				spacing := tex.w + if ja { 0 } else { 5 }
				y := base.y + box.lines.len * 24
				e.draw_game_sprite(gamescript.SpriteDraw{
					asset:    asset
					position: gamescript.Vec2{base.x + box.digit_index * spacing, y - 1}
					source:   gamescript.Rect{0, 0, tex.w, tex.h}
					opacity:  box.cursor_alpha * box.alpha
				}, gamescript.Vec2{}, gamescript.GameTone{}, mut assets)!
				mut tint := box.color
				for i, digit in box.digits {
					if s.world.flags.is_flag_set(179, s.world.flag_context) && i < 4 { tint = gamescript.text_color([
							4,
							2,
							1,
							3,
						][i]) }
					fonts.draw_centered(e.renderer, digit.str(), base.x + tex.w / 2 + 1 +
						i * spacing, y + 4, FontPaint{
						color: core.Color{tint.r, tint.g, tint.b, u8(box.alpha * 255)}
					})
				}
			}
			if box.choices.len > 0 && !box.rolling() {
				asset := if box.portrait != '' {
					'ui/choice_cursor_w_facepic'
				} else {
					'ui/choice_cursor'
				}
				tex := assets.load(asset)!
				e.draw_game_sprite(gamescript.SpriteDraw{
					asset:    asset
					position: gamescript.Vec2{base.x - 4, base.y +
						(box.choice_begin + box.choice_index) * 24}
					source:   gamescript.Rect{0, 0, tex.w, tex.h}
					opacity:  box.cursor_alpha * box.alpha
				}, gamescript.Vec2{}, gamescript.GameTone{}, mut assets)!
			}
			for glyph in box.glyphs {
				color :=
					core.Color{glyph.color.r, glyph.color.g, glyph.color.b, u8(box.alpha * 255)}
				fonts.draw(e.renderer, glyph.character.str(), dst.x + glyph.position.x, dst.y +
					glyph.position.y, FontPaint{ color: color })
			}
			if !box.rolling() && box.choices.len == 0 && box.number_var < 0
				&& (box.pending.len == 0 || box.forced_nod) && box.state == .opened {
				y := (bounds.y + bounds.h) * 2 - 13 + [0, 1, 2, 1][box.nod_index]
				e.draw_game_sprite(gamescript.SpriteDraw{
					asset:    'ui/item_box_arrows'
					position: gamescript.Vec2{(bounds.x + bounds.w / 2) * 2 - 8, y}
					source:   gamescript.Rect{0, 8, 16, 8}
					opacity:  box.alpha
				}, gamescript.Vec2{}, gamescript.GameTone{}, mut assets)!
			}
			C.SDL_SetRenderDrawBlendMode(e.renderer, C.SDL_BLENDMODE_NONE)
		}
		else {}
	}
}

// Entity.Draw: three additive color channels over the normal sprite,
// with the same hue/tone and half opacity.
fn (e Exporter) draw_actor_aberration(draw gamescript.SpriteDraw, state gamescript.CollectibleAberration, tone gamescript.GameTone, mut assets GameAssets) ! {
	r := draw.source
	src := SdlRect{r.x, r.y, r.w, r.h}
	for i, tint in [core.Color{255, 0, 0, 255}, core.Color{0, 255, 0, 255}, core.Color{0, 0, 255, 255}] {
		p := draw.position + state.offsets[i].scale(2)
		dst := SdlRect{p.x, p.y, int(r.w * draw.scale_x), int(r.h * draw.scale_y)}
		if !game_sprite_visible(dst) { continue }
		tex := assets.load_shaded(draw.asset, tone, draw.hue)!
		C.SDL_SetTextureBlendMode(tex.texture, C.SDL_BLENDMODE_ADD)
		C.SDL_SetTextureAlphaMod(tex.texture, u8(math.clamp(draw.opacity * 127.5, 0, 255)))
		C.SDL_SetTextureColorMod(tex.texture, tint.r, tint.g, tint.b)
		C.SDL_RenderCopy(e.renderer, tex.texture, voidptr(&src), voidptr(&dst))
		C.SDL_SetTextureColorMod(tex.texture, 255, 255, 255)
	}
}
