module main

import core
import core.gamescript
import math

fn (mut s GameSession) tick_inventory(mut host WmeBootHost) ! {
	inventory_pressed := s.logical.is_pressed(.inventory)
	if s.inventory.state == .closed {
		if inventory_pressed && s.main_runner == none && s.transition == 0 {
			s.inventory.sync_from_world(s.world)
			s.inventory.open()
			host.play_sfx('menu_decision', 100, 100)!
		}
		return
	}

	s.inventory.sync_from_world(s.world)
	action := s.inventory.update(gamescript.InventoryInput{
		right:     s.logical.is_pressed(.right)
		left:      s.logical.is_pressed(.left)
		up:        s.logical.is_pressed(.up)
		down:      s.logical.is_pressed(.down)
		confirm:   s.logical.is_pressed(.ok)
		cancel:    s.logical.is_pressed(.cancel) || inventory_pressed
		in_script: s.main_runner != none
	}, mut s.world.variables)
	for sound in action.sounds {
		host.play_sfx(sound, 100, 100)!
	}
	if action.common_event > 0 {
		s.queued_common = action.common_event
	}
}

fn (e Exporter) draw_game_ui_asset(asset string, pos gamescript.Vec2, alpha u8, mut assets GameAssets) ! {
	tex := assets.load(asset)!
	draw_game_texture(e.renderer, tex, SdlRect{0, 0, tex.w, tex.h}, SdlRect{pos.x, pos.y, tex.w, tex.h},
		alpha, C.SDL_BLENDMODE_BLEND, 255)
}

fn (e Exporter) draw_game_window_frame(bounds gamescript.Rect, alpha u8, mut assets GameAssets) ! {
	tex := assets.load('ui/window_frame')!
	for y := 0; y < bounds.h; y += 8 {
		for x := 0; x < bounds.w; x += 8 {
			w := math.min(8, bounds.w - x)
			h := math.min(8, bounds.h - y)
			sx := if x == 0 {
				0
			} else if x + w == bounds.w {
				24 - w
			} else {
				8
			}
			sy := if y == 0 {
				0
			} else if y + h == bounds.h {
				24 - h
			} else {
				8
			}
			if sx != 8 || sy != 8 {
				draw_game_texture(e.renderer, tex, SdlRect{sx, sy, w, h}, SdlRect{(bounds.x + x) * 2, (
					bounds.y + y) * 2, w * 2, h * 2}, alpha, C.SDL_BLENDMODE_BLEND, 255)
			}
		}
	}
}

fn (e Exporter) draw_inventory(s GameSession, mut assets GameAssets) ! {
	m := s.inventory
	if m.state == .closed {
		return
	}
	alpha := u8(m.opacity)
	C.SDL_SetRenderDrawBlendMode(e.renderer, C.SDL_BLENDMODE_BLEND)
	for box in [gamescript.Rect{8, 8, 304, 32}, gamescript.Rect{8, 48, 304, 112}] {
		fill := box.shrink(2)
		dst := SdlRect{fill.x * 2, fill.y * 2, fill.w * 2, fill.h * 2}
		C.SDL_SetRenderDrawColor(e.renderer, 24, 12, 30, u8(m.opacity * 200 / 255))
		C.SDL_RenderFillRect(e.renderer, voidptr(&dst))
		e.draw_game_window_frame(box, alpha, mut assets)!
	}
	selected := m.data[m.current_item] or { gamescript.ItemData{} }
	text := if m.current_item < 0 {
		s.locale.twm_text('inventory_no_items_item_description')
	} else {
		s.locale.item_text(selected.id, 'description', selected.description)
	}
	for i, line in gamescript.wrap_special_text(text, 572, true, assets.fonts) {
		assets.fonts.draw_centered(e.renderer, line, 320, 36 + i * 18, FontPaint{
			role:  .small
			color: core.Color{255, 255, 255, alpha}
		})
	}
	for slot in m.visible_slots(s.world.variables.get_variable(1)) {
		pos := slot.position.scale(2)
		if slot.selected {
			e.draw_game_ui_asset('ui/item_cursor', pos, u8(m.opacity * m.cursor_alpha), mut assets)!
		}
		if slot.item.icon_name != '' {
			e.draw_game_ui_asset('item_icons/${slot.item.icon_name}', pos, alpha, mut assets)!
		}
		name := s.locale.item_text(slot.item.id, 'name', slot.item.name)
		color := if slot.equipped {
			core.Color{222, 134, 0, alpha}
		} else if slot.item.common_event_id > 0 {
			core.Color{128, 255, 128, alpha}
		} else {
			core.Color{255, 255, 255, alpha}
		}
		assets.fonts.draw_centered(e.renderer, name, pos.x + 152, pos.y + 4, FontPaint{ color: color })
	}
	C.SDL_SetRenderDrawBlendMode(e.renderer, C.SDL_BLENDMODE_NONE)
}

fn (e Exporter) draw_equipped_item(s GameSession, mut assets GameAssets) ! {
	id := s.world.variables.get_variable(1)
	item := s.inventory.data[id] or { return }
	if item.icon_name == '' {
		return
	}
	asset := 'item_icons/${item.icon_name}'
	tex := assets.load(asset)!
	dst := SdlRect{640 - tex.w * 2, 480 - tex.h * 2, tex.w * 2, tex.h * 2}
	src := SdlRect{0, 0, tex.w, tex.h}
	draw_game_texture(e.renderer, tex, src, dst, 255, C.SDL_BLENDMODE_BLEND, 255)
	if id == gamescript.clover_item_id {
		glow := assets.load(asset + '2')!
		draw_game_texture(e.renderer, glow, src, dst, u8(s.inventory.flash_opacity),
			C.SDL_BLENDMODE_BLEND, 255)
	}
}
