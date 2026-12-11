module main

import core
import os

const minimap_niko = 'niko_icon'
const minimap_warp = 'warp_icon'

fn load_minimap(wd string, current_map string) (core.MinimapView, map[string]XnbTexture) {
	data_dir := os.join_path(wd, 'game', 'gamedata')
	info := os.read_file(os.join_path(data_dir, 'oneshot_minimap_info.json')) or { '' }
	nodes := os.read_file(os.join_path(data_dir, 'oneshot_minimap_nodes.json')) or { '' }
	entries := core.minimap_entries_from_json(info)
	links := core.minimap_links_from_json(nodes)
	zones := core.minimap_zone_keys(info)
	mut names := [minimap_niko, minimap_warp]
	for entry in entries {
		if entry.image != '' && entry.image !in names {
			names << entry.image
		}
	}
	mut assets := map[string]XnbTexture{}
	content_dir := os.join_path(wd, 'game', 'content', 'ui', 'minimap')
	for name in names {
		asset := load_xnb_file(os.join_path(content_dir, '${name}.xnb')) or { continue }
		assets[name] = asset
	}
	view := core.new_minimap_view(zones, entries, links, current_map)
	mut layout_view := view
	mut placed := 0
	mut warps := 0
	for _ in zones {
		layout := layout_minimap(layout_view, assets)
		placed += layout.rooms.len
		warps += layout.warps.len
		layout_view.next_zone()
	}
	println('minimap: zones=${zones.len} entries=${entries.len} warps=${core.minimap_warps_present(entries)} links=${links.len} decoded=${assets.len}/${names.len} placed=${placed} warp_icons=${warps} current_map=${current_map} marked=${layout_minimap(view,
		assets).niko.w > 0}')
	return view, assets
}

struct MinimapSprite {
	name string
	rect SdlRect
}

struct MinimapLayout {
mut:
	rooms    []MinimapSprite
	warps    []MinimapSprite
	selected SdlRect
	niko     SdlRect
}

fn layout_minimap(view core.MinimapView, assets map[string]XnbTexture) MinimapLayout {
	rooms := view.entries()
	mut layout := MinimapLayout{}
	mut left, mut top := 0, 0
	mut right, mut bottom := 0, 0
	for room in rooms {
		asset := assets[room.image] or { continue }
		if layout.rooms.len == 0 || room.offset_x < left { left = room.offset_x }
		if layout.rooms.len == 0 || room.offset_y < top { top = room.offset_y }
		if layout.rooms.len == 0 || room.offset_x + asset.w > right {
			right = room.offset_x + asset.w
		}
		if layout.rooms.len == 0 || room.offset_y + asset.h > bottom {
			bottom = room.offset_y + asset.h
		}
		layout.rooms << MinimapSprite{
			name: room.image
			rect: SdlRect{room.offset_x, room.offset_y, asset.w, asset.h}
		}
	}
	if layout.rooms.len == 0 {
		return layout
	}
	// Fit the authored layout inside the panel while preserving proportions.
	width, height := right - left, bottom - top
	num := if 544 * height < 336 * width { 544 } else { 336 }
	den := if num == 544 { width } else { height }
	x := (640 - width * num / den) / 2
	y := (480 - height * num / den) / 2
	for i, sprite in layout.rooms {
		layout.rooms[i] = MinimapSprite{
			name: sprite.name
			rect: SdlRect{x + (sprite.rect.x - left) * num / den, y +
				(sprite.rect.y - top) * num / den, sprite.rect.w * num / den, sprite.rect.h * num / den}
		}
	}
	for room in rooms {
		asset := assets[room.image] or { continue }
		if room.map_id == view.selected {
			layout.selected = SdlRect{x + (room.offset_x - left) * num / den, y +
				(room.offset_y - top) * num / den, asset.w * num / den, asset.h * num / den}
		}
		marker_x := if room.has_warp { room.warp_x } else { room.offset_x + asset.w / 2 }
		marker_y := if room.has_warp { room.warp_y } else { room.offset_y + asset.h / 2 }
		sx, sy := x + (marker_x - left) * num / den, y + (marker_y - top) * num / den
		if room.has_warp {
			if icon := assets[minimap_warp] {
				layout.warps << MinimapSprite{
					name: minimap_warp
					rect: SdlRect{sx - icon.w / 2, sy - icon.h / 2, icon.w, icon.h}
				}
			}
		}
		if room.map_id == view.current_map && room.map_id != '-1' {
			if icon := assets[minimap_niko] {
				layout.niko = SdlRect{sx - icon.w / 2, sy - icon.h - 8, icon.w, icon.h}
			}
		}
	}
	return layout
}

fn handle_minimap_key(mut view core.MinimapView, sym i32) bool {
	match sym {
		C.SDLK_ESCAPE { return false }
		C.SDLK_TAB { view.next_zone() }
		C.SDLK_LEFT { view.move('left') }
		C.SDLK_RIGHT { view.move('right') }
		C.SDLK_UP { view.move('up') }
		C.SDLK_DOWN { view.move('down') }
		else {}
	}

	return true
}

fn (mut e Exporter) upload_minimap(assets map[string]XnbTexture) map[string]voidptr {
	mut textures := map[string]voidptr{}
	for name, asset in assets {
		tex := e.make_texture(asset)
		if tex != 0 {
			C.SDL_SetTextureBlendMode(tex, C.SDL_BLENDMODE_BLEND)
			textures[name] = tex
		}
	}
	return textures
}

fn (e Exporter) draw_minimap(view core.MinimapView, layout MinimapLayout, textures map[string]voidptr, fonts GameFonts) {
	C.SDL_SetRenderDrawColor(e.renderer, 20, 22, 32, 255)
	panel := SdlRect{16, 16, 608, 448}
	C.SDL_RenderFillRect(e.renderer, &panel)
	for sprite in layout.rooms {
		if tex := textures[sprite.name] {
			C.SDL_RenderCopy(e.renderer, tex, unsafe { nil }, &sprite.rect)
		}
	}
	for sprite in layout.warps {
		if tex := textures[sprite.name] {
			C.SDL_RenderCopy(e.renderer, tex, unsafe { nil }, &sprite.rect)
		}
	}
	if layout.selected.w > 0 {
		C.SDL_SetRenderDrawColor(e.renderer, 255, 235, 135, 255)
		C.SDL_RenderDrawRect(e.renderer, &layout.selected)
	}
	if layout.niko.w > 0 {
		if tex := textures[minimap_niko] {
			C.SDL_RenderCopy(e.renderer, tex, unsafe { nil }, &layout.niko)
		}
	}
	fonts.draw(e.renderer, 'Minimap: ${view.zone()} | Selected map: ${view.selected}', 32, 28, FontPaint{
		role: .small
	})
	fonts.draw(e.renderer, 'Tab: zones   Arrows: select   M / Esc: close', 32, 436, FontPaint{
		role: .small
	})
}
