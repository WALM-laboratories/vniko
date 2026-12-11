module gamescript

import math

pub struct GlitchSegment {
pub:
	offset int
	height int
	color  GameColor
}

pub struct GlitchEffect {
pub mut:
	size       Vec2
	strength   int = 10
	interval   int = 60
	variance   int = 60
	duration   int = 20
	remaining  int
	cycle      int
	next_timer int = 60
	segments   []GlitchSegment
}

fn glitch_color(mut rng RandomSource, low f32) GameColor {
	c := apply_hue(Vec3{1, f_random(mut rng, low, 1), 1}, f_random(mut rng, 0, f32(2 * math.pi)))
	return GameColor{u8(clamp_int(int(c.x * 255), 0, 255)), u8(clamp_int(int(c.y * 255), 0, 255)), u8(clamp_int(int(c.z * 255),
		0, 255)), 255}
}

pub fn new_glitch_effect(size Vec2, strength int, interval int, variance int, duration int, mut rng RandomSource) !GlitchEffect {
	if size.x <= 0 || size.y <= 0 || strength < 0 || interval < 0 || variance < 0 || duration < 0 {
		return error('invalid glitch parameters')
	}
	return GlitchEffect{
		size:       size
		strength:   clamp_int(strength, 0, size.x)
		interval:   interval
		variance:   variance
		duration:   duration
		next_timer: random_inclusive(mut rng, 0, interval + variance)!
	}
}

fn (mut g GlitchEffect) regenerate(mut rng RandomSource) {
	g.segments.clear()
	if g.size.x <= 0 || g.size.y <= 0 { return }
	mut left := g.size.y
	for left > 0 {
		w := random_inclusive(mut rng, -g.strength, g.strength) or { 0 }
		h := random_inclusive(mut rng, g.size.y / 4, g.size.y / 2) or { 1 }
		height := clamp_int(h, 1, left)
		g.segments << GlitchSegment{
			offset: ((w % g.size.x) + g.size.x) % g.size.x
			height: height
			color:  glitch_color(mut rng, 0.75)
		}
		left -= height
	}
}

pub fn (mut g GlitchEffect) tick(mut rng RandomSource) {
	if g.remaining > 0 {
		g.remaining--
		g.cycle++
		if g.cycle >= 5 {
			g.cycle = 0
			g.regenerate(mut rng)
		}
		return
	}
	g.next_timer--
	if g.next_timer <= 0 {
		g.next_timer = random_inclusive(mut rng, g.interval, g.interval + g.variance) or {
			g.interval
		}
		g.remaining = g.duration
		g.cycle = 0
		g.regenerate(mut rng)
	}
}

pub struct GlitchSlice {
pub:
	source   Rect
	position Vec2
	tint     GameColor
}

pub fn (g GlitchEffect) slices(pos Vec2) []GlitchSlice {
	if g.remaining <= 0 || g.segments.len == 0 { return [
			GlitchSlice{
				source:   Rect{0, 0, g.size.x, g.size.y}
				position: pos
				tint:     color_white
			},
		] }
	mut out := []GlitchSlice{}
	mut y := 0
	for seg in g.segments {
		out << GlitchSlice{
			source:   Rect{seg.offset, y, g.size.x - seg.offset, seg.height}
			position: pos + Vec2{0, y}
			tint:     seg.color
		}
		out << GlitchSlice{
			source:   Rect{0, y, seg.offset, seg.height}
			position: pos + Vec2{g.size.x - seg.offset, y}
			tint:     seg.color
		}
		y += seg.height
	}
	return out
}
