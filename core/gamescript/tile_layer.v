// Source: src/Map/TileLayer.cs
module gamescript

import strconv
import math

pub struct TileLayer {
pub mut:
	name  string
	size  Vec2
	tiles []i16
}

pub fn new_tile_layer(name string, size Vec2) !TileLayer {
	if size.x <= 0 || size.y <= 0 || i64(size.x) * size.y > 10000000 {
		return error('invalid layer size')
	}
	return TileLayer{
		name:  name
		size:  size
		tiles: []i16{len: size.x * size.y}
	}
}

pub fn parse_tile_layer(name string, size Vec2, encoding string, data string) !TileLayer {
	if encoding != 'csv' { return error('unsupported tile encoding: ${encoding}') }
	mut layer := new_tile_layer(name, size)!
	fields := data.split(',')
	if fields.len != layer.tiles.len { return error('tile count mismatch') }
	for i, s in fields {
		n := strconv.atoi(s.trim_space())!
		if n < -32768 || n > 32767 { return error('tile id outside signed 16 bit range') }
		layer.tiles[i] = i16(n)
	}
	return layer
}

fn (l TileLayer) index(x int, y int) !int {
	if x < 0 || y < 0 || x >= l.size.x || y >= l.size.y {
		return error('tile coordinate out of range')
	}
	return x + y * l.size.x
}

pub fn (l TileLayer) tile_id(x int, y int) !i16 {
	return l.tiles[l.index(x, y)!]
}

pub fn (mut l TileLayer) set_tile_id(x int, y int, id i16) ! {
	l.tiles[l.index(x, y)!] = id
}

fn tileset_index(sets []TileSet, id int) !int {
	if sets.len == 0 { return error('no tilesets') }
	mut result := 0
	for i, s in sets {
		if s.first_id > id { break
		 }
		result = i
	}
	return result
}

pub fn (l TileLayer) tile(x int, y int, sets []TileSet) !TileInfo {
	id := int(l.tile_id(x, y)!)
	if id == 0 { return TileInfo{} }
	return sets[tileset_index(sets, id)!].tile(id)!
}

pub fn (l TileLayer) rpgmaker_tile_id(x int, y int, sets []TileSet) !i16 {
	id := l.tile_id(x, y)!
	if id == 0 { return 0 }
	index := tileset_index(sets, int(id))!
	return i16(int(id) - sets[index].first_id + index * 48)
}

fn wrap_tile_index(n int, max int) int {
	return ((n % max) + max) % max
}

pub fn (l TileLayer) draw_tile(pos Vec2, x int, y int, sets []TileSet, height int, alpha f32) !SpriteDraw {
	id := int(l.tile_id(x, wrap_tile_index(y - height, l.size.y))!)
	if id == 0 { return SpriteDraw{} }
	s := sets[tileset_index(sets, id)!]
	return SpriteDraw{
		asset:    s.image
		position: pos
		source:   s.source_rect(id)!
		opacity:  alpha
		scale_x:  2
		scale_y:  2
	}
}

// Same visible tile window as original, with safe wrapping for arbitrary camera positions.
pub fn (l TileLayer) visible_tiles(sets []TileSet, cam Vec2, tile_size Vec2, wrapping bool, alpha f32) ![]SpriteDraw {
	if tile_size.x <= 0 || tile_size.y <= 0 || l.size.x <= 0 || l.size.y <= 0 {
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
		x1 = math.min(x1, l.size.x - 1)
		y1 = math.min(y1, l.size.y - 1)
	}
	mut out := []SpriteDraw{}
	for y := y0; y <= y1; y++ {
		for x := x0; x <= x1; x++ {
			draw := l.draw_tile(Vec2{x * tile_size.x - cam.x, y * tile_size.y - cam.y}, wrap_tile_index(x,
				l.size.x), wrap_tile_index(y, l.size.y), sets, 0, alpha)!
			if draw.asset != '' { out << draw }
		}
	}
	return out
}
