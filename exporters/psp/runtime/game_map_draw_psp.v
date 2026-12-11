module main

import core.gamescript
import math

// A GID is safe to omit only if every frame of this tileset is clear.
fn psp_mark_clear_tiles(set gamescript.TileSet, end int, mask []u8, mut clear_gids []bool) {
	if mask.len < 8 || mask[..4] != [u8(`P`), `T`, `1`, `6`]
		|| set.tile_size != gamescript.Vec2{16, 16} || set.columns < 1 { return }
	width := int(mask[4]) + 256 * int(mask[5])
	height := int(mask[6]) + 256 * int(mask[7])
	if width != set.columns * 16 || mask.len != 8 + set.columns * (height / 16) { return }
	for gid in set.first_id .. end {
		mut clear := true
		for frame in 0 .. math.max(set.anim_frames, 1) {
			index := gid - set.first_id + frame * 6 * set.columns
			if index < 0 || index >= set.tiles.len || index >= mask.len - 8 || mask[8 + index] != 1 {
				clear = false
				break
			}
		}
		clear_gids[gid] = clear
	}
}

fn psp_tile_can_skip(gid i16, clear_gids []bool) bool {
	return gid == 0 || (gid > 0 && int(gid) < clear_gids.len && clear_gids[gid])
}

// Keep the core tile order, positions and animated atlas rectangles while
// reusing the caller's storage between layers and frames.
fn psp_visible_tiles_into(layer gamescript.TileLayer, sets []gamescript.TileSet, cam gamescript.Vec2, tile_size gamescript.Vec2, wrapping bool, alpha f32, clear_gids []bool, mut out []gamescript.SpriteDraw) ! {
	out.clear()
	if tile_size.x <= 0 || tile_size.y <= 0 || layer.size.x <= 0 || layer.size.y <= 0 {
		return error('invalid tile geometry')
	}
	mut x0 := cam.x / tile_size.x
	mut y0 := cam.y / tile_size.y
	mut x1 := (cam.x + 320) / tile_size.x + 1
	mut y1 := (cam.y + 240) / tile_size.y + 1
	if wrapping {
		if x0 <= 0 { x0-- }
		if y0 <= 0 { y0-- }
	} else {
		x0 = math.max(x0, 0)
		y0 = math.max(y0, 0)
		x1 = math.min(x1, layer.size.x - 1)
		y1 = math.min(y1, layer.size.y - 1)
	}
	for y in y0 .. y1 + 1 {
		py := y * tile_size.y - cam.y
		row := if wrapping { ((y % layer.size.y) + layer.size.y) % layer.size.y } else { y }
		for x in x0 .. x1 + 1 {
			col := if wrapping { ((x % layer.size.x) + layer.size.x) % layer.size.x } else { x }
			if psp_tile_can_skip(layer.tiles[row * layer.size.x + col], clear_gids) { continue }
			pos := gamescript.Vec2{x * tile_size.x - cam.x, py}
			tile := layer.draw_tile(pos, col, y, sets, 0, alpha)!
			if tile.asset != '' {
				out << tile
			}
		}
	}
}

// Prepared priority layers have the same dimensions as the map. Only nonzero
// cells need the core tileset lookup and sprite geometry.
fn psp_priority_tiles_into(layer gamescript.TileLayer, sets []gamescript.TileSet, columns gamescript.Vec2, y int, cam gamescript.Vec2, tile_size gamescript.Vec2, clear_gids []bool, mut out []gamescript.SpriteDraw) ! {
	out.clear()
	width, height := layer.size.x, layer.size.y
	if width <= 0 || height <= 0 {
		return error('invalid priority layer geometry')
	}
	wrapped_y := ((y % height) + height) % height
	row := wrapped_y * width
	screen_y := y * tile_size.y - cam.y
	mut col := ((columns.x % width) + width) % width
	for x in columns.x .. columns.y + 1 {
		if !psp_tile_can_skip(layer.tiles[row + col], clear_gids) {
			pos := gamescript.Vec2{x * tile_size.x - cam.x, screen_y}
			tile := layer.draw_tile(pos, col, wrapped_y, sets, 0, 1)!
			if tile.asset != '' {
				out << tile
			}
		}
		col++
		if col == width {
			col = 0
		}
	}
}
