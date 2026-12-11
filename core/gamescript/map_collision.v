// Source: TileMapManager.cs TileCollision and collision candidate selection.
module gamescript

import math

pub fn (mut m TileMapManager) set_collision_lines(lines []MapLine) ! {
	mut buckets := map[int][]int{}
	mut ids := map[int]bool{}
	for i, l in lines {
		if l.id in ids { return error('duplicate collision line id ${l.id}') }
		ids[l.id] = true
		for key in l.hash_indices(m.tile_size, m.size)! {
			buckets[key] << i
		}
	}
	m.map_lines = lines.clone()
	m.line_hash = buckets.move()
}

// rect is the entity's local collision box in pixels. Tile and line coordinates use 256 units/pixel.
pub fn (m TileMapManager) resolve_tile_collision(tile Rect, mut e Entity, local Rect, grid Vec2, is_map_tile bool) bool {
	mut p := e.state.pos
	r := Rect{p.x + local.x * 256, p.y + local.y * 256, local.w * 256, local.h * 256}
	if r.x >= tile.x2() || r.x2() <= tile.x || r.y >= tile.y2() || r.y2() <= tile.y { return false }
	a := Vec2{tile.x + tile.w / 2, tile.y + tile.h / 2}
	b := Vec2{r.x + r.w / 2, r.y + r.h / 2}
	vel := e.state.vel
	mut dx := math.abs(b.x - a.x)
	mut dy := math.abs(b.y - a.y)
	if tile.w > tile.h {
		dy += (tile.w - tile.h) / 2
	} else {
		dx += (tile.h - tile.w) / 2
	}
	mut d := Direction.none
	if dx > dy {
		d = if b.x >= a.x { Direction.left } else { .right }
		if vel.y == 0 {
			if b.y < tile.y {
				p.y -= math.abs(vel.x / 2)
			} else if b.y > tile.y2() {
				p.y += math.abs(vel.x / 2)
			}
		}
	} else if dx < dy {
		d = if b.y >= a.y { Direction.up } else { .down }
		if vel.x == 0 {
			if b.x < tile.x {
				p.x -= math.abs(vel.y / 2)
			} else if b.x > tile.x2() {
				p.x += math.abs(vel.y / 2)
			}
		}
	} else {
		left := b.x < a.x
		above := b.y < a.y
		horizontal := if left { Direction.right } else { Direction.left }
		vertical := if above { Direction.down } else { Direction.up }
		xdominant := if left {
			vel.x > 0 && vel.x > math.abs(vel.y)
		} else {
			vel.x < 0 && -vel.x > math.abs(vel.y)
		}
		if xdominant {
			neighbor := grid + Vec2{0, if above { -1 } else { 1 }}
			d = if is_map_tile && m.tile_solid(neighbor) { horizontal } else { vertical }
		} else {
			neighbor := grid + Vec2{if left { -1 } else { 1 }, 0}
			d = if is_map_tile && m.tile_solid(neighbor) { vertical } else { horizontal }
		}
	}
	match d {
		.right { p.x = tile.x - r.w - local.x * 256 }
		.left { p.x = tile.x2() - local.x * 256 }
		.down { p.y = tile.y - r.h - local.y * 256 }
		.up { p.y = tile.y2() - local.y * 256 }
		else {}
	}

	e.state.collision_direction |= 1 << (int(d) / 2)
	e.state.pos = p
	return true
}

struct CollisionCandidate {
	grid     Vec2
	center   Vec2
	distance i64
}

pub fn (m TileMapManager) resolve_map_collision(mut e Entity, local Rect) !int {
	if e.state.ignore_map_collision { return 0 }
	if m.size.x <= 0 || m.size.y <= 0 || m.tile_size.x <= 0 || m.tile_size.y <= 0 {
		return error('invalid collision grid')
	}
	pos := e.state.pos
	pixel := pos.div(256)
	x0 := clamp_int((pixel.x + local.x) / m.tile_size.x, 0, m.size.x - 1)
	y0 := clamp_int((pixel.y + local.y) / m.tile_size.y, 0, m.size.y - 1)
	x1 := clamp_int((pixel.x + local.x + local.w) / m.tile_size.x, 0, m.size.x - 1)
	y1 := clamp_int((pixel.y + local.y + local.h) / m.tile_size.y, 0, m.size.y - 1)
	ts := m.tile_size.scale(256)
	mut candidates := []CollisionCandidate{}
	mut line_ids := []int{}
	mut seen := map[int]bool{}
	for x := x0; x <= x1; x++ {
		for y := y0; y <= y1; y++ {
			for i in m.line_hash[y * m.size.x + x] or { []int{} } {
				if i !in seen {
					seen[i] = true
					line_ids << i
				}
			}
			if m.tile_solid(Vec2{x, y}) {
				center := Vec2{x * ts.x + ts.x / 2, y * ts.y + ts.y / 2}
				candidates << CollisionCandidate{
					grid:     Vec2{x, y}
					center:   center
					distance: math.abs(i64(pos.x) - center.x) + math.abs(i64(pos.y) - center.y)
				}
			}
		}
	}
	candidates.sort(a.distance < b.distance)
	mut hits := 0
	for c in candidates {
		if m.resolve_tile_collision(Rect{c.center.x - ts.x / 2, c.center.y - ts.y / 2, ts.x, ts.y}, mut
			e, local, c.grid, true)
		{
			hits++
		}
	}
	for i in line_ids {
		if m.map_lines[i].resolve(mut e, local) { hits++ }
	}
	return hits
}
