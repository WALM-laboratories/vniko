// Source: src/Map/MapLine.cs. Fixed-point collision geometry, no renderer.
module gamescript

import math

pub enum LineSlope {
	floor
	ceiling
	east_wall
	west_wall
}
pub struct MapLine {
pub:
	id    int
	start Vec2
	end   Vec2
	slope LineSlope
}

pub fn new_map_line(start Vec2, end Vec2, id int) !MapLine {
	d := end - start
	if d.x == 0 && d.y == 0 { return error('zero length collision line') }
	slope := if math.abs(d.x) >= math.abs(d.y) {
		if d.x > 0 { LineSlope.floor } else { LineSlope.ceiling }
	} else {
		if d.y > 0 { LineSlope.west_wall } else { LineSlope.east_wall }
	}
	return MapLine{
		id:    id
		start: start
		end:   end
		slope: slope
	}
}

// Reproduce the original dominant-axis tile walk, including half-tile padding.
pub fn (l MapLine) hash_indices(tile_size Vec2, map_size Vec2) ![]int {
	if tile_size.x <= 0 || tile_size.y <= 0 || map_size.x <= 0 { return error('invalid tile grid') }
	ts := tile_size.scale(256)
	d := l.end - l.start
	mut out := []int{}
	if math.abs(d.x) >= math.abs(d.y) {
		a, b := if d.x > 0 { l.start, l.end } else { l.end, l.start }
		ratio := f32(d.y) / f32(d.x)
		mut prev := a.y / ts.y
		out << prev * map_size.x + a.x / ts.x
		mut i := a.x + 1
		if i % ts.x != 0 { i = (i / ts.x + 1) * ts.x }
		for i <= b.x + ts.x / 2 {
			x := i / ts.x
			y := int(f32(i - a.x) * ratio + f32(a.y)) / ts.y
			out << y * map_size.x + x
			if y != prev { out << y * map_size.x + x - 1 }
			prev = y
			i += ts.x
		}
	} else {
		a, b := if d.y > 0 { l.start, l.end } else { l.end, l.start }
		ratio := f32(d.x) / f32(d.y)
		mut prev := a.x / ts.x
		out << a.y / ts.y * map_size.x + prev
		mut i := a.y + 1
		if i % ts.y != 0 { i = (i / ts.y + 1) * ts.y }
		for i <= b.y + ts.y / 2 {
			y := i / ts.y
			x := int(f32(i - a.y) * ratio + f32(a.x)) / ts.x
			out << y * map_size.x + x
			if x != prev { out << (y - 1) * map_size.x + x }
			prev = x
			i += ts.y
		}
	}
	return out
}

pub struct LineCollision {
pub:
	hit       bool
	pos       Vec2
	direction Direction
}

pub fn (l MapLine) collide(pos Vec2, old Vec2, rect Rect) LineCollision {
	mut a, mut b := l.start, l.end
	mut p, mut q := pos, old
	mut r := rect
	match l.slope {
		.floor {}
		.ceiling {
			a, b = Vec2{l.end.x, -l.end.y}, Vec2{l.start.x, -l.start.y}
			p, q = Vec2{pos.x, -pos.y}, Vec2{old.x, -old.y}
			r = Rect{rect.x, -rect.y - rect.h, rect.w, rect.h}
		}
		.east_wall {
			a, b = Vec2{-l.start.y, l.start.x}, Vec2{-l.end.y, l.end.x}
			p, q = Vec2{-pos.y, pos.x}, Vec2{-old.y, old.x}
			r = Rect{-rect.y - rect.h, rect.x, rect.h, rect.w}
		}
		.west_wall {
			a, b = Vec2{l.start.y, -l.start.x}, Vec2{l.end.y, -l.end.x}
			p, q = Vec2{pos.y, -pos.x}, Vec2{old.y, -old.x}
			r = Rect{rect.y, -rect.x - rect.w, rect.h, rect.w}
		}
	}

	miss := LineCollision{
		pos: pos
	}
	if p.x + (r.x + r.w) * 256 <= a.x || p.x + r.x * 256 >= b.x { return miss }
	ratio := f32(b.y - a.y) / f32(b.x - a.x)
	surface := int(f32(p.x - a.x) * ratio + f32(a.y))
	previous := int(f32(q.x - a.x) * ratio + f32(a.y))
	bottom := p.y + (r.y + r.h) * 256
	if bottom <= surface || p.y + r.y * 256 >= surface || q.y + (r.y + r.h) * 256 > previous + 512 {
		return miss
	}
	delta := surface - bottom
	angle := math.atan2(f64(b.y - a.y), f64(b.x - a.x))
	dx := int(math.sin(angle) * delta)
	dy := int(math.cos(angle) * delta)
	// The original labels both wall directions Right; retain that behavior.
	return match l.slope {
		.floor { LineCollision{true, Vec2{pos.x - dx, pos.y + dy}, .down} }
		.ceiling { LineCollision{true, Vec2{pos.x - dx, pos.y - dy}, .up} }
		.east_wall { LineCollision{true, Vec2{pos.x + dy, pos.y + dx}, .right} }
		.west_wall { LineCollision{true, Vec2{pos.x - dy, pos.y - dx}, .right} }
	}
}

pub fn (l MapLine) resolve(mut e Entity, rect Rect) bool {
	result := l.collide(e.state.pos, e.old_pos, rect)
	if result.hit {
		e.state.pos = result.pos
		e.state.vel = Vec2{}
		e.state.collision_direction |= 1 << (int(result.direction) / 2)
	}
	return result.hit
}
